import 'sim_result.dart';

/// Where each workcenter sits down the page: the order the work happens in.
///
/// **A topological order over what the run observed, not an index into a step
/// list** (§8.9). Within one order the steps are a sequence, so every
/// consecutive pair says "this workcenter came before that one"; those pairs are
/// the only statement about the flow a stored run actually contains, and
/// sorting the workcenters to respect all of them is what puts the chart in
/// routing order.
///
/// **What this replaces, and why it had to go.** It used to take the earliest
/// *index* a workcenter reached in any order's step list. That works only while
/// every routing is the same length: a part that skips two steps reaches its
/// fourth workcenter at index 1, so a workcenter deep in one flow ties with a workcenter
/// early in another. On the real plant it tied TRN-08 with HBM-09 and DBR-02 with
/// HBM-12, and the tie fell through to the Queue table's busiest-first
/// ranking — which is a statement about load standing in for a statement about
/// sequence. §8.1 had just removed one such tie by deleting the phantom steps
/// that caused it; the drive of `0.1.0-2026-08-29a` found the next two the same
/// afternoon, which is the general defect the specific one was hiding.
///
/// Checked against the three studies' own flows on the live database: the index
/// order broke two of them and this breaks none.
///
/// **Cycles are removed before levelling, not tolerated during it** (§9.6).
/// Since §8.6 a routing may visit one workcenter twice, and that is a genuine
/// cycle: on the real plant 2D runs `HBM-09 → TRN-08 → HBM-09`, so each of the
/// two comes before the other. Relaxing over a cyclic graph does not settle —
/// it climbs until the pass cap and drags everything the cycle reaches up with
/// it. Driven, that read as `INS-03:36 TRN-08:36 DBR-02:37`, which is not an order
/// at all; five routings came out wrong where the acyclic version had none.
///
/// So a depth-first walk drops the edges that close a cycle, and the levels are
/// computed on what is left. One edge was dropped on the live plant, and 2B
/// and 2C came out exactly right.
///
/// **Which visit a revisited workcenter is drawn at is not decided here, and
/// cannot be.** It gets one row; `HBM-09 → TRN-08 → HBM-09` says it belongs both
/// above and below, and no single position honours both. The walk settles it
/// deterministically and the answer is stable for a given run, but it is a
/// choice rather than a fact — listed in §11 so the field can say which visit
/// it would rather read.
///
/// **A depth, not an order — and the difference is what keeps the Queue table
/// in the picture.** Workcenters with no routing relationship between them come
/// out at the same depth and stay tied, so `buildGanttChart`'s existing clause
/// still hands them to the ranking and the busier is drawn first. A
/// topological *sequence* would have numbered them all distinctly and taken
/// that decision away without anyone asking; on the live plant the ties that
/// survive are exactly the four cladding machines of one pool and the two
/// pairs of HBM workcenters that sit in parallel across studies.
///
/// Deterministic, as §4.4 requires: relaxation over a fixed graph reaches one
/// fixed point regardless of iteration order.
Map<String, int> routingRanks(SimRunResult result) {
  final byOrder = <String, List<SimOrderStep>>{};
  for (final step in result.steps) {
    byOrder.putIfAbsent(step.orderId, () => []).add(step);
  }

  final workcenters = <String>{};
  final after = <String, Set<String>>{};

  for (final steps in byOrder.values) {
    // `processStart` breaks a tie on `queueStart`, which §8.1 should have made
    // impossible — a step that ends where it starts is no longer a visit — but
    // a stored run made before it can still hold one, and an unstable sort here
    // would draw such a run differently on each open.
    steps.sort((a, b) {
      final byQueue = a.queueStart.compareTo(b.queueStart);
      if (byQueue != 0) return byQueue;
      return a.processStart.compareTo(b.processStart);
    });

    for (var i = 0; i < steps.length; i++) {
      workcenters.add(steps[i].workcenterId);
      if (i + 1 >= steps.length) continue;
      final from = steps[i].workcenterId;
      final to = steps[i + 1].workcenterId;
      // A workcenter immediately following itself is a two-unit stay, not a
      // precedence — and it would be a self-loop nothing could ever satisfy.
      if (from == to) continue;
      after.putIfAbsent(from, () => <String>{}).add(to);
    }
  }

  // **The cycles come out first.** A depth-first walk keeps every edge except
  // the ones pointing back at a workcenter already open on the stack — those are
  // exactly the edges that close a loop, and dropping them leaves a graph the
  // levels below can settle on. Roots and neighbours are taken in id order, so
  // one run always draws the same chart (§4.4).
  const white = 0, grey = 1, black = 2;
  final colour = {for (final workcenter in workcenters) workcenter: white};
  final forward = <String, Set<String>>{};
  final sorted = workcenters.toList()..sort();

  for (final root in sorted) {
    if (colour[root] != white) continue;
    colour[root] = grey;
    final stack = <(String, List<String>, int)>[
      (root, (after[root] ?? const <String>{}).toList()..sort(), 0),
    ];

    while (stack.isNotEmpty) {
      final (node, neighbours, index) = stack.removeLast();
      if (index >= neighbours.length) {
        colour[node] = black;
        continue;
      }
      stack.add((node, neighbours, index + 1));

      final next = neighbours[index];
      // Grey means it is still open above us: this edge closes a cycle.
      if (colour[next] == grey) continue;
      (forward[node] ??= <String>{}).add(next);
      if (colour[next] == white) {
        colour[next] = grey;
        stack.add((
          next,
          (after[next] ?? const <String>{}).toList()..sort(),
          0,
        ));
      }
    }
  }

  // **How deep in the flow, not what order to draw** — the distinction the
  // first attempt at this got wrong. A topological *sequence* gives every
  // workcenter a distinct number, which silently takes the decision away from the
  // Queue table: two workcenters with no routing relationship between them would
  // then be ordered by whatever the sort happened to yield rather than by which
  // of them queued more. A *level* leaves them equal and says so.
  //
  // Longest path from any source: a workcenter sits one below the deepest thing
  // that feeds it. Relaxed to a fixed point over the acyclic graph above, which
  // is what makes the fixed point exist.
  final ranks = {for (final workcenter in workcenters) workcenter: 0};
  for (var pass = 0; pass <= workcenters.length; pass++) {
    var moved = false;
    for (final entry in forward.entries) {
      for (final downstream in entry.value) {
        if (ranks[downstream]! < ranks[entry.key]! + 1) {
          ranks[downstream] = ranks[entry.key]! + 1;
          moved = true;
        }
      }
    }
    if (!moved) break;
  }

  return ranks;
}
