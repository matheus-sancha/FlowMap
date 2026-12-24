import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v2 to v3.
extension StepTo3 on AppDatabase {
  Future<void> upgradeTo3(Migrator m) async {
    // `workcenters.code` is gone: in practice every user filled it with
    // the same value as `name`. A table rebuild, because SQLite cannot
    // drop a column in place on the versions this app runs against.
    // TableMigration copies by name from the current Dart definition, so
    // the dropped column is simply not carried across — and every other
    // value survives whatever column order this machine's table has,
    // which is the reason not to hand-roll the copy.
    //
    // **The transformer is not optional**, and it is the third time the
    // upgrade has learned that (§16.13, §16.15). `TableMigration` copies from
    // the *current* Dart definition, so this reaches for every column
    // `workcenters` has today — including `parallel_capacity`, which v15
    // added and which a table this old has never had. Without a constant
    // naming it the copy fails on a column twelve versions in the future.
    // Every future column on this table needs the same line, here and in
    // the v7 step.
    if (await hasColumn('workcenters', 'code')) {
      await m.alterTable(
        TableMigration(
          workcenters,
          columnTransformer: {
            workcenters.parallelCapacity: const Constant<int>(1),
          },
        ),
      );
    }
  }
}
