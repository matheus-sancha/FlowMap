import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';

/// Everything a [StoredRun] says, as lists and maps that compare by value, in
/// the order it says them.
///
/// So a test can hold two runs against each other whole: a figure nobody thought
/// to name is still in here.
Map<String, Object?> dumpRun(StoredRun run) => {
  'id': run.id,
  'projectId': run.projectId,
  'createdAt': run.createdAt,
  'appVersion': run.appVersion,
  'queues': [for (final q in run.queues.workcenters) '${q.name} ${q.rule}'],
  'studies': [for (final study in run.studies) study.toJson()],
  'result': dumpResult(run.result),
  'plan': [
    for (final entry in run.plan)
      switch (entry) {
        PlanEmptySlot(:final studyId, :final slotAt, :final reason) => [
          studyId,
          slotAt,
          reason,
        ],
        ProductionPlanRow() => [
          _outcome(entry.outcome),
          entry.partNumber,
          entry.partDescription,
          entry.customerProject,
          entry.batchNumber,
          entry.batchSize,
          entry.materialDate,
          entry.theoreticalLeadTime,
        ],
      },
  ],
  'metrics': _metrics(run.metrics),
};

/// [dumpRun]'s part for the result.
///
/// Without `cadenceEndedByStudy` and `theoreticalByOrder`, which a stored run
/// keeps on its study and order rows instead.
Map<String, Object?> dumpResult(SimRunResult result) => {
  'start': result.start,
  'end': result.end,
  'guard': result.guard,
  'abort': result.abort,
  'scheduleHorizon': result.scheduleHorizon,
  'steps': [
    for (final step in result.steps)
      [
        step.studyId,
        step.orderId,
        step.nodeId,
        step.workcenterId,
        step.queueStart,
        step.processStart,
        step.processEnd,
        step.changeoverIncurred,
        step.changeoverSeconds,
        step.processSeconds,
        step.processSecondsBeforeRework,
        step.laneNodeId,
        step.blocked,
      ],
  ],
  'orders': [for (final order in result.orders) _outcome(order)],
  'emptySlots': [
    for (final slot in result.emptySlots) [slot.studyId, slot.at, slot.reason],
  ],
  'busy': result.busyByWorkcenter,
  'open': result.openByWorkcenter,
  'openByMonth': result.openByWorkcenterMonth,
  'blocked': result.blockedByWorkcenter,
  'lanes': [
    for (final lane in result.lanes)
      [
        lane.studyId,
        lane.nodeId,
        lane.position,
        lane.name,
        lane.rule,
        lane.capacity,
      ],
  ],
  'openLaneVisits': [
    for (final visit in result.openLaneVisits)
      [
        visit.studyId,
        visit.orderId,
        visit.laneNodeId,
        visit.stepNodeId,
        visit.enteredAt,
      ],
  ],
};

List<Object?> _outcome(SimOrderOutcome order) => [
  order.studyId,
  order.orderId,
  order.sequence,
  order.partId,
  order.needDate,
  order.released,
  order.delivered,
  order.taktValue,
  order.taktUnit,
];

Map<String, Object?> _metrics(RunMetrics metrics) => {
  'orders': metrics.orders,
  'delivered': metrics.delivered,
  'onTime': metrics.onTime,
  'emptySlots': metrics.emptySlots,
  'averageFloat': metrics.averageFloat,
  'averageLeadTime': metrics.averageLeadTime,
  'theoreticalLeadTime': metrics.theoreticalLeadTime,
  'settledActual': metrics.settledActual,
  'settledTheoretical': metrics.settledTheoretical,
  'settledOrders': metrics.settledOrders,
  'warmUpOrders': metrics.warmUpOrders,
  'parts': [
    for (final part in metrics.parts)
      [
        part.partId,
        part.studyId,
        part.partNumber,
        part.orders,
        part.delivered,
        part.onTime,
        part.averageLeadTime,
        part.averageFloat,
      ],
  ],
  'workcenters': [
    for (final workcenter in metrics.workcenters)
      [
        workcenter.workcenterId,
        workcenter.name,
        workcenter.poolId,
        workcenter.poolName,
        workcenter.typeId,
        workcenter.typeName,
        workcenter.busy,
        workcenter.open,
        workcenter.blocked,
        workcenter.queueTime,
        workcenter.visits,
        workcenter.changeovers,
        workcenter.contributedTime,
      ],
  ],
};
