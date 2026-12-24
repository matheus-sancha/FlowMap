import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flutter_test/flutter_test.dart';

/// One of the computers sharing a folder. What it does to a lock file happens
/// when the test says so, and so do its waits, so two of them can be made to
/// meet at any point.
class LockPc {
  LockPc({this.createsExclusively = true});

  /// False for a share that lets two computers create the same file.
  final bool createsExclusively;

  final _holds = <String, ({Completer<void> reached, Completer<void> go})>{};
  final _waits = <void Function()>[];
  Completer<void> _waiting = Completer<void>();

  /// How many times this one has asked for the lock file to go.
  int deletes = 0;

  /// Its heartbeats, stopped or not.
  final beats = <Timer>[];
  final _beating = <void Function()>[];

  /// Stops this computer just before its next [step] (`read`, `create`,
  /// `write`, `fill` or `delete`): `reached` says it got there, `go` lets it on.
  ///
  /// Writing is two steps, as it is on a disk: `write` empties the file, and
  /// `fill` puts the text at its start, over whatever is there by then.
  ({Future<void> reached, Completer<void> go}) hold(String step) {
    final held = (reached: Completer<void>(), go: Completer<void>());
    _holds[step] = held;
    return (reached: held.reached.future, go: held.go);
  }

  Future<void> _step(String step) async {
    final held = _holds.remove(step);
    if (held == null) return;
    held.reached.complete();
    await held.go.future;
  }

  /// Completes once this computer is waiting for a lock to settle, and has done
  /// whatever it does without waiting for that.
  Future<void> get waiting => _waiting.future.then((_) => pumpEventQueue());

  /// Ends that wait, once it has begun.
  Future<void> settles() async {
    await waiting;
    _waiting = Completer<void>();
    _waits.removeAt(0)();
  }

  /// Ends every wait until [answer] comes, for when how many there are is not
  /// what the test is about.
  Future<T> answers<T>(Future<T> answer) async {
    var over = false;
    final done = answer.whenComplete(() => over = true);
    while (!over) {
      if (_waits.isNotEmpty) await settles();
      await pumpEventQueue();
    }
    return done;
  }

  /// Runs the heartbeat, as a minute going by would.
  void beat() => _beating.last();

  /// Runs [body] on this computer.
  T run<T>(T Function() body) => IOOverrides.runZoned(
    () => runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          if (duration != DocumentLock.settle) {
            return parent.createTimer(zone, duration, callback);
          }
          _waits.add(callback);
          _waiting.complete();
          return parent.createTimer(zone, Duration.zero, () {});
        },
        createPeriodicTimer: (self, parent, zone, duration, callback) {
          final timer = parent.createPeriodicTimer(zone, duration, (_) {});
          beats.add(timer);
          _beating.add(() => callback(timer));
          return timer;
        },
      ),
    ),
    createFile: (path) {
      final file = Zone.root.run(() => File(path));
      return path.endsWith('.lock') ? _SteppedLock(file, this) : file;
    },
  );
}

/// The lock's file as one [LockPc] reaches it. Each step is over at once when
/// it comes, so that what happens next is never up to the disk.
class _SteppedLock implements File {
  _SteppedLock(this._file, this._pc);

  final File _file;
  final LockPc _pc;

  @override
  String get path => _file.path;

  @override
  Future<bool> exists() async => _file.existsSync();

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    await _pc._step('read');
    return _file.readAsStringSync(encoding: encoding);
  }

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await _pc._step('create');
    _file.createSync(
      recursive: recursive,
      exclusive: exclusive && _pc.createsExclusively,
    );
    return this;
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    await _pc._step('write');
    final open = _file.openSync(mode: mode);
    try {
      await _pc._step('fill');
      open.writeStringSync(contents, encoding: encoding);
    } finally {
      open.closeSync();
    }
    return this;
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    _pc.deletes++;
    await _pc._step('delete');
    _file.deleteSync();
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
