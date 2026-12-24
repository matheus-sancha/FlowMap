import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v30 to v31.
extension StepTo31 on AppDatabase {
  Future<void> upgradeTo31(Migrator m) async {
    // **Which build made this run** (#24). One nullable column on a table
    // that predates it, no rebuild — the same shape as v26, v29 and v30.
    //
    // **Deliberately not backfilled.** Every run already stored keeps a
    // null, and null means *"made before builds were stamped"* rather than
    // *"unknown for some other reason"*. Stamping the 165 with the current
    // build would be the one change that makes the app lie about its own
    // records: they span three engine generations, and #19 moved what a run
    // means with no migration at all, so two of them at the same schema
    // version can still disagree about the plant.
    //
    // **No stored run is touched**, which is also what makes this the first
    // migration since v2.0 opened that puts nothing at risk.
    await ensureColumn(m, simulationRuns, simulationRuns.appVersion);
  }
}
