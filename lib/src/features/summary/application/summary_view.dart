/// Occupation, operators and demand takt — what the plant is being asked to do
/// in a period against what it can (DESIGN.md §8).
///
/// Static: every figure here is available before any simulation is run, which
/// is the point. A constraint the Summary can already see is one the user can
/// fix before spending a run on it (§8.1).
///
/// Pure, like the rest of `application/`: it takes the assembled map, the
/// demand table and the sequence, and returns numbers.
library;

import '../../../data/database/database.dart';
import '../../calendar/application/shift_pattern_spec.dart' show dateOnly;
import '../../demand/application/demand_table.dart';
import '../../demand/application/mm3.dart' show mm3StepsOf, partEquivalence;
import '../../flow/application/flow_step_view.dart';
import '../../flow/application/flow_view.dart';
import '../../flow/application/takt_balance.dart' show OrderLot, withRework;
import '../../schedules/application/takt_schedule.dart';

/// One workcenter or pool's load in the viewed period (DESIGN.md §8.1, §8.3).
///
/// Keyed by **target, not by step.** Two steps of a flow may visit the same
/// workcenter, and the workcenter has one calendar and one set of hours: its load is
/// the sum of both visits, and both process boxes report that same figure.
class TargetOccupation {
  const TargetOccupation({
    required this.targetId,
    required this.title,
    required this.visits,
    required this.work,
    required this.changeovers,
    required this.changeoverTime,
    required this.availableProductive,
    required this.operatorsAllocated,
    required this.partsWithoutTimes,
    this.labourPaced = false,
  });

  final String targetId;
  final String title;

  /// How many steps of the flow route through this workcenter.
  final int visits;

  /// `Σ part_pt × batch × (1 + rework)` over the orders due in the period, once
  /// per visit — each order's balanced share where the step is in a run of like
  /// machines (§6.2.1). Availability is **not** applied here — it is in
  /// [availableProductive], and applying it twice is §4.4's oldest trap.
  final Duration work;

  /// Visits by an order whose part differed from the one before it at this
  /// workcenter (§7.6). Sequence-dependent, and the sequence is known, so it is
  /// charged rather than ignored.
  final int changeovers;

  /// What those cost, in the unit of [availableProductive]: **usable hours**, as
  /// typed, once per person where [labourPaced].
  ///
  /// Not how long they hold the workcenter, which is longer by its availability
  /// (§4.4). A run stores that, against hours that are longer in the same
  /// proportion, so the two occupations agree.
  final Duration changeoverTime;

  /// `open time across the span × availability` — the hours the workcenter can
  /// actually run. A walk of real dates, so a shutdown in the period reduces it.
  ///
  /// In **operator-hours** where [labourPaced], as the Occupation grid's
  /// capacity is (§7.5).
  final Duration availableProductive;

  /// Whether the operators set the pace here, which is what makes this row's
  /// hours operator-hours (§7.5).
  final bool labourPaced;

  /// The crew the schedule buys per day: `1/1/1` is three.
  final int operatorsAllocated;

  /// Parts due in the period with no process time at one of this workcenter's
  /// steps — which since §9.7 means **they do not go there**, not that
  /// something is missing.
  ///
  /// **Kept as information rather than as a fault.** It said the required hours
  /// below were an understatement until somebody filled the cell in; a blank is
  /// a deliberate skip now, so what this counts is how much of the period's
  /// demand routes past this workcenter. It is still the figure that would show a
  /// forgotten cell, and after §9.7 that is the only thing that would.
  final int partsWithoutTimes;

  Duration get required => work + changeoverTime;

  /// `required ÷ available productive` — the headline of §8.1. Above 1.0 is a
  /// hard constraint: the workcenter cannot do it however the sequence is
  /// arranged.
  ///
  /// Null when the workcenter is closed for the whole period; a division by zero
  /// dressed up as "infinitely busy" would rank a shut workcenter as the
  /// bottleneck.
  double? get occupation => availableProductive.inSeconds == 0
      ? null
      : required.inSeconds / availableProductive.inSeconds;

  /// The headcount this load implies, against [operatorsAllocated] (§7.5).
  ///
  /// **This is occupation restated in people**, and deliberately so. At a
  /// machine-paced workcenter a second operator does not double the output, so
  /// the only honest thing "operators needed" can mean is the crew the current
  /// staffing pattern would have to become to carry this load. At an
  /// operator-paced one it is the crew that would carry it. Putting it in
  /// headcount is what makes it actionable.
  double? get operatorsNeeded {
    final ratio = occupation;
    return ratio == null ? null : operatorsAllocated * ratio;
  }

  bool get isOverloaded => (occupation ?? 0) > 1;
}

/// The takt demand implies, against the one the line is configured for
/// (DESIGN.md §8.2).
class DemandTaktView {
  const DemandTaktView({
    required this.paceSetterTitle,
    required this.paceSetterWorkingDay,
    required this.paceSetterLabourPaced,
    required this.paceSetterIsOneOfSeveral,
    required this.available,
    required this.orders,
    required this.equivalents,
    required this.configured,
  });

  /// The workcenter the figures are measured at, and the working day they are
  /// rendered in.
  final String paceSetterTitle;
  final Duration paceSetterWorkingDay;

  /// Whether its own row is in operator-hours (§7.5), which [available] never
  /// is, so the two figures differ and the page has to say why.
  final bool paceSetterLabourPaced;

  /// Whether its row adds up several machines, a pool's or a workcenter's own
  /// units, where [available] is one of them. The page says that too.
  final bool paceSetterIsOneOfSeveral;

  /// Productive time of **one machine** at the pace-setter across the period, on
  /// the clock (§8.2).
  final Duration available;

  /// Orders with a need date in the period.
  final int orders;

  /// `Σ eq(part, flow) × batch` over those orders, rework in it (§6.2) — the
  /// demand measured in takts rather than in units.
  final double equivalents;

  /// The line's configured takt, resolved at the pace-setter so all three
  /// figures are in the same hours.
  final Duration? configured;

  /// What a visitor expects: time available divided by units wanted.
  ///
  /// Null, as [adjusted] is, where the machine it is measured at has no hours in
  /// the period: a pool can be the busiest on its other members' alone.
  Duration? get raw => orders == 0 || available == Duration.zero
      ? null
      : Duration(seconds: available.inSeconds ~/ orders);

  /// What actually matters under a mixed part mix: an order worth two takts of
  /// work counts twice.
  Duration? get adjusted => equivalents <= 0 || available == Duration.zero
      ? null
      : Duration(seconds: (available.inSeconds / equivalents).round());
}

/// The Summary for one study at one period.
class SummaryView {
  const SummaryView({
    required this.start,
    required this.end,
    required this.targets,
    required this.ordersInPeriod,
    required this.demandTakt,
    this.taktChange,
    this.scheduleVaries = false,
  });

  final DateTime start;
  final DateTime end;

  /// The takt change inside the viewed span, carried from the map so the Summary
  /// says the same thing the Flow toolbar does (DESIGN.md §7.7.3). The two tabs
  /// share the viewed period, so they share the caveat — see
  /// [FlowView.taktChange].
  final TaktChange? taktChange;

  /// Whether the takt or the staffing moves inside the span — the icon case, for
  /// a staffing change that has no single takt to name.
  final bool scheduleVaries;

  /// Ranked by occupation, busiest first — the §8.1 bottleneck ranking.
  final List<TargetOccupation> targets;

  final int ordersInPeriod;
  final DemandTaktView? demandTakt;

  /// The workcenter the headline names. Null when nothing can be ranked.
  TargetOccupation? get bottleneck =>
      targets.where((t) => t.occupation != null).firstOrNull;

  /// Occupation by target, for the process boxes on the map.
  Map<String, double?> get occupationByTarget => {
    for (final target in targets) target.targetId: target.occupation,
  };
}

/// Builds the Summary (DESIGN.md §8).
///
/// [orders] is the **whole** sequence in order, not just the period's: a
/// changeover is charged against the order that ran before it at that workcenter,
/// and that order may be in the month before (§7.6).
SummaryView buildSummary({
  required FlowView flow,
  required DemandTable demand,
  required List<DemandOrder> orders,
}) {
  final start = flow.asOf;
  final end = flow.periodEnd;

  bool dueInPeriod(DemandOrder order) {
    final due = dateOnly(order.needDate);
    return !due.isBefore(start) && !due.isAfter(end);
  }

  final inPeriod = orders.where(dueInPeriod).toList();

  // Steps grouped by the workcenter they route through: a workcenter visited twice
  // carries both visits' work against one set of hours.
  final byTarget = <String, List<FlowStepView>>{};
  for (final step in flow.steps) {
    final targetId = demandTargetOf(step.node);
    if (targetId == null) continue;
    (byTarget[targetId] ??= []).add(step);
  }

  // **The split the map draws and the run makes** (§6.2.1), one per part and
  // batch: a lot of ten fills the first of a run of like machines no further than
  // a lot of one does. Kept because a month of orders repeats a few of them.
  final splits = <OrderLot, Map<String, Duration>>{};
  Map<String, Duration> workOf(DemandOrder order) =>
      splits[(partId: order.partId, batchSize: order.batchSize)] ??= flow
          .orderWork(
            demand.times[order.partId] ?? const {},
            batchSize: order.batchSize,
          );

  final targets = <TargetOccupation>[];
  for (final entry in byTarget.entries) {
    final targetId = entry.key;
    final steps = entry.value;
    final first = steps.first;
    final rework = first.rework ?? 0;

    // **Summed over the visits, not multiplied by them** (§9). A stored time
    // used to belong to the workcenter, so one figure times the number of steps
    // was the whole of a part's work here. Since v24 each visit carries its
    // own, and a routing that goes back to a machine for a *different*
    // operation — rough then finish — is exactly the case that made the
    // multiplication wrong.
    var work = Duration.zero;
    var missing = 0;
    final seenWithoutTime = <String>{};
    for (final order in inPeriod) {
      var orderWork = Duration.zero;
      var costedEvery = true;
      for (final step in steps) {
        final share = workOf(order)[step.id];
        if (share == null) {
          costedEvery = false;
          continue;
        }
        orderWork += withRework(share, rework);
      }
      // **A part is reported once if any of its visits is uncosted**, not only
      // when all of them are: a second pass nobody has typed a time for is
      // §11's blocking error just as much as a first, and the hours below are
      // an understatement until it is filled in.
      if (!costedEvery && seenWithoutTime.add(order.partId)) missing++;
      work += orderWork;
    }

    // A changeover per visit, charged in full when the part differs from the
    // order before it at this workcenter and at the step's own percentage when it
    // does not (§7.6). Walked over the whole sequence so the first order of the
    // period is compared with the one that really preceded it.
    //
    // **A blank and a zero both say the part does not go there** (§9.7), which is
    // the engine's own test for a step it skips. So neither pays a changeover at
    // that step, and a part with no time at any step here never came between the
    // orders either side of it. A step the balance has emptied is the same to the
    // engine, so it is asked of the share rather than of the measurement.
    //
    // **No previous order counts as a change**, which is the engine's rule since
    // v17: an empty workcenter is set up for nothing. Only the very first order of
    // a sequence takes that branch.
    var changeovers = 0;
    var changeoverTime = Duration.zero;
    String? previousPart;
    for (final order in orders) {
      final work = workOf(order);
      final visited = [
        for (final step in steps)
          if ((work[step.id] ?? Duration.zero) > Duration.zero) step,
      ];
      if (visited.isEmpty) continue;
      if (dueInPeriod(order)) {
        final repeated = previousPart == order.partId;
        for (final step in visited) {
          if (repeated) {
            changeoverTime += step.changeover * step.samePartFraction;
          } else {
            changeovers++;
            changeoverTime += step.changeover;
          }
        }
      }
      previousPart = order.partId;
    }

    targets.add(
      TargetOccupation(
        targetId: targetId,
        title: first.title,
        visits: steps.length,
        work: work,
        changeovers: changeovers,
        // **A changeover holds the whole crew** (§7.5), so at an operator-paced
        // workcenter it spends its time once per person, as the run stores it.
        changeoverTime: changeoverTime * first.crewInPeriod,
        // The whole target's hours, so a pool of four lathes is measured
        // against four lathes rather than against one of them.
        availableProductive: first.capacityInPeriod,
        operatorsAllocated: first.operatorsAllocated,
        partsWithoutTimes: missing,
        labourPaced: first.labourPaced,
      ),
    );
  }

  targets.sort((a, b) => (b.occupation ?? -1).compareTo(a.occupation ?? -1));

  return SummaryView(
    start: start,
    end: end,
    targets: targets,
    ordersInPeriod: inPeriod.length,
    taktChange: flow.taktChange,
    scheduleVaries: flow.scheduleVariesInPeriod,
    demandTakt: _demandTakt(
      flow: flow,
      demand: demand,
      orders: inPeriod,
      paceSetter: targets.where((t) => t.occupation != null).firstOrNull,
    ),
  );
}

/// The demand takt, measured at the busiest workcenter (DESIGN.md §8.2).
///
/// **The bottleneck sets the pace**, so its hours are the ones demand has to
/// fit into. "Available working time" cannot mean the line's, because a line is
/// a set of workcenters with different calendars and no single figure of its own;
/// picking the constraint is the reading that makes the comparison with the
/// configured takt mean something. Recorded as an open assumption (§18.8).
///
/// **On the clock, even where the operators set the pace** (§7.5). A takt is the
/// time between two orders and the configured one is resolved against this
/// workcenter's working day, so dividing operator-hours by orders would show a
/// crew of three a takt three times too long.
///
/// **And one machine's, however many share the load** ([_machineTime]).
DemandTaktView? _demandTakt({
  required FlowView flow,
  required DemandTable demand,
  required List<DemandOrder> orders,
  required TargetOccupation? paceSetter,
}) {
  if (paceSetter == null) return null;

  final step = flow.steps.firstWhere(
    (s) => demandTargetOf(s.node) == paceSetter.targetId,
  );

  final steps = mm3StepsOf(flow);
  var equivalents = 0.0;
  for (final order in orders) {
    final each = partEquivalence(demand.times[order.partId], steps);
    equivalents += (each ?? 0) * order.batchSize;
  }

  final machine = _machineTime(step);
  final all = step.capacityInPeriod * (1 / step.crewInPeriod);

  return DemandTaktView(
    paceSetterTitle: paceSetter.title,
    paceSetterWorkingDay: step.productivePerWorkingDay,
    paceSetterLabourPaced: paceSetter.labourPaced,
    // To the second, because dividing the crew back out rounds.
    paceSetterIsOneOfSeveral: all - machine >= const Duration(seconds: 1),
    available: machine,
    orders: orders.length,
    equivalents: equivalents,
    configured: _configuredTakt(flow.takt, step.productivePerWorkingDay),
  );
}

/// The time the demand takt divides, at the pace setter [step].
///
/// **One machine's: the one its configured takt is resolved at** (§8.2, #70).
/// The two are read against each other, and a pool of three gave three times the
/// hours against one machine's takt, so it looked three times as easy as it was.
///
/// The whole choice is this line. The time of every machine there is
/// `step.capacityInPeriod * (1 / step.crewInPeriod)`.
Duration _machineTime(FlowStepView step) => step.productiveInPeriod;

Duration? _configuredTakt(TaktPeriodSpec? takt, Duration productivePerDay) =>
    takt?.equivalentAt(productivePerDay);
