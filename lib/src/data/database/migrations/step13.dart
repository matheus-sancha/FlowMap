import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v12 to v13.
extension StepTo13 on AppDatabase {
  Future<void> upgradeTo13(Migrator m) async {
    // Field feedback: the Production Plan names the part's description
    // (§8.5), and §7.10 forbids reaching for it through a join to
    // `demand_parts` — a part re-described since would rewrite what a
    // finished run says.
    //
    // One nullable column and nothing else. `simulation_run_orders` is
    // never rebuilt by a `TableMigration`, so §16.13's warning about
    // `demand_orders` — every future column needs a constant in the v9
    // step's `columnTransformer` — does not reach this table.
    await ensureColumn(
      m,
      simulationRunOrders,
      simulationRunOrders.partDescription,
    );
  }
}
