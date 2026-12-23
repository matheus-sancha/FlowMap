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
/// **Only the steps the part visits are walked** (§8.1, §9.7). A blank or a zero
/// is a step the engine passes over without a queue, a changeover or a server,
/// so the standard charges none of them either — a changeover counted here and
/// never run read as an efficiency above 100 % that nobody had earned.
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

import '../../calendar/application/effective_time.dart';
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
/// agree on it. The skip is the engine's own test (`_nextStep`, §8.1), under the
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
  var cursor = needDate;

  try {
    for (final visit in _visits(nodes, part, takt).reversed) {
      final workcenter = workcenters[visit.step.candidates.firstOrNull];
      if (workcenter == null) {
        problems?.add(TheoreticalLeadTimeProblem.unknownWorkcenter);
        return null;
      }

      cursor = _startToEndAt(cursor, visit, workcenter, batchSize);

      // And back through the queue it came out of, on the wall clock.
      if (visit.chargesStock) cursor = cursor.subtract(visit.step.queueStock);
    }
  } on StateError {
    problems?.add(TheoreticalLeadTimeProblem.neverOpen);
    return null;
  }

  return cursor;
}

/// When [visit] has to begin for [workcenter] to be done with it at [end].
///
/// **The rates belong to the start, and the start is what is being asked.** So
/// they are read at the head of the last open window before [end], and read
/// again wherever that puts the start, until the two agree — a step that began
/// under another shift's crew is costed at that crew, as the forward walk and
/// the engine both cost it.
///
/// They need not agree. Where the rate drops, a start just before the drop ends
/// early and one just after it ends late, with nothing between. The earliest
/// start tried is the answer then: it is the one costed at the longest hold, so
/// whatever rate it really runs at, it is not late.
DateTime _startToEndAt(
  DateTime end,
  _Visit visit,
  SimWorkcenter workcenter,
  int batchSize,
) {
  final calendar = workcenter.calendar;
  final lastOpen = calendar.retreat(end, const Duration(seconds: 1));

  var held = _costAt(
    calendar.openWindowFrom(lastOpen)!.start,
    visit,
    workcenter,
    batchSize,
  ).held;
  var earliest = end;
  // Ends because a hold tried twice is a cycle, and a schedule has only so many
  // rates to offer.
  final tried = <Duration>{};
  while (tried.add(held)) {
    final start = calendar.retreat(end, held);
    final actual = _costAt(start, visit, workcenter, batchSize).held;
    if (actual == held) return start;
    if (start.isBefore(earliest)) earliest = start;
    held = actual;
  }
  return earliest;
}
