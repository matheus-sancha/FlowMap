import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

/// The lock beside an open document, and the rule that lets it go stale.
///
/// **Sharing is sequential** (#37): one writer at a time, the way a CAD or
/// Office file on a shared drive already behaves. Concurrent editing was
/// considered and rejected as a different product shape.
///
/// **The heartbeat is what makes this safe to leave alone.** A lock carries who
/// holds it, on which machine, and when it was last touched; the app refreshes
/// that stamp while the document is open. Once it stops being refreshed the
/// lock is stale and the next person simply opens the document — **nobody has
/// to understand locks or decide to break one**, which is the point for an
/// audience that cannot read a stack trace. A crash, a power cut or a dropped
/// VPN heals itself in minutes rather than leaving a file nobody dares touch.
///
/// It is a lock in the cooperative sense only. Nothing stops another program
/// writing the file, and nothing should: the document lives on a drive this app
/// does not own.
///
/// **So a lock is only ever believed once it has been read back** (#76). A
/// shared folder may let two machines create one file, and nothing makes taking
/// over a stale one a single step. Whoever takes it writes their name, waits
/// [settle], and has it only if the name is still theirs: of two who tried at
/// once, the last to write.
class DocumentLock {
  DocumentLock._(this.file, this.holder);

  /// The `.lock` beside the document, not inside it — a document must stay a
  /// single file that can be copied, mailed and renamed without carrying
  /// somebody's session around with it.
  final File file;
  final LockHolder holder;
  Timer? _heartbeat;

  /// The [touch] under way, if one is.
  Future<void>? _touching;

  /// The one [release] there is, however many asked for it.
  Future<void>? _releasing;

  /// How often the stamp is refreshed while a document is open.
  static const heartbeat = Duration(minutes: 1);

  /// How long a lock may go untouched before anyone may take it.
  ///
  /// **Several heartbeats, deliberately.** One missed refresh is a slow disk or
  /// a laptop lid; five minutes without one is a process that is gone. Too
  /// short and a live editor loses their document mid-sentence; too long and a
  /// crash blocks a colleague for the rest of the afternoon.
  static const staleAfter = Duration(minutes: 5);

  /// How long whoever takes the lock waits before reading it back.
  ///
  /// It has to outlast the moment between a rival finding the lock free and the
  /// rival's name reaching the file, which on a slow share is a handful of
  /// round trips. A folder that a sync client copies between machines takes
  /// longer than any wait worth having; there the document's own check, that
  /// the file is still the one it opened, is what keeps the work.
  static const settle = Duration(milliseconds: 300);

  /// How many bytes every lock fills, with spaces after its text.
  ///
  /// **All of one length, so that two written at once leave one of them whole**
  /// (#76). Writing a file empties it and then fills it. When two machines both
  /// empty it before either fills it, the second text lands on top of the first,
  /// and the end of a longer first one stays behind it: that was no lock at all,
  /// and both were refused. Spaces after the text are nothing to any reader,
  /// 2.2.0's included. No user and machine name come near it.
  static const _length = 1024;

  static String lockPathFor(String documentPath) => '$documentPath.lock';

  /// Reads whoever holds the lock on [documentPath], or null if nobody does.
  ///
  /// A lock that cannot be read counts as **absent**: a corrupt or truncated
  /// lock file must not be the thing that stops someone opening their own work.
  static LockHolder? holderOf(String documentPath, {DateTime? now}) {
    final file = File(lockPathFor(documentPath));
    if (!file.existsSync()) return null;
    try {
      final holder = LockHolder.decode(file.readAsStringSync());
      return holder.isStale(now: now) ? null : holder;
    } catch (_) {
      return null;
    }
  }

  /// What is in [file] now: whether it is there at all, and whose it is, stale
  /// or not.
  ///
  /// **One that cannot be read is looked at again after [settle]**, because it
  /// is most likely being written this moment. Still unreadable, it names
  /// nobody, and stands in nobody's way.
  static Future<({bool exists, LockHolder? holder})> _look(File file) async {
    for (var again = false; ; again = true) {
      try {
        final holder = LockHolder.decode(await file.readAsString());
        return (exists: true, holder: holder);
      } on PathNotFoundException {
        return (exists: false, holder: null);
      } catch (_) {
        if (again) return (exists: true, holder: null);
      }
      await Future<void>.delayed(settle);
    }
  }

  /// Takes the lock unless someone else currently holds it.
  ///
  /// Returns the lock, or null when the document is taken — in which case the
  /// caller offers a read-only copy rather than a way to force it.
  ///
  /// [meanwhile] runs while the lock settles, so that the wait costs an opening
  /// nothing. It must be something that can be undone: the answer can still be
  /// null after it. If it throws, the lock is let go and so does this.
  static Future<DocumentLock?> acquire(
    String documentPath, {
    required String user,
    required String machine,
    DateTime? now,
    Future<void> Function()? meanwhile,
  }) async {
    final file = File(lockPathFor(documentPath));
    final found = await _look(file);
    if (found.holder?.isStale(now: now) == false) return null;
    if (!found.exists) {
      try {
        await file.create(exclusive: true);
      } on FileSystemException {
        // Somebody else was a moment quicker, or it cannot be created at all.
        if (await file.exists()) return null;
        rethrow;
      }
    }

    final lock = DocumentLock._(
      file,
      LockHolder(
        user: user,
        machine: machine,
        touched: now ?? DateTime.now(),
        session: const Uuid().v4(),
      ),
    );
    await lock._write(lock.holder);
    lock._heartbeat = Timer.periodic(heartbeat, (_) => lock.touch());

    final settled = Future<void>.delayed(settle);
    try {
      await meanwhile?.call();
    } catch (_) {
      await lock.release();
      rethrow;
    }
    await settled;
    if (lock._isOurs((await _look(file)).holder)) return lock;
    await lock.release();
    return null;
  }

  bool _isOurs(LockHolder? found) => found?.session == holder.session;

  /// Over whatever is in the file, and never by renaming another into its
  /// place: Windows can refuse that while anybody is reading this one.
  Future<void> _write(LockHolder holder) {
    final text = jsonEncode(holder.toJson());
    // Bytes, not characters: a letter with an accent is two.
    final spaces = ' ' * (_length - utf8.encode(text).length);
    return file.writeAsString('$text$spaces', flush: true);
  }

  /// Refreshes the stamp, which is the only thing keeping the lock alive.
  ///
  /// **Unless somebody else holds it by now**, which is what a laptop finds when
  /// it wakes after five minutes: then theirs is left alone and this one is
  /// never refreshed again. A lock that has gone, or that names nobody, is
  /// written afresh.
  ///
  /// One at a time: asked again during one, the answer is that one.
  Future<void> touch({DateTime? now}) async {
    if (_releasing != null) return;
    await (_touching ??= _touch(
      now ?? DateTime.now(),
    ).whenComplete(() => _touching = null));
  }

  Future<void> _touch(DateTime now) async {
    try {
      final found = (await _look(file)).holder;
      if (found != null && !_isOurs(found)) {
        _heartbeat?.cancel();
        return;
      }
      await _write(holder.refreshed(now));
    } catch (_) {
      // A drive that has gone away must not crash the app mid-edit. The lock
      // simply stops being refreshed, and goes stale on its own — which is the
      // same outcome as the process dying, and the right one.
    }
  }

  /// Releases the lock, if it is still ours. Safe to call twice, and safe when
  /// the file is gone.
  ///
  /// **A [touch] under way is waited for**, or it could write the lock back
  /// after it was deleted.
  ///
  /// **One that has gone stale is left where it is**, though it is ours:
  /// somebody may be taking it over this moment, and the delete would land on
  /// theirs. It stands in nobody's way.
  Future<void> release({DateTime? now}) => _releasing ??= _release(now);

  Future<void> _release(DateTime? now) async {
    _heartbeat?.cancel();
    await _touching;
    try {
      final found = (await _look(file)).holder;
      if (_isOurs(found) && !found!.isStale(now: now)) await file.delete();
    } catch (_) {
      // Left behind, it goes stale in [staleAfter] and stops mattering.
    }
  }
}

/// Who holds a lock, and when they last said so.
class LockHolder {
  const LockHolder({
    required this.user,
    required this.machine,
    required this.touched,
    this.session,
  });

  final String user;
  final String machine;
  final DateTime touched;

  /// Which opening of the document this is, so that a session can tell its own
  /// lock from one the same person took since. Null in a lock written by 2.2.0
  /// or earlier, which is never this session's.
  final String? session;

  bool isStale({DateTime? now}) =>
      (now ?? DateTime.now()).difference(touched) > DocumentLock.staleAfter;

  LockHolder refreshed(DateTime now) => LockHolder(
    user: user,
    machine: machine,
    touched: now,
    session: session,
  );

  /// **The stamp is in UTC**, because the next machine to read it may be in
  /// another time zone. 2.2.0 and earlier wrote their local time with no offset;
  /// that is still read, as this machine's local time, and they read this one.
  Map<String, dynamic> toJson() => {
    'user': user,
    'machine': machine,
    'touched': touched.toUtc().toIso8601String(),
    'session': session,
  };

  /// Reads what is in a lock file. Throws when it is not a lock.
  factory LockHolder.decode(String contents) =>
      LockHolder.fromJson(jsonDecode(contents) as Map<String, dynamic>);

  factory LockHolder.fromJson(Map<String, dynamic> json) => LockHolder(
    user: json['user'] as String? ?? 'someone',
    machine: json['machine'] as String? ?? 'another machine',
    touched:
        DateTime.tryParse(json['touched'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    session: json['session'] as String?,
  );

  /// What the second person is told. Names the machine as well as the user,
  /// because on a shared drive the same person on two PCs is the ordinary case.
  String describe() => '$user ($machine)';
}
