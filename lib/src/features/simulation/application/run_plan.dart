import 'sim_model.dart';
import 'theoretical_lead_time.dart';

/// Where a run begins and where it gives up (DESIGN.md §7.8).
class RunPlan {
  const RunPlan({
    required this.start,
    required this.lastNeedDate,
    this.startByStudy = const {},
  });

  /// The run's clock start — the **earliest** of [startByStudy], or null when
  /// no study has a costable first order.
  final DateTime? start;

  /// **Each study's own cold start**, keyed by study id (§7.8).
  ///
  /// A run may carry several studies and each is a line with its own flow, its
  /// own first order and its own need date. The run's clock has to begin
  /// somewhere, so [start] is the earliest of these — but a study whose own
  /// cold start is three months later does not release until then.
  ///
  /// This was collapsed to the minimum and every study was scheduled there. A
  /// study released three months early delivers three months early, so its
  /// float read as slack that did not exist and OTD was flattered; worse, its
  /// orders occupied **shared** workcenters for three months of simulated time
  /// they would never have been there, competing for capacity with the study
  /// that legitimately started. Measuring real contention is what a run is for
  /// (§7.7), so a multi-study run reported queueing that could not happen.
  final Map<String, DateTime> startByStudy;

  /// The furthest need date in the demand.
  final DateTime? lastNeedDate;

  /// Five times the horizon demand implies. A run that reaches this has been
  /// told, by its own numbers, that demand exceeds capacity.
  DateTime guardFrom(DateTime start) {
    final last = lastNeedDate;
    final horizon = last == null || !last.isAfter(start)
        ? const Duration(days: 365)
        : last.difference(start);
    return start.add(horizon * 5);
  }
}

/// Works out the cold start and the horizon without running anything.
RunPlan planRun({
  required List<SimStudy> studies,
  required Map<String, SimWorkcenter> workcenters,
}) {
  DateTime? start;
  DateTime? lastNeed;
  final byStudy = <String, DateTime>{};

  for (final study in studies) {
    for (final order in study.orders) {
      if (lastNeed == null || order.needDate.isAfter(lastNeed)) {
        lastNeed = order.needDate;
      }
    }

    // The first order of the sequence, not the earliest need date: the plant is
    // empty when the sequence starts, and it is the head that sets the offset.
    final first = study.orders.firstOrNull;
    final part = first == null ? null : study.parts[first.partId];
    if (first == null || part == null) continue;

    // **Which takt to walk the first order back at** (§7.9) — and this is the
    // one circularity the per-order takt leaves: the order takes the takt in
    // force when it opens, and when it opens is what this walk is computing.
    //
    // Broken the way §16.10 already breaks the same shape one level up: walk
    // from the need date, and if the start that produces sits under a different
    // takt, walk once more from there. **No third pass** — chasing a fixed
    // point across a boundary would let two takts argue over one order, which
    // is the mid-flight re-cadencing §18.3 rules out.
    var takt = study.taktKeyAt(first.needDate);
    var walked = coldStartDate(
      nodes: study.nodes,
      workcenters: workcenters,
      part: part,
      batchSize: first.batchSize,
      needDate: first.needDate,
      takt: takt,
    );
    if (walked == null) continue;

    // The study's own safety margin, on the wall clock (§7.8). Subtracted here
    // rather than inside the walk: the walk is the plan for one order and this
    // is a deliberate margin on top of it.
    var candidate = walked.subtract(study.startBuffer);

    final atStart = study.taktKeyAt(candidate);
    if (atStart != takt) {
      takt = atStart;
      final again = coldStartDate(
        nodes: study.nodes,
        workcenters: workcenters,
        part: part,
        batchSize: first.batchSize,
        needDate: first.needDate,
        takt: takt,
      );
      if (again != null) candidate = again.subtract(study.startBuffer);
    }

    // **And never before the material lands.** Starting earlier buys nothing:
    // §7.2 gates every release on `material date ≤ slot`, so slots opened ahead
    // of the delivery go out empty and the order waits anyway — the run simply
    // begins with a stretch of empty cadence it could not have used. Only the
    // first order's date matters here, because it is the one this offset is
    // walked back from.
    final material = first.materialDate;
    if (material != null && material.isAfter(candidate)) candidate = material;

    // Kept per study **and** folded into the run's clock start. The fold is
    // only for the clock: what each study releases from is its own entry.
    byStudy[study.id] = candidate;
    if (start == null || candidate.isBefore(start)) start = candidate;
  }

  return RunPlan(start: start, lastNeedDate: lastNeed, startByStudy: byStudy);
}
