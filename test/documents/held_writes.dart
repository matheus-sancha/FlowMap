import 'dart:async';

import 'package:drift/drift.dart';

/// Counts the writes a session begins, and holds one half way when asked, as a
/// slow disk does.
///
/// Every write starts by reading the whole document, the project's row
/// included, so that read stands for the write. It is held once it has its
/// answer: an edit made meanwhile is not in what that write goes on to save.
class HeldWrites extends QueryInterceptor {
  int begun = 0;
  Completer<void>? _reached;
  Completer<void>? _release;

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
    final rows = await super.runSelect(executor, statement, args);
    if (!statement.startsWith('SELECT * FROM "projects"')) return rows;
    begun++;
    final reached = _reached;
    final release = _release;
    _reached = _release = null;
    if (reached != null) {
      reached.complete();
      await release!.future;
    }
    return rows;
  }
}
