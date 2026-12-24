import 'package:drift/drift.dart';

import '../../../features/diagnostics/application/diagnostics.dart';
import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v26 to v27.
extension StepTo27 on AppDatabase {
  Future<void> upgradeTo27(Migrator m) async {
    // **A queue is an aspect of its target, and a box is its workcenter**
    // (#5). Two names go: the queue's, which was never identity, and the
    // step's label, which let a box be captioned something its workcenter was
    // not called.
    //
    // **`DROP COLUMN` rather than the v3 rebuild.** SQLite has supported
    // it since 3.35 and neither column is indexed or part of a key, so the
    // whole copy is unnecessary here — and a copy is not free of risk:
    // `TableMigration` reaches for every column the *current* Dart
    // definition names, which is the trap the v3 step's comment is about.
    // Dropping one column by name cannot reach for a column the table in
    // front of it does not have.
    //
    // **Every dropped value is logged first**, as §16.20's fold logged what
    // it discarded. All 15 of the live database's queue names are `FIFO `
    // plus a mangled target name and all 2 step labels are one pool spelled
    // two ways, so nothing here is information — but `FIFO HBM 02` is
    // recoverable from the diagnostics if anyone asks, and that costs one
    // line.
    if (await hasColumn('project_queues', 'name')) {
      for (final row in await customSelect(
        'SELECT target_id, name FROM project_queues '
        'WHERE name IS NOT NULL AND name <> \'\'',
      ).get()) {
        Diag.event(
          'v27.dropped',
          'queue name ${row.read<String>('name')} '
              'on target ${row.read<String>('target_id')}',
        );
      }
      await customStatement('ALTER TABLE project_queues DROP COLUMN name');
    }

    if (await hasColumn('flow_nodes', 'label')) {
      for (final row in await customSelect(
        'SELECT id, label FROM flow_nodes '
        'WHERE label IS NOT NULL AND label <> \'\'',
      ).get()) {
        Diag.event(
          'v27.dropped',
          'step label ${row.read<String>('label')} '
              'on node ${row.read<String>('id')}',
        );
      }
      await customStatement('ALTER TABLE flow_nodes DROP COLUMN label');
    }
  }
}
