import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v31 to v32.
extension StepTo32 on AppDatabase {
  Future<void> upgradeTo32(Migrator m) async {
    // **A run belongs to a document, not to a project row** (#37).
    //
    // `project_id` referenced `projects` with `onDelete: cascade`, which
    // was right while the database owned the projects. Under the document
    // model the working tables are emptied and refilled on every open, so
    // that cascade would delete every stored run the first time someone
    // opened a second document — the exact opposite of what the decision
    // says runs are for.
    //
    // The value does not change: a document's identity *is* its project
    // id, and it travels inside the file. Only the name and the foreign
    // key do. **A rebuild, reluctantly**, against the upgrade's own rule that
    // a column is kept rather than dropped for tidiness (§16.11) — this is
    // not tidiness, it is a cascade the app would otherwise have to evade
    // on every load.
    //
    // **The transformer is not optional** (§16.13, §16.15): `TableMigration`
    // copies column by column from the *current* Dart definition, so
    // `document_id` has to be named here or the copy reaches for a column
    // the old table does not have. `app_version` needs no line — the
    // v31 step added it, so it exists by the time this runs.
    if (await hasColumn('simulation_runs', 'project_id')) {
      await m.alterTable(
        TableMigration(
          simulationRuns,
          columnTransformer: {
            simulationRuns.documentId: const CustomExpression<String>(
              'project_id',
            ),
          },
        ),
      );
    }
  }
}
