import 'package:path/path.dart' as p;
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../data/database/database_providers.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../data/document_lock.dart';
import '../data/document_migration.dart';
import '../data/documents_directory.dart';
import '../data/document_store.dart';
import '../data/new_document.dart';
import '../data/save_as.dart';
import '../data/recent_documents.dart';
import 'document_session.dart';

export '../data/documents_directory.dart' show documentsDirectory;
export '../data/flowmap_document.dart' show DocumentFormatException;
export '../data/recent_documents.dart' show RecentDocument;

part 'documents_providers.g.dart';

/// Who has the document at [path] open, or null when nobody can be named.
LockHolder? documentHolder(String path) => DocumentLock.holderOf(path);

/// The project name a chosen file name implies.
String projectNameFor(String path) => NewDocument.projectNameFor(path);

/// Opens the working database again after [databaseReadyProvider] failed.
///
/// **The connection, and the probe as well.** A database that failed to open is
/// not asked again by querying the same failed handle. And a probe that only
/// hears that its connection was replaced starts anew: Riverpod asks ten times
/// more, over 38 seconds, before it says that this one failed too.
void reopenDatabase(WidgetRef ref) {
  ref.invalidate(appDatabaseProvider);
  ref.invalidate(databaseReadyProvider);
}

@Riverpod(keepAlive: true)
RecentDocuments recentDocumentsStore(Ref ref) =>
    RecentDocuments(DatabaseSettingsAccess(ref.watch(appDatabaseProvider)));

/// The recent list, newest first.
@riverpod
Future<List<RecentDocument>> recentDocuments(Ref ref) =>
    ref.watch(recentDocumentsStoreProvider).load();

/// Converts any pre-document projects the first time the app runs, and reports
/// what it wrote so the start screen can show them.
///
/// Runs once per machine and is a no-op everywhere else — see
/// [DocumentMigration].
@Riverpod(keepAlive: true)
Future<List<File>> convertedDocuments(Ref ref) async {
  final db = ref.watch(appDatabaseProvider);
  final written = await DocumentMigration(
    db,
    DatabaseSettingsAccess(db),
  ).run(await documentsDirectory());

  // Anything converted is offered in the recent list, so the one machine this
  // happens on finds its work where it expects to.
  final recents = ref.read(recentDocumentsStoreProvider);
  for (final file in written.reversed) {
    await recents.remember(
      file.path,
      name: file.uri.pathSegments.last.replaceAll('.flowmap', ''),
    );
  }
  ref.invalidate(recentDocumentsProvider);
  return written;
}

/// The document that is open, or null when the app is showing the start screen.
///
/// **One document owns the working tables at a time.** Opening or creating
/// another detaches this one first — it writes its last and stops following —
/// and only then are the tables replaced; see [DocumentSession.detach].
@Riverpod(keepAlive: true)
class OpenDocument extends _$OpenDocument {
  /// The session this notifier holds, kept beside [state] because Riverpod
  /// forbids reading `state` inside `onDispose` — which is where the lock has
  /// to be released when the app goes away — and until it has closed, when
  /// [state] is already null, so that nothing goes ahead of its last write.
  DocumentSession? _held;

  /// How many times [close] has been asked for, so that an [open] that had to
  /// wait can tell whether it was overtaken by one.
  int _closes = 0;

  /// Done once the last document asked for has loaded, or could not be. It has
  /// its lock from before that, and until then nothing here can let go of it.
  Future<void> _loading = Future.value();

  /// Done once the last opening, creation or copy asked for is over.
  Future<void> _turn = Future.value();

  @override
  DocumentSession? build() {
    ref.onDispose(() => _held?.close());
    return null;
  }

  /// Opens [path], replacing whatever was open.
  ///
  /// Returns `taken` when someone else has it. What was open is then open still,
  /// unless it could not be put back ([_putBack]) and was closed: a caller looks
  /// at [state] to know. The same goes for when this throws.
  ///
  /// `opened` is also the answer when [close] was asked for while this waited
  /// for the document before it, or loaded this one: nothing is open then, and
  /// there is nothing to report. A caller that goes to the open document looks
  /// at [state] first.
  Future<OpenOutcome> open(
    String path, {
    required String user,
    required String machine,
  }) => _inTurn(
    () => _open(path, user: user, machine: machine, emptied: false),
  );

  /// Runs [act] once whatever was asked for before it is over, unless [close]
  /// was asked for while it waited.
  ///
  /// **There is one set of tables**, and each of these reads them, empties them
  /// or fills them. Two at once had one project's session following another's
  /// tables, and saving them over its own file.
  Future<OpenOutcome> _inTurn(Future<OpenOutcome> Function() act) async {
    final closes = _closes;
    final before = _turn;
    final over = Completer<void>();
    _turn = over.future;
    try {
      await before;
      if (_closes != closes) return const OpenOutcome.opened();
      return await act();
    } finally {
      over.complete();
    }
  }

  /// [open], told whether the working tables are already [emptied] of the
  /// document that is open, as [create] leaves them.
  Future<OpenOutcome> _open(
    String path, {
    required String user,
    required String machine,
    required bool emptied,
  }) async {
    final previous = state;
    // **The document already open here is not someone else's.** Asking the
    // lock again would find this session's own heartbeat and report the user
    // as holding their own project against themselves, which is what a second
    // click on a recent entry did (drive, 2026-09-13).
    if (previous != null && isSameDocument(previous.file.path, path)) {
      if (await previous.fileIsStillOurs()) return const OpenOutcome.opened();
      // **Unless the file was replaced under it** — renamed over, restored,
      // synced in. Then "already open" shows tables that are not the file, and
      // the next save would put them over it: the second loss of 2026-09-13.
      // The work is kept beside the file, the lock on this path is let go, and
      // what is on disk now is opened like any other document.
      if (await _putAway(previous) case final outcome?) return outcome;
      final kept = await _leave();
      final outcome = await _open(
        path,
        user: user,
        machine: machine,
        emptied: false,
      );
      return outcome.taken || outcome.unsaved
          ? outcome
          : OpenOutcome.opened(
              conflictCopy: kept,
              somethingMissing: outcome.somethingMissing,
              originalCopy: outcome.originalCopy,
            );
    }
    // **The open document gets out of the way before anything touches the
    // tables under it** — see [DocumentSession.detach] for what closing it
    // afterwards did to `Plan Q1.flowmap`.
    if (await _putAway(previous) case final outcome?) return outcome;

    final closes = _closes;
    final loaded = Completer<void>();
    _loading = loaded.future;
    final DocumentSession? session;
    try {
      session = await DocumentSession.open(
        path,
        db: ref.read(appDatabaseProvider),
        user: user,
        machine: machine,
      );
      if (_closes != closes) {
        // The window is waiting to go, and would leave this lock behind (#76).
        await session?.close();
        return const OpenOutcome.opened();
      }
    } catch (_) {
      // Nothing was loaded, so what the tables held they still hold, an edit
      // made since [_putAway] included. Filling them again would lose that one,
      // and could fail for the reason the load did.
      await _putBack(previous, reload: emptied);
      rethrow;
    } finally {
      loaded.complete();
    }
    if (session == null) {
      // Refused before this load touched anything, or only once it was over,
      // when somebody took the lock at the same moment — and [create] empties
      // the tables before it gets here. So they are refilled either way.
      await _putBack(previous, reload: true);
      return const OpenOutcome.taken();
    }
    ref.read(documentDatabaseProvider.notifier).replaced();

    // Released only now: closing — rather than detaching — first would leave
    // the app with nothing if the open had failed.
    await previous?.close();
    state = _held = session;

    await ref
        .read(recentDocumentsStoreProvider)
        .remember(path, name: session.projectName);
    ref.invalidate(recentDocumentsProvider);
    return OpenOutcome.opened(
      conflictCopy: previous?.conflictCopy,
      somethingMissing: session.somethingMissing,
      originalCopy: session.originalCopy,
    );
  }

  /// Gets [session] out of the way of whatever is to replace it.
  ///
  /// Returns null when the tables are free to be replaced, and otherwise what
  /// to answer instead.
  Future<OpenOutcome?> _putAway(DocumentSession? session) async {
    final closes = _closes;
    var free = true;
    if (session == null) {
      // The one closed last may still be writing out of the tables.
      await _held?.close();
    } else {
      free = await session.detach();
    }
    // Closed while this waited, usually with the window. What was to be opened
    // next would only leave its lock behind (#99).
    if (_closes != closes) return const OpenOutcome.opened();
    if (free) return null;
    await session?.resume(reload: false);
    return const OpenOutcome.unsaved();
  }

  /// Goes on with [session] after what was to replace it could not be opened, or
  /// closes it when that fails.
  ///
  /// **Never left open over tables that are not its own**: what is on screen
  /// would be another project's, or nothing, and what is typed would reach no
  /// file. Its work is in one, which is why it was let go of, and [state] is
  /// null for the caller to see.
  Future<void> _putBack(DocumentSession? session, {required bool reload}) async {
    try {
      await session?.resume(reload: reload);
    } catch (error, stack) {
      Diag.error('document.putBack', error, stack);
      await _leave();
    }
  }

  /// Writes a new document at [path] and opens it.
  ///
  /// **Creating and opening are the same act after the first line.** A new
  /// document is written to disk and then loaded through the ordinary path, so
  /// there is one loader, one lock, one autosave — and one thing that can be
  /// wrong with any of it.
  Future<OpenOutcome> create(
    String path, {
    required String projectName,
    required String plantName,
    required String user,
    required String machine,
  }) => _inTurn(() async {
    // `NewDocument` empties the working tables itself, so the open document
    // has to be out of the way before that rather than before the load.
    final previous = state;
    if (await _putAway(previous) case final outcome?) return outcome;
    try {
      await NewDocument(
        ref.read(appDatabaseProvider),
      ).create(path, projectName: projectName, plantName: plantName);
    } catch (_) {
      await _putBack(previous, reload: true);
      rethrow;
    }
    return _open(path, user: user, machine: machine, emptied: true);
  });

  /// Writes the open document to [path] as a **separate project**, and opens it.
  ///
  /// This is how a new project gets a plant, since a new document starts empty:
  /// open a reference, save a copy, and the copy is yours. The copy takes a
  /// fresh project id, so its runs are its own rather than the original's —
  /// stored runs are keyed by document id (v32), and a byte-for-byte copy would
  /// leave two files pooling one history.
  Future<OpenOutcome> saveAs(
    String path, {
    required String user,
    required String machine,
  }) => _inTurn(() async {
    final session = state;
    if (session == null) return const OpenOutcome.opened();

    // Flush first, so the copy is of what is on screen rather than of whatever
    // the debounce had last written.
    await session.save();
    // Over the project's own file this is a save like that one, which has just
    // failed to keep the file as it was.
    if (session.owesOriginal && isSameDocument(path, session.file.path)) {
      return const OpenOutcome.unsaved();
    }

    final db = ref.read(appDatabaseProvider);
    final current = await DocumentStore(
      db,
    ).capture(projectId: session.projectId, projectName: session.projectName);
    final copy = SaveAs.rename(
      current,
      newProjectId: const Uuid().v4(),
      newProjectName: SaveAs.projectNameFor(path),
      appVersion: current.manifest.appVersion,
    );
    await DocumentStore.writeAtomically(
      File(path),
      await copy.writeInBackground(),
    );

    return _open(path, user: user, machine: machine, emptied: false);
  });

  /// Flushes and releases, leaving the app on the start screen.
  ///
  /// Returns where the work went when the file had been replaced on disk.
  ///
  /// Asked again before the first is done, it waits for the same close: the
  /// window must not go in the middle of one either (#99). Nor in the middle of
  /// a load, which would leave that document locked for five minutes (#76).
  Future<File?> close() async {
    _closes++;
    final kept = await _leave();
    await _loading;
    return kept;
  }

  /// [close], for one of the others to use on its way.
  Future<File?> _leave() async {
    final session = _held;
    state = null;
    await session?.close();
    // Unless another document was opened meanwhile, which is now the one held.
    if (identical(_held, session)) _held = null;
    return session?.conflictCopy;
  }
}

/// What opening a document did.
class OpenOutcome {
  const OpenOutcome.opened({
    this.conflictCopy,
    this.somethingMissing = false,
    this.originalCopy,
  }) : taken = false,
       unsaved = false;
  const OpenOutcome.taken()
    : taken = true,
      unsaved = false,
      somethingMissing = false,
      originalCopy = null,
      conflictCopy = null;
  const OpenOutcome.unsaved()
    : taken = false,
      unsaved = true,
      somethingMissing = false,
      originalCopy = null,
      conflictCopy = null;

  /// Where the previous document's work was kept, when its own file had been
  /// replaced on disk and could not take it.
  final File? conflictCopy;

  /// True when what was opened referred to something its file did not carry:
  /// [DocumentSession.somethingMissing].
  final bool somethingMissing;

  /// Where the file of [somethingMissing] is kept as it was, or null when that
  /// could not be done: [DocumentSession.originalCopy].
  final File? originalCopy;

  /// True when another person holds the lock and nothing was opened.
  final bool taken;

  /// True when the document already open could not be written, so it was kept
  /// open rather than replaced: its latest work exists only in the database.
  final bool unsaved;
}

/// Whether two paths name one document. Canonicalised, because Windows paths
/// differ in case and separators and still name the same file.
bool isSameDocument(String a, String b) =>
    p.canonicalize(a) == p.canonicalize(b);
