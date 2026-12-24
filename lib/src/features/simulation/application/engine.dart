/// The discrete-event simulation (DESIGN.md §7).
///
/// A priority queue of timestamped events advanced in absolute time, with every
/// duration spent through the §4 calendar. Cost scales with events rather than
/// with horizon length, so a three-year study of five hundred orders is the
/// same work as a three-month one.
///
/// **Deterministic** (§4.4): the same inputs always produce the same output, so
/// two scenarios differ only by what was changed. Every ordering decision here
/// — which event fires first at a shared instant, which free workcenter takes a
/// pool's next order, which waiting order it takes — falls back to keys that
/// cannot tie.
///
/// Pure: no Drift, no widgets, no clock of its own. That is what lets it run on
/// a background isolate (§7.1) and be driven from a test in three lines.
library;

import 'engine_queues.dart';
import 'engine_result.dart';
import 'run_plan.dart';
import 'run_record.dart';
import 'sim_model.dart';
import 'sim_result.dart';
import 'step_cost.dart';

/// Runs [studies] against one shared model of the plant (§7.7).
///
/// [start] and [guard] default to §7.8: a cold start at the earliest order's
/// need date minus its theoretical lead time, and a guard at five times the
/// horizon demand implies.
SimRunResult runSimulation({
  required List<SimStudy> studies,
  required Map<String, SimWorkcenter> workcenters,
  DateTime? start,
  DateTime? guard,
  /// Carried through untouched, for §11.1's warning. The engine never reads
  /// it: past the horizon a schedule is simply carried forward, which is what
  /// `PeriodSchedule` already does, and the run's job is to say that happened
  /// rather than to behave differently.
  DateTime? scheduleHorizon,
  /// **Every workcenter with a schedule, not only the ones this run gave work to**
  /// — the set monthly capacity is written for (§10.2, phase 9).
  ///
  /// [workcenters] is what the routings reach, so capacity used to exist only
  /// where demand did and a workcenter nobody routed to was invisible rather than
  /// idle. This set is the plant's own answer to *who is open*, and the two are
  /// **unioned** rather than swapped: a workcenter can be routed to without a
  /// schedule of its own, and it keeps the rows it has always had.
  ///
  /// It is deliberately not folded into [workcenters], and the reason is
  /// [scheduleHorizon]: letting an unused workcenter into the *resource model*
  /// would drag the horizon back to wherever its schedule happens to stop and
  /// fire §11.1's warning on runs with nothing wrong with them. The horizon is
  /// computed over the workcenters the run **uses**; capacity is written for the
  /// workcenters that are **open**.
  ///
  /// Empty means *the run's own workcenters*, which is what a caller with no
  /// plant-wide view can honestly say.
  Map<String, SimWorkcenter> scheduledWorkcenters = const {},
}) {
  final plan = planRun(studies: studies, workcenters: workcenters);
  final from = start ?? plan.start;
  if (from == null) {
    return SimRunResult(
      start: DateTime.fromMillisecondsSinceEpoch(0),
      end: DateTime.fromMillisecondsSinceEpoch(0),
      guard: DateTime.fromMillisecondsSinceEpoch(0),
      steps: const [],
      orders: const [],
      emptySlots: const [],
      busyByWorkcenter: const {},
      openByWorkcenter: const {},
      abort: SimAbortReason.nothingToRun,
    );
  }

  // An explicit [start] moves the run's clock, and the studies **keep their
  // offsets from each other**: it says where the run begins, not that every
  // line begins together. With one study the shift is exactly [start], which is
  // what a caller overriding it means by it.
  final shift = plan.start == null
      ? Duration.zero
      : from.difference(plan.start!);
  final startByStudy = {
    for (final entry in plan.startByStudy.entries)
      entry.key: entry.value.add(shift),
  };

  return _Engine(
    studies: studies,
    workcenters: workcenters,
    scheduledWorkcenters: scheduledWorkcenters,
    start: from,
    startByStudy: startByStudy,
    guard: guard ?? plan.guardFrom(from),
    scheduleHorizon: scheduleHorizon,
  ).run();
}

class _Engine {
  _Engine({
    required this.studies,
    required this.workcenters,
    required this.start,
    required this.guard,
    required this.scheduleHorizon,
    this.scheduledWorkcenters = const {},
    this.startByStudy = const {},
  });

  final List<SimStudy> studies;
  final Map<String, SimWorkcenter> workcenters;

  /// The workcenters monthly capacity is written for. See `runSimulation`; empty
  /// falls back to [workcenters].
  final Map<String, SimWorkcenter> scheduledWorkcenters;

  final DateTime start;

  /// Where each study's first release slot falls (§7.8). A study absent from
  /// here — no costable first order — falls back to [start].
  final Map<String, DateTime> startByStudy;

  final DateTime guard;

  /// Carried, never read: §11.1's horizon is reported rather than obeyed.
  final DateTime? scheduleHorizon;

  final RunHeap<RunEvent> _queue = RunHeap((a, b) => a.compareTo(b));
  final Map<String, RunServer> _servers = {};

  /// Every lane the flows reach, by target.
  final Map<String, RunLane> _lanes = {};

  /// The lane in front of each study's pacemaker, by study id. Absent where the
  /// study names none, or one that is no longer in its flow.
  final Map<String, RunLane> _paceSetterLanes = {};

  /// Servers the next settle has to look at: the ones just freed, the ones
  /// whose shift just opened, and the ones a lane of theirs gained an order.
  ///
  /// **Nobody else can have anything to do.** An idle server that is not here
  /// had nothing waiting when it was last looked at, or was closed and has its
  /// wake booked.
  final Set<RunServer> _toVisit = {};

  /// Servers holding a finished order the lane ahead has no room for (§5.5).
  final Set<RunServer> _blocked = {};

  /// A full lane has given up an order since [_blocked] was last tried.
  bool _roomMade = false;

  /// Orders let into a lane so far, for [WaitingOrder.entered].
  int _entries = 0;

  /// What it has done so far, which is what the result is read off.
  final RunRecord _record = RunRecord();

  /// Orders currently in the flow, per study, for the CONWIP cap (§7.3).
  final Map<String, int> _open = {};

  /// How far down each study's sequence the releases have got.
  final Map<String, int> _head = {};

  /// The order a server is running, so a finish knows what it completed.
  final Map<String, WaitingOrder> _running = {};

  int _seq = 0;
  late DateTime _now = start;

  SimRunResult run() {
    for (final entry in workcenters.entries) {
      // One server per unit (§3.1). The id carries the index so a finish event
      // names the unit that finished rather than the workcenter it belongs to —
      // two units of one machine can be busy with different orders, and a
      // workcenter-keyed event could not say which had ended.
      final units = entry.value.units < 1 ? 1 : entry.value.units;
      for (var unit = 0; unit < units; unit++) {
        final id = '${entry.key}#$unit';
        _servers[id] = RunServer(id, entry.value);
      }
    }
    _layLanes();
    for (final study in studies) {
      _open[study.id] = 0;
      _head[study.id] = 0;
      for (final order in study.orders) {
        _record.released[order.id] = null;
        _record.delivered[order.id] = null;
      }
      // **Its own cold start, not the run's** (§7.8): the run's clock begins at
      // the earliest study's, and a later line waits for its own.
      if (study.orders.isNotEmpty) {
        _schedule(
          startByStudy[study.id] ?? start,
          RunEventKind.slot,
          study: study,
        );
      }
    }

    SimAbortReason? abort;

    while (!_queue.isEmpty) {
      final at = _queue.first.at;
      if (at.isAfter(guard)) {
        abort = SimAbortReason.horizonExceeded;
        break;
      }
      _now = at;

      // **Every event at this instant, then one settle.** Dispatching after
      // each event in turn would let the order whose arrival happened to be
      // processed first take a free workcenter, which makes the queue's
      // insertion order beat the rules in §7.4 — two studies releasing at the
      // same slot would ignore their priorities. An event handled here may
      // schedule another at the same instant (a finish moves an order straight
      // to the next step); that is picked up by this loop, not left for the
      // next.
      while (!_queue.isEmpty && _queue.first.at == at) {
        final event = _queue.removeFirst();
        switch (event.kind) {
          case RunEventKind.slot:
            _onSlot(event.study!);
          case RunEventKind.arrive:
            _onArrive(event.study!, event.order!, event.index!);
          case RunEventKind.finish:
            _onFinish(event.server!);
          case RunEventKind.wake:
            _toVisit.add(event.server!);
        }
      }

      _settle();
    }

    return buildRunResult(
      studies: studies,
      workcenters: workcenters,
      scheduledWorkcenters: scheduledWorkcenters,
      start: start,
      now: _now,
      guard: guard,
      scheduleHorizon: scheduleHorizon,
      servers: _servers.values,
      runLanes: _lanes.values,
      record: _record,
      abort: abort,
    );
  }

  /// Puts a lane in front of every target the flows name, and tells each server
  /// which of them it may pull from (§3.1, §5.5).
  ///
  /// The first step to name a target lays its lane. Every other step naming it
  /// carries the same queue and the same candidates, because both belong to the
  /// target.
  void _layLanes() {
    final serversOf = <String, List<RunServer>>{};
    for (final server in _servers.values) {
      (serversOf[server.workcenter.id] ??= []).add(server);
    }
    for (final study in studies) {
      for (final step in study.nodes) {
        final lane = _lanes.putIfAbsent(step.queue.targetId, () {
          final lane = RunLane(step.queue);
          for (final candidate in step.candidates) {
            for (final server in serversOf[candidate] ?? const <RunServer>[]) {
              lane.servers.add(server);
              server.lanes.add(lane);
            }
          }
          return lane;
        });
        if (step.id == study.paceSetterNodeId) {
          _paceSetterLanes[study.id] = lane;
        }
      }
    }
  }

  void _schedule(
    DateTime at,
    RunEventKind kind, {
    SimStudy? study,
    SimOrder? order,
    int? index,
    RunServer? server,
  }) => _queue.add(
    RunEvent(
      at,
      kind,
      _seq++,
      study: study,
      order: order,
      index: index,
      server: server,
    ),
  );

  // --- Release ---------------------------------------------------------------

  /// A release slot (§7.2): look at the **head of the sequence only**, release
  /// it or record the slot empty, and never reorder.
  void _onSlot(SimStudy study) {
    final head = _head[study.id]!;
    if (head >= study.orders.length) return;

    // **A slot landing where the line has no takt opens nothing** (§7.9.2), and
    // the check is here rather than only where the next slot is placed: an
    // interval measured inside a period can carry the slot past its end, so the
    // question has to be asked when the slot comes round rather than when it
    // was booked.
    //
    // Not an empty slot either (§18.5). An empty slot is one that came round
    // and went unused — the cadence was there and the order was not ready. Here
    // there is no cadence, so there was never a slot to spend.
    if (study.taktPeriods.isNotEmpty && study.taktAt(_now) == null) {
      final resumes = study.cadenceResumesAfter(_now);
      if (resumes == null) {
        _record.cadenceEnded[study.id] = _now;
      } else {
        _schedule(resumes, RunEventKind.slot, study: study);
      }
      return;
    }

    final order = study.orders[head];
    final cap = study.wipCap;
    final material = order.materialDate;

    if (material != null && material.isAfter(_now)) {
      _record.empties.add(
        SimEmptySlot(
          studyId: study.id,
          at: _now,
          reason: EmptySlotReason.awaitingMaterial,
        ),
      );
    } else if (cap != null && _open[study.id]! >= cap) {
      _record.empties.add(
        SimEmptySlot(
          studyId: study.id,
          at: _now,
          reason: EmptySlotReason.wipCap,
        ),
      );
    } else if (_gateIsFull(study, order, study.taktKeyAt(_now))) {
      // Nowhere to put it. Two lanes can say so, and both are places nothing
      // upstream can be blocked on behalf of: the lane at the head of the flow,
      // which has no workcenter behind it, and the pacemaker's, which is where
      // lean injects the schedule and therefore what the release is really
      // pulled by. §7.2's slots are strict, so the slot is spent rather than
      // deferred.
      _record.empties.add(
        SimEmptySlot(
          studyId: study.id,
          at: _now,
          reason: EmptySlotReason.laneFull,
        ),
      );
    } else {
      _head[study.id] = head + 1;
      _open[study.id] = _open[study.id]! + 1;
      _record.released[order.id] = _now;
      // **The takt it opened under, fixed here and never read again** (§7.9).
      _record.takt[order.id] = study.taktKeyAt(_now);
      _schedule(_now, RunEventKind.arrive, study: study, order: order, index: 0);
    }

    // The next slot comes whether this one was used or not — strict takt slots,
    // no skipping. Stop once the sequence is exhausted, so an idle plant does
    // not accumulate empty slots for orders that do not exist.
    if (_head[study.id]! < study.orders.length) {
      final next = _nextSlot(study);
      if (next == null) {
        // **The line has no takt from here on, so it opens nothing** (§7.9.2).
        // Not an empty slot: an empty slot is a slot that came round and went
        // unused, and there is no cadence left to bring one round.
        _record.cadenceEnded[study.id] = _now;
      } else {
        _schedule(next, RunEventKind.slot, study: study);
      }
    }
  }

  /// When this study's next release slot falls, or **null where its cadence has
  /// ended** (§7.9.2).
  ///
  /// The takt is read at the current instant rather than once at the start: a
  /// takt period says how often orders open *in it*, so a run crossing 1 April
  /// opens at one rate before and another after. An instant no period covers
  /// has no cadence at all — the study looks again at the start of the next
  /// period, and stops for good where there is none.
  ///
  /// **That is what a schedule running out already means one level down**,
  /// where `WorkcenterScheduleSpec` leaves a workcenter with no operators rather
  /// than carrying its last staffing forward.
  DateTime? _nextSlot(SimStudy study) {
    final interval = study.intervalAt(_now);
    if (interval == null) {
      // In a gap, or past the end. Resume at the next period's first day if the
      // line has one; the slot lands there rather than an interval past it,
      // because the new cadence starts when the period does.
      return study.cadenceResumesAfter(_now);
    }

    final calendar = workcenters[study.releaseCalendarId]?.calendar;
    if (calendar == null) return _now.add(interval);
    try {
      return calendar.advance(_now, interval);
    } on StateError {
      return _now.add(interval);
    }
  }

  // --- Movement --------------------------------------------------------------

  /// The queue in front of [step] (§5.5).
  RunLane _laneOf(SimStep step) => _lanes[step.queue.targetId]!;

  /// The first step [order] lands on when it is released — not necessarily
  /// node 0, since §8.1 skips the steps its part does not visit.
  int? _entry(SimStudy study, SimOrder order, SimTakt? takt) =>
      _nextStep(study, order, takt, 0);

  /// Whether a release has to be held back for want of room (§7.2, §5.5).
  ///
  /// **The pacemaker's lane as well as the entry lane.** Lean injects the
  /// schedule at the pacemaker, so the question "may another order start" is
  /// really "can the pacemaker take one" — and gating there makes the
  /// constraint govern the line directly rather than through a chain of blocked
  /// workcenters propagating backwards, which on cell 2B is four workcenters deep.
  /// The entry lane is checked too because nothing upstream of it can be
  /// blocked on its behalf.
  ///
  /// Both are no-ops on a lane with no capacity, which is every lane until
  /// someone types one.
  bool _gateIsFull(SimStudy study, SimOrder order, SimTakt? takt) {
    if (_entry(study, order, takt) case final first?
        when !_laneOf(study.nodes[first]).hasRoom) {
      return true;
    }
    return !(_paceSetterLanes[study.id]?.hasRoom ?? true);
  }

  /// The next step [order] must visit from [from] on, or null when it has
  /// finished the flow.
  ///
  /// Buffers still cost nothing to pass through (§2.12): what they cost is
  /// *room*, and that is charged by [RunLane.hasRoom] at the step they feed rather
  /// than as a delay here.
  ///
  /// **A step worth zero to this order is not a step it visits** (§8.1). Zero
  /// is what a part's routing records where it does not go through a workcenter —
  /// `SimulationRunSteps.processSeconds`' own doc says so — and the engine used
  /// to queue the order there anyway: it took a slot on the lane, occupied the
  /// workcenter for no time, and stored a step row. On a capped lane that slot is
  /// one a real order needed, and on the Gantt those rows pushed every workcenter
  /// behind them one place later, which is how HBM-12 came to be drawn above
  /// HBM-09 on a chart of a line that runs HBM-09 first.
  ///
  /// **Judged under [takt], because zero-ness is not a property of the step.**
  /// `orderWork` prefers `balancedWork[takt]` over the part's own figure, and
  /// §7.4's rebalance is free to empty a workcenter out of a routing at one takt
  /// and fill it at another (§7.9). So the takt an order opened under decides
  /// which steps it has, and it is fixed for that order's whole journey (§7.9).
  ///
  /// **A blank is a zero, since §9.7.** It used to be returned rather than
  /// skipped: null meant "the part is missing a figure it needs", [_admit]
  /// declined to admit the order, and the order never completed at all.
  ///
  /// That was overturned by the field on 2026-08-29, after §9 gave a flow a
  /// second visit to one workcenter and left fifteen parts to be told, one cell
  /// at a time, that they cost `00:00:00` there. *"If it is empty consider
  /// 0."*
  ///
  /// **What it costs is on record rather than hidden**: a time nobody typed and
  /// a step a part genuinely skips are now the same thing to the engine, so a
  /// forgotten cell no longer stops the run — it quietly takes the workcenter out
  /// of that part's routing, and every figure downstream is short by whatever
  /// should have been there. That was §11's *"one intolerable bug"* when the
  /// distinction was drawn; the field has weighed the typing against it and
  /// chosen. Listed in §11 so the trade is visible rather than inherited.
  int? _nextStep(SimStudy study, SimOrder order, SimTakt? takt, int from) {
    final part = study.parts[order.partId];
    for (var index = from; index < study.nodes.length; index++) {
      final work = study.nodes[index].orderWork(
        order.partId,
        part,
        batchSize: order.batchSize,
        takt: takt,
      );
      if (work != null && work > Duration.zero) return index;
    }
    return null;
  }

  void _onArrive(SimStudy study, SimOrder order, int from) {
    final index = _nextStep(study, order, _record.takt[order.id], from);

    if (index == null) {
      _deliver(study, order);
      return;
    }

    _admit(study, order, index);
  }

  /// Puts [order] into the queue in front of the step at [index].
  ///
  /// The caller has already established there is room; this is the write.
  void _admit(SimStudy study, SimOrder order, int index) {
    final step = study.nodes[index];
    final work = step.orderWork(
      order.partId,
      study.parts[order.partId],
      batchSize: order.batchSize,
      takt: _record.takt[order.id],
    );
    if (work == null) {
      // **Unreachable through [_nextStep], which skips a blank as a zero
      // (§9.7).** Kept as the guard it always was rather than removed: nothing
      // else may call this with a step the part has no figure for, and a
      // `null!` here would be a crash where this is a no-op.
      return;
    }

    _enqueue(
      WaitingOrder(
        study: study,
        order: order,
        nodeIndex: index,
        step: step,
        since: _now,
        work: work,
        lane: _laneOf(step),
      ),
    );
  }

  /// Stands [waiting] in its lane, and has every server that could take it
  /// looked at.
  void _enqueue(WaitingOrder waiting) {
    waiting.entered = _entries++;
    waiting.lane.orders.add(waiting);
    _toVisit.addAll(waiting.lane.servers);
  }

  void _deliver(SimStudy study, SimOrder order) {
    _record.delivered[order.id] = _now;
    _open[study.id] = _open[study.id]! - 1;
  }

  // --- Dispatch --------------------------------------------------------------

  /// Starts whatever can start now, until nothing more can.
  ///
  /// Free servers are tried in a deterministic order — least busy first, then
  /// by name — which is §3.1's pool tie-break: whichever member frees first
  /// takes the order, and a genuine tie goes to the least utilised.
  ///
  /// **Only the servers something has happened to** ([_toVisit]), so an event
  /// costs what it touches rather than the size of the plant (§14).
  void _settle() {
    while (_roomMade || _toVisit.isNotEmpty) {
      // **Unload before dispatching.** Taking an order out of a lane is what
      // makes room in it, so a workcenter blocked on that lane can move the moment
      // the pick happens — and it must be offered the space before the next
      // order is admitted, or a jam would clear only when something else
      // happened to arrive. Held in the same settle loop as dispatch so one
      // release can cascade back up a line of blocked workcenters at one instant.
      if (_roomMade) {
        _roomMade = false;
        _unloadBlocked();
      }

      final idle = _toVisit.where((s) => s.isIdle && !s.dead).toList()
        ..sort((a, b) {
          final busy = a.busy.compareTo(b.busy);
          if (busy != 0) return busy;
          final name = a.workcenter.name.compareTo(b.workcenter.name);
          if (name != 0) return name;
          // Two units of one workcenter share a name, so the id is what stops a
          // genuine tie between them being resolved by map order (§4.4).
          return a.id.compareTo(b.id);
        });
      _toVisit.clear();
      idle.forEach(_offerWork);
    }
  }

  /// Offers the room that has been made to whoever has been blocked longest
  /// (§5.5).
  ///
  /// **By [RunServer.blockedSince], then server id.** Several servers can be
  /// blocked on one lane and one slot frees for one of them. It used to go to
  /// whichever workcenter the plant happened to be loaded with first, so an
  /// order finished on Monday could be passed by one finished on Tuesday, and
  /// nothing on screen could say why (§4.4).
  void _unloadBlocked() {
    final longestFirst = _blocked.toList()
      ..sort((a, b) {
        final since = a.blockedSince!.compareTo(b.blockedSince!);
        return since != 0 ? since : a.id.compareTo(b.id);
      });
    for (final server in longestFirst) {
      _tryUnload(server, _running[server.id]!);
    }
  }

  /// Has an idle [server] take its next order, or book a wake for when its
  /// shift opens.
  void _offerWork(RunServer server) {
    final chosen = _pick(server);
    if (chosen == null) return;

    var window = server.window;
    if (window == null || !window.end.isAfter(_now)) {
      window = server.workcenter.calendar.openWindowFrom(_now);
      if (window == null) {
        // Never opens again — recorded once rather than rediscovered on
        // every pass.
        server.dead = true;
        return;
      }
      server.window = window;
    }

    final openAt = window.start;
    if (openAt.isAfter(_now)) {
      // Not open yet. Decide *then* rather than committing now, so an order
      // arriving overnight is not beaten to the shift by one that happened
      // to be queued first.
      if (server.wakeAt != openAt) {
        server.wakeAt = openAt;
        _schedule(openAt, RunEventKind.wake, server: server);
      }
      return;
    }

    _start(server, chosen);
  }

  /// The order this server takes next, by the rule of the lane it is taking it
  /// from (§5.5, §7.4).
  ///
  /// **The comparator comes from the queue, not from the machine.** A server may
  /// be a candidate for its own step and for a pool's, so it can face two
  /// queues; each is governed by the lane in front of *it*, and the two are
  /// compared only after their own rules have chosen a head.
  ///
  /// **Between two heads it is the rule all its lanes share, and arrival when
  /// they do not share one** ([RunServer.betweenHeads]). Under two rules neither may
  /// speak for the other's order, and an order that has waited longer is an
  /// answer both lanes can give.
  WaitingOrder? _pick(RunServer server) {
    WaitingOrder? best;
    for (final lane in server.lanes) {
      if (lane.orders.isEmpty) continue;
      final head = lane.orders.first;
      if (best == null || server.betweenHeads(head, best) < 0) best = head;
    }
    return best;
  }

  void _start(RunServer server, WaitingOrder waiting) {
    // [waiting] is the head of its lane: that is the only order [_pick] offers.
    if (!waiting.lane.hasRoom) _roomMade = true;
    waiting.lane.orders.removeFirst();

    final (:operators, :changeover, :labour, :labourBeforeRework, :occupancy) =
        stepCost(server, waiting, now: _now);

    final DateTime end;
    try {
      end = server.workcenter.calendar.advance(_now, occupancy);
    } on StateError {
      server.dead = true;
      _enqueue(waiting);
      return;
    }

    server
      ..busyUntil = end
      ..lastPartId = waiting.order.partId
      // The debt this order leaves behind, settled by whoever arrives next. It
      // replaces rather than accumulates: a workcenter holds one job's tooling, so
      // there is only ever one strip-down outstanding.
      ..teardownOwed = waiting.step
      ..busy += occupancy;
    _running[server.id] = waiting;

    _record.rowOfServer[server.id] = _record.rows.length;
    _record.rows.add(
      SimOrderStep(
        studyId: waiting.study.id,
        orderId: waiting.order.id,
        nodeId: waiting.step.id,
        workcenterId: server.workcenter.id,
        queueStart: waiting.since,
        processStart: _now,
        processEnd: end,
        changeoverIncurred: changeover > Duration.zero,
        // What it actually cost, not merely that it happened (§7.10). A bool
        // was enough while the answer was all-or-nothing; a repeat charged at a
        // percentage is neither incurred nor not, and this is the only place the
        // new rule can be checked against what it did.
        //
        // **For the whole crew** at an operator-paced workcenter (§7.5): the
        // setup holds the workcenter, and nobody on the crew can start the next
        // order until it is over. So it spends that time once per person, which
        // is the unit `processSeconds` and the capacity are both in. `occupancy`
        // above counts it once.
        changeoverSeconds: (changeover * operators).inSeconds,
        processSecondsBeforeRework: labourBeforeRework.inSeconds,
        // And what the work itself cost, which is the half §7.4 moves and the
        // one an elapsed span cannot be read back into (v21). **In labour
        // hours** since v30 — see `labour` above.
        processSeconds: labour.inSeconds,
        // The lane it was pulled out of, so the run can say where it stood
        // without joining back to a flow that may have been edited (§7.10).
        laneNodeId: waiting.lane.queue.targetId,
      ),
    );

    _schedule(end, RunEventKind.finish, server: server);
  }

  /// A server has finished. It puts the order down if it can, and holds it if
  /// it cannot (§5.5).
  void _onFinish(RunServer server) => _tryUnload(server, _running[server.id]!);

  /// Moves the order a server has finished on to its next queue, or blocks.
  ///
  /// **Blocking is after service**, which is not a simplification but the
  /// physical case: a workcenter cannot know whether the lane ahead will have room
  /// until it has something to put down. So it finishes, and then waits — and
  /// while it waits it is neither idle nor working, which is what carries the
  /// jam backwards up the line.
  void _tryUnload(RunServer server, WaitingOrder waiting) {
    final study = waiting.study;
    final next = _nextStep(
      study,
      waiting.order,
      _record.takt[waiting.order.id],
      waiting.nodeIndex + 1,
    );

    // Nothing ahead: the flow is finished and the customer is an unlimited
    // sink, so the last workcenter can never block. That is also why a linear
    // spine cannot deadlock — the head of the chain always drains (§5.1).
    if (next != null && !_laneOf(study.nodes[next]).hasRoom) {
      server.blockedSince ??= _now;
      _blocked.add(server);
      return;
    }

    if (server.blockedSince case final since?) {
      final held = _now.difference(since);
      server.blocked += held;
      server.blockedSince = null;
      _blocked.remove(server);
      _record.recordHeld(server, held);
    }

    _running.remove(server.id);
    _record.rowOfServer.remove(server.id);
    server.busyUntil = null;
    _toVisit.add(server);

    if (next == null) {
      _deliver(study, waiting.order);
    } else {
      _admit(study, waiting.order, next);
    }
  }
}
