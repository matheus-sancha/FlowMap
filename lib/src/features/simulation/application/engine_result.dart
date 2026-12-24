import '../../calendar/application/local_dates.dart';
import '../../calendar/application/shift_pattern_spec.dart' show dateOnly;
import 'engine_queues.dart';
import 'run_record.dart';
import 'sim_model.dart';
import 'sim_result.dart';
import 'theoretical_lead_time.dart';

/// What the engine reports once it has stopped at [now]: its [record], and
/// what every workcenter offered and spent over the run.
///
/// [runLanes] and [servers] are as the last event left them, with whatever is
/// still standing or still held.
SimRunResult buildRunResult({
  required List<SimStudy> studies,
  required Map<String, SimWorkcenter> workcenters,
  required Map<String, SimWorkcenter> scheduledWorkcenters,
  required DateTime start,
  required DateTime now,
  required DateTime guard,
  required DateTime? scheduleHorizon,
  required Iterable<RunServer> servers,
  required Iterable<RunLane> runLanes,
  required RunRecord record,
  required SimAbortReason? abort,
}) {
  final outcomes = <SimOrderOutcome>[];
  for (final study in studies) {
    for (final order in study.orders) {
      outcomes.add(
        SimOrderOutcome(
          studyId: study.id,
          orderId: order.id,
          sequence: order.sequence,
          partId: order.partId,
          needDate: order.needDate,
          released: record.released[order.id],
          delivered: record.delivered[order.id],
          // The takt it opened under (§7.9), read off what the engine fixed
          // at release rather than looked up again — the two could not differ,
          // and only one of them is what the order was actually costed at.
          taktValue: record.takt[order.id]?.value,
          taktUnit: record.takt[order.id]?.unit,
        ),
      );
    }
  }

  // Open time each workcenter had between the cold start and the last event —
  // utilization's denominator, and what makes it different from occupation.
  //
  // **Multiplied by the unit count**, because the numerator is summed across
  // units below: a two-unit workcenter that ran both of them flat out is 100 %
  // utilised, and a denominator counting one clock would report it at 200 %.
  // Asked once per workcenter rather than once per server — the calendar walk is
  // the expensive part (§16.9) and every unit of a workcenter shares one.
  //
  // **And every workcenter shares its midnights**: fifty calendars over twenty
  // years are asked about the same seven thousand dates.
  final dates = LocalDates();

  /// What a workcenter offers between two instants, in the unit its pacing
  /// measures capacity in (§7.5, v30).
  ///
  /// **Machine-paced is workcenter-hours × units** — how long the machines were
  /// open, which is what capacity has always meant here. **Operator-paced is
  /// operator-hours**: the same open time weighted by the crew standing in
  /// it, because at a bench the people are the capacity and adding one adds
  /// room. Both are *resource* hours; the resource differs.
  ///
  /// `units` does not multiply an operator-paced workcenter: two benches with
  /// one crew between them are not two crews, and the crew is already
  /// counted. A workcenter that is genuinely both says so with its type and its
  /// Orders at once, and this is where they would disagree.
  Duration capacityOf(
    SimWorkcenter workcenter,
    DateTime from,
    DateTime to,
    int units,
  ) => workcenter.labourPaced
      ? workcenter.calendar.operatorTimeBetween(from, to, dates: dates)
      : workcenter.calendar.openTimeBetween(from, to, dates: dates) * units;

  // **One workcenter set, and it is a union** (phase 9). This used to be
  // [workcenters] — what the routings reach — so capacity existed only where
  // demand did and a scheduled workcenter nobody routed to was invisible rather
  // than idle. Occupation is demand against capacity, and a denominator
  // clipped to its own numerator cannot show a plant with room to spare.
  //
  // A union rather than a replacement, because neither set contains the
  // other: a workcenter can be routed to with no schedule of its own, and it
  // keeps the rows it has always had.
  final open = <String, Duration>{};
  final openByMonth = <String, Map<DateTime, Duration>>{};
  final capacityWorkcenters = scheduledWorkcenters.isEmpty
      ? workcenters
      : {...workcenters, ...scheduledWorkcenters};
  for (final entry in capacityWorkcenters.entries) {
    final units = entry.value.units < 1 ? 1 : entry.value.units;
    try {
      // **Workcenter-hours, even at an operator-paced workcenter.** This is
      // utilization's denominator (§8.3) and its numerator is how long the
      // machine was *held* — a question about the machine, so both halves
      // count the machine's clock. Occupation asks the other question and
      // gets the other unit, in the monthly rows below.
      open[entry.key] =
          entry.value.calendar.openTimeBetween(start, now, dates: dates) *
          units;
    } on StateError {
      open[entry.key] = Duration.zero;
    }
  }

  // The same walk cut into months (§10.2), **bounded per workcenter by its own
  // schedule** rather than by the run — so the grid goes ragged: a workcenter
  // whose schedule stops a year earlier is *blank* past it rather than zero.
  // §10.2's own distinction — nobody has said is not the same claim as said
  // zero.
  for (final entry in capacityWorkcenters.entries) {
    final units = entry.value.units < 1 ? 1 : entry.value.units;
    final periods = entry.value.schedule.periods;
    // Sorted by start date, so the last period is not necessarily the one
    // that ends last.
    final DateTime from0;
    final DateTime to0;
    if (periods.isEmpty) {
      // No schedule to be bounded by — the run is all this workcenter can be
      // asked about. Reached by callers that pass no [scheduledWorkcenters].
      from0 = start;
      to0 = now;
    } else {
      from0 = dateOnly(periods.first.startDate);
      // `endDate` is inclusive (§11.1) and `openTimeBetween` is half-open,
      // so the last day of the schedule needs the day after it as the bound.
      // **The next calendar day, not 24 hours later**: a day the clocks change
      // on is 23 or 25 hours long, and the bound would land an hour off.
      final last = periods
          .map((p) => p.endDate)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      to0 = DateTime(last.year, last.month, last.day + 1);
    }
    final months = <DateTime, Duration>{};
    for (
      var month = dates.monthStart(from0.year, from0.month);
      month.isBefore(to0);
      month = dates.monthStart(month.year, month.month + 1)
    ) {
      final next = dates.monthStart(month.year, month.month + 1);
      final from = month.isBefore(from0) ? from0 : month;
      final to = next.isAfter(to0) ? to0 : next;
      if (!to.isAfter(from)) continue;
      try {
        months[month] = capacityOf(entry.value, from, to, units);
      } on StateError {
        // A workcenter with no staffed shift in that month has no open time in
        // it, which is a real answer and is drawn as a floor rather than as a
        // gap (§10.2).
        months[month] = Duration.zero;
      }
    }
    openByMonth[entry.key] = months;
  }

  // Busy time summed back across a workcenter's units, so everything downstream
  // — the Queue table, the bottleneck ranking, the Summary — keeps reading one
  // row per workcenter and never learns that servers exist.
  final busy = <String, Duration>{};
  final blocked = <String, Duration>{};
  for (final server in servers) {
    busy[server.workcenter.id] =
        (busy[server.workcenter.id] ?? Duration.zero) + server.busy;
    // A server still holding an order when the run ends has been blocked
    // since `blockedSince` and will never be released. Closing the span here
    // rather than dropping it: the guard stopping a run is exactly the case
    // where the jam is the finding (§7.8).
    final open = server.blockedSince == null
        ? Duration.zero
        : now.difference(server.blockedSince!);
    // On the step as well, so the two keep adding up to each other: the
    // ranking by share of the flow (§8.1.1) reads the steps.
    if (server.blockedSince != null) record.recordHeld(server, open);
    blocked[server.workcenter.id] =
        (blocked[server.workcenter.id] ?? Duration.zero) +
        server.blocked +
        open;
  }

  // Every lane the run walked, so §8.6 can place a row for one that never
  // held anything — an empty lane between two busy workcenters is a fact
  // about the line, not a row to leave out.
  // **One row per target, not per study.** A queue belongs to the workcenter it
  // stands in front of, so two studies feeding one report the one queue
  // they actually share — which is what stopped the Gantt drawing it twice.
  // The first study to name a target reports it: arbitrary, stable, and what
  // matters is that the second does not report it again.
  final lanes = <String, ({SimStudy study, SimStep node})>{};
  for (final study in studies) {
    for (final node in study.nodes) {
      lanes.putIfAbsent(node.queue.targetId, () => (study: study, node: node));
    }
  }

  return SimRunResult(
    start: start,
    end: now,
    guard: guard,
    scheduleHorizon: scheduleHorizon,
    steps: record.rows,
    orders: outcomes,
    emptySlots: record.empties,
    cadenceEndedByStudy: Map.unmodifiable(record.cadenceEnded),
    theoreticalByOrder: theoreticalLeadTimes(
      outcomes: outcomes,
      studies: studies,
      workcenters: capacityWorkcenters,
    ),
    busyByWorkcenter: busy,
    openByWorkcenter: open,
    openByWorkcenterMonth: openByMonth,
    blockedByWorkcenter: blocked,
    lanes: [
      for (final entry in lanes.entries)
        SimLane(
          studyId: entry.value.study.id,
          nodeId: entry.key,
          position: entry.value.node.position,
          // **No name since v27** (#5): the caption is `<type> · <target>`
          // and both halves are already on the run, so it is derived at
          // render and reads in the reader's language rather than being
          // frozen in whoever's ran it.
          rule: entry.value.node.queue.rule,
          capacity: entry.value.node.queue.capacity,
        ),
    ],
    // Whatever is still standing in a lane, in the order it queued: what is
    // left at the end is exactly what never got pulled.
    openLaneVisits: [
      for (final waiting in [
        for (final lane in runLanes) ...lane.orders.items,
      ]..sort((a, b) => a.entered.compareTo(b.entered)))
        SimOpenLaneVisit(
          studyId: waiting.study.id,
          orderId: waiting.order.id,
          laneNodeId: waiting.lane.queue.targetId,
          stepNodeId: waiting.step.id,
          enteredAt: waiting.since,
        ),
    ],
    abort: abort,
  );
}
