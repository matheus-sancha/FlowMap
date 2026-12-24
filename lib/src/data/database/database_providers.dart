import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/diagnostics/application/diagnostics.dart';
import 'database.dart';

part 'database_providers.g.dart';

/// The one database connection, open for the life of the process.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
}

/// Resolves when the database has opened and every migration has run.
///
/// The database is lazy (`LazyDatabase`), so the first query is what opens it,
/// copies it aside and migrates it. Asking once here, before any screen does,
/// is what gives that moment a face of its own instead of a failed stream in
/// whichever screen happened to query first.
final databaseReadyProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  try {
    await db.customSelect('SELECT 1').get();
  } catch (error, stack) {
    Diag.error('startup.database', error, stack);
    rethrow;
  }
});

/// Opens the database again after [databaseReadyProvider] failed.
///
/// The connection, and the probe with it: a database that failed to open is not
/// asked again by querying the same failed handle.
void reopenDatabase(WidgetRef ref) => ref.invalidate(appDatabaseProvider);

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
