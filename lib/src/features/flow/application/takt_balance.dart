/// Rebalancing a run of like machines against the takt (DESIGN.md §7.4).
///
/// *Field: "If I change the takt time I need to rebalance the operations of the
/// workcenters, otherwise it will be unbalanced. The app should identify
/// workcenters of the same type, then rebalance the process time according to
/// the takt time, topping the first workcenter at the takt time and leaving the
/// rest, under or over, to the last workcenter of the same type in the
/// sequence."*
///
/// **Pure, and shared by the map, the Summary and the engine**, which is the
/// whole reason it is a file of its own. The first two balance against the viewed
/// period's takt and the engine against the one an order opened under, so they
/// legitimately differ — but they must not differ because the arithmetic was
/// written twice.
///
/// **It is told what was measured and what a takt is worth, and does the units
/// itself** (#69). Callers used to hand over a time and a cap they had already
/// scaled, and each scaled them differently: the map had charged the rework into
/// the time and taken it out of the cap as well, and the engine compared one piece
/// with a takt that covers an order. So a caller says what one piece takes, what
/// one takt of capacity is, the rework and the batch, and nothing is multiplied
/// before it gets here.
library;

/// One step, as the balance sees it.
///
/// Deliberately not a `FlowStepView` or a `SimStep`: those are what the callers
/// hold, and a rule that named either of them could not be shared by both.
typedef BalanceStep = ({
  /// The workcenter type, which is the identity a group is formed on. Null
  /// where the step names no workcenter, or its workcenter has no type — either way
  /// it can belong to no group.
  String? typeName,

  /// What was measured at this workcenter for **one piece**: the observation,
  /// straight from the demand table, with no rework and no batch in it.
  ///
  /// **Zero means the part does not route here, and null means nobody has
  /// said** — and neither takes a share (§7.7.1). They are different statements
  /// everywhere else in the app: a blank cell is a blocking readiness error
  /// (§6.2) and a zero is the plant saying it looked and the answer is none.
  /// Here they land in the same place, because a workcenter with no positive work
  /// is a workcenter this part does not use.
  Duration? measured,

  /// **One takt of this workcenter's capacity**, before any rework — what the
  /// workcenter can do between one order and the next. Null where the takt or the
  /// workcenter's schedule could not be resolved.
  ///
  /// **It covers one order, however many pieces the order holds** (§7.2: one takt
  /// slot releases one order). [balanceFlow] is told the batch for that reason.
  ///
  /// **Changeover is deliberately not reserved.** Whether an order pays one is
  /// sequence-dependent — it turns on the part before it at this workcenter — and
  /// the split is computed per part, per takt, with no sequence in view.
  /// Reserving the full setup would over-reserve every repeat and under-fill
  /// the first member for nothing; reserving none is exact whenever the part
  /// does not change. On the plant this was found on, the only balanced member
  /// carrying a setup carries **one minute**. Recorded so the omission is a
  /// decision rather than the next thing somebody finds.
  Duration? takt,

  /// The fraction of the work done again here (§4.4), which is what
  /// [contentThatFitsInOneTakt] takes out of [takt].
  ///
  /// **Each member has its own**, because each fills to its own cap and is charged
  /// at its own rate.
  double rework,

  /// Pinned by the user (§7.7.4): this workcenter keeps what was measured at it
  /// and takes no share.
  ///
  /// **Transparent, not a wall.** The members either side of a pinned workcenter
  /// still balance with each other — it is the same operation, its content is
  /// simply fixed. That is what parts it from an *untyped* workcenter, which has
  /// to be a wall because nothing says it is like its neighbours at all.
  bool pinned,
});

/// An order as the balance sees it: what it is of and how many.
///
/// What a split is kept under, because one takt covers the whole order: ten pieces
/// are not ten times the share one piece has.
typedef OrderLot = ({String partId, int batchSize});

/// Why a step is not taking a derived share, for a surface that has to say so
/// (§7.7.4).
///
/// Ordered by how much the reader can do about it: the first three are facts
/// about the plant or the part, the fourth is the user's own decision.
enum BalanceStanding {
  /// Taking a derived share of its group, filled to its own takt.
  balanced,

  /// The last member of its group: taking **what the others leave** rather than
  /// filling to a takt of its own.
  ///
  /// **Parted from [balanced] because the sentence beside them is not the
  /// same.** A filled workcenter holds exactly one takt once rework is paid, which
  /// is what its caption says; the last one holds the remainder and is
  /// *"allowed to be under or over"* — so on a group over capacity the caption
  /// written for a fill claimed that two-and-a-bit takts of content used one.
  /// Found by driving §9.5 on HBM-12, which read `Filled to 165.2 h of 90.7 h`.
  ///
  /// The split itself is untouched. This says only which of the two sentences
  /// the step has earned, and it is derived from the walk that made the split
  /// for the reason [balanceStandings] gives.
  balancedRemainder,

  /// The workcenter has no type, so nothing says it is like its neighbours.
  noType,

  /// This part has no work here, so the workcenter is not in the pot (§7.7.1).
  noWorkHere,

  /// No adjacent step shares its type, so there is nothing to share work with.
  noLikeNeighbour,

  /// Pinned out of its group by the user.
  pinned,
}

/// A run of adjacent steps that share a workcenter type (§7.4).
class BalanceGroup {
  const BalanceGroup({
    required this.typeName,
    required this.indices,
    required this.measuredTotal,
    required this.derived,
  });

  /// What the group's machines are, and the identity it was formed on.
  final String typeName;

  /// The indices of its members in the list handed to [balanceFlow], in flow
  /// order.
  ///
  /// **The workcenters that take a share**, not every step of the type-run it was
  /// found in: one whose measured time is zero does not route here and is left
  /// out (§7.7.1), without breaking the run for the ones either side of it.
  final List<int> indices;

  /// The work content the group holds for one order of this part — what was
  /// measured at its members for a piece, summed, times the batch. The figure the
  /// split is derived from.
  final Duration measuredTotal;

  /// What each member should take of one order, by index, before its rework is
  /// charged ([withRework]). Sums to [measuredTotal] exactly.
  final Map<int, Duration> derived;
}

/// How much content fits in one takt of [capacity] at a workcenter that does
/// [rework] of its work again (§9.8) — the cap a member fills to.
///
/// **Not one takt of capacity, which is what this was until §9.8.** The engine
/// charges `measured × (1 + rework) ÷ availability` in the workcenter's open
/// clock, so filling to `productive × takt` put every balanced workcenter over its
/// takt by exactly `(1 + rework)`:
///
///     cap     = O·a·T                   filled with measured work
///     charged = (O·a·T) × (1+r) ÷ a  =  O·T·(1+r)
///     open in one takt               =  O·T
///
/// **Availability cancels; rework does not.** Found by the field reading a Gantt:
/// *"the balancing should consider the rework, otherwise the balancing will always
/// be over the takt time."*
Duration contentThatFitsInOneTakt(Duration capacity, double rework) =>
    rework <= 0
    ? capacity
    : Duration(seconds: (capacity.inSeconds / (1 + rework)).round());

/// [work] with the share of it that is done again (§4.4) — what a part costs a
/// workcenter in productive hours, and the other half of
/// [contentThatFitsInOneTakt].
Duration withRework(Duration work, double rework) =>
    Duration(seconds: (work.inSeconds * (1 + rework)).round());

/// How long [crew] people hold a workcenter to do [labour] between them, to the
/// second (§7.5). Its caller knows the crew, which is 1 wherever the operators do
/// not set the pace.
Duration sharedByCrew(Duration labour, int crew) =>
    Duration(seconds: (labour.inSeconds / crew).round());

/// Groups the flow's steps and splits each group's work against the takt.
///
/// **Consecutive steps sharing a type are one group.** A run of adjacent
/// cladding operations shares the work; cladding again after heat treat is a
/// different operation and a new group, because work cannot move across an
/// intervening furnace. Adjacency is what makes the rule physical.
///
/// **A group of one is not a group.** There is nothing to move the work to, so
/// a lone workcenter keeps what was measured at it and never appears here — which
/// is what keeps a flow of unlike machines behaving exactly as it did before
/// this rule existed.
///
/// **Only workcenters with positive work are members** (§7.7.1). A zero is how the
/// plant says a part does not route through a workcenter, so `HBM-09 = 0 h,
/// HBM-12 = 146 h` is one member and therefore no group at all — HBM-12 keeps its
/// 146 h. A workcenter sitting out is **transparent**: the members either side of
/// it still balance with each other.
///
/// **Fill each to its own takt and leave the remainder on the last**, which is
/// what was asked for. The last workcenter is the one allowed to be under or over:
/// under when the group has slack, over when it is the bottleneck, and either
/// way the overflow is visible at the end of the run rather than smeared across
/// it where nobody would see it.
///
/// **A group whose takt cannot be resolved is not balanced at all.** One member
/// with no schedule and there is no cap to fill to, so the split would be an
/// invention — the measured figures stand and the step's own readiness problem
/// says why.
///
/// **The takt is filled by the order, not by the piece.** An order of
/// [batchSize] pieces is released by one slot and moves as one object (§7.2, §7.6),
/// so its whole work is what is split and one takt is what the first workcenter
/// takes of it.
List<BalanceGroup> balanceFlow(
  List<BalanceStep> steps, {
  required int batchSize,
}) {
  final groups = <BalanceGroup>[];

  var start = 0;
  while (start < steps.length) {
    final type = steps[start].typeName;
    if (type == null) {
      start++;
      continue;
    }

    var end = start;
    while (end + 1 < steps.length && steps[end + 1].typeName == type) {
      end++;
    }

    final run = [for (var i = start; i <= end; i++) i];
    start = end + 1;

    // **Only the workcenters this part actually runs on** (§7.7.1). A zero is how
    // the plant says a part does not route through a workcenter, and giving one a
    // share puts work on a machine the part never visits — 94.3 h onto HBM-09
    // for `PN-1043`, which is the defect this rule was corrected for.
    //
    // **Left out without breaking the run.** A workcenter that does not take a
    // share is transparent to the ones either side of it: it is the same
    // operation, it simply has no work of this part. Walling the group at it
    // would stop two machines sharing work for a reason nobody asked for and
    // nothing on screen would say.
    final indices = [for (final i in run) if (_takesAShare(steps[i])) i];
    if (indices.length < 2) continue;

    // Positive by construction now, so there is no zero-total case left to
    // guard: a group is two or more workcenters that each have work.
    final total =
        indices.fold(Duration.zero, (sum, i) => sum + steps[i].measured!) *
        batchSize;
    // Asked of the members only. A workcenter sitting out has no cap to fill and
    // its missing schedule is not this group's problem.
    if (indices.any((i) => steps[i].takt == null)) continue;

    // Fill each but the last to its own takt; the last takes what is left.
    // Walked in flow order because "the first workcenter" and "the last
    // workcenter of the same type in the sequence" are positions, not a
    // ranking.
    final derived = <int, Duration>{};
    var remaining = total;
    for (final i in indices.take(indices.length - 1)) {
      final cap = contentThatFitsInOneTakt(steps[i].takt!, steps[i].rework);
      final take = cap < remaining ? cap : remaining;
      derived[i] = take;
      remaining -= take;
    }
    derived[indices.last] = remaining;

    groups.add(
      BalanceGroup(
        typeName: type,
        indices: indices,
        measuredTotal: total,
        derived: derived,
      ),
    );
  }

  return groups;
}

/// Whether a step can take a share at all: it must have work of this part, and
/// must not be pinned (§7.7.1, §7.7.4).
bool _takesAShare(BalanceStep step) =>
    !step.pinned && (step.measured ?? Duration.zero) > Duration.zero;

/// [balanceFlow]'s answer flattened to the lookup every caller actually wants:
/// the share of one order a step takes, by index, absent where the step is not in
/// a balanced group.
Map<int, Duration> balancedOrderWork(
  List<BalanceStep> steps, {
  required int batchSize,
}) => {
  for (final group in balanceFlow(steps, batchSize: batchSize)) ...group.derived,
};

/// Why each step is or is not taking a share, by index (§7.7.4).
///
/// **Derived from the same walk the split is**, rather than worked out again by
/// whatever wants to display it: a caption that disagreed with the figure beside
/// it would be worse than no caption, and this round exists because a caveat
/// nobody could read cost an evening.
Map<int, BalanceStanding> balanceStandings(List<BalanceStep> steps) {
  // Walked as groups rather than flattened, because which member is *last* is
  // the one thing the flattened map cannot say — and it is the difference
  // between the two balanced standings.
  final balanced = <int, BalanceStanding>{};
  // Which steps are in a group, and which is its last, does not turn on the batch.
  for (final group in balanceFlow(steps, batchSize: 1)) {
    for (final i in group.indices) {
      balanced[i] = i == group.indices.last
          ? BalanceStanding.balancedRemainder
          : BalanceStanding.balanced;
    }
  }
  final standings = <int, BalanceStanding>{};

  for (var i = 0; i < steps.length; i++) {
    if (balanced[i] case final standing?) {
      standings[i] = standing;
      continue;
    }
    final step = steps[i];
    standings[i] = switch (step) {
      _ when step.typeName == null => BalanceStanding.noType,
      _ when step.pinned => BalanceStanding.pinned,
      _ when (step.measured ?? Duration.zero) <= Duration.zero =>
        BalanceStanding.noWorkHere,
      // It has a type, has work and is not pinned, so what it lacks is somebody
      // to share with — either no neighbour of its type, or none that is itself
      // taking a share.
      _ => BalanceStanding.noLikeNeighbour,
    };
  }
  return standings;
}

/// How long a pile of [pieces] lasts (§5.5): **orders' worth of pieces × takt**.
///
/// One takt releases one order, so ten pieces in front of a line whose orders are
/// of ten go in one takt and not in ten. [takt] is that of what drains the pile,
/// and [batchSize] is [averageBatchSize] of the study's orders.
Duration stockDuration({
  required int pieces,
  required double batchSize,
  required Duration takt,
}) => takt * (pieces / batchSize);

/// How many pieces a study's orders hold **on average**, which is what a pile of
/// stock is divided by (§5.5). One where there is no order to read.
///
/// **Not the most common batch**, which is what a box is costed for: a pile
/// drains through every order of the study, large and small, so one order more of
/// one size must not turn a hundred takts of stock into twelve.
///
/// Here because the map and the run both ask it of the same orders. A batch below
/// one is nobody's order and is left out.
double averageBatchSize(Iterable<int> batches) {
  final orders = [for (final batch in batches) if (batch >= 1) batch];
  if (orders.isEmpty) return 1;
  return orders.fold(0, (sum, batch) => sum + batch) / orders.length;
}
