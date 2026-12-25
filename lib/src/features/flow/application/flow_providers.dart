import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../../calendar/application/shift_pattern_spec.dart' show dateOnly;
import '../../demand/application/demand_providers.dart';
import '../../projects/application/projects_providers.dart';
import '../../resources/application/resources_providers.dart';
import '../../schedules/application/schedules_providers.dart';
import '../../schedules/data/schedules_repository.dart';
import '../../studies/application/studies_providers.dart';
import '../data/flow_queues_repository.dart';
import 'flow_layout.dart';
import 'flow_data_source.dart';
import 'flow_view.dart';
import 'flow_view_builder.dart';
import 'takt_balance.dart' show averageBatchSize;

part 'flow_providers.g.dart';

/// The queue in front of each dispatch target, for one project (§7.3).
final flowQueuesRepositoryProvider = Provider(
  (ref) => FlowQueuesRepository(ref.watch(documentDatabaseProvider)),
);

/// Every queue the project has, by target — a workcenter id or a pool id.
///
/// Watched whole rather than per step: two studies through CLD-05 read the same
/// row, and a per-target family would open one subscription per box on the map.
final projectQueuesProvider =
    StreamProvider.family<Map<String, ProjectQueue>, String>(
      (ref, projectId) =>
          ref.watch(flowQueuesRepositoryProvider).watchQueues(projectId),
    );

/// The span the map is showing, and how wide it is.
class ViewedPeriodState {
  const ViewedPeriodState(this.anchor, this.granularity);

  /// The first day of the span.
  final DateTime anchor;
  final PeriodGranularity granularity;
}

/// The period the map is showing (`Aug 2026`, `Q3 2026`, `2026`).
///
/// Every derived number on the map is period-dependent — takt, staffing,
/// availability — so the map needs a span to be about. Kept per study so
/// switching between two studies does not reset the other's period.
@riverpod
class ViewedPeriod extends _$ViewedPeriod {
  @override
  ViewedPeriodState build(String studyId) => ViewedPeriodState(
    PeriodGranularity.month.startOf(DateTime.now()),
    PeriodGranularity.month,
  );

  /// Keeps the moment in view when the width changes: switching from `Aug 2026`
  /// to quarters lands on `Q3 2026`, not on January.
  void setGranularity(PeriodGranularity granularity) =>
      state = ViewedPeriodState(granularity.startOf(state.anchor), granularity);

  void previous() => state = ViewedPeriodState(
    state.granularity.shift(state.anchor, -1),
    state.granularity,
  );

  void next() => state = ViewedPeriodState(
    state.granularity.shift(state.anchor, 1),
    state.granularity,
  );
}

/// Which numbers the process boxes show.
///
/// The flow equivalent is the default because it is the only one that needs no
/// demand: a study opens showing something true about its own capacity before
/// a single part has been typed.
@riverpod
class FlowDataSourceSelection extends _$FlowDataSourceSelection {
  @override
  FlowDataSource build(String studyId) => FlowDataSource.flowEquivalent;

  void select(FlowDataSource source) => state = source;
}

/// A batch size typed on the Flow toolbar, or null to follow the demand table.
///
/// **Null is a real state rather than a missing one.** It means "whatever this
/// part's orders actually use", so switching parts follows the new part instead
/// of carrying the last one's lot across — and typing a number is the lot-sizing
/// experiment §7.6 says Batch Size exists to be. Held in memory per study, like
/// the period and the data source: it is a question being asked of the map, not
/// a property of the study.
@riverpod
class FlowBatchOverride extends _$FlowBatchOverride {
  @override
  int? build(String studyId) => null;

  void set(int? batch) => state = batch;
}

/// The batch the selected part's orders actually use.
///
/// **The most common one**, not the first and not the mean: a part ordered in
/// tens with one sample of one should read ten. Ties break to the larger, which
/// is the more conservative statement of what a workcenter is occupied for.
int modalBatchSize(Iterable<int> batches) {
  final counts = <int, int>{};
  for (final batch in batches) {
    if (batch >= 1) counts[batch] = (counts[batch] ?? 0) + 1;
  }
  if (counts.isEmpty) return 1;
  var best = 1;
  var bestCount = 0;
  for (final entry in counts.entries) {
    if (entry.value > bestCount ||
        (entry.value == bestCount && entry.key > best)) {
      best = entry.key;
      bestCount = entry.value;
    }
  }
  return best;
}

/// How many pieces a study's orders hold on average, which is what a pile of stock
/// is divided by to say how many orders it is (§5.5).
///
/// A provider of its own so the map redraws when this figure moves and not at
/// every edit to an order.
final averageBatchSizeProvider = Provider.family<double, String>(
  (ref, studyId) => averageBatchSize([
    for (final order in ref.watch(demandOrdersProvider(studyId)).value ??
        const <DemandOrder>[])
      order.batchSize,
  ]),
);

/// What the map reads out of the demand table for a study at one period.
///
/// Empty but for that average under [FlowDataSource.flowEquivalent] — assembling a
/// mix nothing will read would make every map redraw on every demand edit.
final flowDemandProvider = Provider.family<FlowDemandInput, String>((
  ref,
  studyId,
) {
  final source = ref.watch(flowDataSourceSelectionProvider(studyId));
  final stockBatch = ref.watch(averageBatchSizeProvider(studyId));
  final empty = FlowDemandInput(stockBatchSize: stockBatch);
  if (!source.isDemandPart) return empty;

  final table = ref.watch(demandTableProvider(studyId));
  if (table == null) return empty;

  // Null means "the first part", resolved here rather than stored, so a
  // deleted part cannot leave the map pointing at nothing.
  final selectedId = ref.watch(selectedDemandPartProvider(studyId));
  final selected =
      table.parts.where((p) => p.id == selectedId).firstOrNull ??
      table.parts.firstOrNull;

  final period = ref.watch(viewedPeriodProvider(studyId));
  final start = period.granularity.startOf(period.anchor);
  final end = period.granularity.endOf(period.anchor);

  // Pieces, not orders: process times are per piece (§7.6), so an order of ten
  // weighs ten times as much in the mix as one of one.
  final pieces = <String, int>{};
  if (source == FlowDataSource.weightedVariants) {
    for (final order in ref.watch(demandOrdersProvider(studyId)).value ??
        const <DemandOrder>[]) {
      final due = dateOnly(order.needDate);
      if (due.isBefore(start) || due.isAfter(end)) continue;
      pieces[order.partId] = (pieces[order.partId] ?? 0) + order.batchSize;
    }
  }

  // One order's worth, because that is what a run charges and what §7.9 walks.
  // The flow equivalent stays one piece: its dummy part *is* one piece (§6.1),
  // and multiplying a takt by a lot size would state a cadence no line runs at.
  final orders = ref.watch(demandOrdersProvider(studyId)).value ??
      const <DemandOrder>[];
  final batch = source == FlowDataSource.singlePart
      ? (ref.watch(flowBatchOverrideProvider(studyId)) ??
            modalBatchSize([
              for (final order in orders)
                if (order.partId == selected?.id) order.batchSize,
            ]))
      : (ref.watch(flowBatchOverrideProvider(studyId)) ??
            modalBatchSize([for (final order in orders) order.batchSize]));

  return FlowDemandInput(
    processTimes: table.times,
    piecesDueInPeriod: pieces,
    selectedPartId: selected?.id,
    selectedPartNumber: selected?.partNumber,
    batchSize: batch,
    stockBatchSize: stockBatch,
  );
});

/// The assembled map, or why there is none yet.
///
/// **Computed from what is already loaded, with no read of its own** (DESIGN.md
/// §16.25). Every input is a provider and each is used by value, so one that
/// changes reaches the map without anybody having listed it, and one that has
/// not changed costs nothing: an edit to a step leaves the calendars standing.
///
/// Null once loaded when the study or its project is gone. An input still
/// loading, or being read again because another document was opened, is a map
/// still loading: never one drawn without it, nor from two documents at once.
/// One that could not be read is that error, and not a map of what it said last.
final flowViewProvider = Provider.family<AsyncValue<FlowView?>, String>((
  ref,
  studyId,
) {
  final study = ref.watch(studyProvider(studyId));
  if (_unready(study) case final waiting?) return waiting;
  final studyRow = study.value;
  if (studyRow == null) return const AsyncData(null);

  final project = ref.watch(projectProvider(studyRow.projectId));
  if (_unready(project) case final waiting?) return waiting;
  final projectRow = project.value;
  if (projectRow == null) return const AsyncData(null);

  final nodes = ref.watch(flowNodesProvider(studyId));
  final calendars = ref.watch(projectCalendarsProvider(projectRow.id));
  final workcenters = ref.watch(workcentersProvider(projectRow.plantId));
  final pools = ref.watch(poolsProvider(projectRow.plantId));
  final membership = ref.watch(poolMembershipProvider(projectRow.plantId));
  final types = ref.watch(workcenterTypesProvider);
  final labourPacedTypes = ref.watch(labourPacedTypeIdsProvider);
  final taktPeriods = ref.watch(
    taktPeriodsProvider((
      projectId: projectRow.id,
      productionLineId: studyRow.productionLineId,
    )),
  );
  final queues = ref.watch(projectQueuesProvider(projectRow.id));
  for (final input in <AsyncValue<Object?>>[
    nodes,
    calendars,
    workcenters,
    pools,
    membership,
    types,
    labourPacedTypes,
    taktPeriods,
    queues,
  ]) {
    if (_unready(input) case final waiting?) return waiting;
  }

  // Whether the demand has arrived and nothing more of it: an edit to it reaches
  // the map as the figures [flowDemandProvider] makes of it. Asked under every
  // source, so that choosing another one does not load the map again.
  for (final waiting in [
    ref.watch(demandOrdersProvider(studyId).select(_unready)),
    ref.watch(demandPartsProvider(studyId).select(_unready)),
    ref.watch(processTimesProvider(studyId).select(_unready)),
  ]) {
    if (waiting != null) return waiting;
  }

  final period = ref.watch(viewedPeriodProvider(studyId));

  // Only the workcenters this map actually touches, directly or through a
  // pool — a plant may have fifty and a study ten.
  final needed = <String>{};
  for (final node in nodes.requireValue) {
    if (node.workcenterId != null) needed.add(node.workcenterId!);
    if (node.poolId != null) {
      needed.addAll(membership.requireValue[node.poolId] ?? const []);
    }
  }

  final byId = {for (final w in workcenters.requireValue) w.id: w};
  final typeNames = {for (final t in types.requireValue) t.id: t.name};
  final contexts = <String, WorkcenterContext>{};
  for (final id in needed) {
    final workcenter = byId[id];
    final hours = calendars.requireValue?.of(id);
    if (workcenter == null || hours == null) continue;
    contexts[id] = WorkcenterContext(
      workcenter: workcenter,
      calendar: hours.calendar,
      schedule: hours.schedule,
      typeName: typeNames[workcenter.typeId],
      labourPaced: labourPacedTypes.requireValue.contains(workcenter.typeId),
    );
  }

  return AsyncData(
    buildFlowView(
      study: studyRow,
      nodes: nodes.requireValue,
      contexts: contexts,
      pools: {for (final p in pools.requireValue) p.id: p},
      poolMembers: membership.requireValue,
      queues: queues.requireValue,
      taktSchedule: SchedulesRepository.taktScheduleOf(
        taktPeriods.requireValue,
      ),
      asOf: period.anchor,
      granularity: period.granularity,
      dataSource: ref.watch(flowDataSourceSelectionProvider(studyId)),
      demand: ref.watch(flowDemandProvider(studyId)),
    ),
  );
});

/// What the map is while [input] is loading or has failed, or null once there is
/// something to draw from it.
///
/// Riverpod keeps the last value beside a failure, which after another document
/// was opened is the previous one's.
AsyncValue<FlowView?>? _unready(AsyncValue<Object?> input) => switch (input) {
  AsyncValue(isLoading: true) => const AsyncLoading(),
  AsyncValue(hasError: true) => input.whenData((_) => null),
  _ => null,
};

/// The map of [study] with everything stored so far in it.
///
/// **Not the one on screen.** What has just been written comes back to
/// [flowViewProvider] a moment after the write is done, so a map read straight
/// after *Save step* is the one from before it. The streams it is made from are
/// told of a write before whoever wrote is, so their next answer has it, and the
/// map is given that answer first.
Future<FlowView?> storedFlowView(ProviderContainer container, Study study) async {
  await (
    container.read(studiesRepositoryProvider).watchNodes(study.id).first,
    container
        .read(flowQueuesRepositoryProvider)
        .watchQueues(study.projectId)
        .first,
  ).wait;
  return container.read(flowViewProvider(study.id)).value;
}

/// The map laid out, once for everything drawn from it. Null while there is no
/// map to draw.
final flowLayoutProvider = Provider.family<FlowLayout?, String>((ref, studyId) {
  final view = ref.watch(flowViewProvider(studyId)).value;
  return view == null ? null : layoutFlow(view);
});

/// The workcenters and pools a step may target, for the step panel.
final flowTargetsProvider =
    FutureProvider.family<
      ({List<Workcenter> workcenters, List<WorkcenterPool> pools}),
      String
    >((ref, studyId) async {
      final study = ref.watch(studyProvider(studyId)).value;
      if (study == null) {
        return (workcenters: <Workcenter>[], pools: <WorkcenterPool>[]);
      }
      final project = ref.watch(projectProvider(study.projectId)).value;
      if (project == null) {
        return (workcenters: <Workcenter>[], pools: <WorkcenterPool>[]);
      }
      return (
        workcenters:
            ref.watch(workcentersProvider(project.plantId)).value ?? [],
        pools: ref.watch(poolsProvider(project.plantId)).value ?? [],
      );
    });
