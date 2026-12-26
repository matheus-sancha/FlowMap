import 'package:flutter/foundation.dart' show listEquals;

import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import 'flow_data_source.dart';
import 'takt_balance.dart';

/// Why a step cannot be costed.
enum StepProblem {
  /// The step targets neither a workcenter nor a pool.
  unbound,

  /// The workcenter it targets has been archived out from under it.
  archivedTarget,

  /// No workcenter schedule period covers the date being viewed.
  noSchedule,

  /// The pool has no members, so there is no capacity to read.
  emptyPool,

  /// The part being shown has no process time here — a blocking readiness
  /// error when a step must be visited (DESIGN.md §11). Only ever raised by a
  /// demand data source; the flow equivalent needs no demand to be costed.
  noProcessTime,
}

/// What a process box is labelled: its workcenter (DESIGN.md §5.4).
///
/// **A box is its workcenter, and it takes one name** (#5, v27). The step's own
/// `label` used to win over this and is gone: only 2 of the live database's 25
/// steps carried one, both on the *same* step in two studies, spelling one pool
/// `Cladding Pool` and `Cladding pool`. That is the identical failure §16.20's fold
/// caught between `FIFO DBR` and `FIFO DBR-02` — the label was not naming a
/// visit, it was working around a target name too long for a 140 pt box.
///
/// _Rejected: keeping it to tell two visits to one workcenter apart._ §16.22 is
/// the argument for it — a routing goes back to a machine because the second
/// pass is a different operation. But **no spine in the live database revisits
/// a target**, and `PartProcessTimes` is keyed by `nodeId`, so two passes keep
/// two columns of data whatever they are captioned; only the *heading* would
/// repeat. The day a real routing doubles back is the day to derive a
/// disambiguator from the revisit — `CLD-05 (2)` — rather than type one.
///
/// Shared with the demand grid, whose columns *are* these boxes, so the two can
/// never disagree about which step is which.
String flowStepTitle({
  required String? workcenterName,
  required String? poolName,
}) {
  final name = poolName ?? workcenterName;
  return (name == null || name.isEmpty) ? '—' : name;
}

/// What the queue in front of a target is called — derived, never typed
/// (#5, v27).
///
/// **`<type> · <target>`**: `FIFO · CLD-05`, and `Queue · HBM-06` for a lane
/// nobody has given a discipline. The type is the only new information the line
/// carries; the target is named with its own name, never a mangled one.
///
/// **A middot rather than the hyphen the ticket wrote**, because the app's one
/// pool is named `Cladding pool - Cell 2B/C` and `FIFO - Cladding pool - Cell
/// 2B/C` is three dash-separated segments with nothing to say which dash is
/// the app's. The middot is already this app's qualifier separator — the Gantt
/// writes `Cladding pool · CLD-01` for a pooled row and its legend `part · study`.
String flowQueueCaption(String type, String? targetName) =>
    (targetName == null || targetName.isEmpty) ? type : '$type · $targetName';

/// How the material flow between two boxes is drawn (DESIGN.md §5.2, §7.3).
///
/// **The queue type chooses it, and the queue type is typed where it can be
/// validated.** Every link on the spine is explained by something stored — the
/// study's WIP cap, and the discipline on the queue in front of the step the
/// link runs into — which is §5.2's standing rule that drawing documents intent
/// while the number that drives the engine lives somewhere it can be checked.
/// The connector is where that queue is *drawn*; §7.3 makes it where the queue
/// is set, which is the same one source of truth reached from the picture.
enum FlowConnectionKind {
  /// The striped arrow: material moved downstream whether or not the next step
  /// asked for it, and piles up where it lands. The honest default — with no
  /// supermarkets in the model (§5.5) and no discipline set, everything here
  /// **is** a push.
  push,

  /// The open arrow: a release requires a completion, so the flow is pulled.
  /// A study-level CONWIP cap (§7.3) is the only real pull lever FlowMap has.
  pull,

  /// A sequenced lane, taken in arrival order (§7.4).
  fifoLane,

  /// The top of the stack first — a lane on a plant that stacks material
  /// rather than channelling it.
  lifoLane,

  /// Earliest need date first.
  eddLane,

  /// Shortest processing time first.
  sptLane;

  /// The word written inside the channel, or null for the two shapes that are
  /// arrows rather than channels.
  ///
  /// **Untranslated on purpose.** `FIFO` is the notation's own word, not a
  /// sentence about it, and a value-stream map read in three languages carries
  /// the same four marks — which is also what lets the printed map (§13) write
  /// what the canvas draws.
  String? get channelLabel => switch (this) {
    FlowConnectionKind.push || FlowConnectionKind.pull => null,
    FlowConnectionKind.fifoLane => 'FIFO',
    FlowConnectionKind.lifoLane => 'LIFO',
    FlowConnectionKind.eddLane => 'EDD',
    FlowConnectionKind.sptLane => 'SPT',
  };

  bool get isChannel => channelLabel != null;
}

/// What to draw on the link **into** [downstream].
///
/// The kind belongs to the arrow's destination, not its source: a queue forms
/// in front of a workcenter, and it is that workcenter's discipline the channel
/// describes. The last link of the spine runs into the customer, which is not a
/// workcenter and has no queue, so it falls back to the study's own kind.
///
/// **A stored discipline is a decision; an unset one is not.** Every workcenter
/// dispatches FIFO by default (§7.4), so drawing a channel wherever a queue
/// *behaves* as FIFO would put one on every link and say nothing. An unset rule
/// therefore draws the push arrow — which is what an uncontrolled pile is, and
/// what §7.3's table lists it as — and choosing FIFO in the editor is the
/// statement that the lane is sequenced.
FlowConnectionKind connectionKindInto(
  FlowStepView? downstream, {
  required bool hasWipCap,
}) => switch (downstream?.queue?.rule) {
  DispatchRule.fifo => FlowConnectionKind.fifoLane,
  DispatchRule.lifo => FlowConnectionKind.lifoLane,
  DispatchRule.earliestDueDate => FlowConnectionKind.eddLane,
  DispatchRule.shortestProcessing => FlowConnectionKind.sptLane,
  null => hasWipCap ? FlowConnectionKind.pull : FlowConnectionKind.push,
};

/// The queue standing in front of one step, as the map draws it (§7.3, §5.5).
///
/// **One per target, shared by every step that feeds it.** Two studies whose
/// flows both reach CLD-05 draw the same queue, because the plant has one floor
/// space there — which is the correction §7.3 exists for, and the reason this
/// is keyed by [targetId] rather than carried on the node.
///
/// The stock figure is an **observation of a current state**, not a delay the
/// engine charges (§5.5): it feeds the lead-time ladder and the days-of-stock a
/// current-state map exists to state, and a run measures the real wait itself.
class FlowQueueView {
  const FlowQueueView({
    required this.targetId,
    required this.targetName,
    required this.wait,
    this.rule,
    this.capacity,
    this.quantity,
    this.unit,
    this.isCalendarWait = false,
    this.referenceWorkingDay,
  });

  /// The workcenter or pool the queue stands in front of — the key it is stored
  /// under, and what the editor writes back to.
  final String targetId;

  /// `CLD-01` or `CLD Pool` — the workcenter's own name.
  ///
  /// The editor names the target and says the queue is shared by every step
  /// that feeds it (§7.3). Since v27 it is also the *only* name in play: a
  /// step's label is gone, so both studies reaching CLD-05 caption their box and
  /// their queue from this.
  ///
  /// **The caption is derived from it and the type**, never stored — see
  /// [flowQueueCaption]. The queue's own `name` column went with the label
  /// (#5): all 15 in the live database were `FIFO ` plus a mangled form of this.
  final String targetName;

  /// The discipline someone set, or null for an uncontrolled pile. Null is not
  /// the same as FIFO here even though the engine treats it so: see
  /// [connectionKindInto].
  final DispatchRule? rule;

  /// Orders it holds before the workcenter behind it is blocked. Null is
  /// unlimited.
  final int? capacity;

  /// How long the stock standing here represents. For a quantity this is
  /// `pieces ÷ batch × takt` ([stockDuration]), resolved through the capacity of
  /// the step it feeds.
  final Duration wait;

  /// Pieces, for a quantity observation.
  final int? quantity;

  /// The unit a fixed wait was typed in, so the map reads `2 days` rather than
  /// converting it to something nobody wrote.
  final DurationUnit? unit;

  /// A wait measured on the wall clock — cooling, transport — that does not
  /// stop for the weekend.
  final bool isCalendarWait;

  /// The productive day this queue's rung is drawn in.
  final Duration? referenceWorkingDay;

  /// Whether there is anything standing here to draw a triangle for.
  bool get hasStock => wait > Duration.zero || (quantity ?? 0) > 0;

  /// [wait] in the days its own rung is drawn in (§17.4).
  double get waitDays {
    // A calendar wait is measured in calendar days: 48 h of cooling is two
    // days, not the 2.9 productive days it would be against a 16.77-hour
    // working day.
    final day =
        (isCalendarWait ? null : referenceWorkingDay) ??
        const Duration(hours: 24);
    return day.inSeconds == 0 ? 0 : wait.inSeconds / day.inSeconds;
  }

  /// The working day the rung's `d` is measured in, or null where the wall
  /// clock is.
  Duration? get rungWorkingDay =>
      isCalendarWait || referenceWorkingDay == Duration.zero
      ? null
      : referenceWorkingDay;

  /// Every field, as [FlowStepView] compares itself.
  List<Object?> get _fields => [
    targetId,
    targetName,
    rule,
    capacity,
    wait,
    quantity,
    unit,
    isCalendarWait,
    referenceWorkingDay,
  ];

  @override
  bool operator ==(Object other) =>
      other is FlowQueueView && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// A process box, and the queue standing in front of it.
///
/// **The only kind of node the spine has now** (§7.3). An inventory used to be
/// a second kind, sitting between two boxes with its own name, discipline and
/// capacity — and two studies through one machine therefore had two of them.
/// The queue belongs to what a step targets, so it belongs to the step, and
/// `FlowNodeView`'s sealed hierarchy became a base class with one subclass.
class FlowStepView {
  const FlowStepView(
    this.node, {
    required this.title,
    required this.typeName,
    required this.poolMemberCount,
    required this.dataSource,
    required this.processTime,
    required this.measuredProcessTime,
    this.standing = BalanceStanding.noLikeNeighbour,
    required this.equivalentProcessTime,
    required this.changeover,
    this.samePartFraction = 0,
    required this.openPerWorkingDay,
    required this.productivePerWorkingDay,
    required this.openInPeriod,
    required this.capacityInPeriod,
    this.labourPaced = false,
    this.crewOnWork = 1,
    this.crewInPeriod = 1,
    required this.operatorsAllocated,
    required this.operatorsPerShift,
    required this.availability,
    required this.rework,
    required this.problems,
    this.usesLocalEquivalent = false,
    this.scheduleCarriedForward = false,
    this.queue,
  });

  final FlowNode node;

  String get id => node.id;
  int get position => node.position;

  /// The queue in front of this step (§7.3), or null when the step targets
  /// nothing and so stands in front of no floor space.
  ///
  /// Drawn on the link *into* this box rather than on the box, because that is
  /// where the queue is: between the workcenter before it and this one.
  final FlowQueueView? queue;

  /// `CLD-01` or the pool's name — what the box is labelled.
  final String title;

  /// The targeted workcenter's type — `Cladding` — which is what the box says
  /// about itself beyond its name. Null for a pool, and for a workcenter with
  /// no type set.
  ///
  /// Kept as the type's own name rather than a ready-made sentence: this layer
  /// has no `BuildContext`, so composing anything for the reader here would put
  /// an untranslated string on the map.
  final String? typeName;

  /// How many workcenters the pool holds, or null when the step targets one
  /// workcenter directly.
  final int? poolMemberCount;

  /// Which numbers this box is showing — carried here so a step can say for
  /// itself whether it has an [equivalence] to report.
  final FlowDataSource dataSource;

  /// What the box shows, under the selected data source (DESIGN.md §5.4).
  ///
  /// [FlowDataSource.flowEquivalent] shows [equivalentProcessTime]; the other
  /// two show a real part's own time with its rework applied (§6.2), and divided
  /// by [crewOnWork], so it is how long the workcenter is held. The box,
  /// the lead-time ladder and the footer totals all read this one figure, so a
  /// step never reports two different times and PCE stays a ratio of like with
  /// like.
  ///
  /// Null when [problems] is non-empty: a step that cannot be costed shows a
  /// dash rather than a plausible zero.
  ///
  /// **Inside a balance group this is the derived share, not the measurement**
  /// (§7.4). Every consumer that reads a step's time wants the effective one —
  /// the ladder, the footer, PCE, the printed map — so the derived figure lands
  /// here and the observation moves to [measuredProcessTime], rather than the
  /// other way round where each of those would have to remember to ask.
  final Duration? processTime;

  /// What was actually measured at this workcenter, before §7.4 rebalanced it.
  ///
  /// Equal to [processTime] everywhere except inside a balance group, where the
  /// two differ by whatever the takt moved between workcenters, and where the
  /// operators set the pace: this is their work, before [crewOnWork] shares it, and
  /// [processTime] is how long that holds the workcenter. It is the figure
  /// the demand grid holds and edits, so a surface showing what someone typed
  /// shows this — and a surface showing what the flow costs shows the other.
  ///
  /// _Kept beside the derived figure rather than instead of it_, which is
  /// §5.5's rule about never overwriting an observation with a rule, applied a
  /// third time.
  final Duration? measuredProcessTime;

  /// Whether [processTime] is a derived share rather than the measurement
  /// (§7.4) — what a surface needs to know before it presents one as the other.
  bool get isBalanced {
    final measured = measuredProcessTime;
    if (measured == null) return false;
    return processTime !=
        (dataSource.isDemandPart
            ? sharedByCrew(measured, crewOnWork)
            : measured);
  }

  /// Why this step is or is not taking a derived share (§7.7.4).
  ///
  /// **Carried rather than re-derived by whatever displays it.** The step
  /// panel says in words why a workcenter is not being rebalanced, and a caption
  /// worked out separately from the split could disagree with the figure beside
  /// it — which is worse than no caption, and is the failure this whole round
  /// came out of.
  final BalanceStanding standing;

  /// Pinned out of its balance group by the user (§7.7.4), whether or not it
  /// would otherwise have been in one.
  bool get isPinned => node.balanceDisabled ?? false;

  /// This step as §6.2.1's balance reads it, for a part that takes [measured] a
  /// piece here.
  ///
  /// **A step that cannot be costed is not a member**, whatever the part needs
  /// there: its box is a dash (§11), and there is no share to put in one. A part
  /// with no time here is not that problem, and [measured] already says it.
  BalanceStep asBalanceStep(Duration? measured, {required double rework}) => (
    typeName: typeName,
    measured: problems.any((p) => p != StepProblem.noProcessTime)
        ? null
        : measured,
    // A step that states its own equivalent has said what a takt is worth at it,
    // and that is what it fills to rather than the line's (§6.1.1).
    takt: equivalentProcessTime,
    rework: rework,
    pinned: isPinned,
  );

  /// One takt of this workcenter's productive capacity — the flow equivalent's
  /// process time here (DESIGN.md §6.1), or the step's own Process Specific
  /// Takt Time where it carries one (§6.1.1).
  ///
  /// ```
  /// takt × (open_hours_per_working_day × availability)
  /// ```
  ///
  /// **Availability is in it; rework is not.** Availability is a property of
  /// the workcenter's capacity, so it belongs here; rework is a loss on the work a
  /// *part* requires, so it attaches to that part's process time instead.
  ///
  /// Computed whatever the data source, because it is the **yardstick**: it is
  /// what [equivalence] divides by, and a step's share of the flow means
  /// nothing without it.
  final Duration? equivalentProcessTime;

  /// `part_pt ÷ FE_pt` at this step — how many takts of this workcenter's capacity
  /// the part being shown actually consumes (DESIGN.md §6.2).
  ///
  /// Null under [FlowDataSource.flowEquivalent], where it would be 1.0 by
  /// construction and would say nothing.
  double? get equivalence {
    if (!dataSource.isDemandPart) return null;
    final part = processTime;
    final yardstick = equivalentProcessTime;
    if (part == null || yardstick == null || yardstick.inSeconds == 0) {
      return null;
    }
    return part.inSeconds / yardstick.inSeconds;
  }

  /// Whether [equivalentProcessTime] came from this step's own override rather
  /// than the line's takt — marked on the box, because a reader comparing two
  /// steps needs to know one of them is not measured in takts.
  final bool usesLocalEquivalent;

  /// What one full changeover costs here — teardown then setup, as a part
  /// change pays it (§7.6).
  final Duration changeover;

  /// How much of that a repeat of the same part still pays, as a fraction.
  ///
  /// On the view rather than left in the database because §8.4's occupation has
  /// to charge repeats the same way the engine does, or the Summary and the run
  /// disagree about the same plant — which is the failure §1.2 and §2.2 both
  /// exist to prevent.
  final double samePartFraction;

  /// What the calendar says the workcenter is open, before any loss.
  final Duration openPerWorkingDay;

  /// `open × availability` — the 16.77 h of a 22:40 workcenter at 74 %.
  ///
  /// The divisor the ladder renders days against, which is what makes one takt
  /// read as exactly the takt: `50.32 h ÷ 16.77 h = 3.0 d`.
  final Duration productivePerWorkingDay;

  /// What the calendar says the workcenter is open across the **whole** viewed
  /// span, weekends and exceptions accounted for — a walk of real dates, not
  /// [openPerWorkingDay] multiplied by a working-day count.
  ///
  /// The denominator of Occupation (§8.1, §8.3), which is why it is here rather
  /// than recomputed: the summary and the process box have to divide by the
  /// same hours, and the calendars are already loaded at this point.
  final Duration openInPeriod;

  /// `openInPeriod × availability` — the hours **one machine** can run in the
  /// period. What a single order's elapsed time is measured against.
  Duration get productiveInPeriod => openInPeriod * (availability ?? 1);

  /// The productive hours this step's target can supply across the period,
  /// **summed over a pool's members**.
  ///
  /// A pool of four lathes is four lathes' worth of hours: an order goes to
  /// whichever frees first (§3.1), so they share the load. Occupation divides
  /// by this (§8.1); dividing by one member's hours read a full pool as four
  /// times as busy as it is — reported from the field.
  ///
  /// The flow equivalent deliberately does **not** use it. `FE_pt` is one takt
  /// of a *machine's* capacity (§6.1), because the dummy part is one piece and
  /// one piece runs on one machine.
  ///
  /// **In operator-hours where the operators set the pace** (§7.5), as the run
  /// counts it: each open hour weighted by the crew on it, and not multiplied by
  /// the workcenter's units.
  final Duration capacityInPeriod;

  /// Whether the crew is this step's throughput (§7.5), so [capacityInPeriod]
  /// is in operator-hours. True of a pool with any member paced that way.
  final bool labourPaced;

  /// How many people do one order's work here at once: the crew at an
  /// operator-paced step, and 1 at every other. What a process time, which is one
  /// operator's work, is divided by to be how long the workcenter is held.
  ///
  /// **Whole, and not [crewInPeriod]**: a job keeps the crew it began under
  /// (§7.5), and the map begins one as the working day opens. In a pool it is the
  /// first member's, as every other figure of the box is.
  final int crewOnWork;

  /// How many hours of [capacityInPeriod] one open hour is worth: the crew at an
  /// operator-paced step, averaged over the open time where the shifts differ,
  /// and 1 at every other. In a pool it is averaged over the members as well,
  /// a machine-paced one counting as 1.
  ///
  /// What a changeover is multiplied by to be weighed against that capacity,
  /// because it holds the whole crew for as long as it lasts (§7.5).
  final double crewInPeriod;

  /// Operators across the target, summed over a pool's members for the same
  /// reason (§7.5).
  final int operatorsAllocated;

  final List<int> operatorsPerShift;
  final double? availability;

  /// Fraction of work redone here (§4.4). Not in [equivalentProcessTime] — it
  /// is a loss on the work a *part* requires, so it is applied to that part's
  /// process time and never to the yardstick.
  final double? rework;

  final List<StepProblem> problems;

  /// The schedule period in force was carried forward past its end
  /// (DESIGN.md §11.1) — a warning, not an error.
  final bool scheduleCarriedForward;

  int get staffedShiftCount => operatorsPerShift.where((o) => o > 0).length;

  /// How long an order spends *in this box* — its work **and its changeover**.
  ///
  /// **The changeover is in the rung since the map went per order.** It was on
  /// the box as a figure and in no total, so typing a setup moved one row and
  /// nothing else; the engine has always charged it as part of a workcenter's
  /// occupancy (§7.6), and a ladder that left it out could not be compared with
  /// what a run reports. The queue's wait is its own rung above the link.
  Duration get ladderTime => (processTime ?? Duration.zero) + changeover;

  /// The working day the ladder renders [ladderTime] against, so a rung can
  /// read `3.8 d` the way a value-stream map draws it. Null — and the rung
  /// falls back to hours — when no schedule gives this workcenter a working day.
  Duration? get referenceWorkingDay =>
      productivePerWorkingDay == Duration.zero ? null : productivePerWorkingDay;

  /// [ladderTime] in the days its own rung is drawn in.
  ///
  /// The footer totals are summed from these rather than from the durations,
  /// so `Lead time` is the sum of the rungs above it even when the steps
  /// differ in how long their day is (DESIGN.md §17.4).
  double get ladderDays {
    final day = referenceWorkingDay ?? const Duration(hours: 24);
    return day.inSeconds == 0 ? 0 : ladderTime.inSeconds / day.inSeconds;
  }

  /// Every field, because a box is redrawn only when its step has changed
  /// (DESIGN.md §16.25): one left out here is a figure that stays on screen after
  /// it stopped being true.
  ///
  /// The two lists are spread, since a list equals only itself.
  List<Object?> get _fields => [
    node,
    queue,
    title,
    typeName,
    poolMemberCount,
    dataSource,
    processTime,
    measuredProcessTime,
    standing,
    equivalentProcessTime,
    usesLocalEquivalent,
    changeover,
    samePartFraction,
    openPerWorkingDay,
    productivePerWorkingDay,
    openInPeriod,
    capacityInPeriod,
    labourPaced,
    crewOnWork,
    crewInPeriod,
    operatorsAllocated,
    availability,
    rework,
    scheduleCarriedForward,
    ...problems,
    ...operatorsPerShift,
  ];

  @override
  bool operator ==(Object other) =>
      other is FlowStepView && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}
