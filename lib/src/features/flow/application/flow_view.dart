/// What the map draws, computed once and rendered twice — on the canvas and
/// into the PDF (DESIGN.md §12.2).
///
/// A pure function of the study, the period being viewed and the schedules, so
/// every number on a process box can be tested without a widget tree. Nothing
/// here is stored: a schedule edit changes the map because the map is derived
/// (DESIGN.md §5.4).
library;

import '../../../common/period_granularity.dart';
import '../../../data/database/database.dart';
import '../../schedules/application/takt_schedule.dart';
import 'flow_data_source.dart';
import 'flow_step_view.dart';
import 'takt_balance.dart';

/// **Re-exported, not redefined** (#17). [PeriodGranularity] moved to
/// `common/` when the Occupation grid started columning by it too; every
/// caller here reached it through this library, so they still do.
export '../../../common/period_granularity.dart' show PeriodGranularity;

/// Which end of the flow a stock observation stands at.
enum FlowEnd {
  /// Raw material waiting in front of the first box, against the supplier.
  inbound,

  /// Finished goods waiting after the last box, against the customer.
  outbound,
}

/// Stock standing at one end of the flow (§7.3, §5.5).
///
/// **Not a queue, and the difference is the whole reason it is a separate
/// type.** A queue belongs to what a step targets and every step has one; these
/// two belong to the *study* and have no step to stand in front of. Nothing
/// dispatches out of them either — §7.2 releases orders on a takt rather than
/// pulling from a rack, and inventing a pull here would be a mechanism the
/// engine does not have.
///
/// What it is for is the other half of what a current-state map states: the
/// **days of stock** at the two ends, which is exactly the figure a value-stream
/// map is drawn to expose and which no queue in the middle can answer.
class FlowEndStockView {
  const FlowEndStockView({
    required this.end,
    required this.quantity,
    required this.wait,
    this.referenceWorkingDay,
  });

  final FlowEnd end;

  /// Pieces standing there. Always set — a [FlowEndStockView] is not built at
  /// all when the study records nothing, so `0` means *someone looked and there
  /// was none*, which is a different statement from silence (§5.2).
  final int quantity;

  /// How many orders [quantity] is, × the line's takt — how long that pile
  /// represents ([stockDuration]).
  ///
  /// **The line's takt, never a workcenter's equivalent.** Stock at the ends
  /// drains at the rate units leave the line, which is the same argument
  /// [FlowQueueView] makes for a quantity queue.
  final Duration wait;

  /// The productive day [wait] is rendered against, taken from the step this
  /// pile is adjacent to — the first for [FlowEnd.inbound], the last for
  /// [FlowEnd.outbound].
  ///
  /// **Borrowed, because an endpoint is not a workcenter and has no day of its
  /// own.** It only matters when the takt is stated in `days`, where it is the
  /// unit conversion rather than a claim about the endpoint (§6.1.1). The
  /// adjacent workcenter is the honest lender: raw material drains at the rate the
  /// first box consumes it, and finished goods pile at the rate the last box
  /// makes them.
  final Duration? referenceWorkingDay;

  bool get hasStock => quantity > 0;

  /// [wait] in the days its own rung is drawn in (§17.4).
  double get waitDays {
    final day = referenceWorkingDay ?? const Duration(hours: 24);
    return day.inSeconds == 0 ? 0 : wait.inSeconds / day.inSeconds;
  }

  Duration? get rungWorkingDay =>
      referenceWorkingDay == Duration.zero ? null : referenceWorkingDay;
}

/// The whole map for one study at one moment.
class FlowView {
  const FlowView({
    required this.study,
    required this.nodes,
    required this.asOf,
    required this.periodEnd,
    required this.granularity,
    required this.dataSource,
    required this.takt,
    required this.taktMissing,
    required this.taktCarriedForward,
    required this.scheduleVariesInPeriod,
    this.workingDaysPerWeek = 5,
    this.taktChange,
    this.selectedPartNumber,
    this.demandBatchSize = 1,
    this.inbound,
    this.outbound,
  });

  final Study study;

  /// Stock at the two ends of the flow, or null where the study records none
  /// (§7.3).
  ///
  /// **Null and zero say different things**, which is why these are nullable
  /// rather than defaulting to an empty pile. Null is *nobody has said*, and
  /// draws no triangle and no rung; zero is *someone looked and there is none*,
  /// and draws both. That is §5.2's rule that the map shows decisions, and it
  /// is what keeps every map made before this feature looking exactly as it
  /// did.
  final FlowEndStockView? inbound;
  final FlowEndStockView? outbound;

  /// The two end piles that exist, in flow order — the one thing that wants
  /// both and does not care which is which.
  Iterable<FlowEndStockView> get endStock => [?inbound, ?outbound];

  /// The process boxes, in flow order. Each carries the queue standing in
  /// front of it (§7.3), which is what the link into it is drawn as.
  final List<FlowStepView> nodes;

  /// The first day of the span the navigator is showing, and the day every
  /// figure on the map is read at.
  final DateTime asOf;

  /// The last day of that span.
  final DateTime periodEnd;

  final PeriodGranularity granularity;

  /// Whether a takt or schedule boundary falls inside the span, so the map is
  /// showing one state of several.
  ///
  /// Reported rather than averaged: the average of a 3-day and a 4-day takt is
  /// a takt the line never runs at.
  final bool scheduleVariesInPeriod;

  /// How many days of an ordinary week the plant's shift pattern works, which
  /// is what [runningDayFactor] restates the lead time by.
  final int workingDaysPerWeek;

  /// The takt change that falls inside the viewed span, or null when none does
  /// (DESIGN.md §7.7.3).
  ///
  /// **What the map's caption names.** [scheduleVariesInPeriod] is the broader
  /// "takt or staffing moved" that only ever earned an icon; this is the one
  /// change a reader can be told about in words — which takt, when, and what it
  /// becomes — because the takt is a single figure and staffing is fifty. Null
  /// when the takt holds across the whole span, which is the common case and
  /// draws no caption at all.
  final TaktChange? taktChange;

  final FlowDataSource dataSource;

  /// The part whose numbers the boxes are showing, for the header of a printed
  /// map. Null unless [dataSource] is [FlowDataSource.singlePart].
  final String? selectedPartNumber;

  /// How many pieces the boxes were costed for (§7.6) — one under the flow
  /// equivalent. Carried so the toolbar can show what the map used and the
  /// printed map can say what it was drawn for.
  final int demandBatchSize;

  /// The takt in force, or null if none is defined for [asOf].
  final TaktPeriodSpec? takt;

  final bool taktMissing;
  final bool taktCarriedForward;

  Iterable<FlowStepView> get steps => nodes;

  /// The step drawn for [nodeId], or null once the flow no longer has it.
  FlowStepView? stepAt(String nodeId) =>
      nodes.where((step) => step.id == nodeId).firstOrNull;

  /// The work of one order of [batchSize] pieces at each step, by node id, for a
  /// part that takes [perPiece] of them — balanced where the step shares its work
  /// (§6.2.1), and before the rework is charged ([withRework]).
  ///
  /// **What the boxes show for one part, for any part**: the Summary adds up a
  /// month of orders from this, so its rows and the boxes are the same split at
  /// the same takt. Absent where the part has no time.
  Map<String, Duration> orderWork(
    Map<String, Duration> perPiece, {
    required int batchSize,
  }) {
    final shares = balancedOrderWork([
      for (final step in nodes)
        step.asBalanceStep(perPiece[step.id], rework: step.rework ?? 0),
    ], batchSize: batchSize);
    return {
      for (final (i, step) in nodes.indexed)
        step.id: ?shares[i] ?? _times(perPiece[step.id], batchSize),
    };
  }

  static Duration? _times(Duration? perPiece, int batchSize) =>
      perPiece == null ? null : perPiece * batchSize;

  /// The queues the flow stands in, in flow order.
  ///
  /// **Deduplicated by target**, because two steps of one study may feed the
  /// same workcenter and the plant has one floor space there. Counting it twice is
  /// the doubling §7.3 exists to undo, and it would land in the lead-time
  /// ladder as well as in the picture.
  Iterable<FlowQueueView> get queues {
    final seen = <String>{};
    return [
      for (final step in nodes)
        if (step.queue case final queue?)
          if (seen.add(queue.targetId)) queue,
    ];
  }

  /// Time at the workcenters — the `Process time` footer figure, and the sum of
  /// the ladder's lower rungs (§17.4).
  ///
  /// **Work plus changeover**, because that is what an order occupies a workcenter
  /// for and what §7.6 charges it. It is therefore the map's statement of the
  /// same quantity §7.9 walks as the theoretical lead time, and the gap between
  /// this and what a run observes is the queueing — which is the one thing a run
  /// exists to measure.
  Duration get processTime => steps.fold(
    Duration.zero,
    (total, step) => total + step.ladderTime,
  );

  /// Process plus what is standing in the queues and at the two ends — the
  /// `Lead time` footer figure.
  ///
  /// **The ends count**, because the lead time a current-state map states is
  /// the door-to-door one: material sitting in goods-in has not started and
  /// finished goods sitting in the despatch bay have not shipped. §7.3 is
  /// explicit that they feed the ladder, and the footer is the sum of the rungs
  /// (§17.4) — so leaving them out here would make the total disagree with the
  /// comb drawn above it, which is the one invariant that section exists for.
  Duration get leadTime =>
      processTime +
      queues.fold(Duration.zero, (total, queue) => total + queue.wait) +
      endStock.fold(Duration.zero, (total, end) => total + end.wait);

  /// What the map multiplies working days by to state running days.
  ///
  /// **Seven over the days the pattern works — a planning convention, not a
  /// measurement.** It is 7 ÷ 5 on a Monday-to-Friday pattern and 1 on one that
  /// runs every day, where a working day already is a running day. The field
  /// asked for the convention after seeing the alternative on screen: a
  /// calendar walk was built first and rejected in use. So the running-days
  /// figure here is a restatement of the working-days one and the two cannot
  /// disagree, which is the point — it is the number a planner expects to see
  /// beside a working-day lead time.
  ///
  /// **It will not match the simulation**, and that is not a defect in either.
  /// A run walks each workcenter's real calendar (§7.2), so it charges the
  /// weekends and shutdowns this plant actually has; the map states the
  /// convention. When they differ, the run is what happened.
  ///
  /// **The map is generic and the plan is specific** (§7.9). The calendar's only
  /// job here is to say what a day is worth in this period
  /// (`open hours × availability`), so [leadTime] is work content that does not
  /// change with the weekday you happen to be looking at. The production plan's
  /// `Theoretical LT` is an elapsed span for one order on real dates and
  /// legitimately varies row to row. A calendar walk lived here briefly and put
  /// an elapsed span under a label reading *working days*; §17.2 has the story.
  ///
  /// A pattern that works no weekday at all has no ratio to give, so it keeps
  /// the five-day one.
  double get runningDayFactor =>
      7 / (workingDaysPerWeek == 0 ? 5 : workingDaysPerWeek);

  /// [leadTime] restated in running days (§17.2).
  Duration get leadTimeInRunningDays => leadTime * runningDayFactor;

  /// Process ÷ lead time: the fraction of elapsed time that is value-adding.
  double get processCycleEfficiency {
    final lead = leadTime.inSeconds;
    return lead == 0 ? 0 : processTime.inSeconds / lead;
  }

  /// The footer totals in ladder days — each node measured against its own
  /// rung's working day, then added up (DESIGN.md §17.4).
  double get processTimeInDays =>
      steps.fold(0, (total, step) => total + step.ladderDays);

  double get leadTimeInDays =>
      processTimeInDays +
      queues.fold<double>(0, (total, queue) => total + queue.waitDays) +
      endStock.fold<double>(0, (total, end) => total + end.waitDays);

  /// Days of stock at the two ends — the figure a current-state map is drawn to
  /// expose, stated on its own rather than only folded into [leadTimeInDays].
  double get endStockInDays =>
      endStock.fold<double>(0, (total, end) => total + end.waitDays);

  /// The working day that makes [processTime] read as [processTimeInDays], for
  /// the one formatter the boxes, rungs and footer all share.
  ///
  /// A derived divisor rather than a chosen one: the steps of a flow do not
  /// have to share a working day — a single-shift workcenter and a three-shift one
  /// legitimately differ — so there is no one day to pick, only the one that
  /// makes the total agree with the rungs it is a total of. Null for an empty
  /// flow, where the formatter's own 24-hour fallback is as good an answer as
  /// any.
  Duration? get processTimeWorkingDay =>
      _workingDayFor(processTime, processTimeInDays);

  Duration? get leadTimeWorkingDay => _workingDayFor(leadTime, leadTimeInDays);

  static Duration? _workingDayFor(Duration total, double days) =>
      days <= 0 ? null : Duration(seconds: (total.inSeconds / days).round());

  /// The yardstick totalled across the flow — Σ FE_pt.
  Duration get equivalentProcessTime => steps.fold(
    Duration.zero,
    (total, step) => total + (step.equivalentProcessTime ?? Duration.zero),
  );

  /// `eq(part, flow) = Σ part_pt ÷ Σ FE_pt` (DESIGN.md §6.2).
  ///
  /// **A ratio of sums, not a mean of the per-step ratios.** The two differ
  /// whenever the steps are unequal, and only this one answers the question the
  /// measure exists for: how many takts of the whole flow's capacity this part
  /// consumes. A step where the part is unusually slow should weigh in
  /// proportion to how long that step is.
  ///
  /// **Work over work: no changeover on either side.** `FE_pt` holds none, and
  /// what ran before an order is not a property of its part. So this sums the
  /// steps' own [FlowStepView.processTime], not [processTime], which is the
  /// ladder's figure and has the changeover in it.
  ///
  /// Null under [FlowDataSource.flowEquivalent], where it is 1.0 by
  /// construction.
  double? get flowEquivalence {
    if (!dataSource.isDemandPart) return null;
    final yardstick = equivalentProcessTime.inSeconds;
    if (yardstick == 0) return null;
    final work = steps.fold(
      Duration.zero,
      (total, step) => total + (step.processTime ?? Duration.zero),
    );
    return work.inSeconds / yardstick;
  }

  bool get hasBlockingProblems =>
      taktMissing || steps.any((s) => s.problems.isNotEmpty);
}
