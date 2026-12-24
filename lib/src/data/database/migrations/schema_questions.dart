import 'package:drift/drift.dart';

import '../database.dart';

/// Asking the database what it has.
///
/// A migration is not atomic — see the note at the top of `onUpgrade` — so
/// `from` says where the counter stopped, not what the tables look like. A
/// step that has already run must be a no-op rather than an error, or one
/// interrupted upgrade locks the user out of their own data for good.
extension SchemaQuestions on AppDatabase {
  Future<bool> hasTable(String name) async => (await customSelect(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
    variables: [Variable<String>(name)],
  ).get()).isNotEmpty;

  /// Interpolated rather than bound: `PRAGMA` takes no parameters, and every
  /// step passes a table name written in its own file.
  Future<bool> hasColumn(String table, String column) async {
    if (!await hasTable(table)) return false;
    final columns = await customSelect('PRAGMA table_info($table)').get();
    return columns.any((row) => row.read<String>('name') == column);
  }

  Future<void> ensureTable(Migrator m, TableInfo<Table, dynamic> table) async {
    if (!await hasTable(table.actualTableName)) await m.createTable(table);
  }

  /// Adds [column] unless it is already there — or the table is not.
  ///
  /// **The missing-table case is not defensive padding.** A step adds columns to
  /// tables an earlier step creates, and `from` says only where the counter
  /// stopped: a database whose upgrade died between the two has the version of
  /// the second and the tables of neither (§16.11). Asking is what the note at
  /// the top of `onUpgrade` requires, and [ensureTable] has always asked.
  ///
  /// Skipping is safe rather than merely quiet: whatever creates the table
  /// later builds it from the current Dart definition, which already carries
  /// the column. There is no path where this loses one.
  Future<void> ensureColumn(
    Migrator m,
    TableInfo<Table, dynamic> table,
    GeneratedColumn<Object> column,
  ) async {
    if (!await hasTable(table.actualTableName)) return;
    if (!await hasColumn(table.actualTableName, column.name)) {
      await m.addColumn(table, column);
    }
  }
}
