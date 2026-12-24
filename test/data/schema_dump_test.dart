import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flutter_test/flutter_test.dart';

/// `drift_schemas/` holds what each schema version was, so the next migration
/// can be written and checked against it. That is only true while a change to
/// the tables lands with its dump (README.md, *Changing the schema*).
void main() {
  test('the current schema version has its dump', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final file = File('drift_schemas/drift_schema_v${db.schemaVersion}.json');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'v${db.schemaVersion} has no ${file.path}',
    );
    final dump = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    List<Map<String, dynamic>> listOf(Object? json) =>
        (json! as List<dynamic>).cast();
    final dumped = {
      for (final entity in listOf(dump['fixed_sql']))
        entity['name'] as String:
            listOf(entity['sql']).single['sql'] as String,
    };

    final created = {
      for (final row
          in await db
              .customSelect(
                'SELECT name, sql FROM sqlite_master WHERE name NOT LIKE ?',
                variables: [const Variable<String>('sqlite_%')],
              )
              .get())
        row.read<String>('name'): row.read<String>('sql'),
    };

    // What SQLite stores drops the clause and the semicolon Drift writes.
    String stored(String sql) => sql
        .replaceFirst('CREATE TABLE IF NOT EXISTS ', 'CREATE TABLE ')
        .replaceFirst(RegExp(r';$'), '');
    expect(
      created,
      dumped.map((name, sql) => MapEntry(name, stored(sql))),
      reason: 'the tables are not the ones ${file.path} describes',
    );
  });
}
