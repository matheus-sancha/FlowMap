import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v8 to v9.
extension StepTo9 on AppDatabase {
  Future<void> upgradeTo9(Migrator m) async {
    // A part carries the **customer's** project — their programme, not the
    // FlowMap project the study sits in.
    //
    // Raw SQL, because v14 moved this column off `demand_parts` and Drift
    // can no longer name a column the current definition does not have.
    // The step still has to run: v14 reads these values to put them on the
    // orders, so a database arriving from v8 must grow the column here and
    // lose it there, in that order.
    if (!await hasColumn('demand_parts', 'customer_project')) {
      await customStatement(
        'ALTER TABLE demand_parts ADD COLUMN customer_project TEXT',
      );
    }

    // `demand_orders.order_number` is gone. A simulation identifies an
    // order by the row it is; asking a planner to type a works order
    // number they already hold in their own system was work for nothing.
    // A table rebuild, because SQLite cannot drop a column in place on the
    // versions this app runs against — and only if the column is still
    // there, because a database older than v6 got `demand_orders` from the
    // *current* definition at the v6 step and never had it.
    //
    // **The transformer is not optional.** `TableMigration` copies column
    // by column from the *current* Dart definition, so this step reaches
    // for every column `demand_orders` has today — including
    // `batch_number`, which v12 added and which a table this old has never
    // had. Without a constant naming it the copy fails on a column that
    // will not exist until three versions later, and the upgrade dies
    // here. Every future column on this table needs the same line —
    // `customer_project`, added by v14, is the second one to need it.
    if (await hasColumn('demand_orders', 'order_number')) {
      await m.alterTable(
        TableMigration(
          demandOrders,
          columnTransformer: {
            demandOrders.batchNumber: const Constant<String>(null),
            demandOrders.customerProject: const Constant<String>(null),
          },
        ),
      );
    }
  }
}
