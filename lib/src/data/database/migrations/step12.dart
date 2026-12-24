import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v11 to v12.
extension StepTo12 on AppDatabase {
  Future<void> upgradeTo12(Migrator m) async {
    // Field feedback: a batch carries the planner's own number, a workcenter
    // may override the run's dispatch rule, and a run records enough of an
    // order to print a production plan from it.
    //
    // Every one of these is additive — two new tables and five nullable
    // columns — so no existing row is rewritten and no table is rebuilt.
    // That matters more here than usual: the database this runs against
    // first is the one that already survived a half-finished upgrade
    // (§16.11), and a step that cannot rebuild a table cannot leave one
    // half-rebuilt.
    await ensureColumn(m, demandOrders, demandOrders.batchNumber);

    // Deliberately not backfilled from the demand: a run stored before now
    // has no answer, and a blank saying so is true (§7.10).
    await ensureColumn(
      m,
      simulationRunOrders,
      simulationRunOrders.customerProject,
    );
    await ensureColumn(
      m,
      simulationRunOrders,
      simulationRunOrders.batchNumber,
    );
    await ensureColumn(
      m,
      simulationRunOrders,
      simulationRunOrders.batchSize,
    );
    await ensureColumn(
      m,
      simulationRunOrders,
      simulationRunOrders.materialDate,
    );
  }
}
