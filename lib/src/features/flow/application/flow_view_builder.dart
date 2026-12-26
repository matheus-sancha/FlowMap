import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../calendar/application/working_calendar.dart';
import '../../schedules/application/takt_schedule.dart';
import '../../schedules/application/workcenter_schedule.dart';
import 'flow_data_source.dart';
import 'flow_step_view.dart';
import 'flow_view.dart';
import 'takt_balance.dart';

/// Everything the view needs about one workcenter, gathered by the repository.
class WorkcenterContext {
  const WorkcenterContext({
    required this.workcenter,
    required this.calendar,
    required this.schedule,
    this.typeName,
    this.labourPaced = false,
  });

  final Workcenter workcenter;
  final WorkingCalendar calendar;
  final WorkcenterScheduleSpec schedule;

  /// The name of the workcenter's type, resolved by the repository. The
  /// workcenter itself carries only the type's id, and this layer cannot query.
  final String? typeName;

  /// Whether that type's crew is its throughput (§7.5), which decides the unit
  /// its capacity is counted in.
  final bool labourPaced;
}

/// Builds the map (DESIGN.md §5.4, §6.1, §7.3).
///
/// [contexts] is keyed by workcenter id, [poolMembers] by pool id and [queues]
/// by dispatch target — a workcenter id **or** a pool id, which is the key the
/// queue is stored under. All three are loaded in one pass by the repository so
/// this stays a pure function.
FlowView buildFlowView({
  required Study study,
  required List<FlowNode> nodes,
  required Map<String, WorkcenterContext> contexts,
  required Map<String, WorkcenterPool> pools,
  required Map<String, List<String>> poolMembers,
  required TaktScheduleSpec taktSchedule,
  required DateTime asOf,
  Map<String, ProjectQueue> queues = const {},
  PeriodGranularity granularity = PeriodGranularity.month,
  FlowDataSource dataSource = FlowDataSource.flowEquivalent,
  FlowDemandInput demand = const FlowDemandInput(),
}) {
  final start = granularity.startOf(asOf);
  final end = granularity.endOf(asOf);

  final taktLookup = taktSchedule.lookup(start);
  final takt = taktLookup.period;

  // Uniform if every lookup gives the same period at both ends of the span.
  var varies = taktSchedule.lookup(end).period != takt;
  for (final context in contexts.values) {
    if (context.schedule.lookup(end).period !=
        context.schedule.lookup(start).period) {
      varies = true;
    }
  }

  // The takt change the caption names (§7.7.3): the first one strictly after the
  // span's first day, kept only when it also lands on or before the last. A
  // change three months past the period being viewed is not this map's caveat,
  // and `varies` above already covers a staffing-only move that has no takt to
  // name.
  final nextTaktChange = taktSchedule.changeAfter(start);
  final taktChange = nextTaktChange != null && !nextTaktChange.at.isAfter(end)
      ? nextTaktChange
      : null;

  // **Inventory nodes are skipped, not drawn** (§7.3). The rows stay on a v19
  // database as the recovery path for a name the fold discarded, and nothing
  // constructs one — but a spine that still drew them would show the floor
  // space twice: once as a triangle between two boxes and once as the queue on
  // the connector, which is the doubling this re-model exists to undo.
  final steps = [
    for (final node in nodes)
      if (node.kind == FlowNodeKind.step) node,
  ];

  // **The dummy part is one piece and pays no rework** (§6.1), so the equivalent
  // is worth one takt at every member of a group and the balance has nothing to
  // move. Charging it the workcenter's rework would make it over by that much.
  final isPart = dataSource.isDemandPart;
  final batchSize = isPart && demand.batchSize > 1 ? demand.batchSize : 1;

  FlowStepView buildOne(
    FlowNode node, [
    Duration? balanced,
    BalanceStanding standing = BalanceStanding.noLikeNeighbour,
  ]) => _buildStep(
    node: node,
    contexts: contexts,
    pools: pools,
    poolMembers: poolMembers,
    queues: queues,
    takt: takt,
    asOf: start,
    periodEnd: end,
    dataSource: dataSource,
    demand: demand,
    batchSize: batchSize,
    balanced: balanced,
    standing: standing,
  );

  // **Built twice, because a balance group is a property of the flow and
  // `_buildStep` sees one node** (§7.4). The first pass is what one takt is worth
  // at each workcenter; the balance reads the sequence of those beside what was
  // measured there, and the second pass hands each group member its share.
  //
  // Calling a pure function twice rather than making the view mutable or giving
  // it a twenty-field `copyWith`. A flow is a handful of steps, and the two
  // passes cannot disagree because the second differs only in the argument the
  // first computed.
  final draft = [for (final node in steps) buildOne(node)];
  final balanceInput = [
    for (final step in draft)
      step.asBalanceStep(
        isPart
            ? _timePerPiece(
                node: step.node,
                dataSource: dataSource,
                demand: demand,
              )
            : step.equivalentProcessTime,
        rework: isPart ? step.rework ?? 0 : 0,
      ),
  ];
  final shares = balancedOrderWork(balanceInput, batchSize: batchSize);
  final standings = balanceStandings(balanceInput);

  final views = [
    for (var i = 0; i < steps.length; i++)
      buildOne(steps[i], shares[i], standings[i]!),
  ];

  // The ends borrow the adjacent step's productive day, because an endpoint is
  // not a workcenter (see [FlowEndStockView.referenceWorkingDay]). On an empty
  // flow there is nothing to borrow from and a takt in `days` cannot be
  // resolved, which lands the pile at zero — the same answer a queue with no
  // bound workcenter already gives.
  return FlowView(
    study: study,
    nodes: views,
    inbound: _buildEndStock(
      end: FlowEnd.inbound,
      quantity: study.inboundStock,
      batchSize: demand.stockBatchSize,
      takt: takt,
      productivePerWorkingDay: views.firstOrNull?.referenceWorkingDay,
    ),
    outbound: _buildEndStock(
      end: FlowEnd.outbound,
      quantity: study.outboundStock,
      batchSize: demand.stockBatchSize,
      takt: takt,
      productivePerWorkingDay: views.lastOrNull?.referenceWorkingDay,
    ),
    asOf: start,
    periodEnd: end,
    granularity: granularity,
    dataSource: dataSource,
    takt: takt,
    taktMissing: taktLookup.isMissing,
    taktCarriedForward: taktLookup.isCarriedForward,
    scheduleVariesInPeriod: varies,
    // One pattern per project (§4.1), so any workcenter's calendar has it. A
    // flow that reaches none keeps the five-day week.
    workingDaysPerWeek:
        contexts.values.firstOrNull?.calendar.pattern.workingDaysPerWeek ?? 5,
    taktChange: taktChange,
    selectedPartNumber: dataSource == FlowDataSource.singlePart
        ? demand.selectedPartNumber
        : null,
    demandBatchSize: batchSize,
  );
}

FlowStepView _buildStep({
  required FlowNode node,
  required Map<String, WorkcenterContext> contexts,
  required Map<String, WorkcenterPool> pools,
  required Map<String, List<String>> poolMembers,

  /// Every queue the project has, by dispatch target (§7.3).
  required Map<String, ProjectQueue> queues,
  required TaktPeriodSpec? takt,
  required DateTime asOf,
  required DateTime periodEnd,
  required FlowDataSource dataSource,
  required FlowDemandInput demand,

  /// How many pieces the box is costed for.
  required int batchSize,

  /// The share of one order §7.4's balance gave this step, before its rework is
  /// charged, or null where it is in no group.
  ///
  /// Passed in rather than resolved here because a group is a property of the
  /// *flow* — which steps sit next to which — and this function sees one node.
  Duration? balanced,

  /// Why it is or is not taking one (§7.7.4), from the same walk.
  BalanceStanding standing = BalanceStanding.noLikeNeighbour,
}) {
  final problems = <StepProblem>[];

  // A pool step reads the capacity of its members. Members are interchangeable
  // by definition (DESIGN.md §3.1), so the first one stands for the pool; a
  // pool whose members differ in staffing is a resource-modelling error, not
  // something to average away here.
  String? targetId = node.workcenterId;
  String? poolName;
  String? typeName;
  int? poolMemberCount;

  if (node.poolId != null) {
    final pool = pools[node.poolId];
    final members = poolMembers[node.poolId] ?? const <String>[];
    poolName = pool?.name;
    poolMemberCount = members.length;
    if (members.isEmpty) {
      problems.add(StepProblem.emptyPool);
    } else {
      targetId = members.first;
    }
  } else if (targetId == null) {
    problems.add(StepProblem.unbound);
  }

  final context = targetId == null ? null : contexts[targetId];
  String? workcenterName;
  if (node.poolId == null) {
    if (context != null) {
      final workcenter = context.workcenter;
      workcenterName = workcenter.name;
      typeName = context.typeName;
      if (workcenter.archivedAt != null) {
        problems.add(StepProblem.archivedTarget);
      }
    } else if (targetId != null) {
      problems.add(StepProblem.archivedTarget);
    }
  }

  final title = flowStepTitle(
    workcenterName: workcenterName,
    poolName: poolName,
  );

  var openPerDay = Duration.zero;
  var openInPeriod = Duration.zero;
  var capacityInPeriod = Duration.zero;
  var operatorsAllocated = 0;
  List<int> operators = const [];
  // Availability is read here and folded into the productive day below; rework
  // is read here and charged against a *part's* time, never against the
  // yardstick (DESIGN.md §4.4, §6.1).
  double? availability;
  double? rework;
  // One operator's work is what a process time holds, so where the operators set
  // the pace the crew divides it, as it does in a run (§7.5).
  var crewOnWork = 1;
  var carriedForward = false;

  if (context != null) {
    final lookup = context.schedule.lookup(asOf);
    if (lookup.isMissing) {
      problems.add(StepProblem.noSchedule);
    } else {
      carriedForward = lookup.isCarriedForward;
      operators = lookup.period!.operatorsPerShift;
      availability = lookup.period!.availability;
      rework = lookup.period!.rework;
      openPerDay = context.calendar.openTimePerWorkingDay(asOf);
      if (context.labourPaced) {
        crewOnWork = context.calendar.crewAtOpening(asOf);
      }
      // Exclusive upper bound: the span's last date runs to the following
      // midnight, so a shift that starts on the 31st is counted whole.
      openInPeriod = context.calendar.openTimeBetween(
        asOf,
        DateTime(periodEnd.year, periodEnd.month, periodEnd.day + 1),
      );
    }
  }

  // Capacity is summed across everything that can run this step. For a single
  // workcenter that is the same figure again; for a pool it is the whole
  // group, which is the point of having one.
  //
  // **A workcenter's parallel units multiply here and nowhere else** (§3.1). A
  // pool of three is the precedent: its members raise this total while
  // `productivePerDay` below stays one machine's clock, so §8.4's occupation
  // halves for two units and §6.1's equivalent still reads per machine. Putting
  // units into the clock instead would also stretch the release cadence, since
  // §7.2 measures a takt in days on the pace setter's productive day — and how
  // many machines a workcenter has is not how long its day is.
  //
  // **Where the operators set the pace the crew is the capacity** (§7.5), and
  // units do not multiply it: two benches sharing one crew are not two crews.
  // The engine's `capacityOf` is the same rule, and the two have to agree or a
  // crew of three reads three times as busy here as on the run's own grid.
  var clockInPeriod = Duration.zero;
  var labourPaced = false;
  final capacityMembers = node.poolId != null
      ? (poolMembers[node.poolId] ?? const <String>[])
      : [?targetId];
  final until = DateTime(periodEnd.year, periodEnd.month, periodEnd.day + 1);
  for (final memberId in capacityMembers) {
    final member = contexts[memberId];
    if (member == null) continue;
    final lookup = member.schedule.lookup(asOf);
    if (lookup.isMissing) continue;
    final units = member.labourPaced ? 1 : member.workcenter.parallelCapacity;
    final clock =
        member.calendar.openTimeBetween(asOf, until) *
        lookup.period!.availability *
        units;
    clockInPeriod += clock;
    if (member.labourPaced) {
      labourPaced = true;
      capacityInPeriod +=
          member.calendar.operatorTimeBetween(asOf, until) *
          lookup.period!.availability;
    } else {
      capacityInPeriod += clock;
    }
    operatorsAllocated += lookup.period!.operatorsPerShift.fold(
      0,
      (sum, count) => sum + count,
    );
  }

  // The flow equivalent's process time at this step (DESIGN.md §6.1):
  //
  //     takt × (open_hours_per_working_day × availability)
  //
  // Availability is part of the workcenter's capacity, so it is in here; rework is
  // a loss on the work a *part* needs, so it is not. A step may state this
  // itself instead of taking one takt — an inspection worth a fraction of a
  // takt, so the equivalent is not skewed at that step.
  //
  // Null rather than zero when anything is missing — a dash is honest, a zero
  // is a number someone will add up.
  final productivePerDay = openPerDay * (availability ?? 1);

  // The full changeover — teardown then setup — as a part change would pay it
  // (§7.6). Resolved here rather than at the top of this function because
  // `days` means this workcenter's productive day, which is not known until the
  // schedule has been read.
  //
  // **The repeat percentage is deliberately not applied.** The box states what
  // a changeover costs, and how often one is paid is a property of the
  // *sequence* rather than of the step — §8.4's occupation is where that is
  // counted, over the orders actually due.
  final changeover =
      taktUnitDuration(
        node.setupValue ?? 0,
        node.setupUnit ?? TaktUnit.seconds,
        productivePerDay,
      ) +
      taktUnitDuration(
        node.teardownValue ?? 0,
        node.teardownUnit ?? TaktUnit.seconds,
        productivePerDay,
      );

  final equivalentProcessTime = problems.isNotEmpty
      ? null
      : oneTaktAt(
          node,
          takt: takt == null ? null : (value: takt.value, unit: takt.unit),
          productivePerDay: productivePerDay,
        );

  // What the box shows. The equivalent needs no demand at all; the other two
  // read a real part's stored time and charge this workcenter's rework against it
  // (DESIGN.md §6.2) — for **a whole order's work, in productive hours** (§7.6).
  // This was one piece, which is why a box read a tenth of what a run charged an
  // order of ten.
  //
  // **Availability is deliberately not divided out here**, and the tests that
  // caught it doing so are §6.2's: the engine works in open-clock hours and
  // divides by availability to get there, while the map works in *productive*
  // hours throughout and divides the rung by a productive day. The two units
  // differ by exactly that factor, so applying it here would count the loss
  // twice — and it is why `pt × batch × (1 + rework)` over a productive day
  // lands on the same number of days §7.9 walks over an open one.
  Duration charged(Duration work) =>
      dataSource.isDemandPart ? withRework(work, rework ?? 0) : work;

  // **The crew is divided out, at an operator-paced workcenter** (§7.5). The rung
  // the box is drawn on is the workcenter's clock, and there three people hold a
  // bench for a third of the work they do. Not from the flow equivalent, which is
  // a takt of that clock already (§6.1).
  Duration held(Duration labour) =>
      dataSource.isDemandPart ? sharedByCrew(labour, crewOnWork) : labour;

  var processTime = equivalentProcessTime;
  if (dataSource.isDemandPart && problems.isEmpty) {
    final perPiece = _timePerPiece(
      node: node,
      dataSource: dataSource,
      demand: demand,
    );
    processTime = perPiece == null ? null : charged(perPiece * batchSize);
    // A step the part being shown has no time for is a blocking readiness
    // error (§11) — not a zero, and not a quiet fall-back to the takt.
    //
    // **§7.4 weakened this and §7.7.1 puts it back.** The weakening let a group
    // member with no time take a share, on the reading that inside a group the
    // work belongs to the group. That is true of a *blank* and false of a
    // *zero*, and nothing here distinguished them — so a part storing `0` at
    // HBM-09 to say it does not route there was handed 94.3 h of HBM-12's work.
    // The balance now takes only workcenters with positive time, so a null here is
    // a null again: an unanswered question, and §6.2 is right that it blocks.
    if (processTime == null) problems.add(StepProblem.noProcessTime);
  }

  final measuredProcessTime = processTime;
  if (balanced != null) processTime = charged(balanced);
  if (processTime != null) processTime = held(processTime);

  return FlowStepView(
    node,
    // **Keyed by what the step targets, not by the node in front of it**
    // (§7.3). A pool is a target in its own right, so `CLD Pool` has one queue
    // its three machines pull from — which is the shape §3.1 dispatches in and
    // what the Gantt heading already drew.
    queue: _buildQueue(
      targetId: node.poolId ?? node.workcenterId,
      targetName: poolName ?? workcenterName ?? title,
      queues: queues,
      batchSize: demand.stockBatchSize,
      takt: takt,
      productivePerWorkingDay: productivePerDay,
    ),
    title: title,
    typeName: typeName,
    poolMemberCount: poolMemberCount,
    dataSource: dataSource,
    processTime: processTime,
    measuredProcessTime: measuredProcessTime,
    standing: standing,
    equivalentProcessTime: equivalentProcessTime,
    usesLocalEquivalent: node.equivalentValue != null,
    changeover: changeover,
    samePartFraction: (node.samePartPercent ?? 0) / 100,
    openPerWorkingDay: openPerDay,
    productivePerWorkingDay: productivePerDay,
    openInPeriod: openInPeriod,
    capacityInPeriod: capacityInPeriod,
    labourPaced: labourPaced,
    crewOnWork: crewOnWork,
    crewInPeriod: clockInPeriod == Duration.zero
        ? 1
        : capacityInPeriod.inMicroseconds / clockInPeriod.inMicroseconds,
    operatorsAllocated: operatorsAllocated,
    operatorsPerShift: operators,
    availability: availability,
    rework: rework,
    problems: problems,
    scheduleCarriedForward: carriedForward,
  );
}

/// One takt of [node]'s own capacity (DESIGN.md §6.1): the line's [takt] over a
/// productive day of the workcenter it targets, or the step's Process Specific
/// Takt Time where it states one (§6.1.1).
///
/// Shared with the run's assembler, because it is what a balance group fills to
/// (§6.2.1): the run used to read the line's takt at a step that states its own,
/// and split its work differently from the map.
Duration? oneTaktAt(
  FlowNode node, {
  required ({double value, TaktUnit unit})? takt,
  required Duration productivePerDay,
}) {
  final value = node.equivalentValue ?? takt?.value;
  if (value == null) return null;
  final unit = node.equivalentValue == null
      ? takt!.unit
      : node.equivalentUnit ?? TaktUnit.hours;
  return taktUnitDuration(value, unit, productivePerDay);
}

/// The queue in front of one step, resolved for the period being viewed
/// (§7.3, §5.5).
///
/// Null only when the step targets nothing: there is no floor space in front of
/// a step that names no workcenter.
///
/// **A target with no stored row still has a queue**, with everything about it
/// unset. Every step has a queue in front of it (§7.3) — what differs is the
/// rule — so a target nobody has configured is an unlimited pile with nothing
/// standing in it, which is exactly what an absent row means. It is also what
/// gives the connector something to click before the first edit.
///
/// **An unset rule is not FIFO here.** The engine dispatches such a queue in
/// arrival order because a pile has to be taken in some order, but nobody has
/// *decided* that, and §5.2's rule is that the map draws decisions rather than
/// defaults.
/// One end of the flow's stock, or null where the study records none (§7.3).
///
/// **Null in, null out.** A study that has never been asked about its ends is
/// not the same as one whose ends are empty, and only the second draws a
/// triangle and a rung — see [FlowView.inbound].
FlowEndStockView? _buildEndStock({
  required FlowEnd end,
  required int? quantity,
  required double batchSize,
  required TaktPeriodSpec? takt,
  required Duration? productivePerWorkingDay,
}) {
  if (quantity == null) return null;

  final productive =
      productivePerWorkingDay == null ||
          productivePerWorkingDay == Duration.zero
      ? null
      : productivePerWorkingDay;
  final perOrder = takt == null || productive == null
      ? Duration.zero
      : takt.equivalentAt(productive);

  return FlowEndStockView(
    end: end,
    quantity: quantity,
    wait: stockDuration(pieces: quantity, batchSize: batchSize, takt: perOrder),
    referenceWorkingDay: productive,
  );
}

FlowQueueView? _buildQueue({
  required String? targetId,
  required String targetName,
  required Map<String, ProjectQueue> queues,
  required double batchSize,
  required TaktPeriodSpec? takt,
  required Duration productivePerWorkingDay,
}) {
  if (targetId == null) return null;
  final row = queues[targetId];

  final productive = productivePerWorkingDay == Duration.zero
      ? null
      : productivePerWorkingDay;
  final mode = row?.stockMode ?? InventoryMode.quantity;

  // A quantity is `pieces ÷ batch × takt` (§5.5) — days of stock at the rate the
  // orders drain it. The **line's** takt, deliberately, never the step's own equivalent:
  // stock drains at the rate units leave the line, and a step's equivalent is a
  // yardstick for balancing the equivalent part rather than a local rate.
  final quantity = mode == InventoryMode.quantity
      ? (row?.stockQuantity ?? 0)
      : null;
  final perOrder = takt == null || productive == null
      ? Duration.zero
      : takt.equivalentAt(productive);

  return FlowQueueView(
    targetId: targetId,
    targetName: targetName,
    rule: row?.rule,
    capacity: row?.capacity,
    wait: mode == InventoryMode.quantity
        ? stockDuration(
            pieces: quantity ?? 0,
            batchSize: batchSize,
            takt: perOrder,
          )
        : Duration(seconds: row?.stockSeconds ?? 0),
    quantity: quantity,
    unit: row?.stockUnit,
    // A fixed wait is charged on the wall clock unless it is working time. The
    // per-queue flag the inventory node carried has not been re-modelled, so a
    // duration is a calendar wait — which is what cooling, curing and transport
    // are, and §5.5 leaves the other half open.
    isCalendarWait: mode == InventoryMode.duration,
    referenceWorkingDay: productive,
  );
}

/// What one piece takes at one step, as measured: one part's own time, or the mean
/// of the mix (DESIGN.md §5.4, §6.2). Null where the part has none.
///
/// **Keyed by the step, not by what it targets** (§9). Reading it by target id
/// compiles and returns null on every box, so a flow that visits one workcenter
/// twice — and every flow that does not — reported the part uncosted while the
/// grid was showing its times. A pool step still needs no special case: the
/// step is one step whichever member stands in for it (§3.1).
Duration? _timePerPiece({
  required FlowNode node,
  required FlowDataSource dataSource,
  required FlowDemandInput demand,
}) {
  switch (dataSource) {
    case FlowDataSource.flowEquivalent:
      return null;

    case FlowDataSource.singlePart:
      return demand.processTimes[demand.selectedPartId]?[node.id];

    case FlowDataSource.weightedVariants:
      // Sigma(pt x pieces) / Sigma pieces, over the parts that actually visit
      // this step. A part that skips it is left out of the denominator too:
      // averaging its absence in would claim the workcenter is faster than any
      // piece passing through it ever is (§5.1).
      var work = 0.0;
      var pieces = 0;
      for (final entry in demand.piecesDueInPeriod.entries) {
        if (entry.value <= 0) continue;
        final stored = demand.processTimes[entry.key]?[node.id];
        if (stored == null) continue;
        work += stored.inSeconds * entry.value;
        pieces += entry.value;
      }
      return pieces == 0 ? null : Duration(seconds: (work / pieces).round());
  }
}
