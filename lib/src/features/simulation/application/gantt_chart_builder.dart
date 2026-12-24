import 'gantt_chart.dart';
import 'routing_ranks.dart';
import 'run_metrics.dart';
import 'sim_result.dart';

/// What a lane band is called, given the lane the run stored (#5, v27).
///
/// **A callback, because the caption is localized and this file is pure.** Since
/// v27 a new run stores no lane name: the caption is `<type> · <target>`, both
/// halves of which the run already copies in — the lane's `rule` and the
/// workcenter's name — so it is derived at render and reads in the reader's own
/// language. Runs stored before v27 carry the name that was typed, and the
/// default below draws it.
typedef GanttLaneCaption = String Function(SimLane lane);

/// The fallback: what the run stored, or a stand-in where nothing was.
///
/// Kept so `buildGanttChart` still has one argument in a test and in any caller
/// that predates v27's caption.
String _storedLaneName(SimLane lane) => lane.name ?? _unnamedLane;

/// Resolves [result] into rows and bars, using [metrics] for the orders they
/// are drawn in and the order they are drawn in.
///
/// **One chart for the whole run, all studies together** — deliberately the
/// opposite of §8.5's per-study sectioning, and for a stated reason: the plan's
/// rows are orders and an order belongs to one line, but a workcenter is shared.
/// Splitting per study would draw a workcenter idle during hours it was in fact
/// running another study's order, which is the one thing §7.7 exists to model.
///
/// A step whose order or part the run cannot name is dropped. It cannot happen
/// through `loadRun`, where the steps, the orders and the metrics are three
/// readings of the same stored run — but a bar that cannot be labelled is a bar
/// nothing can be said about, and drawing it anonymously would be worse than
/// leaving the row a little short.
GanttChart buildGanttChart({
  required SimRunResult result,
  required RunMetrics metrics,
  bool includeLanes = true,
  GanttLaneCaption laneCaption = _storedLaneName,
}) {
  final parts = <GanttPart>[
    for (var i = 0; i < metrics.parts.length; i++)
      GanttPart(
        partId: metrics.parts[i].partId,
        partNumber: metrics.parts[i].partNumber,
        studyId: metrics.parts[i].studyId,
        colourIndex: i,
      ),
  ];
  final partsById = {for (final part in parts) part.partId: part};
  final ordersById = {for (final order in result.orders) order.orderId: order};

  var start = result.start;
  var end = result.end;
  final byWorkcenter = <String, List<GanttBar>>{};

  for (final step in result.steps) {
    final outcome = ordersById[step.orderId];
    final part = outcome == null ? null : partsById[outcome.partId];
    if (outcome == null || part == null) continue;

    byWorkcenter
        .putIfAbsent(step.workcenterId, () => [])
        .add(
          GanttBar(
            orderId: step.orderId,
            // 1-based, as `ProductionPlanRow.orderNumber` is, so the hover card and
            // the plan name one order the same way.
            orderNumber: outcome.sequence + 1,
            studyId: step.studyId,
            part: part,
            start: step.processStart,
            end: step.processEnd,
            wait: step.wait,
            changeover: step.changeoverIncurred,
            process: step.process,
          ),
        );

    if (step.processStart.isBefore(start)) start = step.processStart;
    if (step.processEnd.isAfter(end)) end = step.processEnd;
  }

  // **What a lane feeds, and what a header labels, is the group** — the pool
  // where the workcenter ran in one (§3.1), the workcenter itself otherwise. Read off
  // the metrics, which read it off the run, so a plant re-pooled since cannot
  // move a band (§7.10).
  final groupOf = {
    for (final workcenter in metrics.workcenters)
      workcenter.workcenterId: workcenter.poolId ?? workcenter.workcenterId,
  };

  // Down the page in the order the work happens, with the Queue table's
  // ranking left to break ties.
  final flow = routingRanks(result);

  // **A group sorts where its busiest member would have sorted.** Each takes
  // the earliest routing rank and the best Queue rank any of its members has —
  // so a pool cannot be split by one machine also appearing later in the flow,
  // and an ungrouped workcenter is its own group and lands exactly where it always
  // did. Ranking a group by its name instead would have been simpler and would
  // have thrown away the Queue table's order for every workcenter that is not in
  // a pool.
  final groupFlow = <String, int>{};
  final groupQueue = <String, int>{};
  for (var i = 0; i < metrics.workcenters.length; i++) {
    final workcenter = metrics.workcenters[i];
    final group = groupOf[workcenter.workcenterId]!;
    final rank = flow[workcenter.workcenterId] ?? _unrouted;
    if (rank < (groupFlow[group] ?? _unrouted)) groupFlow[group] = rank;
    groupQueue[group] = groupQueue[group] ?? i;
  }

  final ordered =
      [
        for (var i = 0; i < metrics.workcenters.length; i++)
          (workcenter: metrics.workcenters[i], queueRank: i),
      ]..sort((a, b) {
        final groupA = groupOf[a.workcenter.workcenterId]!;
        final groupB = groupOf[b.workcenter.workcenterId]!;
        final byFlow = (groupFlow[groupA] ?? _unrouted).compareTo(
          groupFlow[groupB] ?? _unrouted,
        );
        if (byFlow != 0) return byFlow;
        // Two groups can share a routing rank — a step on a pool and a step on
        // a lone workcenter at one position — and their members must not
        // interleave, or a header would sit above a machine belonging to the
        // other. Ordered by the Queue ranking rather than by name, which is
        // what keeps this identical to the old two-clause sort wherever no
        // pool is involved.
        final byGroup = (groupQueue[groupA] ?? 0).compareTo(
          groupQueue[groupB] ?? 0,
        );
        // The Queue table's own order underneath, which is what keeps a pool's
        // three machines — all at one position in the routing — in the same
        // order twice running, and puts the busiest of them first.
        return byGroup != 0 ? byGroup : a.queueRank.compareTo(b.queueRank);
      });

  final workcenters = <GanttRow>[];
  for (final entry in ordered) {
    final bars = byWorkcenter[entry.workcenter.workcenterId];
    if (bars == null) continue;

    bars.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      // Order id last, so a workcenter handed two bars starting in the same
      // second draws them the same way twice running.
      return byStart != 0 ? byStart : a.orderId.compareTo(b.orderId);
    });

    // The topmost sub-row free when each bar starts. One unit re-uses slot 0
    // throughout, which is what keeps every single-unit workcenter drawn exactly
    // as it was before §3.2 gave a workcenter more than one.
    final freeAt = <DateTime>[];
    final placed = <GanttBar>[];
    for (final bar in bars) {
      var slot = freeAt.indexWhere((free) => !free.isAfter(bar.start));
      if (slot < 0) {
        slot = freeAt.length;
        freeAt.add(bar.end);
      } else {
        freeAt[slot] = bar.end;
      }
      placed.add(bar.atSlot(slot));
    }

    workcenters.add(
      GanttRow(
        workcenterId: entry.workcenter.workcenterId,
        name: entry.workcenter.name,
        bars: placed,
        depth: freeAt.isEmpty ? 1 : freeAt.length,
        poolId: entry.workcenter.poolId,
        poolName: entry.workcenter.poolName,
      ),
    );
  }

  // The lane bands are what makes the chart read as a queue; without them it
  // reads as a flow, which is the other thing a reader comes to it for. The
  // toggle is a view control, so it is a parameter here rather than a second
  // chart — `barAt`, the hover card and the floored-bar count all follow from
  // the rows and need to know nothing about it.
  final lanes = includeLanes
      ? _laneRows(
          result: result,
          partsById: partsById,
          ordersById: ordersById,
          groupOf: groupOf,
          laneCaption: laneCaption,
          poolNameOf: {
            for (final workcenter in metrics.workcenters)
              if (workcenter.poolId != null && workcenter.poolName != null)
                workcenter.poolId!: workcenter.poolName!,
          },
        )
      : const <String, List<GanttLaneRow>>{};

  // **Emitted a group at a time.** A pool's members sit under one header, the
  // lanes that feed the pool are drawn once above them rather than once per
  // machine, and a workcenter standing on its own draws exactly as it always did.
  final rows = <GanttBand>[];
  var group = _noGroup;
  for (final workcenter in workcenters) {
    final key = groupOf[workcenter.workcenterId]!;
    if (key == group) {
      rows.add(workcenter);
      continue;
    }
    group = key;

    // **No heading band.** A pool used to get a row of its own above its
    // machines, and it read as a lane rather than as a label — a band with
    // nothing in it, between the axis and the first thing that had bars. The
    // pool travels on the rows instead: every member and every lane feeding it
    // is labelled `Cladding pool · CLD-05`, so what belongs together says so without
    // a band that belongs to nothing.
    //
    // The lanes come first: an order stands in the lane and is then taken by
    // the workcenter, so upstream is up the page.
    rows.addAll(lanes[key] ?? const []);
    rows.add(workcenter);
  }

  return GanttChart(rows: rows, parts: parts, start: start, end: end);
}

/// No group has been opened yet. A sentinel rather than null, so the first
/// workcenter always opens one and the loop has no special first case.
const _noGroup = '';

/// Each lane's band, keyed by the workcenter whose row it is drawn above.
///
/// **The lane is placed by the step it feeds, not by its stored position.**
/// `SimLane.position` is a place on one study's spine, and the chart merges
/// every study into one set of workcenter rows (§7.7) — so a spine position cannot
/// be turned into a row index without the very join to the flow §7.10 forbids.
/// What the run does keep is which lane each step waited in, and `routingRanks`
/// already places the workcenters; a lane therefore goes directly above the
/// workcenter its own visits were pulled into.
///
/// A lane no step ever names is **dropped rather than guessed at**. It means no
/// order passed that point, so the run holds nothing that says where it sat.
/// Drawing it at an invented position would put a band between two workcenters it
/// may never have joined, which is worse than a chart that shows only the
/// buffers the run can actually place.
///
/// **Keyed by the group a lane feeds, and a group can have several.** A lane
/// feeds a *step*, and a step may target a pool — so the band belongs above the
/// pool's header rather than above whichever member happened to pull the first
/// order out of it, which is what made one machine look detached from its
/// siblings.
///
/// And the value is a list, because two studies can both step on one pool with
/// a lane of their own in front (§7.7). This was a `Map<String, GanttLaneRow>`
/// keyed by workcenter, so the second lane silently overwrote the first and one
/// FIFO band vanished from the chart with nothing on screen saying so — the
/// defect the field reported as *"CLD-05 out of the CLD pool with two FIFOs"*.
Map<String, List<GanttLaneRow>> _laneRows({
  required SimRunResult result,
  required Map<String, GanttPart> partsById,
  required Map<String, SimOrderOutcome> ordersById,
  required Map<String, String> groupOf,
  required GanttLaneCaption laneCaption,
  required Map<String, String> poolNameOf,
}) {
  if (result.lanes.isEmpty) return const {};

  final laneById = {for (final lane in result.lanes) lane.nodeId: lane};

  // Where each lane's orders went next, and every stay in it.
  final feeds = <String, String>{};
  final stays =
      <
        String,
        List<({DateTime from, DateTime to, String orderId, bool open})>
      >{};

  for (final step in result.steps) {
    final laneId = step.laneNodeId;
    if (laneId == null || !laneById.containsKey(laneId)) continue;
    // The group rather than the machine. Every step out of one lane feeds one
    // step of one study, so its candidates are one pool or one workcenter — the
    // group is the same whichever member happened to take this order, which is
    // what makes `putIfAbsent` safe here where taking the first workcenter was
    // not.
    feeds.putIfAbsent(
      laneId,
      () => groupOf[step.workcenterId] ?? step.workcenterId,
    );
    stays.putIfAbsent(laneId, () => []).add((
      from: step.queueStart,
      to: step.processStart,
      orderId: step.orderId,
      open: false,
    ));
  }

  // Orders the guard caught mid-wait leave no step, and dropping them would
  // draw the lane emptiest exactly when a jam is the finding.
  for (final open in result.openLaneVisits) {
    if (!laneById.containsKey(open.laneNodeId)) continue;
    stays.putIfAbsent(open.laneNodeId, () => []).add((
      from: open.enteredAt,
      to: result.end,
      orderId: open.orderId,
      open: true,
    ));
  }

  final rows = <String, List<GanttLaneRow>>{};
  // In lane-node order, so two studies' bands above one pool are stacked the
  // same way twice running rather than following whatever order the steps
  // happened to arrive in.
  final byGroup = feeds.entries.toList()
    ..sort((a, b) {
      final byTarget = a.value.compareTo(b.value);
      return byTarget != 0 ? byTarget : a.key.compareTo(b.key);
    });
  for (final entry in byGroup) {
    final lane = laneById[entry.key]!;
    final held = stays[entry.key] ?? const [];

    final visits = _stackVisits(
      held,
      lane: lane,
      partsById: partsById,
      ordersById: ordersById,
    );

    // An uncapped lane's depth is how full it actually got — an observation,
    // which §5.5 is careful to say is not a rule. A capped one is drawn at its
    // capacity whether or not it ever filled, because the empty slots are the
    // headroom and hiding them would make every capped lane look full.
    final deepest = visits.fold(
      0,
      (most, v) => v.slot + 1 > most ? v.slot + 1 : most,
    );
    final wanted = lane.capacity ?? deepest;
    final depth = wanted.clamp(1, GanttMetrics.maxLaneDepth);

    // Appended rather than assigned: a group fed by two lanes keeps both.
    rows
        .putIfAbsent(entry.value, () => [])
        .add(
          GanttLaneRow(
            laneNodeId: lane.nodeId,
            name: laneCaption(lane),
            poolName: poolNameOf[entry.value],
            capacity: lane.capacity,
            depth: depth,
            visits: visits,
          ),
        );
  }
  return rows;
}

/// A buffer that was never labelled. Named rather than blank, so the frozen
/// label column does not have a nameless band in it.
const _unnamedLane = 'Buffer';

/// Assigns each stay the topmost slot no overlapping stay is using.
///
/// The classic greedy pass over intervals sorted by arrival: a lane holding
/// three orders at once uses three slots, and one holding them one after
/// another re-uses the first. A capped lane can never need more slots than its
/// capacity, because the engine did not let more in — so the stack fits the
/// band by construction rather than by clamping, and a slot past the drawn
/// depth means an **uncapped** lane deeper than [GanttMetrics.maxLaneDepth].
List<GanttLaneVisit> _stackVisits(
  List<({DateTime from, DateTime to, String orderId, bool open})> stays, {
  required SimLane lane,
  required Map<String, GanttPart> partsById,
  required Map<String, SimOrderOutcome> ordersById,
}) {
  final sorted = [...stays]
    ..sort((a, b) {
      final byArrival = a.from.compareTo(b.from);
      return byArrival != 0 ? byArrival : a.orderId.compareTo(b.orderId);
    });

  // When each slot next falls free.
  final freeAt = <DateTime>[];
  final visits = <GanttLaneVisit>[];

  for (final stay in sorted) {
    final outcome = ordersById[stay.orderId];
    final part = outcome == null ? null : partsById[outcome.partId];
    if (outcome == null || part == null) continue;

    var slot = freeAt.indexWhere((free) => !free.isAfter(stay.from));
    if (slot < 0) {
      slot = freeAt.length;
      freeAt.add(stay.to);
    } else {
      freeAt[slot] = stay.to;
    }

    visits.add(
      GanttLaneVisit(
        orderId: stay.orderId,
        orderNumber: outcome.sequence + 1,
        // **The order's study, not the lane's.** A queue belongs to the workcenter
        // it stands in front of since v19 (§7.3), so a lane shared by two
        // studies carries the id of only one of them (§16.20) — and the hover
        // card, which names the study on a multi-study run, would have named the
        // wrong one for every order the other study put in that queue. A bar
        // takes its study from its step; a stay now takes it from the same
        // place a bar does.
        studyId: outcome.studyId,
        part: part,
        entered: stay.from,
        left: stay.to,
        slot: slot,
        open: stay.open,
      ),
    );
  }
  return visits;
}

/// A workcenter nothing routed through, which sorts last.
const _unrouted = 1 << 30;
