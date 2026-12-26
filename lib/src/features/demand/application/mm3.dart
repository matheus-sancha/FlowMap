/// MM3 — how smooth the demand sequence is (DESIGN.md §6.3).
///
/// A centered moving average of 3 over the equivalence of the sequence:
/// `(prev + current + next) ÷ 3`, blank at both ends. Closer to 1.0 is better
/// levelled. The user reorders by hand and watches it improve; nothing here
/// suggests an order, because a suggestion that violates a need date is worse
/// than no suggestion.
library;

import '../../../data/database/database.dart';
import '../../flow/application/flow_view.dart';
import 'demand_table.dart';

/// What the measure is taken over: the whole flow, or one step of it.
class Mm3Scope {
  const Mm3Scope({required this.targetId, required this.title});

  /// Null for the whole flow.
  final String? targetId;

  /// What to call it on screen — a step's title, or the flow's own label.
  final String title;

  bool get isWholeFlow => targetId == null;
}

/// One order's row in the table and point on the chart.
class Mm3Point {
  const Mm3Point({
    required this.orderId,
    required this.sequence,
    required this.partNumber,
    required this.batchSize,
    required this.partEquivalence,
    required this.slotLoad,
    required this.movingAverage,
  });

  final String orderId;

  /// Zero-based position in the sequence.
  final int sequence;

  final String partNumber;
  final int batchSize;

  /// `eq(part, scope)` — how many takts of the scope's capacity **one piece**
  /// of this part consumes (DESIGN.md §6.2).
  ///
  /// A property of the part, so every order of PN1 shows the same figure. Null
  /// when the part has no process time anywhere in scope: it cannot be placed
  /// against the yardstick at all, which is different from consuming nothing.
  final double? partEquivalence;

  /// What this **slot** costs: [partEquivalence] × batch size (§18.7).
  ///
  /// The two are separate columns deliberately. §6.2's equivalence belongs to
  /// the part and must not appear to drift; the load a slot carries is what
  /// MM3 averages, because one takt slot releases one order whatever its size
  /// and a batch of ten genuinely loads the flow ten times as hard. Showing
  /// only the product under a heading of "Equivalent" made §6.2's quantity
  /// look unstable — reported from the field.
  final double? slotLoad;

  /// The centered mean of this order's [slotLoad] and its two neighbours'.
  ///
  /// Null at the first and last order, which have no neighbour on one side —
  /// blank rather than averaged over two, because a two-point mean is a
  /// different statistic wearing the same column heading.
  final double? movingAverage;
}

/// The sequence, measured.
class Mm3Series {
  const Mm3Series({required this.scope, required this.points});

  final Mm3Scope scope;
  final List<Mm3Point> points;

  Iterable<double> get _averages =>
      points.map((p) => p.movingAverage).whereType<double>();

  /// Mean distance from 1.0 across the points that have a moving average —
  /// the headline figure. `0.042` reads as "4.2 % off takt on average".
  ///
  /// A mean rather than a worst case: one awkward order in two hundred is not
  /// what the measure is for, and a maximum would make every sequence look
  /// equally bad.
  double? get averageDeviation {
    final values = _averages.toList();
    if (values.isEmpty) return null;
    return values.fold<double>(0, (sum, v) => sum + (v - 1).abs()) /
        values.length;
  }

  /// Whether anything could be measured at all.
  bool get isEmpty => _averages.isEmpty;
}

/// How far off 1.0 a point is allowed to be before it is worth looking at
/// (DESIGN.md §6.3). Defaults are ±10 % amber, ±20 % red.
class Mm3Bands {
  const Mm3Bands({this.warning = 0.10, this.severe = 0.20});

  final double warning;
  final double severe;
}

/// What one step contributes to the measure: the yardstick there, the rework
/// charged against a part's time there, and the crew that shares it.
class Mm3Step {
  const Mm3Step({
    required this.nodeId,
    required this.targetId,
    required this.equivalentProcessTime,
    required this.rework,
    this.crew = 1,
  });

  /// The flow node, and **what a process time is keyed by** (§9).
  ///
  /// Carried beside [targetId] rather than instead of it, because the two
  /// answer different questions here: a time belongs to the step, and a chart
  /// is scoped to the workcenter. A flow that visits one workcenter twice has two
  /// steps with their own times and one MM3 column.
  final String nodeId;

  /// The workcenter or pool, which is what [Mm3Scope] narrows to.
  final String targetId;

  /// `FE_pt` at this step — one takt of its own productive capacity (§6.1).
  /// Null where the step cannot be costed; such a step is left out of the
  /// yardstick rather than counted as free.
  final Duration? equivalentProcessTime;

  final double rework;

  /// How many people do the work at once where the operators set the pace, and 1
  /// at every other step ([FlowStepView.crewOnWork], §7.5).
  final int crew;
}

/// [flow]'s steps, reduced to what [partEquivalence] needs from each.
///
/// Reads the flow view rather than recomputing capacity: the yardstick is the
/// same figure the map's boxes are drawn from, so the two can never disagree
/// about what one takt of a workcenter is worth.
List<Mm3Step> mm3StepsOf(FlowView flow) => [
  for (final step in flow.steps)
    if (demandTargetOf(step.node) case final targetId?)
      Mm3Step(
        nodeId: step.node.id,
        targetId: targetId,
        equivalentProcessTime: step.equivalentProcessTime,
        rework: step.rework ?? 0,
        crew: step.crewOnWork,
      ),
];

/// `eq(part, scope) = Σ part_pt ÷ Σ FE_pt` over [steps], for **one piece** whose
/// stored [times] are by node (DESIGN.md §6.2), rework charged and divided by the
/// crew: `FE_pt` is a takt of the clock, and a time stored where the operators set
/// the pace is one operator's work (§7.5).
///
/// **The one definition**, for the sequence's smoothness here and for the
/// Summary's demand takt (§8.2). They were two, and the Summary's left the
/// rework out.
///
/// A step that cannot be costed contributes nothing to either side. Null where
/// the part has no time at any step, or no step can be costed.
double? partEquivalence(Map<String, Duration>? times, Iterable<Mm3Step> steps) {
  var yardstick = 0;
  var work = 0.0;
  var visited = false;
  for (final step in steps) {
    final oneTakt = step.equivalentProcessTime;
    if (oneTakt == null) continue;
    yardstick += oneTakt.inSeconds;
    final stored = times?[step.nodeId];
    if (stored == null) continue;
    visited = true;
    work += stored.inSeconds * (1 + step.rework) / step.crew;
  }
  return visited && yardstick > 0 ? work / yardstick : null;
}

/// Measures [orders] against [scope].
///
/// **A blank cell is a skip, not a hole.** §5.1 says a part that does not visit
/// a step simply has no time in that column, so a blank contributes nothing to
/// the numerator and the part is still measurable. Only a part with no time
/// anywhere in scope has no equivalence at all.
///
/// **Batch size multiplies the equivalence.** One takt slot releases one order
/// (§7.2), so an order of ten pieces genuinely loads the flow ten times as
/// hard as one of one — and lot sizing is exactly a lever this measure should
/// respond to (§7.6). With batch 1 throughout it reduces to the per-part
/// equivalence of §6.2.
Mm3Series computeMm3({
  required Mm3Scope scope,
  required List<DemandOrder> orders,
  required DemandTable table,
  required List<Mm3Step> steps,
}) {
  final inScope = scope.isWholeFlow
      ? steps
      : steps.where((s) => s.targetId == scope.targetId).toList();

  final partsById = {for (final part in table.parts) part.id: part};

  final perPart = <double?>[];
  final perSlot = <double?>[];
  for (final order in orders) {
    final part = partsById[order.partId];
    final each = part == null
        ? null
        : partEquivalence(table.times[part.id], inScope);
    perPart.add(each);
    perSlot.add(each == null ? null : each * order.batchSize);
  }

  final points = <Mm3Point>[];
  for (var i = 0; i < orders.length; i++) {
    final order = orders[i];

    double? average;
    if (i > 0 && i < orders.length - 1) {
      final window = [perSlot[i - 1], perSlot[i], perSlot[i + 1]];
      // Blank if any of the three is missing: a mean over two of them is a
      // different number wearing the same column heading.
      if (!window.contains(null)) {
        average = window.cast<double>().reduce((a, b) => a + b) / 3;
      }
    }

    points.add(
      Mm3Point(
        orderId: order.id,
        sequence: i,
        partNumber: partsById[order.partId]?.partNumber ?? '—',
        batchSize: order.batchSize,
        partEquivalence: perPart[i],
        slotLoad: perSlot[i],
        movingAverage: average,
      ),
    );
  }

  return Mm3Series(scope: scope, points: points);
}

/// The step the whole sequence holds for longest — what the scope selector opens
/// on (DESIGN.md §6.3). A bench is held for its work ÷ its crew (§7.5).
///
/// The busiest workcenter is where a lumpy sequence hurts first, so it is the one
/// worth showing before the user has chosen anything.
String? busiestTargetId({
  required List<DemandOrder> orders,
  required DemandTable table,
  required List<Mm3Step> steps,
}) {
  final work = <String, double>{};
  for (final order in orders) {
    for (final step in steps) {
      // **Read by the step, summed by the workcenter** (§9). The time belongs
      // to the node; the busiest *workcenter* is what this is looking for, so
      // two visits to one workcenter add up on it rather than competing.
      final stored = table.times[order.partId]?[step.nodeId];
      if (stored == null) continue;
      work[step.targetId] =
          (work[step.targetId] ?? 0) +
          stored.inSeconds * order.batchSize / step.crew;
    }
  }
  if (work.isEmpty) return null;
  return work.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}
