import '../../../data/database/database.dart';
import '../../demand/data/demand_repository.dart';
import '../../resources/data/resources_repository.dart';
import '../../schedules/application/takt_schedule.dart';
import '../../schedules/data/schedules_repository.dart';
import '../../studies/data/studies_repository.dart';
import '../application/engine.dart';
import '../application/sim_assembly.dart';
import '../application/sim_model.dart';

/// Gathers a project's run from what is stored (DESIGN.md §7.7).
///
/// The loading half of `sim_assembly.dart`: this reads the rows and builds the
/// calendars, and every decision about what they mean — what a quantity buffer
/// becomes, which workcenter paces the releases, whether a study can run at all —
/// stays in the pure assembler beside it, where it is a unit test rather than a
/// question you answer by pressing Simulate.
///
/// **One resource model of the plant** (§7.7): a workcenter reached by three
/// studies is loaded once and appears once, because that shared use is the
/// contention the run exists to show.
class SimulationRepository {
  SimulationRepository(
    this._db,
    this._resources,
    this._schedules,
    this._studies,
    this._demand,
  );

  final AppDatabase _db;
  final ResourcesRepository _resources;
  final SchedulesRepository _schedules;
  final StudiesRepository _studies;
  final DemandRepository _demand;

  /// Builds the whole run, or says why it cannot be built.
  ///
  /// Returns an input whose [SimRunInput.canRun] is false rather than throwing:
  /// an unbound step is a state the readiness panel reports and deep-links to
  /// (§11), not an exception to surface mid-render.
  Future<SimRunInput> assembleRun(String projectId) async {
    final project = await (_db.select(
      _db.projects,
    )..where((p) => p.id.equals(projectId))).getSingleOrNull();
    if (project == null) return const SimRunInput.empty();

    final flagged = await _studies.loadFlaggedStudies(projectId);
    if (flagged.isEmpty) return const SimRunInput.empty();

    final nodesByStudy = {
      for (final study in flagged) study.id: await _studies.loadNodes(study.id),
    };

    // Every workcenter any flagged study can reach, directly or through a
    // pool — loaded once, so the model contends properly.
    final poolMembers = await _resources.loadPoolMembership(project.plantId);
    final needed = <String>{};
    for (final nodes in nodesByStudy.values) {
      for (final node in nodes) {
        if (node.workcenterId != null) needed.add(node.workcenterId!);
        if (node.poolId != null) {
          needed.addAll(poolMembers[node.poolId] ?? const []);
        }
      }
    }

    final workcenterRows =
        await (_db.select(
          _db.workcenters,
        )..where((w) => w.plantId.equals(project.plantId))).get();
    final byId = {for (final row in workcenterRows) row.id: row};

    // Read before the loop below so a workcenter can carry its own type into the
    // run (§10.2). By id *and* by name: the balance compares two workcenters by
    // name (§7.4) and §10.3's pivot columns need an identity a rename cannot
    // move, so the run keeps both.
    final typeRows = await _db.select(_db.workcenterTypes).get();
    final typeNames = {for (final type in typeRows) type.id: type.name};
    // Whether a type's crew is its throughput (§7.5, v30). Read here with the
    // names because it travels the same way: a property of the type, copied
    // onto each workcenter so the engine never joins back to the plant.
    final labourPaced = {
      for (final type in typeRows)
        if (type.isLabourPaced) type.id,
    };

    final workcenters = <String, SimWorkcenter>{};
    for (final id in needed) {
      final row = byId[id];
      if (row == null) continue;
      final calendar = await _schedules.loadWorkcenterCalendar(
        projectId: projectId,
        workcenterId: id,
      );
      if (calendar == null) continue;
      workcenters[id] = SimWorkcenter(
        id: id,
        name: row.name,
        calendar: calendar,
        schedule: await _schedules.loadWorkcenterSchedule(projectId, id),
        units: row.parallelCapacity,
        typeId: row.typeId,
        typeName: typeNames[row.typeId],
        labourPaced: labourPaced.contains(row.typeId),
      );
    }

    // **Every workcenter the plant has scheduled**, which is a wider set than the
    // routings reach and is what monthly capacity is written for (phase 9).
    //
    // A workcenter with a schedule and no demand is *idle*; a workcenter with neither
    // is *unmodelled*, and drawing it as a row of zeroes would invent a machine
    // nobody has said anything about. So the schedule is the filter — on the
    // live plant that is 18 of 42 workcenters, and 17 of the 18 already carry
    // work.
    //
    // The schedule is read before the calendar because it is the cheap half of
    // the pair and it decides: 24 of the 42 are answered without a calendar
    // walk. Workcenters already assembled above are reused rather than rebuilt.
    final scheduledWorkcenters = <String, SimWorkcenter>{};
    for (final row in workcenterRows) {
      final existing = workcenters[row.id];
      if (existing != null) {
        if (existing.schedule.periods.isNotEmpty) {
          scheduledWorkcenters[row.id] = existing;
        }
        continue;
      }
      final schedule = await _schedules.loadWorkcenterSchedule(
        projectId,
        row.id,
      );
      if (schedule.periods.isEmpty) continue;
      final calendar = await _schedules.loadWorkcenterCalendar(
        projectId: projectId,
        workcenterId: row.id,
      );
      if (calendar == null) continue;
      scheduledWorkcenters[row.id] = SimWorkcenter(
        id: row.id,
        name: row.name,
        calendar: calendar,
        schedule: schedule,
        units: row.parallelCapacity,
        typeId: row.typeId,
        typeName: typeNames[row.typeId],
        labourPaced: labourPaced.contains(row.typeId),
      );
    }

    // Workcenter → the name of its type, which is the identity §7.4 balances
    // on. By name rather than by id because the balance compares two workcenters
    // and a name is what a reader would compare them by — and because the type
    // rows are a handful, so the join is one query for the whole plant.
    final workcenterTypeNames = {
      for (final row in workcenterRows) row.id: ?typeNames[row.typeId],
    };

    final pools = await (_db.select(
      _db.workcenterPools,
    )..where((p) => p.plantId.equals(project.plantId))).get();

    // The queue in front of each dispatch target (§5.5). Read whole-project and
    // handed to every study, which is the point: two studies stepping on CLAD07
    // are given the *same* queue, so the engine contends over one floor space
    // rather than one each.
    //
    // A target with no row is an uncapped FIFO — what a shop floor does, and
    // what every lane was before it could say otherwise. The assembler applies
    // that default, so a plant nobody has configured behaves exactly as it did.
    final queues = {
      for (final row in await (_db.select(
        _db.projectQueues,
      )..where((q) => q.projectId.equals(project.id))).get())
        row.targetId: SimQueue(
          targetId: row.targetId,
          // **Carried as stored, null and all** (v28). §5.5 is explicit that
          // an unset rule is not the statement that a lane is FIFO even though
          // the engine runs it that way, and the default used to be applied
          // here — before the run copied the lane in, so a stored run could not
          // tell the two apart. `SimQueue.effectiveRule` applies it where the
          // engine sorts instead.
          rule: row.rule,
          capacity: row.capacity,
          // Raw, for the assembler to resolve against each study's takt.
          stockMode: row.stockMode,
          stockQuantity: row.stockQuantity,
          stockSeconds: row.stockSeconds,
        ),
    };

    // Where each study sits, read once and copied into the run so §12.1's cell
    // and line filters never join back to a plant that may have been
    // rearranged since (§7.10). Whole-plant rather than per-study: there are a
    // handful of each, and two queries beat one per flagged study.
    final cellNames = {
      for (final cell
          in await (_db.select(
            _db.productionCells,
          )..where((c) => c.plantId.equals(project.plantId))).get())
        cell.id: cell.name,
    };
    final lineNames = {
      for (final line in await _db.select(_db.productionLines).get())
        line.id: line.name,
    };

    final demand = <String, _StudyDemand>{};
    for (final study in flagged) {
      demand[study.id] = (
        parts: await _demand.loadParts(study.id),
        orders: await _demand.loadOrders(study.id),
        processTimes: await _demand.loadProcessTimes(study.id),
        takt: await _schedules.loadTaktSchedule(
          projectId,
          study.productionLineId,
        ),
      );
    }

    SimRunInput assembleAt(RunPlan? plan) {
      final assembled = <SimStudy>[];
      final readiness = <StudyReadiness>[];

      for (final study in flagged) {
        final rows = demand[study.id]!;
        final problems = <SimAssemblyProblem>[];
        // **The study's own start** (§7.8): in a run of several studies the
        // clock may begin months before this line does, under another of its
        // takts or none. The run's is where the engine puts a study it cannot
        // cost. The first order of the sequence sets the offset, so its need
        // date is the best answer available before a start exists.
        final asOf =
            plan?.startByStudy[study.id] ??
            plan?.start ??
            rows.orders.firstOrNull?.needDate ??
            DateTime.now();

        // A takt in days means days of a workcenter (§6.1), so resolving one
        // into a duration needs each workcenter's own.
        //
        // **Read once for the study, at its first slot.** §7.9 made the *takt*
        // the order's, but a workcenter's staffing is a second axis: one whose
        // shift pattern changes after that slot still reports one day for the
        // study's whole run, and every takt period is resolved against it.
        final slot = rows.takt.firstSlotFrom(asOf);

        final built = assembleSimStudy(
          study: study,
          nodes: nodesByStudy[study.id] ?? const [],
          parts: rows.parts,
          processTimes: rows.processTimes,
          orders: rows.orders,
          taktSchedule: rows.takt,
          resources: SimResourceContext(
            workcenterNames: {
              for (final entry in workcenters.entries) entry.key: entry.value.name,
            },
            poolNames: {for (final pool in pools) pool.id: pool.name},
            poolMembers: poolMembers,
            productivePerWorkingDay: {
              for (final MapEntry(:key, :value) in workcenters.entries)
                key:
                    value.calendar.openTimePerWorkingDay(slot) *
                    value.schedule.availabilityOn(slot),
            },
            // What a release slot is measured in (§7.2) — the open clock the
            // engine actually walks, not the productive content of a takt.
            openPerWorkingDay: {
              for (final MapEntry(:key, :value) in workcenters.entries)
                key: _firstOpenDay(value, slot),
            },
            // Read at the same instant as the productive day above, so the cap
            // and the charge cannot disagree (§9.8).
            rework: {
              for (final MapEntry(:key, :value) in workcenters.entries)
                key: value.schedule.reworkOn(slot),
            },
            queues: queues,
            cellNames: cellNames,
            lineNames: lineNames,
            workcenterTypeNames: workcenterTypeNames,
          ),
          asOf: asOf,
          problems: problems,
        );

        if (built != null) assembled.add(built);
        readiness.add(
          StudyReadiness(
            studyId: study.id,
            name: study.name,
            problems: problems,
            warnings: [
              if (study.paceSetterTargetId != null &&
                  chosenPaceSetter(
                        nodesByStudy[study.id] ?? const [],
                        study.paceSetterTargetId,
                      ) ==
                      null)
                SimAssemblyWarning.paceSetterLost,
            ],
          ),
        );
      }

      return SimRunInput(
        studies: assembled,
        workcenters: workcenters,
        scheduledWorkcenters: scheduledWorkcenters,
        readiness: readiness,
        // **Over the workcenters the run USES, not the ones it can draw**, and
        // this is the trap in phase 9. On the live plant the one idle
        // scheduled workcenter ends 2026-12-31 while all seventeen busy ones end
        // 2027-12-31, so `scheduledWorkcenters.values` here would drag the
        // horizon back a year and fire §11.1's warning on runs with nothing
        // wrong with them.
        scheduleHorizon: _horizonOf(
          takts: [for (final study in flagged) demand[study.id]!.takt],
          workcenters: workcenters.values,
        ),
      );
    }

    // Assembled twice, deliberately, and it survives §7.9 with a smaller job.
    // A study's start is its first order's need date minus its theoretical lead
    // time (§7.8), which cannot be walked until the study has been assembled.
    // So the first pass uses the need date itself and the plan it produces
    // gives the real start.
    //
    // **What the second pass now settles is the staffing and the study's stated
    // takt, not which cadence the run keeps.** The engine reads the takt at
    // each slot from the schedule it was handed, so a run spanning a change no
    // longer depends on this pass to notice. What it still fixes is each
    // workcenter's working day and the `taktValue` a study reports as its first
    // release's. There is no third pass: chasing a fixed point across a takt
    // boundary would let two takts argue over one order, which is the
    // mid-flight re-cadencing §18.3 rules out.
    final first = assembleAt(null);
    final plan = planRun(studies: first.studies, workcenters: workcenters);
    if (plan.start == null) return first.blockingEndedCadences(plan);

    // **Readiness asks the takt of the plan the engine will make** (§7.2), from
    // the same studies, so the two cannot disagree about where a study starts.
    // Asked of whichever studies assembled, so one that is not ready for another
    // reason does not hide this one's.
    final settled = assembleAt(plan);
    return settled.blockingEndedCadences(
      planRun(studies: settled.studies, workcenters: workcenters),
    );
  }
}

/// One study's demand and cadence, read once per assembly.
typedef _StudyDemand = ({
  List<DemandPart> parts,
  List<DemandOrder> orders,
  Map<String, Map<String, Duration>> processTimes,
  TaktScheduleSpec takt,
});

/// [workcenter]'s ordinary open day at [slot], or on the first day after it that
/// has anyone on shift (§7.2).
///
/// A pace setter staffed from July has no day in June to space slots by, and an
/// empty one would put every slot of the run at one instant. Zero where nobody
/// is on shift from [slot] on.
Duration _firstOpenDay(SimWorkcenter workcenter, DateTime slot) => [
  slot,
  for (final period in workcenter.schedule.periods)
    if (period.startDate.isAfter(slot)) period.startDate,
].map(workcenter.calendar.openTimePerWorkingDay).firstWhere(
  (open) => open > Duration.zero,
  orElse: () => Duration.zero,
);

/// The last date every schedule in the run is actually defined for (§11.1).
///
/// **The minimum of each schedule's own last end date**, because past the
/// earliest of them at least one schedule is being carried forward — and a
/// figure is only as defined as the least-defined thing that produced it.
/// Taking the maximum would say the run was covered right up to whichever
/// workcenter happened to have the longest schedule.
///
/// Null when nothing has any periods, which is a state the readiness panel
/// already blocks on: there is no horizon to be past.
DateTime? _horizonOf({
  required Iterable<TaktScheduleSpec> takts,
  required Iterable<SimWorkcenter> workcenters,
}) {
  DateTime? earliest;
  void consider(Iterable<DateTime> ends) {
    if (ends.isEmpty) return;
    final last = ends.reduce((a, b) => a.isAfter(b) ? a : b);
    if (earliest == null || last.isBefore(earliest!)) earliest = last;
  }

  for (final takt in takts) {
    consider([for (final period in takt.periods) period.endDate]);
  }
  for (final workcenter in workcenters) {
    consider([for (final period in workcenter.schedule.periods) period.endDate]);
  }
  return earliest;
}
