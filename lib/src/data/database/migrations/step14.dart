import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v13 to v14.
extension StepTo14 on AppDatabase {
  Future<void> upgradeTo14(Migrator m) async {
    // Field feedback: the customer's project belongs to the **order**, not
    // to the part. A part number means one part; the process times are the
    // part's, and the project is what a given batch of it is for (§9.3).
    //
    // Three steps, and the order of them is the whole migration: the values
    // have to be read off the parts before the column carrying them is
    // dropped, and the numbers have to be made unique before a key that
    // demands it is applied.
    await ensureColumn(m, demandOrders, demandOrders.customerProject);

    // Guarded because a database that never reached v9 never had the
    // column — there is then nothing to carry across, which is not an
    // error.
    if (await hasColumn('demand_parts', 'customer_project')) {
      // 1. Carry each order's project down from the part it is for. Blank
      //    becomes null: on the part it had to be an empty string so
      //    SQLite's UNIQUE would not treat two unprojected parts as
      //    distinct (§16.2), and on the order — a label in no key — null
      //    is what "none" honestly is.
      await customStatement('''
            UPDATE demand_orders SET customer_project = (
              SELECT NULLIF(p.customer_project, '')
              FROM demand_parts p WHERE p.id = demand_orders.part_id
            )
          ''');

      // 2. Two parts differing only by project are about to collide on
      //    `(study, number)`. Keep both — each has its own process times,
      //    and merging them would silently give every order of one the
      //    other's times, which is §11's one intolerable bug. The earliest
      //    keeps the number the planner typed; the rest say which project
      //    they came from, so the rename is legible on the Parts grid
      //    rather than mysterious. A part with no project falls back to a
      //    fragment of its id, which is ugly and unique — and only reachable
      //    for an unprojected part that is *not* the earliest of its twins.
      await customStatement('''
            UPDATE demand_parts
            SET part_number = part_number || ' (' ||
                  COALESCE(NULLIF(customer_project, ''), substr(id, 1, 4)) || ')'
            WHERE EXISTS (
              SELECT 1 FROM demand_parts q
              WHERE q.study_id = demand_parts.study_id
                AND q.part_number = demand_parts.part_number
                AND (q.created_at < demand_parts.created_at
                     OR (q.created_at = demand_parts.created_at
                         AND q.id < demand_parts.id))
            )
          ''');
    }

    // 3. Drop the column and take the new key. No `columnTransformer`:
    //    every column the current definition still has already exists in
    //    the old table, and `customer_project` is dropped precisely by not
    //    being named in it.
    await m.alterTable(TableMigration(demandParts));
  }
}
