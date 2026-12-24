import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v14 to v15.
extension StepTo15 on AppDatabase {
  Future<void> upgradeTo15(Migrator m) async {
    // Field feedback: the inventories should govern the flow. The queue
    // discipline moves off the workcenter and onto the lane in front of it
    // (§5.5, §7.4), lanes gain a capacity that blocks upstream, a workcenter
    // may run more than one order at once (§3.1), and a study may add a
    // margin ahead of its derived cold start (§7.8).
    //
    // **No table is rebuilt**, which is deliberate on a database that has
    // already survived a half-finished upgrade (§16.11): nullable or
    // defaulted columns and two new tables, so no step here can leave one
    // half-copied. The two tables that go are dropped outright at the end,
    // after their values have been carried across and after the code that
    // read them has gone.
    await ensureColumn(m, flowNodes, flowNodes.laneRule);
    await ensureColumn(m, flowNodes, flowNodes.laneCapacity);
    await ensureColumn(m, studies, studies.startBufferDays);
    await ensureColumn(m, studies, studies.paceSetterTargetId);
    await ensureColumn(m, workcenters, workcenters.parallelCapacity);

    await ensureColumn(
      m,
      simulationRunStudies,
      simulationRunStudies.startBufferDays,
    );
    await ensureColumn(
      m,
      simulationRunSteps,
      simulationRunSteps.laneNodeId,
    );
    await ensureColumn(
      m,
      simulationRunSteps,
      simulationRunSteps.blockedSeconds,
    );
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.blockedSeconds,
    );
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.units,
    );
    await ensureTable(m, simulationRunLanes);
    await ensureTable(m, simulationRunLaneVisits);

    // Carry every stored dispatch rule onto the lane that feeds its target.
    //
    // The rule was keyed by workcenter or pool; a lane is the inventory
    // node immediately before the step pointing at that target, which is
    // the same queue seen from the other side. §5.1's spine is what makes
    // "immediately before" exact — positions are dense and ordered, so the
    // lane feeding a step is the node at `position - 1` if that node is an
    // inventory.
    //
    // A target with no lane in front of it — a step that opens a flow, or a
    // workcenter in no flow at all — has nowhere to carry its rule to and
    // loses it. That is the honest outcome rather than a loss: the rule
    // described a queue that the model no longer holds anywhere, and §7.4's
    // fallback to the run's rule is what it becomes. `workcenter_dispatch`
    // is still here if a value ever needs recovering by hand.
    if (await hasTable('workcenter_dispatch')) {
      await customStatement('''
            UPDATE flow_nodes SET lane_rule = (
              SELECT d.rule
              FROM flow_nodes step
              JOIN studies s ON s.id = step.study_id
              JOIN workcenter_dispatch d
                ON d.project_id = s.project_id
               AND d.target_id = COALESCE(step.pool_id, step.workcenter_id)
              WHERE step.study_id = flow_nodes.study_id
                AND step.position = flow_nodes.position + 1
                AND step.kind = 'step'
            )
            WHERE flow_nodes.kind = 'inventory'
          ''');
    }

    // Dropped last, and only once nothing reads them. `workcenter_dispatch`
    // has been carried onto the lanes above; `simulation_run_dispatch` is
    // superseded by `simulation_run_lanes`, which records the same fact
    // about the queue that actually held the orders.
    await customStatement('DROP TABLE IF EXISTS workcenter_dispatch');
    await customStatement('DROP TABLE IF EXISTS simulation_run_dispatch');
  }
}
