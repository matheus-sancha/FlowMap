import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../data/document_lock.dart';
import '../data/document_store.dart';
import '../data/flowmap_document.dart';
import '../data/known_contents.dart';

/// What the open document is doing, for the one indicator the app shows.
enum SaveState {
  /// Everything in the database has reached the file.
  saved,

  /// A change is waiting for the debounce, or is being written now.
  saving,

  /// The last write failed. The work is still in the database; the file is
  /// behind.
  ///
  /// Or the document could not be put back after another was refused
  /// ([DocumentSession.resume]). Then it is the other way round: its file, or
  /// its conflict copy, has all the work, and the tables may hold another
  /// document.
  failed,

  /// The file on disk is no longer the one this session read or wrote —
  /// renamed over, restored, or synced in from elsewhere — so it is not saved
  /// over. The work is still in the database, and leaving the document keeps
  /// it as a separate copy beside the file.
  conflict,
}

/// The open document: its file, its lock, and the write-through that keeps the
/// two in step.
///
/// **There is no Save button** (#37). Every edit commits to the working database
/// exactly as it always has — §12 has never had a Save, and unsaved work would
/// be new vocabulary on every screen for people who cannot be walked through
/// recovery. The file simply follows.
///
/// **Changes are noticed through Drift rather than through the app.** Every
/// write raises a table update, so this watches the database instead of asking
/// nine repositories to report in. That is what keeps #37's promise that all
/// nine are untouched.
///
/// **A run does not dirty the document.** Runs belong to the machine, not the
/// file (#37), and pressing Simulate writes hundreds of thousands of rows — so
/// the eight `simulation_run*` tables are deliberately not watched. Without
/// that, every simulation would rewrite the document over the network for no
/// reason.
class DocumentSession {
  DocumentSession._({
    required this.file,
    required this.lock,
    required this._store,
    required this._db,
    required this.projectId,
    required this.projectName,
    required this._debounce,
    required this._onDisk,
    required this.somethingMissing,
    required this._originalCopy,
  }) : _detachedAs = _onDisk.bytes;

  /// How long a change waits before it is written.
  ///
  /// Long enough that typing a name is one write rather than twelve, short
  /// enough that closing the lid a second later has already saved. It matters
  /// most on a network share, which is where #37 expects these files to live.
  static const defaultDebounce = Duration(seconds: 2);

  final File file;
  final DocumentLock lock;
  final DocumentStore _store;
  final GeneratedDatabase _db;
  final String projectId;
  final String projectName;

  /// Whether the file referred to something it did not carry, so that what is
  /// open is not quite what it held. See [DocumentStore.load].
  final bool somethingMissing;

  /// Where the file as it was opened is kept, when [somethingMissing]: what is
  /// saved over it no longer has all it held. Null until that worked, and until
  /// then nothing is saved over it.
  File? get originalCopy => _originalCopy;
  File? _originalCopy;

  /// Whether [file] is the only one that holds all it was opened with.
  bool get owesOriginal => somethingMissing && _originalCopy == null;

  final Duration _debounce;

  StreamSubscription<void>? _watch;
  Timer? _pending;
  Future<void>? _writing;

  /// The one save waiting for [_writing] to end, however many asked for it.
  Future<void>? _next;

  /// How many edits this session has heard, so that a write can tell whether
  /// one arrived while it ran.
  int _edits = 0;

  /// [_edits] as the last [detach] left it, so that [resume] can tell whether
  /// one was made since.
  int _editsPutAway = 0;

  /// The one [close] there is, however many asked for it.
  Future<void>? _closing;

  /// True once this session is being put away, and after: nothing schedules a
  /// save, and only [detach]'s own last write runs, until it [resume]s.
  bool _detached = false;

  /// Whether the last [detach] left the work in a file.
  bool _detachedOk = false;

  /// The [detach] still writing, if one is.
  Future<bool>? _detaching;

  /// Whether [detach] was asked for since the last [resume] began, so that one
  /// still reading the document back leaves it put away.
  ///
  /// **A second guard.** `OpenDocument` opens one document at a time, so nothing
  /// in the app asks for that today. It stays because without it this session,
  /// used by itself, would save the next document over this one's file.
  bool _leftAgain = false;

  /// What this session last read from or wrote to [file].
  ///
  /// **A file is only ever saved over when it is still this.** The second loss
  /// on 2026-09-13 was a session holding a path whose file had been replaced
  /// under it — the restored Q1, renamed into the damaged one's place — and one
  /// more write would have put the damaged tables over it again.
  KnownContents _onDisk;

  /// What [resume] reloads: the file as opened, or what [detach] last wrote,
  /// wherever it wrote it.
  Uint8List _detachedAs;

  /// Where this session's work went when its file had been replaced, if it did.
  File? get conflictCopy => _conflictCopy;
  File? _conflictCopy;

  final _states = StreamController<SaveState>.broadcast();

  /// The save indicator's source: `saved 14:22` / `saving…`.
  Stream<SaveState> get states => _states.stream;

  SaveState _state = SaveState.saved;
  SaveState get state => _state;

  DateTime? _savedAt;

  /// When the file last matched the database.
  DateTime? get savedAt => _savedAt;

  /// Opens [path] into the working database and begins following it.
  ///
  /// Returns null when someone else holds the lock — the caller offers a
  /// read-only copy rather than a way to force it. The tables may have been
  /// replaced by then: they are filled while the lock settles, and somebody who
  /// took it at the same moment can still turn out to be the one who has it.
  ///
  /// **When it throws, the tables are as they were.** The load is the last thing
  /// here that can fail, and it is all or nothing.
  static Future<DocumentSession?> open(
    String path, {
    required GeneratedDatabase db,
    required String user,
    required String machine,
    Duration debounce = defaultDebounce,
  }) async {
    final file = File(path);
    final onDisk = await KnownContents.read(file);
    final document = await FlowmapDocument.readInBackground(onDisk.bytes);
    if (document.manifest.isFromNewerFormat) {
      throw DocumentFormatException(
        'This document was written by a newer version of FlowMap. '
        'Update FlowMap to open it.',
      );
    }

    final store = DocumentStore(db);
    var somethingMissing = false;
    final lock = await DocumentLock.acquire(
      path,
      user: user,
      machine: machine,
      meanwhile: () => Future.wait([
        store.load(document).then((found) => somethingMissing = found),
        DocumentStore.removeAbandoned(
          file,
          justWritten: DocumentLock.lockPathFor(path),
        ),
      ]),
    );
    if (lock == null) return null;
    // Only now: a file somebody else has is not this session's to save over, so
    // there is nothing to keep it from.
    File? originalCopy;
    if (somethingMissing) {
      try {
        originalCopy = await _keepOriginal(file, onDisk.bytes);
      } catch (_) {
        // Still opened, because nobody is kept out of their own work. [_write]
        // tries again, and does not touch the file before it has worked.
      }
    }
    announceLoad(db);

    final session = DocumentSession._(
      file: file,
      lock: lock,
      store: store,
      db: db,
      projectId: document.manifest.projectId,
      projectName: document.manifest.projectName,
      debounce: debounce,
      onDisk: onDisk,
      somethingMissing: somethingMissing,
      originalCopy: originalCopy,
    );
    session._savedAt = DateTime.now();
    session._follow();
    return session;
  }

  /// Tells every stream reading a working table that its rows were replaced.
  ///
  /// **A load raises no table update of its own** (see `DocumentStore.load`),
  /// so without this every list already on screen went on showing the previous
  /// document — which is what Resources did on 2026-09-13.
  ///
  /// **Called before a session follows, never after.** Drift delivers these
  /// synchronously to the listeners present at that moment, so the session about
  /// to follow does not hear its own load as an edit; and a session that was
  /// following has already [detach]ed, so what it hears saves nothing.
  static void announceLoad(GeneratedDatabase db) {
    db.notifyUpdates({
      for (final info in db.allTables)
        if (DocumentStore.workingTables.contains(info.actualTableName))
          TableUpdate.onTable(info),
    });
  }

  /// Watches every table the document owns, and nothing else.
  void _follow() {
    final watched = [
      for (final info in _db.allTables)
        if (DocumentStore.workingTables.contains(info.actualTableName)) info,
    ];
    _watch = _db
        .tableUpdates(TableUpdateQuery.onAllTables(watched))
        .listen((_) => _markDirty());
  }

  void _markDirty() {
    _edits++;
    _saveSoon();
  }

  void _saveSoon() {
    // In conflict nothing is written until the document is left, so there is
    // nothing to schedule. While it is being left the last write counts the
    // edits itself, and goes again for one it missed.
    if (_closing != null || _detached || _state == SaveState.conflict) return;
    _emit(SaveState.saving);
    _pending?.cancel();
    // Restarted on every change, so a burst of edits is one write at the end
    // rather than one per keystroke.
    _pending = Timer(_debounce, () {
      // Cleared, so that [_pending] only ever means a save still to come. Left
      // here, a save that then waited for another took itself for a newer one
      // and gave way to it, and the edit was never written (#93).
      _pending = null;
      unawaited(_flush());
    });
  }

  /// Writes now, whatever the debounce was going to do.
  ///
  /// Used on close, and by anything that wants the file current before it is
  /// read by something else.
  Future<void> save() async {
    _pending?.cancel();
    _pending = null;
    await _flush();
  }

  Future<void> _flush() async {
    // A detached session's tables may already hold another document, and a
    // capture now would write that document into this one's file.
    if (_detached) return;
    // One writer at a time inside the process, too: two overlapping captures
    // would race to rename over the same file. Everything asked for during a
    // write is one more write after it.
    final inFlight = _writing;
    if (inFlight != null) return _next ??= _flushAfter(inFlight);
    final work = _write();
    _writing = work;
    try {
      await work;
    } finally {
      if (identical(_writing, work)) _writing = null;
    }
  }

  /// Writes once [inFlight] has ended, unless a newer edit's debounce is still
  /// running and will, or [inFlight] found the file replaced.
  Future<void> _flushAfter(Future<void> inFlight) async {
    await inFlight;
    _next = null;
    if (_pending != null || _state == SaveState.conflict) return;
    await _flush();
  }

  /// Whether the file at [file]'s path is still the one this session knows.
  ///
  /// A file that is simply gone is: writing it again replaces nothing.
  Future<bool> fileIsStillOurs() => _onDisk.isStillIn(file);

  /// Captures the database and writes it to [file].
  ///
  /// When [leaving], a file replaced on disk gets the work beside it as a
  /// conflict copy instead, because this is the last chance to keep it.
  /// Returns whether the work is now in a file somewhere.
  Future<bool> _write({bool leaving = false}) async {
    try {
      // Nothing was changed, so the file holds everything already, if it is
      // still there.
      if (owesOriginal && leaving && _edits == 0 && await file.exists()) {
        return true;
      }
      final edits = _edits;
      _emit(SaveState.saving);
      if (owesOriginal) {
        _originalCopy = await _keepOriginal(file, _onDisk.bytes);
      }
      final document = await _store.capture(
        projectId: projectId,
        projectName: projectName,
      );
      // **A document without its project is never the work** — it is what a
      // capture of somebody else's tables looks like, which is exactly what
      // the first loss wrote. Whatever led here, it is written nowhere.
      //
      // And when leaving, tables that do not hold this project hold none of
      // its work either, so there is nothing to keep and nothing to stop the
      // next document opening — which is the state the damaged Q1 left behind.
      if (document.project['projects']?.isEmpty ?? true) {
        _emit(SaveState.failed);
        return leaving;
      }
      final bytes = await document.writeInBackground();

      if (!await DocumentStore.writeAtomically(
        file,
        bytes,
        onlyIf: fileIsStillOurs,
      )) {
        if (!leaving) {
          _emit(SaveState.conflict);
          return false;
        }
        // The same copy when this leaving has already made one, and is
        // writing again for an edit made meanwhile.
        final copy =
            _conflictCopy ??
            File(_pathBeside(file.path, 'conflict', DateTime.now()));
        await DocumentStore.writeAtomically(copy, bytes);
        _conflictCopy = copy;
        _detachedAs = bytes;
        _emit(SaveState.conflict);
        return true;
      }

      _onDisk = KnownContents(bytes);
      _detachedAs = bytes;
      await _onDisk.noteTime(file);
      _savedAt = DateTime.now();
      // An edit heard since the capture is not in what was just written. It
      // has a save of its own coming, and that one says `saved`.
      if (_edits == edits) _emit(SaveState.saved);
      return true;
    } catch (_) {
      // **Never thrown at the app.** A share that has gone away, a file gone
      // read-only, a disk that is full: the work is still in the database and
      // the next change tries again. What must not happen is an edit failing
      // because saving did.
      _emit(SaveState.failed);
      return false;
    }
  }

  /// Writes [bytes], which [file] was opened with, beside it, and returns where.
  ///
  /// **One copy, however often the file is opened before anything is saved over
  /// it**: a copy that already holds just this is the answer.
  static Future<File> _keepOriginal(File file, Uint8List bytes) async {
    final kept = await _originalAlreadyKept(file, bytes);
    if (kept != null) return kept;
    while (true) {
      final copy = File(_pathBeside(file.path, 'original', DateTime.now()));
      if (await DocumentStore.writeAtomically(
        copy,
        bytes,
        // Taken since the name was chosen, it is somebody's.
        onlyIf: () async => !await copy.exists(),
      )) {
        return copy;
      }
    }
  }

  static Future<File?> _originalAlreadyKept(File file, Uint8List bytes) async {
    final stem = RegExp.escape(_stemOf(file.path));
    final name = RegExp(
      '^$stem \\(original [^)]*\\)\\.flowmap\$',
      caseSensitive: false,
    );
    try {
      await for (final found in file.parent.list()) {
        if (found is File &&
            name.hasMatch(p.basename(found.path)) &&
            await KnownContents(bytes).isStillIn(found)) {
          return found;
        }
      }
    } catch (_) {
      // One copy too many is better than none.
    }
    return null;
  }

  /// What the names of [path]'s siblings begin with: its own without the
  /// ending, cut where a longer one would leave no room for what
  /// [_pathBeside] and a temporary file add to it.
  ///
  /// A name can have 255 bytes, or on Windows 255 characters, which are never
  /// more than its bytes. What is added takes up to 55.
  static String _stemOf(String path) {
    var stem = p
        .basename(path)
        .replaceFirst(RegExp(r'\.flowmap$', caseSensitive: false), '');
    while (utf8.encode(stem).length > 200) {
      stem = String.fromCharCodes(stem.runes.take(stem.runes.length - 1));
    }
    return stem;
  }

  /// A sibling of [path] that says [what] it holds: `conflict` for work its
  /// file could not take — `Plan Q1 (conflict 2026-09-13 2031).flowmap` — and
  /// `original` for a file as it was opened. Never a name already taken.
  static String _pathBeside(String path, String what, DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    final dir = p.dirname(path);
    final stem = _stemOf(path);
    final stamp =
        '${at.year}-${two(at.month)}-${two(at.day)} '
        '${two(at.hour)}${two(at.minute)}';
    var candidate = p.join(dir, '$stem ($what $stamp).flowmap');
    for (var n = 2; File(candidate).existsSync(); n++) {
      candidate = p.join(dir, '$stem ($what $stamp, $n).flowmap');
    }
    return candidate;
  }

  void _emit(SaveState next) {
    if (_state == next) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  /// Writes one last time and stops saving what is edited, **keeping the
  /// lock**.
  ///
  /// **Called before anything replaces the working tables** — opening another
  /// document, or creating one. Closing afterwards is too late, because a close
  /// writes and by then the tables hold the other document: A's session
  /// captured B, found no row for A's project, and wrote B's plant and an empty
  /// project over A's file. That is what emptied `Plan Q1.flowmap` on
  /// 2026-09-13.
  ///
  /// Returns whether the work is now in a file — this session's own, or a
  /// conflict copy beside it when its own was replaced on disk. When it is in
  /// neither, the caller must not replace the tables — the only copy of the
  /// last edit is in them — and [resume]s instead. Asked again while the first
  /// is still writing, the answer is no: the work is not in a file yet. Asked
  /// while [resume] reads the document back, it is what it was before that, and
  /// the document stays put away.
  Future<bool> detach() async {
    if (_detached) {
      _leftAgain = true;
      return _detachedOk;
    }
    _detached = true;
    _detachedOk = false;
    _pending?.cancel();
    _pending = null;
    _detachedOk = await (_detaching = _writeLast());
    _detaching = null;
    return _detachedOk;
  }

  /// Writes until the file holds every edit sent to the database by the end of
  /// the write.
  ///
  /// **It listens all along**, because on a slow folder an edit can be made
  /// after the write has read the tables and before it is over (#99).
  Future<bool> _writeLast() async {
    await _writing;
    // An earlier leaving's copy is a file of its own by now, and somebody may
    // have it open.
    _conflictCopy = null;
    bool kept;
    int edits;
    do {
      edits = _edits;
      kept = await _write(leaving: true);
      await _hearEditsUnderWay();
    } while (_edits != edits);
    _editsPutAway = edits;
    return kept;
  }

  /// Returns once every edit already sent to the database has been heard.
  ///
  /// **An edit is heard only when it has committed**, so one sent during a
  /// write can still be on its way when the write ends. The database answers in
  /// the order it was asked, so by the time it answers this, it has answered
  /// that edit. A plain read on purpose: a transaction starts ahead of a single
  /// statement sent before it.
  ///
  /// **What is sent after this read is not waited for**: an edit begun once the
  /// last write has ended, or the write of one that reads first, outside a
  /// transaction, and is still reading.
  Future<void> _hearEditsUnderWay() async {
    try {
      await _db.customSelect('SELECT 1').get();
    } catch (_) {
      // A database that cannot answer this has no edit to hand over either, and
      // must not keep the document from closing.
    }
  }

  /// Follows the database again after a [detach] that led nowhere.
  ///
  /// With [reload] the tables are refilled from this session's own file first,
  /// for when they hold something else by now. That is exact, because a
  /// replacement only starts once [detach] said the file held everything.
  ///
  /// Throws when that cannot be done. The tables may then hold another document,
  /// so this one stays put away, and says that it is not saving: all there is
  /// to do is to close it, or to try again.
  ///
  /// Does nothing while the detach is still writing, or once the document is
  /// being closed: following again would save after the lock is gone.
  Future<void> resume({required bool reload}) async {
    if (_closing != null || !_detached || _detaching != null) return;
    if (reload) {
      _leftAgain = false;
      // What [detach] wrote, wherever it went: the file, or the conflict copy
      // when the file was no longer this session's.
      //
      // **The tables are claimed before anything is waited for**, and unpacking
      // it takes a moment on another isolate: a document opened meanwhile then
      // loads after this one, and is not overwritten by it.
      try {
        await _db.transaction(() async {
          await _watch?.cancel();
          await _store.load(await FlowmapDocument.readBack(_detachedAs));
        });
      } catch (_) {
        _emit(SaveState.failed);
        rethrow;
      }
      announceLoad(_db);
      if (_closing != null) return;
      // What was heard meanwhile was about the rows this has just replaced.
      _edits = _editsPutAway;
      _follow();
      // The next document is on its way into the tables, and saving now would
      // write that one over this one's file. Should it not get there, this is
      // asked for again.
      if (_leftAgain) return;
    }
    _detached = false;
    // A write that failed before is still owed to the file, and so is an edit
    // made meanwhile, which is still in tables that were kept. Neither is an
    // edit of its own: a project nobody changed can still be left as it is.
    if (_edits != _editsPutAway || _state == SaveState.failed) _saveSoon();
  }

  /// Flushes anything outstanding, releases the lock, and stops following.
  ///
  /// **The flush comes first.** Releasing a lock on a document whose last edit
  /// has not landed invites the next person to open a file that is behind. A
  /// session that has already [detach]ed wrote its last then, and does not
  /// write again: the tables may hold another document by now. One that is
  /// still detaching is waited for (#99): the window closing in the middle of a
  /// switch used to let go of the lock, and end the app, before that write did.
  ///
  /// Everyone who asks waits for the same close, so the lock is let go once —
  /// a second time could be somebody else's by then.
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    await (_detaching ?? detach());
    await _watch?.cancel();
    await lock.release();
    await _states.close();
  }
}
