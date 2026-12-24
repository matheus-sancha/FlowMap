import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

/// Counts the writes a session begins, and holds one half way when asked, as a
/// slow disk does.
///
/// Every write starts by reading the whole document, the project's row
/// included, so that read stands for the write. It is held once all of it is
/// read and the database is free again: an edit made meanwhile goes through, and
/// is not in what that write goes on to save.
class HeldWrites extends QueryInterceptor {
  int begun = 0;

  /// Whether every read fails from now on.
  bool failing = false;
  Completer<void>? _reached;
  Completer<void>? _release;

  /// The transaction that is reading the document, until it ends.
  QueryExecutor? _reading;

  /// Holds the next write until `release` completes; `reached` says it is held.
  ({Future<void> reached, Completer<void> release}) holdNext() {
    final reached = _reached = Completer<void>();
    final release = _release = Completer<void>();
    return (reached: reached.future, release: release);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (failing) throw StateError('the database has gone');
    final rows = await super.runSelect(executor, statement, args);
    if (!statement.startsWith('SELECT * FROM "projects"')) return rows;
    begun++;
    _reading = executor;
    return rows;
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    await super.commitTransaction(inner);
    if (!identical(inner, _reading)) return;
    _reading = null;
    final reached = _reached;
    final release = _release;
    _reached = _release = null;
    if (reached != null) {
      reached.complete();
      await release!.future;
    }
  }
}

/// Runs [body] with every lock taken in it watched: [onRelease] runs each time
/// one is let go, just before its file goes.
Future<T> watchingLocks<T>(
  Future<T> Function() body, {
  required void Function() onRelease,
}) => IOOverrides.runZoned(
  body,
  createFile: (path) {
    final file = Zone.root.run(() => File(path));
    return path.endsWith('.lock') ? _WatchedLock(file, onRelease) : file;
  },
);

/// The lock's file, telling [onDelete] each time it is asked to go.
class _WatchedLock implements File {
  _WatchedLock(this._file, this._onDelete);

  final File _file;
  final void Function() _onDelete;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString(encoding: encoding);

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) =>
      _file.create(recursive: recursive, exclusive: exclusive);

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => _file.writeAsString(contents, flush: flush);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) {
    _onDelete();
    return _file.delete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
