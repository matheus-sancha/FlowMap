import 'package:drift/drift.dart';

import '../../../app/build_info.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../application/run_metrics.dart';
import '../application/sim_assembly.dart' show simWorkcenterPools;
import '../application/sim_model.dart';
import '../application/sim_result.dart';
import 'stored_run.dart';

/// Where a run is kept, and what it comes back as (DESIGN.md §7.10).
///
/// A run is written **whole, in one transaction**, and read back as the same
/// [SimRunResult] the engine produced plus the [RunMetrics] it reported at the
/// time. That round trip is the point: everything a report asks later — order
/// Gantts, queue histories, bottleneck evidence, "why was PN2 late" — is a
/// query over these rows rather than another run.
///
/// The snapshot columns (study names, part numbers, workcenter names, each order's
/// theoretical lead time) are what keep that true after the plant beneath the
/// run is edited. Nothing here joins back to a study, a part or a workcenter.
class SimulationRunsRepository {
  SimulationRunsRepository(this._db);

  final AppDatabase _db;

  /// The project's runs, newest first, each with what its workcenters dispatched
  /// by (§7.3).
  ///
  /// Ties break by id. Dates are stored to the second, the convention the rest
  /// of the schema uses, so two runs made inside one second would otherwise
  /// come back in whatever order the database felt like — and a list that
  /// reorders itself between rebuilds is the kind of thing a user reports as a
  /// bug in the run itself.
  ///
  /// **The workcenters come with the list rather than on demand.** The history
  /// menu labels every row with its queue type, so a per-run query would be one
  /// query per menu item; this is one row per workcenter per run, which on the real
  /// database is 35 runs of about ten. Reading them here is also what lets the
  /// menu row and the run header be folded by the same code — a menu saying
  /// `FIFO` over a header saying `mixed` is exactly the disagreement §12.6 is
  /// about.
  Stream<List<RunListing>> watchRuns(String projectId) {
    final workcenters = _db.simulationRunWorkcenters;
    final studies = _db.simulationRunStudies;
    final query =
        _db.select(_db.simulationRuns).join([
            leftOuterJoin(
              workcenters,
              workcenters.runId.equalsExp(_db.simulationRuns.id),
            ),
            // The studies a run covered, by the names they ran under: a run is
            // named by them and its date (drive, 2026-09-13), and Compare finds
            // each study's latest run here.
            leftOuterJoin(
              studies,
              studies.runId.equalsExp(_db.simulationRuns.id),
            ),
          ])
          ..where(_db.simulationRuns.documentId.equals(projectId))
          ..orderBy([
            OrderingTerm(
              expression: _db.simulationRuns.createdAt,
              mode: OrderingMode.desc,
            ),
            OrderingTerm(expression: _db.simulationRuns.id),
            OrderingTerm(expression: workcenters.name),
          ]);

    return query.watch().map((rows) {
      // Grouped in the order the join produced, so the newest-first ordering
      // above is the ordering that comes out.
      final headers = <String, SimulationRun>{};
      final byRun = <String, List<({String name, DispatchRule rule})>>{};
      final covered = <String, List<RunListingStudy>>{};
      // The two joins multiply: one row per (workcenter × study), so a workcenter or a
      // study is seen once per row of the other and has to be counted once.
      final seenWorkcenters = <String, Set<String>>{};
      final seenStudies = <String, Set<String>>{};
      for (final row in rows) {
        final header = row.readTable(_db.simulationRuns);
        headers[header.id] = header;
        final queues = byRun.putIfAbsent(header.id, () => []);
        final workcenter = row.readTableOrNull(workcenters);
        if (workcenter != null &&
            (seenWorkcenters[header.id] ??= {}).add(workcenter.workcenterId)) {
          final rule = _workcenterRule(workcenter.queueType, header.dispatch);
          if (rule != null) queues.add((name: workcenter.name, rule: rule));
        }
        final study = row.readTableOrNull(studies);
        if (study != null &&
            (seenStudies[header.id] ??= {}).add(study.studyId)) {
          (covered[header.id] ??= []).add((
            id: study.studyId,
            name: study.name,
            cellName: study.productionCellName,
            lineName: study.productionLineName,
          ));
        }
      }
      return [
        for (final entry in headers.entries)
          (
            run: entry.value,
            queues: RunQueues(byRun[entry.key] ?? const []),
            studies: covered[entry.key] ?? const [],
          ),
      ];
    });
  }

  Future<void> deleteRun(String runId) =>
      (_db.delete(_db.simulationRuns)..where((r) => r.id.equals(runId))).go();

  /// Stores a finished run, returning its id.
  ///
  /// [studies] and [workcenters] are the ones the run was given — read here
  /// only to copy the names before the plant they describe can change.
  ///
  /// [onStoring] is handed the run as [loadRun] would give it back, so whoever
  /// made it need not read it. **Before the rows are written**, because writing
  /// them is what puts the run in [watchRuns], and a caller watching that list
  /// has to know the run by then.
  Future<String> saveRun({
    required String projectId,
    required SimRunResult result,
    required List<SimStudy> studies,
    /// **Identity for every workcenter the result mentions**, which since phase 9
    /// is wider than the resource model: a scheduled workcenter the routings never
    /// reach has capacity rows and must still be stored under its own name and
    /// type, or §10.2's grid draws a uuid. Pass the union.
    required Map<String, SimWorkcenter> workcenters,
    void Function(StoredRun run)? onStoring,
  }) async {
    final runId = newId();
    final partNumbers = {
      for (final study in studies)
        for (final part in study.parts.values) part.id: part.partNumber,
    };
    final descriptions = {
      for (final study in studies)
        for (final part in study.parts.values)
          if (part.description != null) part.id: part.description!,
    };
    // What §8.5's plan needs and the result does not carry: the engine reports
    // outcomes per order id, and the order's own batch and dates live on the
    // input it was built from.
    final ordersById = {
      for (final study in studies)
        for (final order in study.orders) order.id: order,
    };
    // Which pool each workcenter was dispatched through, resolved now rather than
    // joined later: the plant can be re-grouped tomorrow and this run has to
    // keep saying what it observed (§7.10).
    final pools = simWorkcenterPools(studies);
    // The queue each workcenter dispatched by, copied in for the same reason
    // (§7.10): the queue lives on the project and can be retuned tomorrow, and
    // a run that read it back would silently change what it claims to have
    // done. Keyed by workcenter rather than by target, because that is what the
    // row is — a pool's members all carry the pool's queue. A workcenter that
    // stands behind two queues reports the first a study names, as a lane does.
    final queues = <String, SimQueue>{};
    for (final study in studies) {
      for (final step in study.nodes) {
        for (final candidate in step.candidates) {
          queues.putIfAbsent(candidate, () => step.queue);
        }
      }
    }

    final rows = _RunRows(
      header: SimulationRun(
        id: runId,
        documentId: projectId,
        // **Written empty, because a run no longer has one rule** (§7.3).
        // The column is `NOT NULL` and stays on the schema so the runs
        // made before v19 keep the rule they really were made with; empty
        // parses to no rule, so it contributes nothing to the fold in
        // [_workcenterRule] and every workcenter of a v19 run speaks for itself.
        // Widening it to nullable would rebuild the table, which §16.11
        // is the record of the cost of.
        dispatch: '',
        runStart: _toSecond(result.start),
        runEnd: _toSecond(result.end),
        guard: _toSecond(result.guard),
        abortReason: result.abort?.name,
        scheduleHorizon: _toSecondOrNull(result.scheduleHorizon),
        // **Which build made it** (#24). `kBuildLabel` is what the
        // diagnostics header and both exports already stamp, so a run, a
        // file and a log all name the build the same way. Null is
        // reserved for runs made before this column existed.
        appVersion: kBuildLabel,
        createdAt: _toSecond(DateTime.now()),
      ),
      studies: [
        for (final study in studies)
          SimulationRunStudy(
            runId: runId,
            studyId: study.id,
            name: study.name,
            // The interval at this study's **first release** (§7.9). It was
            // the whole run's cadence until an order took the takt in force
            // when it opened; what a run spanning a change actually ran at is
            // read off its orders now.
            releaseSeconds: study.releaseInterval.inSeconds,
            releaseCalendarId: study.releaseCalendarId,
            // The takt as typed, beside the interval it resolved to (§7.7.2)
            // — the one it first released at, and the schedule it came from
            // may be edited tomorrow, which is why it is copied not joined.
            taktValue: study.taktValue,
            taktUnit: study.taktUnit?.name,
            // When it stops being that figure — the boundary this run
            // crossed, since §7.9 made the engine act on it (§7.7.3).
            nextTaktChange: _toSecondOrNull(study.nextTaktChange),
            // And where its cadence ran out, if it did (§7.9.2). Absent for
            // every study that released its whole sequence.
            cadenceEndedAt: _toSecondOrNull(
              result.cadenceEndedByStudy[study.id],
            ),
            // Copied in so a run can still say why it began where it did
            // after the study's buffer is changed (§7.10).
            startBufferDays: study.startBuffer.inDays,
            wipCap: study.wipCap,
            // Where it sat in the plant, so §12.1's cell and line filters can
            // read a stored run rather than joining to a study that may have
            // moved since (§7.10). Id and name both: the id survives a rename
            // and the name survives a deletion.
            productionCellId: study.productionCellId,
            productionCellName: study.productionCellName,
            productionLineId: study.productionLineId,
            productionLineName: study.productionLineName,
          ),
      ],

      orders: [
        for (final order in result.orders)
          SimulationRunOrder(
            runId: runId,
            studyId: order.studyId,
            orderId: order.orderId,
            sequence: order.sequence,
            partId: order.partId,
            partNumber: partNumbers[order.partId] ?? order.partId,
            customerProject: ordersById[order.orderId]?.customerProject,
            partDescription: descriptions[order.partId],
            batchNumber: ordersById[order.orderId]?.batchNumber,
            batchSize: ordersById[order.orderId]?.batchSize,
            materialDate: _toSecondOrNull(
              ordersById[order.orderId]?.materialDate,
            ),
            needDate: _toSecond(order.needDate),
            released: _toSecondOrNull(order.released),
            delivered: _toSecondOrNull(order.delivered),
            // **The takt it opened under** (§7.9, v22) — the cause of which
            // v21's `process_seconds` is the effect. Null where it never
            // opened, which is the same blank as every other figure an
            // unreleased order has nothing to say about.
            taktValue: order.taktValue,
            taktUnit: order.taktUnit?.name,
            theoreticalSeconds:
                result.theoreticalByOrder[order.orderId]?.inSeconds,
          ),
      ],

      steps: [
        for (final step in result.steps)
          SimulationRunStep(
            runId: runId,
            studyId: step.studyId,
            orderId: step.orderId,
            nodeId: step.nodeId,
            workcenterId: step.workcenterId,
            queueStart: _toSecond(step.queueStart),
            processStart: _toSecond(step.processStart),
            processEnd: _toSecond(step.processEnd),
            changeoverIncurred: step.changeoverIncurred,
            changeoverSeconds: step.changeoverSeconds,
            processSeconds: step.processSeconds,
            // The same work before rework, so §10.3 can draw the two as
            // separate segments of one bar (§10.2).
            processSecondsBeforeRework: step.processSecondsBeforeRework,
            // The lane it was pulled out of, and how long the workcenter then
            // stood holding it (§5.5). Both are read back below, and a column
            // written by nobody is the failure §1.5 found once already.
            laneNodeId: step.laneNodeId,
            blockedSeconds: step.blocked.inSeconds,
          ),
      ],

      emptySlots: [
        for (final slot in result.emptySlots)
          SimulationRunEmptySlot(
            runId: runId,
            studyId: slot.studyId,
            slotAt: _toSecond(slot.at),
            reason: slot.reason.name,
          ),
      ],

      // Every workcenter in the model, not only the ones an order reached: a
      // workcenter that sat idle all run is evidence too, and its open time is
      // the denominator that says so.
      workcenters: [
        for (final entry in result.openByWorkcenter.entries)
          SimulationRunWorkcenter(
            runId: runId,
            workcenterId: entry.key,
            name: workcenters[entry.key]?.name ?? entry.key,
            busySeconds:
                (result.busyByWorkcenter[entry.key] ?? Duration.zero).inSeconds,
            openSeconds: entry.value.inSeconds,
            // Kept out of `busySeconds` on purpose (§8.3): a workcenter holding
            // a finished order it cannot put down is occupied and producing
            // nothing, and folding the two would report the jam as output.
            blockedSeconds:
                (result.blockedByWorkcenter[entry.key] ?? Duration.zero)
                    .inSeconds,
            // Copied in like the name, and for the same reason: a workcenter
            // re-rated from one unit to two afterwards would otherwise
            // silently change what this run's utilization meant (§3.1).
            units: workcenters[entry.key]?.units ?? 1,
            // Null id where the workcenter was named directly, or reached
            // through more than one pool — ungrouped either way, and the
            // name still says which pools it served (§3.1).
            poolId: pools[entry.key]?.id,
            poolName: pools[entry.key]?.name,
            // **How the workcenter dispatched, not what someone chose** —
            // so the default belongs here. This column answers the history
            // picker's "what rule did this run use?", and an untyped lane
            // ran FIFO (§5.5). The lane's own row keeps the null, because
            // there the question is what the map should caption.
            queueType: queues[entry.key]?.effectiveRule.name,
            queueCapacity: queues[entry.key]?.capacity,
            // Copied in for the same reason the pool name is: a workcenter
            // retyped afterwards would otherwise re-column every stored run
            // in the picker (§7.10, §10.2).
            typeId: workcenters[entry.key]?.typeId,
            typeName: workcenters[entry.key]?.typeName,
          ),
      ],

      // A row per workcenter per month of the run (§10.2). Written from the
      // same walk that produced the whole-run figure above, so the months sum
      // to it rather than being a second opinion about the same calendar.
      workcenterMonths: [
        for (final entry in result.openByWorkcenterMonth.entries)
          for (final month in entry.value.entries)
            SimulationRunWorkcenterMonth(
              runId: runId,
              workcenterId: entry.key,
              month: _toSecond(month.key),
              openSeconds: month.value.inSeconds,
            ),
      ],

      // Every lane in the flow, whether or not anything queued in it (§5.5).
      //
      // All of it copied in: the name a reader recognises, the discipline
      // that decided the order, the capacity that decided the blocking, and
      // the position §8.6 needs to draw a lane row between the two workcenter
      // rows it connects. §7.10 joins to nothing, and the flow beneath a run
      // may be edited the moment after it is stored.
      //
      // **One row per target now, not per study.** A queue belongs to the
      // workcenter it stands in front of (§5.5), so two studies feeding the same
      // one store the one queue they share — and `node_id` holds the *target* id,
      // which is what a lane is identified by since v19. **Copied from the
      // result**, which already settled which study reports a shared one.
      lanes: [
        for (final lane in result.lanes)
          SimulationRunLane(
            runId: runId,
            studyId: lane.studyId,
            nodeId: lane.nodeId,
            // **Null since v27** (#5). The 147 runs stored before it keep the
            // caption they were saved with and draw it; a run stored now
            // derives one from `rule` and the workcenter's name, both of which
            // this table and `simulation_run_workcenters` already carry.
            name: null,
            position: lane.position,
            // **Null stays null** (v28). The default was once applied at
            // load, so an untyped lane was stored `fifo` and captioned `FIFO`
            // on a Gantt whose map said `Queue`.
            rule: lane.rule?.name,
            capacity: lane.capacity,
          ),
      ],

      // **Only what was still standing in a lane when the run stopped.** Every
      // other stay is on its step — `queueStart` is when the order entered and
      // `processStart` is when it was pulled out — so a row for one would be a
      // second record of the same event, and nothing read it. Runs stored
      // before #72 have those rows, and [loadRun] passes over them.
      openLaneVisits: [
        for (final open in result.openLaneVisits)
          SimulationRunLaneVisit(
            runId: runId,
            studyId: open.studyId,
            orderId: open.orderId,
            targetId: open.laneNodeId,
            stepNodeId: open.stepNodeId,
            enteredAt: _toSecond(open.enteredAt),
          ),
      ],
    ).inKeyOrder();
    onStoring?.call(_storedRun(rows));

    // One transaction: a run half-written is worse than one not written at
    // all, because the second is visibly missing and the first reads as real.
    await _db.transaction(() async {
      await _db.into(_db.simulationRuns).insert(rows.header);
      await _db.batch((b) {
        b.insertAll(_db.simulationRunStudies, rows.studies);
        b.insertAll(_db.simulationRunOrders, rows.orders);
        b.insertAll(_db.simulationRunSteps, rows.steps);
        b.insertAll(_db.simulationRunEmptySlots, rows.emptySlots);
        b.insertAll(_db.simulationRunWorkcenters, rows.workcenters);
        b.insertAll(_db.simulationRunWorkcenterMonths, rows.workcenterMonths);
        b.insertAll(_db.simulationRunLanes, rows.lanes);
        b.insertAll(_db.simulationRunLaneVisits, rows.openLaneVisits);
      });
    });

    return runId;
  }

  /// Reads a run back as the engine's own result plus what it reported.
  ///
  /// Returns null when the run is gone — a deleted project takes its runs, and
  /// a screen holding an id across that is a state to report rather than throw
  /// on.
  Future<StoredRun?> loadRun(String runId) async {
    final header = await (_db.select(
      _db.simulationRuns,
    )..where((r) => r.id.equals(runId))).getSingleOrNull();
    if (header == null) return null;

    return _storedRun(
      _RunRows(
        header: header,
        studies: await (_db.select(
          _db.simulationRunStudies,
        )..where((s) => s.runId.equals(runId))).get(),
        orders: await (_db.select(
          _db.simulationRunOrders,
        )..where((o) => o.runId.equals(runId))).get(),
        steps: await (_db.select(
          _db.simulationRunSteps,
        )..where((s) => s.runId.equals(runId))).get(),
        emptySlots: await (_db.select(
          _db.simulationRunEmptySlots,
        )..where((s) => s.runId.equals(runId))).get(),
        workcenters: await (_db.select(
          _db.simulationRunWorkcenters,
        )..where((w) => w.runId.equals(runId))).get(),
        // Empty on every run made before v25, which is what makes §10.3 offer
        // no graph rather than an empty one.
        workcenterMonths: await (_db.select(
          _db.simulationRunWorkcenterMonths,
        )..where((m) => m.runId.equals(runId))).get(),
        lanes: await (_db.select(
          _db.simulationRunLanes,
        )..where((l) => l.runId.equals(runId))).get(),
        // Runs stored before #72 hold every stay here. One that ended is on its
        // step already, so reading it as well would give the chart two records
        // of one event.
        openLaneVisits: await (_db.select(
          _db.simulationRunLaneVisits,
        )..where((v) => v.runId.equals(runId) & v.leftAt.isNull())).get(),
      ).inKeyOrder(),
    );
  }

  /// The share of a stored run's orders that were on time, or null for a run
  /// with no order in it, which has no figure rather than a zero.
  ///
  /// **For the sidebar, which shows it on every screen** (§12.1), so it reads the
  /// orders and none of the steps. Counted by the rule [loadRun]'s own metrics
  /// use, off the same [SimOrderOutcome].
  Future<double?> onTimeDelivery(String runId) async {
    final orders = await (_db.select(
      _db.simulationRunOrders,
    )..where((o) => o.runId.equals(runId))).get();
    if (orders.isEmpty) return null;
    return orders.where((row) => _outcome(row).isOnTime).length / orders.length;
  }

  static SimOrderOutcome _outcome(SimulationRunOrder row) => SimOrderOutcome(
    studyId: row.studyId,
    orderId: row.orderId,
    sequence: row.sequence,
    partId: row.partId,
    needDate: row.needDate,
    released: row.released,
    delivered: row.delivered,
    // The takt it opened under (§7.9, v22). Null on a run stored before it,
    // which is *made before a run said this* — the plan's column and the hover
    // card show nothing rather than guessing.
    taktValue: row.taktValue,
    taktUnit: row.taktUnit == null
        ? null
        : _parseOrNull(TaktUnit.values, row.taktUnit!),
  );

  /// A run as its rows tell it: the engine's own result plus what it reported.
  ///
  /// The one way to a [StoredRun], whether the rows were read or are about to be
  /// written, so a run on screen cannot differ from the same run opened tomorrow.
  static StoredRun _storedRun(_RunRows rows) {
    final _RunRows(
      :header,
      :studies,
      :orders,
      :steps,
      :emptySlots,
      :workcenters,
      :workcenterMonths,
      :lanes,
      :openLaneVisits,
    ) = rows;
    final byOrderId = {for (final row in orders) row.orderId: row};
    final openByMonth = <String, Map<DateTime, Duration>>{};
    for (final row in workcenterMonths) {
      (openByMonth[row.workcenterId] ??= {})[row.month] = Duration(
        seconds: row.openSeconds,
      );
    }

    // What each workcenter dispatched by (§7.3), by name so the breakdown reads
    // as a list of workcenters rather than of uuids.
    final queues = RunQueues(
      [
        for (final row in workcenters)
          if (_workcenterRule(row.queueType, header.dispatch) case final rule?)
            (name: row.name, rule: rule),
      ]..sort((a, b) => a.name.compareTo(b.name)),
    );

    final result = SimRunResult(
      start: header.runStart,
      end: header.runEnd,
      guard: header.guard,
      steps: [
        for (final row in steps)
          SimOrderStep(
            studyId: row.studyId,
            orderId: row.orderId,
            nodeId: row.nodeId,
            workcenterId: row.workcenterId,
            queueStart: row.queueStart,
            processStart: row.processStart,
            processEnd: row.processEnd,
            changeoverIncurred: row.changeoverIncurred,
            changeoverSeconds: row.changeoverSeconds,
            processSeconds: row.processSeconds,
            processSecondsBeforeRework: row.processSecondsBeforeRework,
            laneNodeId: row.laneNodeId,
            blocked: Duration(seconds: row.blockedSeconds),
          ),
      ],
      orders: [
        for (final row in orders) _outcome(row),
      ],
      emptySlots: [
        for (final row in emptySlots)
          SimEmptySlot(
            studyId: row.studyId,
            at: row.slotAt,
            reason: _parse(
              EmptySlotReason.values,
              row.reason,
              EmptySlotReason.awaitingMaterial,
            ),
          ),
      ],
      busyByWorkcenter: {
        for (final row in workcenters)
          row.workcenterId: Duration(seconds: row.busySeconds),
      },
      openByWorkcenter: {
        for (final row in workcenters)
          row.workcenterId: Duration(seconds: row.openSeconds),
      },
      openByWorkcenterMonth: openByMonth,
      blockedByWorkcenter: {
        for (final row in workcenters)
          row.workcenterId: Duration(seconds: row.blockedSeconds),
      },
      lanes: [
        for (final row in lanes)
          SimLane(
            studyId: row.studyId,
            nodeId: row.nodeId,
            position: row.position,
            name: row.name,
            rule: row.rule == null
                ? null
                : DispatchRule.values.asNameMap()[row.rule!],
            capacity: row.capacity,
          ),
      ],
      // Only the stays that never ended. Every other one is readable off the
      // steps — `queueStart` and `processStart` are its two ends.
      openLaneVisits: [
        for (final row in openLaneVisits)
          SimOpenLaneVisit(
            studyId: row.studyId,
            orderId: row.orderId,
            laneNodeId: row.targetId,
            stepNodeId: row.stepNodeId,
            enteredAt: row.enteredAt,
          ),
      ],
      scheduleHorizon: header.scheduleHorizon,
      abort: header.abortReason == null
          ? null
          : _parse(
              SimAbortReason.values,
              header.abortReason!,
              SimAbortReason.nothingToRun,
            ),
    );

    return StoredRun(
      id: header.id,
      projectId: header.documentId,
      createdAt: header.createdAt,
      appVersion: header.appVersion,
      queues: queues,
      studies: studies,
      result: result,
      // Built from the same `orders` rows the result above was, so the plan's
      // dates and the metrics' cannot come from two different readings.
      plan:
          <PlanEntry>[
            for (final outcome in result.orders)
              if (byOrderId[outcome.orderId] case final row?)
                ProductionPlanRow(
                  outcome: outcome,
                  partNumber: row.partNumber,
                  partDescription: row.partDescription,
                  customerProject: row.customerProject,
                  batchNumber: row.batchNumber,
                  batchSize: row.batchSize,
                  materialDate: row.materialDate,
                  theoreticalLeadTime: row.theoreticalSeconds == null
                      ? null
                      : Duration(seconds: row.theoreticalSeconds!),
                ),
            for (final slot in result.emptySlots)
              PlanEmptySlot(
                studyId: slot.studyId,
                slotAt: slot.at,
                reason: slot.reason,
              ),
          ]..sort((a, b) {
            // By date, so the table reads as the cadence ran. An order that
            // never released has no date and goes to the end rather than to the
            // beginning, where a null would sort it.
            final left = a.at;
            final right = b.at;
            if (left == null) return right == null ? 0 : 1;
            if (right == null) return -1;
            final byDate = left.compareTo(right);
            if (byDate != 0) return byDate;
            // A slot and the order it released at the same instant: the order
            // first, because the slot that produced it is not an empty one.
            return a is ProductionPlanRow ? -1 : 1;
          }),
      metrics: summariseRun(
        result: result,
        partNumbers: {for (final row in orders) row.partId: row.partNumber},
        workcenterNames: {
          for (final row in workcenters) row.workcenterId: row.name,
        },
        // The whole run, so a scheduled workcenter nobody loaded keeps its name
        // and its type for §10.3's grid and its filters.
        includeUnvisited: true,
        // Read back rather than re-derived: the pools the plant has today are
        // not necessarily the ones this run dispatched through (§7.10). A row
        // written before v18 has neither column and is simply absent, which is
        // a workcenter that groups under nothing.
        pools: {
          for (final row in workcenters)
            if (row.poolName != null)
              row.workcenterId: SimWorkcenterPool(
                id: row.poolId,
                name: row.poolName!,
              ),
        },
        // The type the run copied in (§10.2), for the same reason as the pool
        // above: a workcenter retyped since must not re-column a stored run.
        // Absent on every row written before v25 and on a workcenter that has no
        // type, which the plant allows.
        types: {
          for (final row in workcenters)
            if (row.typeId != null && row.typeName != null)
              row.workcenterId: (id: row.typeId!, name: row.typeName!),
        },
        theoreticalByOrder: {
          for (final row in orders)
            if (row.theoreticalSeconds != null)
              row.orderId: Duration(seconds: row.theoreticalSeconds!),
        },
      ),
    );
  }

  /// Resolves a stored enum name, falling back rather than throwing.
  ///
  /// A database written by a later build may hold a rule this one has never
  /// heard of, and a list of runs that cannot be opened at all is a worse
  /// answer than one run that reads as the default (see `SimulationRuns`).
  static T _parse<T extends Enum>(List<T> values, String name, T fallback) =>
      _parseOrNull(values, name) ?? fallback;

  static T? _parseOrNull<T extends Enum>(List<T> values, String name) =>
      values.where((v) => v.name == name).firstOrNull;

  /// What one workcenter of a run dispatched by (§7.3).
  ///
  /// **The run-level rule fills in, and is the only thing it is still read
  /// for.** A run made before v19 recorded no queue type per workcenter and really
  /// did dispatch the whole plant by one rule, so reading it here is what keeps
  /// the 35 stored runs saying what they did. A v19 run writes the column empty
  /// (see `saveRun`), which parses to null — so a workcenter that also has no queue
  /// type recorded has nothing to say and is left out rather than reported as
  /// FIFO.
  static DispatchRule? _workcenterRule(String? queueType, String runRule) =>
      _parseOrNull(DispatchRule.values, queueType ?? runRule);
}

/// [t] as the database gives it back: local, and to the second.
DateTime _toSecond(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
  t.millisecondsSinceEpoch ~/
      Duration.millisecondsPerSecond *
      Duration.millisecondsPerSecond,
);

DateTime? _toSecondOrNull(DateTime? t) => t == null ? null : _toSecond(t);

/// Every row of one run, table by table.
class _RunRows {
  const _RunRows({
    required this.header,
    required this.studies,
    required this.orders,
    required this.steps,
    required this.emptySlots,
    required this.workcenters,
    required this.workcenterMonths,
    required this.lanes,
    required this.openLaneVisits,
  });

  final SimulationRun header;
  final List<SimulationRunStudy> studies;
  final List<SimulationRunOrder> orders;
  final List<SimulationRunStep> steps;
  final List<SimulationRunEmptySlot> emptySlots;
  final List<SimulationRunWorkcenter> workcenters;
  final List<SimulationRunWorkcenterMonth> workcenterMonths;
  final List<SimulationRunLane> lanes;
  final List<SimulationRunLaneVisit> openLaneVisits;

  /// The same rows, each table in the order of its key.
  ///
  /// **The order is part of the answer.** A tie in the plan, or between two
  /// workcenters of one name, falls to whichever row came first, so a run about
  /// to be written and the same run read back both come through here.
  _RunRows inKeyOrder() => _RunRows(
    header: header,
    studies: _sorted(studies, (a, b) => a.studyId.compareTo(b.studyId)),
    orders: _sorted(orders, (a, b) => a.orderId.compareTo(b.orderId)),
    steps: _sorted(steps, (a, b) {
      final order = a.orderId.compareTo(b.orderId);
      return order != 0 ? order : a.nodeId.compareTo(b.nodeId);
    }),
    emptySlots: _sorted(emptySlots, (a, b) {
      final study = a.studyId.compareTo(b.studyId);
      return study != 0 ? study : a.slotAt.compareTo(b.slotAt);
    }),
    workcenters: _sorted(
      workcenters,
      (a, b) => a.workcenterId.compareTo(b.workcenterId),
    ),
    workcenterMonths: _sorted(workcenterMonths, (a, b) {
      final workcenter = a.workcenterId.compareTo(b.workcenterId);
      return workcenter != 0 ? workcenter : a.month.compareTo(b.month);
    }),
    lanes: _sorted(lanes, (a, b) => a.nodeId.compareTo(b.nodeId)),
    openLaneVisits: _sorted(openLaneVisits, (a, b) {
      final order = a.orderId.compareTo(b.orderId);
      return order != 0 ? order : a.stepNodeId.compareTo(b.stepNodeId);
    }),
  );

  static List<T> _sorted<T>(List<T> rows, int Function(T a, T b) compare) =>
      [...rows]..sort(compare);
}
