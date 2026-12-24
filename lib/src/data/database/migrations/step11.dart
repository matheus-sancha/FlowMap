import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v9 to v11.
extension StepTo11 on AppDatabase {
  Future<void> upgradeTo11(Migrator m) async {
    // M4: where a run is kept (DESIGN.md §7.10). Six new tables and no
    // change to an existing one, so building them from the current
    // definition is safe at any starting version.
    await ensureTable(m, simulationRuns);
    await ensureTable(m, simulationRunStudies);
    await ensureTable(m, simulationRunOrders);
    await ensureTable(m, simulationRunSteps);
    await ensureTable(m, simulationRunEmptySlots);
    await ensureTable(m, simulationRunWorkcenters);
  }
}
