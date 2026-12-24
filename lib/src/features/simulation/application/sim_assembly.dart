/// Turning a project's stored rows into what the engine can run (DESIGN.md §7).
///
/// Pure: it takes rows and specs and returns [SimStudy] values. The repository
/// beside it does the loading; keeping the resolution here means "what does a
/// quantity buffer become" and "how fast do slots come round" are unit tests
/// rather than questions you answer by running the app.
library;

import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../calendar/application/shift_pattern_spec.dart' show dateOnly;
import '../../demand/application/demand_table.dart';
import '../../flow/application/flow_step_view.dart' show flowStepTitle;
import '../../flow/application/flow_view_builder.dart' show oneTaktAt;
import '../../flow/application/takt_balance.dart';
import '../../schedules/application/takt_schedule.dart';
import 'run_plan.dart' show RunPlan;
import 'sim_model.dart';

/// Why a study cannot be run.
enum SimAssemblyProblem {
  /// No takt covers the study's start and none begins after it in time, so it
  /// would open nothing (§7.2).
  noTakt,

  /// The sequence is empty; there is nothing to release.
  noOrders,

  /// A step targets neither a workcenter nor a pool, or its pool is empty
  /// (§11). The engine will not guess where the work goes.
  unboundStep,

  /// No step of the flow can pace the releases — every one of them is unbound.
  noPaceSetter,
}

/// What the reader should know about a study that runs all the same (§11).
enum SimAssemblyWarning {
  /// The pacemaker the study names is no longer in its flow, so the run paces
  /// it automatically (§7.2).
  paceSetterLost,
}

/// One study's standing to take part in a run (DESIGN.md §11).
///
/// Carried per study rather than as one flat list, because the panel has to
/// name which study is not ready — "a step has no workcenter" is not actionable
/// until you know whose step it is.
class StudyReadiness {
  const StudyReadiness({
    required this.studyId,
    required this.name,
    required this.problems,
    this.warnings = const [],
  });

  final String studyId;
  final String name;
  final List<SimAssemblyProblem> problems;

  /// Beside [problems] rather than among them: these stop nothing.
  final List<SimAssemblyWarning> warnings;

  bool get isReady => problems.isEmpty;
}

/// A project's run, as far as the stored rows allow it to be built.
///
/// **One resource model of the plant** (§7.7): each workcenter appears once in
/// [workcenters] however many of the [studies] point at it, which is what makes
/// line A's orders genuinely delay line B's.
class SimRunInput {
  const SimRunInput({
    required this.studies,
    required this.workcenters,
    required this.readiness,
    this.scheduledWorkcenters = const {},
    this.scheduleHorizon,
  });

  const SimRunInput.empty()
    : studies = const [],
      workcenters = const {},
      scheduledWorkcenters = const {},
      readiness = const [],
      scheduleHorizon = null;

  /// The studies that assembled. A study with problems is absent here and
  /// present in [readiness] — the engine is never handed a half-built one.
  final List<SimStudy> studies;

  final Map<String, SimWorkcenter> workcenters;

  /// **Every workcenter the plant has scheduled**, which is a superset of
  /// [workcenters] and is what monthly capacity is written for (phase 9).
  ///
  /// Kept separate rather than folded in, and the reason is [scheduleHorizon]:
  /// a workcenter with a schedule and no work still has a last defined date, and
  /// admitting it to the resource model would pull the horizon back to it. A
  /// run is answerable for the workcenters it uses and can *draw* the ones that
  /// are merely open.
  final Map<String, SimWorkcenter> scheduledWorkcenters;

  /// Every flagged study, ready or not, in the order the sidebar shows them.
  final List<StudyReadiness> readiness;

  /// The last date **every** schedule this run uses is actually defined for
  /// (§11.1), or null when nothing has periods at all.
  ///
  /// The minimum of each schedule's own last end date, not the maximum: past
  /// the earliest of them, at least one schedule is being carried forward, and
  /// that is the point from which the run stops describing a plant anyone has
  /// defined.
  final DateTime? scheduleHorizon;

  /// Whether Simulate may be pressed (§11).
  ///
  /// Every flagged study has to be ready, not merely one of them: a run the
  /// user asked for over three studies that quietly ran two would report a
  /// plant that was never contended for.
  bool get canRun =>
      studies.isNotEmpty && readiness.every((study) => study.isReady);

  /// This input with every study blocked that would open nothing, because **no
  /// takt covers its own start in [plan] and none begins in time** (§7.2).
  ///
  /// It is asked here rather than in [assembleSimStudy] because the start comes
  /// out of the assembled study: a need date no period covers is fine while the
  /// orders for it open inside one.
  ///
  /// A plan with no start is a run that opens nothing, so no period begins in
  /// time for it. The need date is then the only day there is to ask about.
  SimRunInput blockingEndedCadences(RunPlan plan) {
    bool opensNothing(SimStudy study) {
      final start = plan.start;
      final first = study.orders.first;
      if (start == null) {
        return study.cadenceIsOverAt(first.needDate, guard: first.needDate);
      }
      var from = plan.startByStudy[study.id];
      if (from == null) {
        // The run's own start is where the engine puts a study it cannot cost,
        // and such a start has not been held back to the first order's material
        // as a study's own is.
        final material = first.materialDate;
        from = material != null && material.isAfter(start) ? material : start;
      }
      return study.cadenceIsOverAt(from, guard: plan.guardFrom(start));
    }

    final ended = {
      for (final study in studies)
        if (opensNothing(study)) study.id,
    };
    if (ended.isEmpty) return this;
    return SimRunInput(
      studies: [
        for (final study in studies)
          if (!ended.contains(study.id)) study,
      ],
      workcenters: workcenters,
      scheduledWorkcenters: scheduledWorkcenters,
      readiness: [
        for (final study in readiness)
          ended.contains(study.studyId)
              ? StudyReadiness(
                  studyId: study.studyId,
                  name: study.name,
                  problems: [...study.problems, SimAssemblyProblem.noTakt],
                  warnings: study.warnings,
                )
              : study,
      ],
      scheduleHorizon: scheduleHorizon,
    );
  }

  /// Nothing is flagged for a run (§10.1). Distinct from "not ready" — there
  /// is nothing wrong, there is just nothing selected.
  bool get isEmpty => readiness.isEmpty;
}

/// Everything the assembler needs about the plant, gathered once by the caller.
class SimResourceContext {
  const SimResourceContext({
    required this.workcenterNames,
    required this.poolNames,
    required this.poolMembers,
    required this.productivePerWorkingDay,
    required this.openPerWorkingDay,
    this.rework = const {},
    this.queues = const {},
    this.cellNames = const {},
    this.lineNames = const {},
    this.workcenterTypeNames = const {},
  });

  final Map<String, String> workcenterNames;
  final Map<String, String> poolNames;

  /// Workcenter id → the name of its type, which is the identity §7.4 forms a
  /// balance group on.
  ///
  /// Defaulted to empty because a run with no types is a run where no two
  /// adjacent workcenters are alike, which is what every flow was before this rule
  /// existed — so the balance simply finds no groups.
  final Map<String, String> workcenterTypeNames;

  /// Cell and line id → name, so a study can copy where it sat into the run
  /// (§7.10) rather than leaving a filter to join back to the plant.
  ///
  /// Defaulted to empty because nothing the engine does depends on them: a run
  /// with no names still runs, and the filter simply falls back to the ids.
  final Map<String, String> cellNames;
  final Map<String, String> lineNames;

  /// Pool id → member workcenter ids, in a stable order.
  final Map<String, List<String>> poolMembers;

  /// The queue in front of each dispatch target, by target id (§5.5).
  ///
  /// One row per `{project, target}`, so two studies stepping on CLD-05 are
  /// handed the *same* queue — which is what stopped the engine contending over
  /// two floor spaces the plant does not have. A target with no row yet gets an
  /// uncapped FIFO, which is what every lane was before it could say otherwise.
  final Map<String, SimQueue> queues;

  /// `open × availability` for each workcenter, read at the study's first slot.
  ///
  /// **Work content, never a cadence.** A takt in days means productive days of
  /// a workcenter (§6.1), so the balance cap and the flow equivalent resolve
  /// against this. How often a release slot comes round does not — see
  /// [openPerWorkingDay], and §7.2 for why the two must not be swapped.
  ///
  /// Read once rather than per slot: §18.3 leaves mid-flight takt changes open,
  /// and the engine currently runs at one cadence throughout.
  final Map<String, Duration> productivePerWorkingDay;

  /// The ordinary open hours of each workcenter's working day — the same
  /// figure as [productivePerWorkingDay] before availability is taken off.
  ///
  /// **What a release cadence is measured in** (§7.2). The engine walks the
  /// pace setter's calendar with [WorkingCalendar.advance], which spends *open*
  /// time, so an interval resolved against the productive day is spent short by
  /// exactly the availability: on cell 2D a 4-day takt came round every 3.33
  /// working days instead of 4, releasing an order 15 h 13 min sooner than any
  /// workcenter filled to that takt could take one. Sixty orders stacked that into
  /// a 55-day queue at CLD-04.
  ///
  /// Carried beside the productive day rather than derived from it, because
  /// dividing by an availability the context does not hold is how the two came
  /// to be confused in the first place.
  ///
  /// Read at the study's first slot, or at the first day after it that is
  /// staffed: slots spaced by an empty day would all fall together.
  final Map<String, Duration> openPerWorkingDay;

  /// Fraction of work redone at each workcenter (§4.4), by workcenter id.
  ///
  /// **Carried for the balance cap and nothing else** (§9.8). The engine
  /// charges rework off the workcenter's own schedule; this is the same figure,
  /// here because the balance has to divide a takt of capacity by it and has no
  /// schedule in view.
  final Map<String, double> rework;
}

/// Builds one study's engine input.
///
/// Returns null when it cannot be run; [problems] then says why, so the
/// readiness panel can name the reason rather than the run failing silently.
///
/// [asOf] is this study's own start (§7.8), and it decides which takt the study
/// states as its first. Until a plan has found that start it is the first need
/// date, and the study is assembled again once one has.
SimStudy? assembleSimStudy({
  required Study study,
  required List<FlowNode> nodes,
  required List<DemandPart> parts,
  required Map<String, Map<String, Duration>> processTimes,
  required List<DemandOrder> orders,
  required TaktScheduleSpec taktSchedule,
  required SimResourceContext resources,
  required DateTime asOf,
  List<SimAssemblyProblem>? problems,
}) {
  void report(SimAssemblyProblem problem) => problems?.add(problem);

  if (orders.isEmpty) {
    report(SimAssemblyProblem.noOrders);
    return null;
  }

  // Only a line with no takt at all is refused here. Where [asOf] is outside
  // every period this still answers with one, and whether the study opens
  // anything is `SimRunInput.blockingEndedCadences`' question.
  final takt = taktSchedule.firstTaktFrom(asOf);
  if (takt == null) {
    report(SimAssemblyProblem.noTakt);
    return null;
  }

  final batchSize = averageBatchSize([for (final o in orders) o.batchSize]);

  final simNodes = <SimStep>[];
  for (final node in nodes) {
    switch (node.kind) {
      case FlowNodeKind.step:
        final candidates = _candidatesFor(node, resources);
        if (candidates.isEmpty) {
          report(SimAssemblyProblem.unboundStep);
          return null;
        }
        simNodes.add(
          SimStep(
            id: node.id,
            position: node.position,
            title: flowStepTitle(
              workcenterName: resources.workcenterNames[node.workcenterId],
              poolName: resources.poolNames[node.poolId],
            ),
            candidates: candidates,
            // **The node, since §9** — a process time belongs to the step
            // rather than to the workcenter, so two steps on one workcenter cost
            // what each of them was given.
            demandKey: node.id,
            // **The queue of what this step targets**, shared with every other
            // step naming it. Absent means nobody has set one, which is an
            // uncapped FIFO — what a shop floor does, and what every lane was
            // before a rule could be typed (§7.4).
            queue:
                resources.queues[demandTargetOf(node)!] ??
                SimQueue(targetId: demandTargetOf(node)!),
            // Resolved here rather than on the queue, because a quantity is
            // `pieces ÷ batch × takt` and both belong to *this* study while the
            // queue is shared with every study that reaches the target
            // (§7.3). At this step's own productive day, which is the arithmetic
            // the map draws — so the two report the same days of stock.
            queueStock: _stockAt(
              resources.queues[demandTargetOf(node)!],
              batchSize: batchSize,
              takt: takt,
              productiveDay:
                  resources.productivePerWorkingDay[candidates.first] ??
                  Duration.zero,
            ),
            // What the machines below are collectively called, where they are
            // a pool at all. `candidates` cannot say it, and §7.10's copy-in
            // rule needs it before the plant can be re-grouped underneath a
            // finished run.
            poolId: node.poolId,
            poolName: resources.poolNames[node.poolId],
            // Carried unresolved: `days` is a productive day of whichever
            // server ends up running the order, and a pool's members do not
            // share one (§7.6).
            setupValue: node.setupValue,
            setupUnit: node.setupUnit,
            teardownValue: node.teardownValue,
            teardownUnit: node.teardownUnit,
            // Stored as a percentage because that is how it is typed; the
            // engine wants a fraction, and converting here means the engine
            // never has to remember which of the two it is holding. Null is
            // 0 %, which is the free-repeat rule every study had before v17.
            samePartFraction: (node.samePartPercent ?? 0) / 100,
          ),
        );

      case FlowNodeKind.inventory:
        // **Read no more.** An inventory node was a queue belonging to one
        // study's spine; the queue now belongs to the target the next step
        // names (§5.5). The rows are kept rather than deleted — they are the
        // recovery path for anything v19's fold discarded — and nothing here
        // looks at them.
        break;
    }
  }

  // **Rebalance each run of adjacent like machines against the takt** (§7.4),
  // once per part and batch, and hand each step its share.
  //
  // After the loop because a group is a property of the *sequence* — which
  // steps sit next to which — and the loop above sees one node at a time. Per
  // part because the work content being split is a part's, and two parts of one
  // flow legitimately balance differently. Per batch because one takt covers the
  // whole order (§6.2.1), so ten pieces are not split like one.
  //
  // **One split per distinct takt the line ever states** (§7.9), because an
  // order takes the takt it opened under and a run spans as many as its
  // releases reach. The map differs only in balancing against the *viewed*
  // period's takt — both call the same function, so they can differ by their
  // takt and never by their arithmetic.
  //
  // Every period, not only the ones this run reaches: the run's span is not
  // known here, the set collapses by figure anyway, and a schedule of six
  // periods stating two takts costs two splits.
  final balanced = _balanceSteps(
    simNodes,
    nodes: nodes,
    lots: {
      for (final order in orders)
        (partId: order.partId, batchSize: order.batchSize),
    },
    processTimes: processTimes,
    takts: {
      (value: takt.value, unit: takt.unit),
      for (final period in taktSchedule.periods)
        (value: period.value, unit: period.unit),
    },
    resources: resources,
  );
  if (balanced.isNotEmpty) {
    for (var i = 0; i < simNodes.length; i++) {
      final shares = balanced[simNodes[i].id];
      if (shares != null) simNodes[i] = simNodes[i].withBalance(shares);
    }
  }

  // Which workcenter's clock the takt's days are measured in, and therefore how
  // often a slot comes round (§7.2). It must be one workcenter's clock, and it
  // must not depend on a period, because a run spans years while §8.2's
  // occupation is monthly.
  //
  // **The study may name it**; the busiest step by work content is only the
  // default. The pacemaker gained a second job when lanes got capacity — §7.2
  // gates a release on whether its queue has room — and a workcenter chosen
  // silently by summing batch sizes would be a gate that moves to another
  // machine because someone edited the demand, and tells nobody (§18.8).
  //
  // Computed after the loop above, so a flow with an unbound step is reported
  // as unbound rather than as having nothing to pace it — the second is true
  // but it is not the thing to go and fix.
  final paceNode =
      chosenPaceSetter(nodes, study.paceSetterTargetId) ??
      _paceSetter(
        nodes: nodes,
        orders: orders,
        processTimes: processTimes,
        resources: resources,
      );
  final paceSetter = paceNode == null
      ? null
      : _firstCandidate(paceNode, resources);
  if (paceSetter == null) {
    report(SimAssemblyProblem.noPaceSetter);
    return null;
  }

  Duration slotGap(TaktPeriodSpec takt) =>
      _slotGap(takt, resources.openPerWorkingDay[paceSetter]);

  return SimStudy(
    id: study.id,
    name: study.name,
    // Copied in at assembly, so the run reports where the study sat *when it
    // ran* rather than where it sits when someone opens the result (§7.10).
    productionCellId: study.productionCellId,
    productionCellName: resources.cellNames[study.productionCellId],
    productionLineId: study.productionLineId,
    productionLineName: resources.lineNames[study.productionLineId],
    nodes: simNodes,
    parts: {
      for (final part in parts)
        part.id: SimPart(
          id: part.id,
          partNumber: part.partNumber,
          description: part.description,
          processTimes: processTimes[part.id] ?? const {},
        ),
    },
    orders: [
      for (final order in orders)
        SimOrder(
          id: order.id,
          sequence: order.sequence,
          partId: order.partId,
          batchSize: order.batchSize,
          batchNumber: order.batchNumber,
          customerProject: order.customerProject,
          needDate: order.needDate,
          materialDate: order.materialDate,
        ),
    ],
    // **The pace setter's open day, not its productive one** (§7.2).
    //
    // The engine spends this interval with `WorkingCalendar.advance`, which
    // consumes open time, so a cadence resolved against the productive day is
    // spent short by exactly the availability — a 4-day takt at 83.2 % came
    // round every 3.33 working days. §7.2 has always said a 3-day takt is
    // three *working* days apart; this is the figure that makes it so.
    //
    // Work content is the other question and still reads the productive day:
    // §6.1's equivalent, §9.8's balance cap, a setup given in days. What a
    // workcenter can do in a takt is derated by availability; when the next slot
    // opens is not.
    releaseInterval: slotGap(takt),
    // **The whole cadence, not just the one in force at the start** (§7.9).
    // Resolved here for the same reason the single interval was: the engine is
    // handed durations rather than a schedule to interpret.
    //
    // Against *one* working day — the pace setter's at the study's first slot —
    // rather than re-reading its staffing period by period. That axis is unchanged by this
    // round: the day has always been resolved once, and a workcenter whose
    // staffing changes mid-run already reports one figure here.
    taktPeriods: [
      for (final period in taktSchedule.periods)
        SimTaktPeriod(
          // Days to instants: the period runs to the midnight that closes its
          // last day (§7.2).
          start: dateOnly(period.startDate),
          end: DateTime(
            period.endDate.year,
            period.endDate.month,
            period.endDate.day + 1,
          ),
          value: period.value,
          unit: period.unit,
          interval: slotGap(period),
        ),
    ],
    releaseCalendarId: paceSetter,
    // The takt as it was typed, beside the interval it resolves to (§7.7.2) —
    // **the one this study first releases at**, since §7.9 made the takt the
    // order's rather than the run's.
    taktValue: takt.value,
    taktUnit: takt.unit,
    // And when it stops being that figure — the boundary the run crosses now
    // rather than one it ignores (§7.7.3, §7.9).
    // Asked from the first slot, which a start outside every period waits for.
    nextTaktChange:
        taktSchedule.changeAfter(taktSchedule.firstSlotFrom(asOf))?.at,
    paceSetterNodeId: paceNode!.id,
    // Calendar days, which is what the column stores and what every surface
    // showing it says (§7.8, §17.4).
    startBuffer: Duration(days: study.startBufferDays),
    wipCap: study.wipCap,
  );
}

/// The gap between release slots at [takt], for a pace setter open [openPerDay]
/// on its working day (§7.2).
///
/// **Never zero, because the engine's clock is moved on by nothing else** while
/// an order waits for its material: slots booked at one instant would keep the
/// run there for ever, short of the guard that stops it (§7.8). A pace setter
/// nobody staffs puts its slots on the wall clock, so its day is a calendar one;
/// and a takt under a second is one, the smallest the engine counts.
Duration _slotGap(TaktPeriodSpec takt, Duration? openPerDay) {
  final day = openPerDay == null || openPerDay == Duration.zero
      ? const Duration(days: 1)
      : openPerDay;
  final gap = takt.equivalentAt(day);
  return gap > Duration.zero ? gap : const Duration(seconds: 1);
}

/// The share of an order each step of each balance group takes, as
/// `step id → {takt → {part and batch → duration}}` (§7.4).
///
/// Empty where no two adjacent steps share a workcenter type, which is every
/// flow that existed before this rule — so a run with no groups is byte for byte
/// the run it was.
///
/// **A pool step is in no group.** Its members are interchangeable and the pool
/// is one target with one queue (§3.1), so "the first workcenter and the last of
/// the same type in the sequence" names nothing inside it. Typed as null here,
/// which is what keeps it out.
Map<String, Map<SimTakt, Map<OrderLot, Duration>>> _balanceSteps(
  List<SimStep> steps, {
  required List<FlowNode> nodes,
  required Set<OrderLot> lots,
  required Map<String, Map<String, Duration>> processTimes,
  required Set<SimTakt> takts,
  required SimResourceContext resources,
}) {
  // The run has to honour what a step says of itself — its pin (§7.7.4), its own
  // takt (§6.1.1) — or the map and the Gantt would place work differently.
  final nodesById = {for (final node in nodes) node.id: node};
  final types = [
    for (final step in steps)
      step.poolId != null
          ? null
          : resources.workcenterTypeNames[step.candidates.firstOrNull],
  ];
  if (types.every((t) => t == null)) return const {};

  final shares = <String, Map<SimTakt, Map<OrderLot, Duration>>>{};
  for (final takt in takts) {
    // The flow equivalent at each step (§6.1), before any rework. What of it a
    // part's work may fill is the balance's own division, so that the map and
    // this cannot make it differently.
    final capacities = [
      for (final step in steps)
        switch (resources.productivePerWorkingDay[step.candidates.firstOrNull]) {
          null => null,
          final day => oneTaktAt(
            nodesById[step.id]!,
            takt: takt,
            productivePerDay: day,
          ),
        },
    ];

    for (final lot in lots) {
      final measured = processTimes[lot.partId] ?? const <String, Duration>{};
      final derived = balancedOrderWork([
        for (final (i, step) in steps.indexed)
          (
            typeName: types[i],
            measured: measured[step.demandKey],
            takt: capacities[i],
            rework: resources.rework[step.candidates.firstOrNull] ?? 0,
            pinned: nodesById[step.id]!.balanceDisabled ?? false,
          ),
      ], batchSize: lot.batchSize);
      derived.forEach((i, duration) {
        ((shares[steps[i].id] ??= {})[takt] ??= {})[lot] = duration;
      });
    }
  }
  return shares;
}

/// The workcenters a step may run on, in a stable order.
List<String> _candidatesFor(FlowNode node, SimResourceContext resources) {
  if (node.poolId != null) {
    return [...?resources.poolMembers[node.poolId]]..sort();
  }
  final workcenterId = node.workcenterId;
  return workcenterId == null ? const [] : [workcenterId];
}

/// The step the study named as its pacemaker, or null when it named none — or
/// named one that is no longer in the flow.
///
/// Falling back to the derivation rather than refusing to run: a study whose
/// pacemaker was deleted from the map still has a defensible cadence, and
/// stopping the run over it would make a node deletion look like a broken
/// study. The fallback is never silent: readiness warns of it, and Study
/// Settings marks the choice (#55).
FlowNode? chosenPaceSetter(List<FlowNode> nodes, String? targetId) {
  if (targetId == null) return null;
  for (final node in nodes) {
    if (node.kind != FlowNodeKind.step) continue;
    if ((node.poolId ?? node.workcenterId) == targetId) return node;
  }
  return null;
}

/// The step whose work content across the whole demand is largest.
///
/// Returns the **node** rather than the workcenter it targets, because the
/// pacemaker is now a place in the flow as well as a clock: §7.2 gates a
/// release on the room in the lane in front of it, and a workcenter id cannot
/// say which of two appearances of one machine is meant.
FlowNode? _paceSetter({
  required List<FlowNode> nodes,
  required List<DemandOrder> orders,
  required Map<String, Map<String, Duration>> processTimes,
  required SimResourceContext resources,
}) {
  final work = <FlowNode, int>{};
  FlowNode? fallback;

  for (final node in nodes) {
    if (node.kind != FlowNodeKind.step) continue;
    if (_firstCandidate(node, resources) == null) continue;
    fallback ??= node;

    // **By the node, since §9.** Read by target this found no time at all and
    // every study fell back to its first step.
    var total = 0;
    for (final order in orders) {
      final stored = processTimes[order.partId]?[node.id];
      if (stored != null) total += stored.inSeconds * order.batchSize;
    }
    work[node] = (work[node] ?? 0) + total;
  }

  if (work.isEmpty) return fallback;
  // Ties break by position, so two identically loaded steps do not make two
  // runs of the same study disagree (§4.4). Position rather than workcenter id
  // because the node is what is being chosen — and a step's position is the one
  // thing about it that is unique within a study by construction (§5.1).
  final best = work.entries.reduce(
    (a, b) =>
        b.value > a.value ||
            (b.value == a.value && b.key.position < a.key.position)
        ? b
        : a,
  );
  return best.value == 0 ? fallback : best.key;
}

String? _firstCandidate(FlowNode node, SimResourceContext resources) =>
    _candidatesFor(node, resources).firstOrNull;

/// Which pool each workcenter was dispatched through in this run (DESIGN.md §3.1,
/// §7.10), for [SimulationRunWorkcenters] to copy in.
///
/// **A workcenter can be reached through more than one pool.**
/// `WorkcenterPoolMembers` is keyed `{poolId, workcenterId}`, so with two
/// studies in one run line A can step on CLD-05 through `CLD` while line B
/// reaches it through `All Lathes`. There is no single right answer for that
/// workcenter, and picking one arbitrarily would group three machines under a
/// heading that describes only some of their work.
///
/// So: **exactly one pool is a grouping; none or several is a label.**
/// [SimWorkcenterPool.id] is what the views group by and is null in both the other
/// cases; [SimWorkcenterPool.name] carries the pools it served so a reader can still
/// see why it is loose. A workcenter named directly by every step that used it is
/// absent from the map entirely.
///
/// Pure, and over the model the run was built from rather than over the plant —
/// the plant can be re-grouped tomorrow and this run must keep saying what it
/// observed.
Map<String, SimWorkcenterPool> simWorkcenterPools(List<SimStudy> studies) {
  // Ordered, so a workcenter reached through two pools names them the same way
  // twice running and two runs of one project cannot disagree about a label.
  final byWorkcenter = <String, Map<String, String>>{};

  for (final study in studies) {
    for (final node in study.nodes) {
      final id = node.poolId;
      if (id == null) continue;
      for (final workcenterId in node.candidates) {
        byWorkcenter.putIfAbsent(workcenterId, () => <String, String>{})[id] =
            node.poolName ?? id;
      }
    }
  }

  return {
    for (final entry in byWorkcenter.entries)
      if (entry.value.length == 1)
        entry.key: SimWorkcenterPool(
          id: entry.value.keys.first,
          name: entry.value.values.first,
        )
      else
        entry.key: SimWorkcenterPool(
          id: null,
          // Sorted rather than in encounter order: the studies arrive in
          // whatever order the project lists them, and a label that depends on
          // that would change under a rename.
          name: (entry.value.values.toList()..sort()).join(' · '),
        ),
  };
}


/// How long the stock in [queue] represents (§5.5).
///
/// A fixed wait is what was typed. A quantity is `pieces ÷ batch × takt` — days of
/// stock at the rate the orders drain it — resolved at the workcenter the queue feeds, which
/// is how the map reads it. Zero where nothing is standing there, and zero when
/// no schedule gives the workcenter a productive day to measure a takt against.
Duration _stockAt(
  SimQueue? queue, {
  required double batchSize,
  required TaktPeriodSpec takt,
  required Duration productiveDay,
}) {
  if (queue == null) return Duration.zero;
  if (queue.stockMode == InventoryMode.duration) {
    return Duration(seconds: queue.stockSeconds ?? 0);
  }
  final pieces = queue.stockQuantity ?? 0;
  if (pieces <= 0 || productiveDay == Duration.zero) return Duration.zero;
  return stockDuration(
    pieces: pieces,
    batchSize: batchSize,
    takt: takt.equivalentAt(productiveDay),
  );
}
