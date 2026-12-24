import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'database.dart';

part 'database_providers.g.dart';

/// The one database connection, open for the life of the process.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
}

/// The same database, for reading the open document out of it.
///
/// **What is read through this is read again when another document is loaded**,
/// and is loading until it has been (DESIGN.md §16.25). A load fills every table
/// and each stream then answers in its own time, so one that merely emitted again
/// would leave a figure of the new document beside one of the old.
@Riverpod(keepAlive: true)
class DocumentDatabase extends _$DocumentDatabase {
  @override
  AppDatabase build() => ref.watch(appDatabaseProvider);

  /// Says that the tables now hold another document.
  void replaced() => ref.notifyListeners();
}
