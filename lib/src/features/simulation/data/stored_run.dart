import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../application/run_metrics.dart';
import '../application/sim_model.dart';
import '../application/sim_result.dart';

/// One ordered takt sequence per study, from whatever carries a takt and a
/// moment (§7.9).
///
/// **The sequence, not the set.** A run that opened at 4 days and then at 5 is
/// not the run that did the reverse, and a label saying `4 → 5 days` has to know
/// which way round it went. Ordered by when each takt was first opened under;
/// entries with no moment sort first, which is where an order that never
/// released would sit if it carried a takt at all — it does not.
///
/// Shared by the runs-history menu and the run header, which read the same facts
/// out of different shapes: aggregated rows in the repository, order outcomes in
/// the view. The fold below then cannot name a run two ways because one of them
/// grouped it differently.
List<List<(double, String?)>> taktSequences(
  Iterable<({String studyId, DateTime? at, double? value, String? unit})>
  entries,
) {
  final byStudy = <String, List<(DateTime?, (double, String?))>>{};
  for (final entry in entries) {
    if (entry.value case final value?) {
      (byStudy[entry.studyId] ??= []).add((entry.at, (value, entry.unit)));
    }
  }

  return [
    for (final found in byStudy.values)
      [
        for (final pair in (found
              ..sort((a, b) {
                if (a.$1 == null) return b.$1 == null ? 0 : -1;
                if (b.$1 == null) return 1;
                return a.$1!.compareTo(b.$1!);
              })))
          pair.$2,
      ].fold<List<(double, String?)>>([], (seen, pair) {
        // Distinct **consecutively**: a study that ran 4, then 5, then 4 again
        // is three regimes and not two, and collapsing by value alone would
        // report it as a single change it never made.
        if (seen.isEmpty || seen.last != pair) seen.add(pair);
        return seen;
      }),
  ];
}

/// One line of the runs history: a run's header row, what it dispatched by, and
/// the takts each of its studies ran through (§7.7.2, §7.9).
///
/// **[takts] is one ordered sequence per study**, of raw `(value, unit-name)`
/// pairs rather than full study rows: the menu labels every run, so it reads the
/// lightest thing that can name a takt. Ordered by when each was first released
/// under, because a run that went `4 → 5 days` is not the run that went
/// `5 → 4`.
///
/// The sequences collapse to one label — a figure, a change, or `mixed` —
/// through `taktLabelForValues`, the same fold the run header uses, so the menu
/// and the header it opens cannot name a run two different ways.
typedef RunListing = ({
  SimulationRun run,
  RunQueues queues,
  List<RunListingStudy> studies,
});

/// A study as a run recorded it: the name it ran under, and where it stood.
typedef RunListingStudy = ({
  String id,
  String name,
  String? cellName,
  String? lineName,
});

/// What each workcenter of a run dispatched by, as the run recorded it (§7.3).
///
/// **This replaced `simulation_runs.dispatch` as the thing a run is labelled
/// with.** The queue type belongs to a workcenter since v19, so a header claiming
/// the run had one rule was describing a decision the engine had stopped making
/// — and the count of workcenters that "overrode" it described an override of
/// nothing.
///
/// [uniform] and [isMixed] are both derived from [workcenters], so the one-line
/// label and the breakdown beneath it cannot disagree about the same run.
class RunQueues {
  const RunQueues(this.workcenters);

  /// Every workcenter that recorded a queue type, by name.
  final List<({String name, DispatchRule rule})> workcenters;

  /// The one type every workcenter shared, or null when they differed.
  ///
  /// Also null when the run recorded no workcenter at all, which [isMixed]
  /// separates: one is `mixed`, the other is a run with nothing to say.
  DispatchRule? get uniform {
    final types = _types;
    return types.length == 1 ? types.single : null;
  }

  bool get isMixed => _types.length > 1;

  Set<DispatchRule> get _types => {
    for (final workcenter in workcenters) workcenter.rule,
  };

  /// How this reads in one line: the shared type's name, or `mixed`.
  ///
  /// Null when there is nothing to name, and the caller drops the clause rather
  /// than inventing FIFO for a run that never said so.
  ///
  /// Takes its words rather than an `AppLocalizations`, so the fold stays in the
  /// data layer where the run is read and no layer below the widgets has to know
  /// what a locale is.
  String? label({
    required String Function(DispatchRule) name,
    required String mixed,
  }) {
    if (isMixed) return mixed;
    final rule = uniform;
    return rule == null ? null : name(rule);
  }
}

/// A run as it comes back out of storage.
class StoredRun {
  const StoredRun({
    required this.id,
    required this.projectId,
    required this.createdAt,
    // Optional because null is a real state — a run made before v31 — rather
    // than a missing argument.
    this.appVersion,
    required this.queues,
    required this.studies,
    required this.result,
    required this.metrics,
    required this.plan,
  });

  final String id;
  final String projectId;
  final DateTime createdAt;

  /// The build that made this run, or null for one made before builds were
  /// stamped (v31, #24).
  ///
  /// **Comparison's whole comparability test.** Two runs whose origin is
  /// equally known compare freely; a mismatched pair warns. Schema cannot stand
  /// in for it — #19 changed what a run *means* with no migration at all — and
  /// every run stored before v31 is null, which is what keeps the 165 already
  /// in this file usable with each other.
  final String? appVersion;

  /// What each workcenter dispatched by, as the run recorded it (§7.3).
  final RunQueues queues;

  /// The production plan (§8.5), in date order, all studies together.
  ///
  /// The UI sections it by study. **Ordered by date rather than by sequence**
  /// since the empty slots joined it: §7.2 releases strictly from the head and
  /// never reorders, so for the orders alone the two orderings are the same list
  /// — but a slot that produced nothing has a date and no sequence number, and
  /// only a timeline can say where it belongs. An order that never released has
  /// neither and sorts last.
  final List<PlanEntry> plan;

  /// The studies that took part, as they stood at the time.
  final List<SimulationRunStudy> studies;

  final SimRunResult result;

  /// What §8 said about it. Recomputed on read from the stored rows rather
  /// than stored as numbers, so there is one implementation of every figure.
  final RunMetrics metrics;
}

/// One line of the production plan (DESIGN.md §8.5).
///
/// `Order | Part Number | Project | Batch Number | Batch Size | Need Date |
/// Material Date | Order Start Date | Delivery Date | Float`
///
/// **The outcome is held rather than unpacked**, so Float comes from
/// [SimOrderOutcome.float] — the one place it is defined — instead of being
/// worked out a second time here. A plan whose Float disagreed with the tab's
/// average float would be worse than no plan.
///
/// The demand half is nullable throughout because a run stored before schema
/// v12 did not record it (§16.13). A blank cell says "this run did not keep
/// that", which is true; it is not the same as an empty batch number.
/// One line of the production plan: an order, or a release slot that went out
/// empty (DESIGN.md §8.5, §7.2).
///
/// **Empty slots are rows.** The plan used to be the orders that survived the
/// release gate, so a study that spent eight of twenty-three slots waiting for
/// material read as a plan with gaps nobody could see — reported from the field
/// as wanting them shown. Interleaved by date, the table reads as the cadence
/// actually ran: three slots, one order.
sealed class PlanEntry {
  const PlanEntry();

  /// The study whose sequence this belongs to — what the plan sections by.
  String get studyId;

  /// When it happened, and what the plan sorts by. Null for an order that never
  /// released, which has no place in a timeline and sorts last.
  DateTime? get at;
}

/// A release slot that produced nothing, and why (§7.2).
class PlanEmptySlot extends PlanEntry {
  const PlanEmptySlot({
    required this.studyId,
    required this.slotAt,
    required this.reason,
  });

  @override
  final String studyId;

  final DateTime slotAt;

  /// Awaiting material, the WIP cap, or a full lane — the three gates §7.2
  /// checks. Kept per slot rather than counted, because *which* gate held the
  /// line is the thing a planner acts on.
  final EmptySlotReason reason;

  @override
  DateTime? get at => slotAt;
}

class ProductionPlanRow extends PlanEntry {
  const ProductionPlanRow({
    required this.outcome,
    required this.partNumber,
    required this.partDescription,
    required this.customerProject,
    required this.batchNumber,
    required this.batchSize,
    required this.materialDate,
    required this.theoreticalLeadTime,
  });

  final SimOrderOutcome outcome;
  final String partNumber;

  @override
  String get studyId => outcome.studyId;

  @override
  DateTime? get at => outcome.released;

  /// Null on a run stored before v13, which did not record it (§16.14).
  final String? partDescription;

  final String? customerProject;
  final String? batchNumber;
  final int? batchSize;
  final DateTime? materialDate;

  /// The `Order` column: the row's place in the study's sequence, 1-based
  /// because the grid it came from numbers its rows that way.
  int get orderNumber => outcome.sequence + 1;

  /// When it entered the flow (§7.2). Null means it never did.
  DateTime? get orderStart => outcome.released;

  DateTime? get delivery => outcome.delivered;

  /// §7.9's queue-free walk for this order, as the run stored it.
  ///
  /// Null when the order never finished, which is the same set of rows
  /// [actualLeadTime] is null for. A run stored before a blank step was skipped
  /// also has it null where the part had no time at some step.
  final Duration? theoreticalLeadTime;

  /// Order end minus order start: the wall-clock time this order was in the
  /// flow. Read from [outcome] rather than stored, so the column and the tab's
  /// average lead time cannot come from two different subtractions.
  ///
  /// The gap between this and [theoreticalLeadTime] is what the order queued.
  Duration? get actualLeadTime => outcome.leadTime;

  /// Slack against the need date: positive is early (§8).
  Duration? get float => outcome.float;

  /// This order's own `theoretical ÷ actual` (§8.7), or null when either half
  /// is missing.
  ///
  /// **Carries no warm-up exclusion, unlike the metrics card's headline.** The
  /// early orders of a study meet a flow nothing has queued in yet and score
  /// far above 1.0; that ramp is real and a planner should be able to see it
  /// and judge it. A column that silently blanked its own first rows would be
  /// the same hiding in a different place.
  double? get leadTimeEfficiency {
    final actual = actualLeadTime;
    final theoretical = theoreticalLeadTime;
    if (actual == null || theoretical == null || actual.inSeconds == 0) {
      return null;
    }
    return theoretical.inSeconds / actual.inSeconds;
  }
}
