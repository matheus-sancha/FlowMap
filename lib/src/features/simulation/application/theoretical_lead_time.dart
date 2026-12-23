/// What an order would take with the plant to itself (DESIGN.md §7.9).
///
/// ```
/// theoretical_LT = Σ_steps (part_pt × batch ÷ availability × (1 + rework))
/// ```
///
/// **One walk, two answers**, because two questions are asked of it and they
/// want different contents:
///
/// * [TheoreticalLeadTime.elapsed] is **when an order has to start** — so it
///   counts the changeover each step charges and the stock already standing in
///   each queue, because both are real time an order spends between release and
///   delivery. This is what the map's headline lead time and the production
///   plan both report, and it is what the cold start is walked backwards from.
/// * [TheoreticalLeadTime.workingTime] is **the floor** — step work only. It is
///   the denominator of Lead Time Efficiency, and the gap between it and what a
///   run observes *is* the queueing.
///
/// **The two must not be confused, and the reason is on the record.** A run
/// charges nothing for stock (§5.5), so a span that counts it is not a floor
/// under that run: counting it in the floor once gave célula 11B 35.1
/// theoretical days against 25.8 actual — an efficiency above 1.0 that §8 says
/// cannot happen. Keeping both out of one traversal is what stops them drifting
/// while keeping each honest about its own question.
///
/// **Only the steps the part visits are walked** (§7.9). A blank or a zero is a
/// step the engine passes over without a queue, a changeover or a server, so the
/// standard charges none of them either — a changeover counted here and never
/// run read as an efficiency above 100 % that nobody had earned.
///
/// **Stock is counted once per target**, at the first *visited* step to reach
/// it. Two steps of one flow on one workcenter share a floor space, and the map
/// dedupes it the same way — charging it twice is the doubling §7.3 exists to
/// undo.
///
/// **Rates are read where the step's work begins** — availability, rework, crew
/// and the productive day behind a changeover in `days` — which is the open
/// instant the engine reads them at (§7.5). Never at a closed one, where there
/// is no crew to read.
///
/// Walked through the working calendar rather than summed, so it lands on real
/// dates: forty open hours off a Monday morning is the previous Tuesday, not
/// the previous Saturday. Stock is spent on the **wall clock**: it is standing
/// there over the weekend too.
library;

import 'dart:math' show max, min;

import '../../calendar/application/effective_time.dart';
import '../../calendar/application/working_calendar.dart';
import 'sim_model.dart';

/// Why an order cannot be costed without queueing.
enum TheoreticalLeadTimeProblem {
  /// A step whose target is not in the run's resource model.
  unknownWorkcenter,

  /// A calendar that can never open: every shift unstaffed.
  neverOpen,
}

/// The walk's answer.
class TheoreticalLeadTime {
  const TheoreticalLeadTime({
    required this.start,
    required this.end,
    required this.workingTime,
  });

  final DateTime start;
  final DateTime end;

  /// Open time actually spent at the workcenters, buffers excluded — the
  /// value-adding part, for PCE.
  final Duration workingTime;

  /// Wall-clock span, weekends and shutdowns included.
  Duration get elapsed => end.difference(start);
}

/// A step [_visits] found the part really goes through.
typedef _Visit = ({SimStep step, Duration perPiece, bool chargesStock});

/// The steps this part visits, in flow order, each with whether it is the one
/// its queue's stock is charged at.
///
/// **One list for both walks**, because they invert each other only while they
/// agree on it. The skip is the engine's own test (`_nextStep`, §7.9), under the
/// same takt: a balance may empty a step at one takt and fill it at another.
///
/// The stock belongs to the first visited step to reach each target, in *flow*
/// order. Going backwards, the first step to *meet* a target is the last one in
/// flow order, so charging it where it is met puts the stock at the wrong end of
/// the flow. That is not a rounding difference. Stock is spent on the wall clock
/// and work on the calendar (§7.9), so moving a two-day jump from the front of a
/// flow to the back changes which weekends the work after it crosses: for
/// `A → B → A` with two days at A, the walks landed 5 Jun → 10 Jun forwards and
/// 10 Jun → 4 Jun backwards. The first order's start date and its stated lead
/// time then do not add up to its need date.
List<_Visit> _visits(List<SimStep> nodes, SimPart part, SimTakt? takt) {
  // One floor space per target, however many steps of this flow feed it.
  final counted = <String>{};
  return [
    for (final step in nodes)
      if (step.processTimeFor(part.id, part, takt: takt) case final perPiece?
          when perPiece > Duration.zero)
        (
          step: step,
          perPiece: perPiece,
          chargesStock: counted.add(step.queue.targetId),
        ),
  ];
}

/// What [visit] costs begun at [at], an instant [workcenter] is open: the work
/// alone, and how long the workcenter is held for it with the changeover on.
({Duration work, Duration held}) _costAt(
  DateTime at,
  _Visit visit,
  SimWorkcenter workcenter,
  int batchSize,
) {
  // Read on the day the step starts, not once for the whole run: a walk may
  // cross a schedule boundary where availability changes.
  final availability = workcenter.schedule.availabilityOn(at);

  // A changeover typed in `days` means this workcenter's productive day (§7.6),
  // so it has to be resolved before either half is charged. **Charged in full**:
  // an order walking a plant it has to itself starts cold, so nothing repeats.
  final productiveDay =
      workcenter.calendar.openTimePerWorkingDay(at) * availability;

  final work = effectiveProcessTime(
    processTimePerPiece: visit.perPiece,
    batchSize: batchSize,
    availability: availability,
    rework: workcenter.schedule.reworkOn(at),
    // The crew divides the work at a labour-paced workcenter (§7.5), and the
    // theoretical walk has to charge what the run will or the two disagree about
    // the same order — which is what §8.2's efficiency ratio is the ratio *of*.
    operators: workcenter.labourPaced ? workcenter.calendar.operatorsAt(at) : 1,
  );

  return (
    work: work,
    held:
        work +
        visit.step.setupAt(productiveDay, repeated: false) +
        visit.step.teardownAt(productiveDay, repeated: false),
  );
}

/// Walks one order forward from [from] with no queueing.
///
/// Returns null when it cannot be walked; [problems] then says why. A null is
/// honest where a plausible number would be quietly wrong.
TheoreticalLeadTime? theoreticalLeadTime({
  required List<SimStep> nodes,
  required Map<String, SimWorkcenter> workcenters,
  required SimPart part,
  required int batchSize,
  required DateTime from,
  SimTakt? takt,
  List<TheoreticalLeadTimeProblem>? problems,
}) {
  var cursor = from;
  var working = Duration.zero;

  try {
    for (final visit in _visits(nodes, part, takt)) {
      // A pool step is costed on the member that would run it if the pool were
      // empty — its first, which is the same workcenter the map draws its
      // capacity from. Members are interchangeable (§3.1), so which one is not a
      // question this measure has to answer.
      final workcenter = workcenters[visit.step.candidates.firstOrNull];
      if (workcenter == null) {
        problems?.add(TheoreticalLeadTimeProblem.unknownWorkcenter);
        return null;
      }

      // The queue first: an order joins the line in front of the workcenter
      // before the workcenter touches it. On the wall clock, because stock
      // stands there whether or not the plant is open.
      if (visit.chargesStock) cursor = cursor.add(visit.step.queueStock);

      final start = workcenter.calendar.nextOpen(cursor);
      final cost = _costAt(start, visit, workcenter, batchSize);
      cursor = workcenter.calendar.advance(start, cost.held);

      // **The floor counts the work and nothing else.** Not the changeover,
      // which depends on what ran before and is not a property of the part; not
      // the stock, which a run never charges.
      working += cost.work;
    }
  } on StateError {
    problems?.add(TheoreticalLeadTimeProblem.neverOpen);
    return null;
  }

  return TheoreticalLeadTime(start: from, end: cursor, workingTime: working);
}

/// When a run has to begin for its first order to be delivered on time
/// (DESIGN.md §7.8).
///
/// The plant is empty at the start, so the first order is limited only by its
/// own theoretical lead time. Walked **backwards** through the calendars rather
/// than subtracted, because a working day is not a fixed fraction of a calendar
/// one.
///
/// **It is the start whose forward walk ends closest to [needDate] without
/// passing it**, and the latest of those if several tie. So it ends exactly there
/// wherever any start does. Where a rate drops, or a workcenter is shut, none
/// may, and then it is early by as little as it can be (§7.9).
///
/// Returns null on the same grounds [theoreticalLeadTime] does.
DateTime? coldStartDate({
  required List<SimStep> nodes,
  required Map<String, SimWorkcenter> workcenters,
  required SimPart part,
  required int batchSize,
  required DateTime needDate,
  SimTakt? takt,
  List<TheoreticalLeadTimeProblem>? problems,
}) {
  final route = [
    for (final visit in _visits(nodes, part, takt).reversed)
      (visit, workcenters[visit.step.candidates.firstOrNull]),
  ];

  // Every start that ends up to a day early, or failing any, two days, four, …
  for (var early = const Duration(days: 1); early <= _horizon; early *= 2) {
    var arrivals = [
      OpenInterval(needDate.subtract(early), needDate.add(_instant)),
    ];
    for (final (visit, workcenter) in route) {
      if (workcenter == null) {
        problems?.add(TheoreticalLeadTimeProblem.unknownWorkcenter);
        return null;
      }
      arrivals = _arrivalsFor(arrivals, visit, workcenter, batchSize);
    }

    DateTime? best;
    DateTime? closest;
    for (final span in arrivals) {
      // Later in a span is never earlier at the end of the flow, so the last
      // instant of each is the only one worth walking.
      final from = span.end.subtract(_instant);
      final end = theoreticalLeadTime(
        nodes: nodes,
        workcenters: workcenters,
        part: part,
        batchSize: batchSize,
        from: from,
        takt: takt,
      )!.end;
      if (closest == null || end.isAfter(closest)) {
        best = from;
        closest = end;
      }
    }
    if (best != null) return best;
  }

  problems?.add(TheoreticalLeadTimeProblem.neverOpen);
  return null;
}

/// How far back a start is looked for: as far as the calendar itself looks.
const _horizon = Duration(days: 3660);

/// The step from one [DateTime] to the next, so a half-open span can hold a
/// single one.
const _instant = Duration(microseconds: 1);

/// The arrivals in front of [visit] that leave [workcenter] done with it inside
/// one of [ends]. Both latest first.
///
/// **The rates belong to the start, and the start is what is being asked**, so
/// this asks it of each stretch in which no rate can change. There the hold is
/// one figure, and the starts that end inside a span are a span themselves.
List<OpenInterval> _arrivalsFor(
  List<OpenInterval> ends,
  _Visit visit,
  SimWorkcenter workcenter,
  int batchSize,
) {
  if (ends.isEmpty) return ends;
  final calendar = workcenter.calendar;
  final longest = _longestHold(visit, workcenter, batchSize);
  final stock = visit.chargesStock ? visit.step.queueStock : Duration.zero;

  // Measured as open time back from the last of [ends], where the calendar is
  // out of the way and a hold is a subtraction. A span is bounded by the last
  // instant before it and the last instant in it.
  final last = ends.first.end;
  Duration back(DateTime end) =>
      calendar.openTimeBetween(end.subtract(_instant), last);
  final targets = [
    for (final end in ends) (after: back(end.start), upTo: back(end.end)),
  ];

  final arrivals = <OpenInterval>[];
  var here = Duration.zero;
  for (final stretch in calendar.stretchesBefore(last)) {
    // Further back than the slowest rate reaches: done before every span.
    if (here - targets.last.after > longest) break;
    here += stretch.duration;
    // The schedule grid takes a 0 %, and no work can be begun under one.
    if (workcenter.schedule.availabilityOn(stretch.start) <= 0) continue;

    final held = _costAt(stretch.start, visit, workcenter, batchSize).held;
    // The first instant too late to be done by [target].
    DateTime tooLate(Duration target) =>
        stretch.start.add(here - target - held + _instant);

    for (final target in targets) {
      var from = _later(tooLate(target.after), stretch.start);
      final to = _earlier(tooLate(target.upTo), stretch.end);
      if (!to.isAfter(from)) continue;

      // An order that arrives while the workcenter is shut begins when it opens.
      if (from == stretch.start) {
        from =
            calendar.stretchesBefore(from).firstOrNull?.end ??
            from.subtract(_horizon);
      }
      arrivals.add(OpenInterval(from.subtract(stock), to.subtract(stock)));
    }
  }
  return arrivals;
}

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

/// The longest [visit] could hold [workcenter], under the worst figures its
/// schedule has: a bound on how far back a start can be, not a cost.
Duration _longestHold(_Visit visit, SimWorkcenter workcenter, int batchSize) {
  // What a date no period covers is read at.
  var availability = 1.0;
  var rework = 0.0;
  for (final period in workcenter.schedule.periods) {
    // No work begins under a 0 %, so it sets no bound.
    if (period.availability <= 0) continue;
    availability = min(availability, period.availability);
    rework = max(rework, period.rework);
  }
  const wholeDay = Duration(days: 1);
  return effectiveProcessTime(
        processTimePerPiece: visit.perPiece,
        batchSize: batchSize,
        availability: availability,
        rework: rework,
      ) +
      visit.step.setupAt(wholeDay, repeated: false) +
      visit.step.teardownAt(wholeDay, repeated: false);
}
