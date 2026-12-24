import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/demand/data/demand_repository.dart';
import 'package:flowmap/src/features/flow/data/flow_queues_repository.dart';
import 'package:flowmap/src/features/projects/data/projects_repository.dart';
import 'package:flowmap/src/features/resources/data/resources_repository.dart';
import 'package:flowmap/src/features/schedules/data/schedules_repository.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/simulation/data/simulation_repository.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// The seam where a stored project becomes something the engine can run
/// (DESIGN.md §7.7).
///
/// The pure assembler is tested next door against hand-built rows; what these
/// catch is the wiring the pure suite cannot see — a study that is not flagged
/// taking part anyway, a pool loaded as one workcenter, a plant model built per
/// study instead of once.
void main() {
  late AppDatabase db;
  late ResourcesRepository resources;
  late ProjectsRepository projects;
  late SchedulesRepository schedules;
  late StudiesRepository studies;
  late DemandRepository demand;
  late SimulationRepository simulation;

  late String plantId;
  late String cellId;
  late String lineId;
  late String otherLineId;
  late String claddingId;
  late String millId;
  late String projectId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    resources = ResourcesRepository(db);
    projects = ProjectsRepository(db);
    schedules = SchedulesRepository(db, resources);
    studies = StudiesRepository(db);
    demand = DemandRepository(db);
    simulation = SimulationRepository(
      db,
      resources,
      schedules,
      studies,
      demand,
    );

    plantId = await resources.createPlant(name: 'Werk Nord');
    cellId = await resources.createCell(plantId: plantId, name: 'Cell A');
    lineId = await resources.createLine(cellId: cellId, name: 'Line 1');
    otherLineId = await resources.createLine(cellId: cellId, name: 'Line 2');
    claddingId = await resources.createWorkcenter(
      plantId: plantId,
      name: 'CLD-01',
      lineIds: {lineId},
    );
    millId = await resources.createWorkcenter(
      plantId: plantId,
      name: 'MIL-02',
      lineIds: {lineId},
    );

    final patterns = await resources.watchShiftPatterns().first;
    projectId = await projects.createProject(
      name: 'H2 2026',
      plantId: plantId,
      shiftPatternId: patterns.firstWhere((p) => p.name == 'ABC').id,
    );

    for (final workcenterId in [claddingId, millId]) {
      await schedules.createWorkcenterSchedulePeriod(
        projectId: projectId,
        workcenterId: workcenterId,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: const [1, 1, 1],
        availability: 1,
        rework: 0,
      );
    }
  });

  tearDown(() => db.close());

  Future<void> taktFor(
    String line, {
    double hours = 6,
    double? days,
    DateTime? from,
    DateTime? until,
  }) => schedules.createTaktPeriod(
    projectId: projectId,
    productionLineId: line,
    startDate: from ?? DateTime(2026),
    endDate: until ?? DateTime(2026, 12, 31),
    takt: days ?? hours,
    unit: days == null ? TaktUnit.hours : TaktUnit.days,
  );

  Future<void> staff(
    String workcenterId, {
    required DateTime from,
    required DateTime until,
    List<int> crew = const [1, 1, 1],
    double availability = 1,
    double rework = 0,
  }) => schedules.createWorkcenterSchedulePeriod(
    projectId: projectId,
    workcenterId: workcenterId,
    startDate: from,
    endDate: until,
    operatorsPerShift: crew,
    availability: availability,
    rework: rework,
  );

  /// A workcenter whose schedule begins on [from].
  Future<String> workcenterFrom(DateTime from, {DateTime? until}) async {
    final id = await resources.createWorkcenter(
      plantId: plantId,
      name: 'CLD-05',
      lineIds: {lineId, otherLineId},
    );
    await staff(id, from: from, until: until ?? DateTime(2026, 12, 31));
    return id;
  }

  /// A two-step study with two orders of one part, flagged for the run.
  Future<String> seedStudy({
    required String name,
    required String line,
    List<String>? targets,
    bool flagged = true,
    DateTime? firstNeed,
    DateTime? secondMaterial,
    int? startBufferDays,
    Duration time = const Duration(hours: 2),
  }) async {
    final need = firstNeed ?? DateTime(2026, 8, 20);
    final studyId = await studies.createStudy(
      projectId: projectId,
      productionCellId: cellId,
      productionLineId: line,
      name: name,
    );
    final steps = targets ?? [claddingId, millId];
    // **The ids the steps came back with**, because §9 keys a process time by
    // the node rather than by the workcenter it points at - and the foreign key
    // refuses a workcenter id standing in for one.
    final stepIds = <String>[];
    for (var i = 0; i < steps.length; i++) {
      stepIds.add(
        await studies.insertStep(
          studyId: studyId,
          atPosition: i,
          workcenterId: steps[i],
        ),
      );
    }
    final partId = await demand.createPart(
      studyId: studyId,
      partNumber: 'PN1',
    );
    for (final stepId in stepIds) {
      await demand.setProcessTime(
        partId: partId,
        nodeId: stepId,
        time: time,
      );
    }
    for (var i = 0; i < 2; i++) {
      await demand.createOrder(
        studyId: studyId,
        partId: partId,
        needDate: DateTime(need.year, need.month, need.day + i),
        materialDate: i == 1 ? secondMaterial : null,
      );
    }
    if (startBufferDays != null) {
      await studies.updateStudy(
        studyId,
        name: name,
        startBufferDays: startBufferDays,
      );
    }
    if (flagged) await studies.setIncludedInSimulation(studyId, true);
    return studyId;
  }

  test('assembles a flagged study into something the engine runs', () async {
    await taktFor(lineId);
    final studyId = await seedStudy(name: 'Current state', line: lineId);

    final input = await simulation.assembleRun(projectId);

    expect(input.canRun, isTrue);
    expect(input.studies.single.id, studyId);
    expect(input.studies.single.name, 'Current state');
    expect(input.readiness.single.problems, isEmpty);

    // Both workcenters of the flow are in the model, each once, with the
    // project's calendar under them.
    expect(input.workcenters.keys, unorderedEquals([claddingId, millId]));
    expect(
      input.workcenters.values.map((w) => w.name),
      unorderedEquals(['CLD-01', 'MIL-02']),
    );

    // And it actually runs: two orders in, two orders out.
    final result = runSimulation(
      studies: input.studies,
      workcenters: input.workcenters,
    );
    expect(result.orders, hasLength(2));
    expect(result.undelivered, isEmpty);
    expect(result.steps, hasLength(4));
  });

  test('an assembled run survives the trip to a background isolate', () async {
    await taktFor(lineId);
    await seedStudy(name: 'Current state', line: lineId);
    final input = await simulation.assembleRun(projectId);

    // The real isolate, not a stand-in. `SimStudy` and `SimWorkcenter` hold no
    // database handle so that this works (§7.1), and nothing running in
    // process would ever catch a value that cannot be sent — it would surface
    // as Simulate throwing on a machine nobody is watching.
    final result = await compute(runSimulationOffThread, (
      studies: input.studies,
      workcenters: input.workcenters,
      // A second map of `SimWorkcenter`, and a workcenter in it may be in neither
      // study — phase 9 sends the plant's scheduled set across as well.
      scheduledWorkcenters: input.scheduledWorkcenters,
      // A `DateTime` has to cross the isolate too, and null is not a test of
      // that — the horizon is what §11.1's warning is built on, so a value
      // that could not be sent would surface as Simulate throwing.
      scheduleHorizon: input.scheduleHorizon,
    ));

    expect(result.orders, hasLength(2));
    expect(result.undelivered, isEmpty);
    expect(
      result.busyByWorkcenter.keys,
      unorderedEquals([claddingId, millId]),
    );
  });

  test('a study that is not flagged stays out of the run', () async {
    await taktFor(lineId);
    await taktFor(otherLineId);
    final included = await seedStudy(name: 'Current state', line: lineId);
    await seedStudy(name: 'Idea', line: otherLineId, flagged: false);

    final input = await simulation.assembleRun(projectId);

    expect(input.studies.map((s) => s.id), [included]);
    expect(input.readiness.map((r) => r.name), ['Current state']);
  });

  test('two lines contend for one plant model', () async {
    await taktFor(lineId);
    await taktFor(otherLineId);
    await seedStudy(name: 'A', line: lineId);
    await seedStudy(name: 'B', line: otherLineId);

    final input = await simulation.assembleRun(projectId);

    expect(input.studies, hasLength(2));
    // The point of §7.7: CLD-01 exists once however many studies point at it,
    // which is what makes line A's orders genuinely delay line B's.
    expect(input.workcenters.keys, unorderedEquals([claddingId, millId]));
    expect(input.canRun, isTrue);
  });

  test('a pool step brings its members into the model', () async {
    await taktFor(lineId);
    final lathe1 = await resources.createWorkcenter(
      plantId: plantId,
      name: 'TRN-11',
      lineIds: {lineId},
    );
    final lathe2 = await resources.createWorkcenter(
      plantId: plantId,
      name: 'TRN-12',
      lineIds: {lineId},
    );
    for (final id in [lathe1, lathe2]) {
      await schedules.createWorkcenterSchedulePeriod(
        projectId: projectId,
        workcenterId: id,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: const [1, 1, 1],
        availability: 1,
        rework: 0,
      );
    }
    final poolId = await resources.createPool(
      plantId: plantId,
      name: 'CNC Lathes',
    );
    await resources.setPoolMembers(poolId, {lathe1, lathe2});

    final studyId = await studies.createStudy(
      projectId: projectId,
      productionCellId: cellId,
      productionLineId: lineId,
      name: 'With the pool',
    );
    final poolStep = await studies.insertStep(
      studyId: studyId,
      atPosition: 0,
      poolId: poolId,
    );
    final partId = await demand.createPart(studyId: studyId, partNumber: 'PN1');
    // **Keyed by the step, and the step targets the pool** — so the members
    // still share one time, which is the rule §3.1 cared about and which §9
    // left standing: a part has one process time at a pool, not one per lathe.
    await demand.setProcessTime(
      partId: partId,
      nodeId: poolStep,
      time: const Duration(hours: 2),
    );
    await demand.createOrder(
      studyId: studyId,
      partId: partId,
      needDate: DateTime(2026, 8, 20),
    );
    await studies.setIncludedInSimulation(studyId, true);

    final input = await simulation.assembleRun(projectId);

    expect(input.canRun, isTrue);
    expect(input.workcenters.keys, unorderedEquals([lathe1, lathe2]));
    final step = input.studies.single.steps.single;
    expect(step.isPool, isTrue);
    expect(step.candidates, unorderedEquals([lathe1, lathe2]));
    // **The step, not the pool** (§9). What the members share is the step
    // that targets them; the key is the node, and `poolId` is what that node
    // points at — which is why a part still has one time here rather than one
    // per lathe.
    expect(step.demandKey, poolStep);
    expect(step.poolId, poolId);
  });

  test('an unbound step blocks the run and names the study', () async {
    await taktFor(lineId);
    final studyId = await seedStudy(name: 'Current state', line: lineId);
    // The workcenter goes; §5.1's `ON DELETE SET NULL` leaves the step
    // pointing at nothing, which is §11's first blocking error.
    await resources.deleteWorkcenter(millId);

    final input = await simulation.assembleRun(projectId);

    expect(input.canRun, isFalse);
    expect(input.studies, isEmpty);
    expect(input.readiness.single.studyId, studyId);
    expect(input.readiness.single.name, 'Current state');
    expect(
      input.readiness.single.problems,
      contains(SimAssemblyProblem.unboundStep),
    );
  });

  test('no takt covering the run is a blocking problem, not a guess', () async {
    await seedStudy(name: 'Current state', line: lineId);

    final input = await simulation.assembleRun(projectId);

    expect(input.canRun, isFalse);
    expect(
      input.readiness.single.problems,
      contains(SimAssemblyProblem.noTakt),
    );
  });

  test('a study with no sequence has nothing to release', () async {
    await taktFor(lineId);
    final studyId = await studies.createStudy(
      projectId: projectId,
      productionCellId: cellId,
      productionLineId: lineId,
      name: 'Empty',
    );
    await studies.insertStep(
      studyId: studyId,
      atPosition: 0,
      workcenterId: claddingId,
    );
    await studies.setIncludedInSimulation(studyId, true);

    final input = await simulation.assembleRun(projectId);

    expect(input.canRun, isFalse);
    expect(
      input.readiness.single.problems,
      contains(SimAssemblyProblem.noOrders),
    );
  });

  test('nothing flagged is empty rather than unready', () async {
    await taktFor(lineId);
    await seedStudy(name: 'Current state', line: lineId, flagged: false);

    final input = await simulation.assembleRun(projectId);

    expect(input.isEmpty, isTrue);
    expect(input.canRun, isFalse);
    expect(input.readiness, isEmpty);
  });

  test('one ready study does not carry an unready one into the run', () async {
    await taktFor(lineId);
    await taktFor(otherLineId);
    final spare = await resources.createWorkcenter(
      plantId: plantId,
      name: 'DRL-01',
      lineIds: {otherLineId},
    );
    await schedules.createWorkcenterSchedulePeriod(
      projectId: projectId,
      workcenterId: spare,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      operatorsPerShift: const [1, 1, 1],
      availability: 1,
      rework: 0,
    );
    await seedStudy(name: 'A', line: lineId);
    await seedStudy(name: 'B', line: otherLineId, targets: [spare]);
    // B's only step loses its workcenter; A never used it and still assembles.
    await resources.deleteWorkcenter(spare);

    final input = await simulation.assembleRun(projectId);

    // A run the user asked for over two studies that quietly ran one would
    // report a plant that was never contended for (§7.7).
    expect(input.canRun, isFalse);
    expect(input.readiness.where((r) => r.isReady).map((r) => r.name), ['A']);
    expect(input.readiness.where((r) => !r.isReady).map((r) => r.name), ['B']);
  });

  test('the takt is resolved at the run start, not at the need date', () async {
    // Two periods, and an order whose theoretical lead time straddles the
    // boundary: the need date is in the second, the cold start the run
    // actually begins at is in the first (§7.8). Which of the two the run
    // takes its cadence from is what the second assembly pass decides.
    await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: lineId,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 8, 15),
      takt: 3,
      unit: TaktUnit.hours,
    );
    await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: lineId,
      startDate: DateTime(2026, 8, 16),
      endDate: DateTime(2026, 12, 31),
      takt: 9,
      unit: TaktUnit.hours,
    );

    final studyId = await studies.createStudy(
      projectId: projectId,
      productionCellId: cellId,
      productionLineId: lineId,
      name: 'Current state',
    );
    final claddingStep = await studies.insertStep(
      studyId: studyId,
      atPosition: 0,
      workcenterId: claddingId,
    );
    final partId = await demand.createPart(studyId: studyId, partNumber: 'PN1');
    // Weeks of work per order, so the walk back from the need date lands
    // comfortably inside the earlier period rather than a few hours before it.
    await demand.setProcessTime(
      partId: partId,
      nodeId: claddingStep,
      time: const Duration(hours: 400),
    );
    await demand.createOrder(
      studyId: studyId,
      partId: partId,
      needDate: DateTime(2026, 8, 20),
    );
    await studies.setIncludedInSimulation(studyId, true);

    final input = await simulation.assembleRun(projectId);

    expect(input.studies.single.releaseInterval, const Duration(hours: 3));
  });

  test('a line that changes takt reaches the run as both (§7.9)', () async {
    // **The end-to-end claim of the round**, through the real assembly rather
    // than a hand-built study: a takt period says how often orders open in it,
    // so a line stating two of them hands the engine two cadences and the
    // engine picks per release. Before this, `taktOn(runStart)` was read once
    // and the second period could not reach a run at all.
    await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: lineId,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 6, 30),
      takt: 6,
      unit: TaktUnit.hours,
    );
    await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: lineId,
      startDate: DateTime(2026, 7),
      endDate: DateTime(2026, 12, 31),
      takt: 12,
      unit: TaktUnit.hours,
    );
    await seedStudy(name: 'Current state', line: lineId);

    final input = await simulation.assembleRun(projectId);
    final study = input.studies.single;

    expect(study.taktPeriods, hasLength(2));
    expect(study.taktAt(DateTime(2026, 3, 1))?.interval, const Duration(hours: 6));
    expect(study.taktAt(DateTime(2026, 9, 1))?.interval, const Duration(hours: 12));

    // And the study still reports one takt as its own — the one it first
    // releases at (§7.7.2). That is what a run stores and what its header says;
    // what it *ran* at is now read off its orders.
    //
    // **It is the second period's here**, and that is the fixture being useful
    // rather than a stray: this demand is needed in late August, so the cold
    // start lands past 1 July. Which is exactly the shape the round exists for
    // — before it, the 6-hour period was unreachable by any run of this study,
    // and now it is one instant's lookup away.
    expect(study.taktValue, 12);
    expect(study.releaseInterval, const Duration(hours: 12));
  });

  test('an instant no takt covers has no cadence at all (§7.9.2)', () async {
    // The takt table stops at the end of August. A study whose releases would
    // run past it does not carry a 6-hour cadence into September — it carries
    // none, and the engine stops opening orders rather than inventing a rate
    // the plant never stated.
    await taktFor(lineId, until: DateTime(2026, 8, 31));
    await seedStudy(name: 'Current state', line: lineId);

    final study = (await simulation.assembleRun(projectId)).studies.single;

    expect(study.taktAt(DateTime(2026, 9, 1)), isNull);
    expect(study.intervalAt(DateTime(2026, 9, 1)), isNull);
    expect(study.cadenceResumesAfter(DateTime(2026, 9, 1)), isNull);
  });

  group('readiness past the last takt period (§7.2, §11.1)', () {
    // The engine carries no takt forward, so readiness may not either: a study
    // it let through on a carried takt ran to the end and opened nothing.

    test('a study that starts after it is blocked', () async {
      await taktFor(lineId, until: DateTime(2026, 6, 30));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(input.studies, isEmpty);
      expect(input.readiness.single.problems, [SimAssemblyProblem.noTakt]);
    });

    test('one that starts on its last day is ready, and opens', () async {
      // Needed at 00:00 on 20 August, the day after the takt ends, with four
      // hours of work: the first order has to open on the evening of the 19th.
      // Judging the need date would refuse a run the engine can release.
      await taktFor(lineId, hours: 1, until: DateTime(2026, 8, 19));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);
      expect(input.canRun, isTrue);

      final result = runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
      );
      expect(result.orders.map((o) => o.released?.day), [19, 19]);
      expect(result.undelivered, isEmpty);
    });

    test('each study is judged at its own start, not the run s', () async {
      // The run's clock starts in March, where both lines have a takt. The
      // second study does not start until August (§7.8), and its line's takt
      // stopped in June.
      await taktFor(lineId);
      await taktFor(otherLineId, until: DateTime(2026, 6, 30));
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      await seedStudy(name: 'B', line: otherLineId);

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(
        {for (final study in input.readiness) study.name: study.problems},
        {
          'A': isEmpty,
          'B': [SimAssemblyProblem.noTakt],
        },
      );
    });

    test('and named while another study is not ready either', () async {
      // Fixing one study only to be told about the next is two trips to a panel
      // that knew both.
      await taktFor(lineId);
      await taktFor(otherLineId, until: DateTime(2026, 6, 30));
      await seedStudy(name: 'A', line: lineId, targets: [claddingId, millId]);
      await seedStudy(name: 'B', line: otherLineId, targets: [claddingId]);
      await resources.deleteWorkcenter(millId);

      final input = await simulation.assembleRun(projectId);

      expect(
        {for (final study in input.readiness) study.name: study.problems},
        {
          'A': [SimAssemblyProblem.unboundStep],
          'B': [SimAssemblyProblem.noTakt],
        },
      );
    });
  });

  group('readiness before the first takt period and in a gap (§7.2)', () {
    // The same rule as past the last one. A study here is needed on 20 and 21
    // August with four hours of work, so it starts on the evening of the 19th.

    SimRunResult runOf(SimRunInput input) => runSimulation(
      studies: input.studies,
      workcenters: input.workcenters,
    );

    test('a run that starts before a line s takt does not block it', () async {
      // The run's clock starts in March with the first study. The second line
      // states no takt until July, and its study does not start until August.
      await taktFor(lineId);
      await taktFor(otherLineId, from: DateTime(2026, 7));
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      final later = await seedStudy(name: 'B', line: otherLineId);

      final input = await simulation.assembleRun(projectId);
      expect(input.readiness.expand((r) => r.problems), isEmpty);
      expect(input.canRun, isTrue);

      final result = runOf(input);
      final released = [
        for (final order in result.orders)
          if (order.studyId == later) order.released,
      ];
      expect(released.map((at) => (at?.month, at?.day)), [(8, 19), (8, 20)]);
      expect(result.undelivered, isEmpty);
    });

    test('and it states the takt of its own start, not the run s', () async {
      // A run stores the takt at each study's first release (§7.10). In March
      // this line is at 3 hours; its study opens in August, at 9.
      await taktFor(lineId);
      await taktFor(otherLineId, hours: 3, until: DateTime(2026, 6, 30));
      await taktFor(otherLineId, hours: 9, from: DateTime(2026, 7));
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      await seedStudy(name: 'B', line: otherLineId);

      final later = (await simulation.assembleRun(projectId)).studies.last;

      expect(later.taktValue, 9);
      expect(later.releaseInterval, const Duration(hours: 9));
      expect(later.nextTaktChange, isNull);
    });

    test('a first need date in a gap does not block a covered start', () async {
      await taktFor(lineId, hours: 1, until: DateTime(2026, 8, 19));
      await taktFor(lineId, hours: 1, from: DateTime(2026, 9));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);
      expect(input.canRun, isTrue);

      final result = runOf(input);
      expect(result.orders.map((o) => o.released?.day), [19, 19]);
      expect(result.undelivered, isEmpty);
    });

    test('a start in a gap waits for the next period', () async {
      await taktFor(lineId, until: DateTime(2026, 8, 15));
      await taktFor(lineId, hours: 9, from: DateTime(2026, 8, 24));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);
      expect(input.canRun, isTrue);
      expect(input.studies.single.taktValue, 9);

      final result = runOf(input);
      expect(result.orders.first.released, DateTime(2026, 8, 24));
      expect(result.orders.map((o) => o.taktValue), [9, 9]);
      expect(result.undelivered, isEmpty);
    });

    test('a start before the first period waits for it', () async {
      await taktFor(
        lineId,
        from: DateTime(2026, 8, 24),
        until: DateTime(2026, 8, 31),
      );
      await taktFor(lineId, hours: 9, from: DateTime(2026, 9));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);
      expect(input.canRun, isTrue);
      expect(input.studies.single.taktValue, 6);
      expect(input.studies.single.nextTaktChange, DateTime(2026, 9));

      final result = runOf(input);
      expect(result.orders.first.released, DateTime(2026, 8, 24));
      expect(result.undelivered, isEmpty);
    });

    test('but one the run would give up before is blocked', () async {
      // The run's guard is five times its horizon (§7.8), and this horizon is a
      // day and a bit. Waiting for October, it would stop in August having
      // opened nothing, and call that demand over capacity.
      await taktFor(lineId, until: DateTime(2026, 8, 15));
      await taktFor(lineId, from: DateTime(2026, 10));
      await seedStudy(name: 'Current state', line: lineId);

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(input.readiness.single.problems, [SimAssemblyProblem.noTakt]);
    });

    test('nor one whose first order could never have been made', () async {
      // Nothing is open before the 24th, so no start can be walked back from
      // the 20th and the run would open nothing. The takt begins on the 24th
      // too, and its beginning is not something a study with no start waits for.
      final late = await workcenterFrom(DateTime(2026, 8, 24));
      await taktFor(lineId, from: DateTime(2026, 8, 24));
      await seedStudy(name: 'Current state', line: lineId, targets: [late]);

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(input.readiness.single.problems, [SimAssemblyProblem.noTakt]);
    });

    test('nor beside a study that has one, its material too late', () async {
      // The run starts in March with the first study and puts the second there
      // too, having no start of its own for it. Its takt comes round in July
      // and is over before the material its first order waits for arrives.
      final late = await workcenterFrom(DateTime(2026, 8, 24));
      await taktFor(lineId);
      await taktFor(
        otherLineId,
        from: DateTime(2026, 7),
        until: DateTime(2026, 7, 31),
      );
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      final id = await seedStudy(
        name: 'B',
        line: otherLineId,
        targets: [late],
      );
      final first = (await demand.loadOrders(id)).first;
      await demand.updateOrder(
        first.id,
        partId: first.partId,
        needDate: first.needDate,
        materialDate: DateTime(2026, 8, 10),
        batchSize: 1,
      );

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(input.readiness.last.problems, [SimAssemblyProblem.noTakt]);
    });

    test('in a gap or past the last period either', () async {
      final late = await workcenterFrom(DateTime(2026, 8, 24));
      await taktFor(lineId, until: DateTime(2026, 8, 15));
      await seedStudy(name: 'A', line: lineId, targets: [late]);
      await taktFor(otherLineId, until: DateTime(2026, 8, 15));
      await taktFor(otherLineId, from: DateTime(2026, 8, 24));
      await seedStudy(name: 'B', line: otherLineId, targets: [late]);

      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isFalse);
      expect(
        [for (final study in input.readiness) study.problems],
        [
          [SimAssemblyProblem.noTakt],
          [SimAssemblyProblem.noTakt],
        ],
      );
    });
  });

  group('the working day a takt in days is measured in (§7.2)', () {
    // Three shifts are open 22:40 a day, so three days of them are 68 hours.
    // No interval may be zero, and [ready] asserts it before a run is started: a
    // run at a zero one with an order waiting for material never ends, and would
    // hang the suite. The engine paces by the periods' and not by the stated one.

    Future<SimRunInput> ready() async {
      final input = await simulation.assembleRun(projectId);
      expect(input.readiness.expand((r) => r.problems), isEmpty);
      for (final study in input.studies) {
        expect(
          [
            study.releaseInterval,
            for (final period in study.taktPeriods) period.interval,
          ],
          everyElement(greaterThan(Duration.zero)),
        );
      }
      return input;
    }

    SimRunResult runOf(SimRunInput input) => runSimulation(
      studies: input.studies,
      workcenters: input.workcenters,
    );

    List<(int, int)> releasesOf(SimRunResult result, String studyId) => [
      for (final order in result.orders)
        if (order.studyId == studyId)
          (order.released!.month, order.released!.day),
    ];

    for (final material in [null, DateTime(2026, 8, 20)]) {
      final waiting = material == null ? '' : ', material late';
      test('is the study s own in a run of two$waiting', () async {
        // The run starts in March. The second line is staffed, and given a
        // takt, from July; its study opens in August.
        final late = await workcenterFrom(DateTime(2026, 7));
        await taktFor(lineId);
        await taktFor(otherLineId, days: 3, from: DateTime(2026, 7));
        await seedStudy(
          name: 'A',
          line: lineId,
          firstNeed: DateTime(2026, 3, 20),
        );
        final later = await seedStudy(
          name: 'B',
          line: otherLineId,
          targets: [late],
          secondMaterial: material,
        );

        final input = await ready();
        final study = input.studies.last;
        expect(study.releaseInterval, const Duration(hours: 68));
        expect(study.taktPeriods.single.interval, const Duration(hours: 68));

        final result = runOf(input);
        // From the Wednesday, three working days on: the weekend is not one.
        expect(releasesOf(result, later), [(8, 19), (8, 24)]);
        expect(result.undelivered, isEmpty);
      });
    }

    for (final material in [null, DateTime(2026, 7, 3)]) {
      final waiting = material == null ? '' : ', material late';
      test('is the next period s where the start waits for it$waiting', () async {
        // Started a fortnight early, before the line has a takt or a crew.
        final late = await workcenterFrom(DateTime(2026, 7));
        await taktFor(lineId, days: 3, from: DateTime(2026, 7));
        final id = await seedStudy(
          name: 'Current state',
          line: lineId,
          targets: [late],
          firstNeed: DateTime(2026, 7, 6),
          secondMaterial: material,
          startBufferDays: 14,
        );

        final input = await ready();
        expect(input.studies.single.releaseInterval, const Duration(hours: 68));

        final result = runOf(input);
        // Wednesday, Thursday and Friday whole: the third day closes with
        // Friday's night shift, on Saturday morning.
        expect(releasesOf(result, id), [(7, 1), (7, 4)]);
        expect(result.undelivered, isEmpty);
      });
    }

    test('is the first staffed one where the takt begins sooner', () async {
      // The line has a takt all year and a crew from July.
      final late = await workcenterFrom(DateTime(2026, 7));
      await taktFor(lineId, days: 3);
      await seedStudy(
        name: 'Current state',
        line: lineId,
        targets: [late],
        firstNeed: DateTime(2026, 7, 6),
        secondMaterial: DateTime(2026, 7, 3),
        startBufferDays: 14,
      );

      final input = await ready();
      expect(input.studies.single.releaseInterval, const Duration(hours: 68));
      expect(runOf(input).undelivered, isEmpty);
    });

    test('of the period the start waits for, not of the start', () async {
      // Three shifts while the study waits, one from the day its takt begins.
      final changing = await workcenterFrom(
        DateTime(2026),
        until: DateTime(2026, 6, 30),
      );
      await staff(
        changing,
        crew: const [1, 0, 0],
        from: DateTime(2026, 7),
        until: DateTime(2026, 12, 31),
      );
      await taktFor(lineId, days: 3, from: DateTime(2026, 7));
      await seedStudy(
        name: 'Current state',
        line: lineId,
        targets: [changing],
        firstNeed: DateTime(2026, 7, 6),
        startBufferDays: 14,
      );

      final input = await ready();
      expect(
        input.studies.single.releaseInterval,
        const Duration(hours: 26, minutes: 24),
      );
    });

    test('and skips a period with nobody on shift', () async {
      // One shift to the end of May, nobody in June, when the study starts, and
      // three from July. The crew that has already left sets nothing.
      final late = await workcenterFrom(DateTime(2026, 7));
      await staff(
        late,
        crew: const [1, 0, 0],
        from: DateTime(2026),
        until: DateTime(2026, 5, 31),
      );
      await staff(
        late,
        crew: const [0, 0, 0],
        from: DateTime(2026, 6),
        until: DateTime(2026, 6, 30),
      );
      await taktFor(lineId, days: 3);
      await seedStudy(
        name: 'Current state',
        line: lineId,
        targets: [late],
        firstNeed: DateTime(2026, 7, 6),
        startBufferDays: 14,
      );

      final input = await ready();
      expect(input.studies.single.releaseInterval, const Duration(hours: 68));
    });

    test('is a calendar day at a pace setter nobody ever staffs', () async {
      // Named by the study and visited by no part, so nothing else stops the
      // run. Its slots already fall on the wall clock, and an empty day would
      // put every one of them at the same instant.
      final unstaffed = await resources.createWorkcenter(
        plantId: plantId,
        name: 'DRL-01',
        lineIds: {lineId},
      );
      await taktFor(lineId, days: 3);
      final id = await seedStudy(
        name: 'Current state',
        line: lineId,
        secondMaterial: DateTime(2026, 8, 20),
      );
      await studies.insertStep(
        studyId: id,
        atPosition: 2,
        workcenterId: unstaffed,
      );
      await studies.updateStudy(
        id,
        name: 'Current state',
        paceSetterTargetId: unstaffed,
        paceSetterGiven: true,
      );

      final input = await ready();
      expect(input.studies.single.releaseInterval, const Duration(days: 3));

      final result = runOf(input);
      // Three calendar days on, a Saturday.
      expect(releasesOf(result, id), [(8, 19), (8, 22)]);
      expect(result.undelivered, isEmpty);
    });

    test('and a takt too short to be a second is one', () async {
      await taktFor(lineId, hours: 0.0001);
      await seedStudy(name: 'Current state', line: lineId);

      final input = await ready();
      expect(input.studies.single.releaseInterval, const Duration(seconds: 1));
    });

    test('follows a change of crew between two studies starts', () async {
      // Three shifts in March, when the run starts; one from July, when the
      // second study does. A 3-day takt there is three of those shorter days,
      // and so is the stock standing in front of it, less its availability.
      final changing = await workcenterFrom(
        DateTime(2026),
        until: DateTime(2026, 6, 30),
      );
      await staff(
        changing,
        crew: const [1, 0, 0],
        from: DateTime(2026, 7),
        until: DateTime(2026, 12, 31),
        availability: 0.5,
      );
      await FlowQueuesRepository(db).saveQueue(
        projectId: projectId,
        targetId: changing,
        stockMode: InventoryMode.quantity,
        stockQuantity: 2,
      );
      await taktFor(lineId);
      await taktFor(otherLineId, days: 3);
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      await seedStudy(name: 'B', line: otherLineId, targets: [changing]);

      final input = await ready();
      final day = input.workcenters[changing]!.calendar.openTimePerWorkingDay(
        DateTime(2026, 8, 19),
      );
      expect(day, const Duration(hours: 8, minutes: 48));

      final study = input.studies.last;
      expect(study.releaseInterval, const Duration(hours: 26, minutes: 24));
      expect(study.steps.single.queueStock, study.releaseInterval);
    });

    test('and so does the rework a balance leaves room for', () async {
      // Two like machines share ten hours. A takt of six holds six of them at
      // the first, and four where half its work is done again (§9.8). It is
      // from July, and the run starts in March.
      final type = await resources.createWorkcenterType('Lathe');
      final pair = [
        for (final name in ['TRN-11', 'TRN-12'])
          await resources.createWorkcenter(
            plantId: plantId,
            name: name,
            typeId: type,
            lineIds: {otherLineId},
          ),
      ];
      for (final id in pair) {
        await staff(id, from: DateTime(2026), until: DateTime(2026, 6, 30));
        await staff(
          id,
          from: DateTime(2026, 7),
          until: DateTime(2026, 12, 31),
          rework: 0.5,
        );
      }
      await taktFor(lineId);
      await taktFor(otherLineId);
      await seedStudy(
        name: 'A',
        line: lineId,
        firstNeed: DateTime(2026, 3, 20),
      );
      await seedStudy(
        name: 'B',
        line: otherLineId,
        targets: pair,
        time: const Duration(hours: 5),
      );

      final study = (await ready()).studies.last;
      final part = study.parts.values.single;
      final takt = study.taktKeyAt(DateTime(2026, 8, 19));
      expect(
        [
          for (final step in study.steps)
            step.orderWork(part.id, part, batchSize: 1, takt: takt),
        ],
        const [Duration(hours: 4), Duration(hours: 6)],
      );
    });

    test('and a balance is of the period the start waits for', () async {
      // Two like machines share ten hours at one day of takt, from July. The
      // study starts in June, when both have three full shifts and no rework.
      // From July they have one of 8:48, half of it available, a tenth of it
      // done again: 4:24 of work, and room for four hours at the first.
      final type = await resources.createWorkcenterType('Lathe');
      final pair = [
        for (final name in ['TRN-11', 'TRN-12'])
          await resources.createWorkcenter(
            plantId: plantId,
            name: name,
            typeId: type,
            lineIds: {lineId},
          ),
      ];
      for (final id in pair) {
        await staff(id, from: DateTime(2026), until: DateTime(2026, 6, 30));
        await staff(
          id,
          crew: const [1, 0, 0],
          from: DateTime(2026, 7),
          until: DateTime(2026, 12, 31),
          availability: 0.5,
          rework: 0.1,
        );
      }
      await taktFor(lineId, days: 1, from: DateTime(2026, 7));
      await seedStudy(
        name: 'Current state',
        line: lineId,
        targets: pair,
        time: const Duration(hours: 5),
        firstNeed: DateTime(2026, 7, 6),
        startBufferDays: 14,
      );

      final study = (await ready()).studies.single;
      final part = study.parts.values.single;
      final takt = study.taktKeyAt(DateTime(2026, 7));
      expect(
        [
          for (final step in study.steps)
            step.orderWork(part.id, part, batchSize: 1, takt: takt),
        ],
        const [Duration(hours: 4), Duration(hours: 6)],
      );
    });
  });

  group('a pacemaker no step reaches any more (§7.2)', () {
    // One shift where the flow's own two machines have three, so a 3-day takt
    // measured on its clock is 26 h 24 min and on theirs 68 h: which of them
    // paces the run is in every release.
    late String lathe;
    late String studyId;

    setUp(() async {
      lathe = await resources.createWorkcenter(
        plantId: plantId,
        name: 'TRN-06',
        lineIds: {lineId},
      );
      await staff(
        lathe,
        crew: const [1, 0, 0],
        from: DateTime(2026),
        until: DateTime(2026, 12, 31),
      );
      await taktFor(lineId, days: 3);
      studyId = await seedStudy(name: 'Current state', line: lineId);
    });

    Future<void> pace(String? targetId) => studies.updateStudy(
      studyId,
      name: 'Current state',
      paceSetterTargetId: targetId,
      paceSetterGiven: true,
    );

    Future<String> insertLathe() => studies.insertStep(
      studyId: studyId,
      atPosition: 2,
      workcenterId: lathe,
    );

    /// When each order was released and delivered, by the calendar.
    Future<List<(DateTime?, DateTime?)>> figures() async {
      final input = await simulation.assembleRun(projectId);
      final result = runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
      );
      return [
        for (final order in result.orders) (order.released, order.delivered),
      ];
    }

    test('is warned of, and the run goes ahead at the same figures', () async {
      final automatic = await figures();
      expect(
        (await simulation.assembleRun(projectId)).readiness.single.warnings,
        isEmpty,
        reason: 'a study left on automatic has lost nothing',
      );

      await pace(lathe);
      final input = await simulation.assembleRun(projectId);

      expect(input.canRun, isTrue);
      final readiness = input.readiness.single;
      expect(readiness.studyId, studyId);
      expect(readiness.problems, isEmpty);
      expect(readiness.warnings, [SimAssemblyWarning.paceSetterLost]);

      expect(input.studies.single.releaseInterval, const Duration(hours: 68));
      final lost = await figures();
      expect(lost, hasLength(2));
      expect(lost, automatic);
    });

    test('and so is one whose workcenter was deleted', () async {
      final automatic = await figures();
      await pace(lathe);
      await resources.deleteWorkcenter(lathe);

      final input = await simulation.assembleRun(projectId);
      expect(input.canRun, isTrue);
      expect(input.readiness.single.warnings, [
        SimAssemblyWarning.paceSetterLost,
      ]);
      expect(await figures(), automatic);
    });

    test('and counts again once the step is put back', () async {
      const chosen = Duration(hours: 26, minutes: 24);
      await pace(lathe);
      final step = await insertLathe();

      Future<void> expectPacedAt(
        Duration interval,
        List<SimAssemblyWarning> warnings,
      ) async {
        final input = await simulation.assembleRun(projectId);
        expect(input.studies.single.releaseInterval, interval);
        expect(input.readiness.single.warnings, warnings);
      }

      await expectPacedAt(chosen, const []);

      await studies.deleteNode(studyId, step);
      await expectPacedAt(const Duration(hours: 68), const [
        SimAssemblyWarning.paceSetterLost,
      ]);
      expect((await studies.loadStudy(studyId))!.paceSetterTargetId, lathe);

      await insertLathe();
      await expectPacedAt(chosen, const []);
    });

    test('is still known of a study that cannot run', () async {
      // A sequence that starts past the last takt period is refused after the
      // study has been assembled, and that must not lose what was found.
      await pace(lathe);
      await db.delete(db.taktPeriods).go();
      await taktFor(lineId, days: 3, until: DateTime(2026, 6, 30));

      final readiness = (await simulation.assembleRun(
        projectId,
      )).readiness.single;
      expect(readiness.problems, [SimAssemblyProblem.noTakt]);
      expect(readiness.warnings, [SimAssemblyWarning.paceSetterLost]);
    });
  });

  test('a machine not staffed yet still takes no share of a balance', () async {
    // Two like machines, the first of them staffed from September. In August it
    // has no takt of capacity to fill, so its twin does all ten hours and the
    // first order can be made on time. Only the gap between slots looks ahead
    // to the day somebody is there.
    final type = await resources.createWorkcenterType('Lathe');
    final pair = [
      for (final name in ['TRN-11', 'TRN-12'])
        await resources.createWorkcenter(
          plantId: plantId,
          name: name,
          typeId: type,
          lineIds: {lineId},
        ),
    ];
    final until = DateTime(2026, 12, 31);
    await staff(pair.first, from: DateTime(2026, 9), until: until);
    await staff(pair.last, from: DateTime(2026), until: until);
    await taktFor(lineId, days: 3);
    await seedStudy(
      name: 'Current state',
      line: lineId,
      targets: pair,
      time: const Duration(hours: 5),
    );

    final input = await simulation.assembleRun(projectId);
    expect(input.canRun, isTrue);

    final study = input.studies.single;
    final part = study.parts.values.single;
    final takt = study.taktKeyAt(DateTime(2026, 8, 19));
    expect(study.releaseCalendarId, pair.first);
    expect(study.releaseInterval, const Duration(hours: 68));
    expect(
      [
        for (final step in study.steps)
          step.orderWork(part.id, part, batchSize: 1, takt: takt),
      ],
      const [Duration.zero, Duration(hours: 10)],
    );
  });

  group('the schedule horizon (§11.1)', () {
    test('is the last date every schedule is defined for', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);

      // Everything seeded runs to the end of 2026.
      final input = await simulation.assembleRun(projectId);
      expect(input.scheduleHorizon, DateTime(2026, 12, 31));
    });

    test('takes the earliest of them, not the latest', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);

      // One workcenter defined only to mid-August. Past that date the run is
      // carrying its schedule forward, whatever the others say — so a figure
      // is only as defined as the least-defined thing that produced it.
      // Taking the maximum here would report the run covered to December.
      await schedules.createWorkcenterSchedulePeriod(
        projectId: projectId,
        workcenterId: claddingId,
        startDate: DateTime(2027),
        endDate: DateTime(2027, 8, 15),
        operatorsPerShift: const [1, 1, 1],
        availability: 1,
        rework: 0,
      );

      final input = await simulation.assembleRun(projectId);
      expect(input.scheduleHorizon, DateTime(2026, 12, 31));
    });

  test('reaches the stored run, so the warning survives a reload', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);
      final input = await simulation.assembleRun(projectId);

      final result = runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
        scheduleHorizon: input.scheduleHorizon,
      );

      // The engine carries it without reading it: past the horizon a schedule
      // is simply carried forward, and the run's job is to say so.
      expect(result.scheduleHorizon, DateTime(2026, 12, 31));
    });
  });

  group('capacity follows the schedule, not the demand (phase 9)', () {
    /// A workcenter the plant has scheduled and no study routes to — and it stops
    /// **half a year before** the two that carry work, which is the shape of
    /// the trap this phase is mostly about.
    Future<String> idleWorkcenter() async {
      final id = await resources.createWorkcenter(
        plantId: plantId,
        name: 'IDL-01',
        lineIds: {lineId},
      );
      await schedules.createWorkcenterSchedulePeriod(
        projectId: projectId,
        workcenterId: id,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 6, 30),
        operatorsPerShift: const [1, 1, 1],
        availability: 1,
        rework: 0,
      );
      return id;
    }

    test('it is capacity, and deliberately not a resource', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);
      final idle = await idleWorkcenter();

      final input = await simulation.assembleRun(projectId);

      // The resource model is what the routings reach, unchanged.
      expect(input.workcenters.keys, unorderedEquals([claddingId, millId]));
      // The capacity set is what the plant has scheduled — a superset.
      expect(
        input.scheduledWorkcenters.keys,
        unorderedEquals([claddingId, millId, idle]),
      );
    });

    test('a workcenter with no schedule at all stays out of both', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);
      // Scheduled by nobody, in any project: *unmodelled*, not idle. A row of
      // zeroes for it would invent a machine no one has said anything about.
      await resources.createWorkcenter(
        plantId: plantId,
        name: 'UNK-01',
        lineIds: {lineId},
      );

      final input = await simulation.assembleRun(projectId);

      expect(
        input.scheduledWorkcenters.values.map((w) => w.name),
        isNot(contains('UNK-01')),
      );
    });

    test('the idle workcenter does not drag the horizon back', () async {
      // **The trap in the phase.** `scheduleHorizon` is the *minimum* of each
      // schedule's last end date, so admitting a workcenter with no work to the
      // resource model in order to give it capacity rows would pull the
      // horizon back to whenever that machine happens to stop — here half a
      // year — and start firing §11.1's warning on a run with nothing wrong
      // with it. The horizon is computed over the workcenters the run uses.
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);
      await idleWorkcenter();

      final input = await simulation.assembleRun(projectId);

      expect(input.scheduleHorizon, DateTime(2026, 12, 31));
    });

    test('it gets capacity rows, bounded by its own schedule', () async {
      await taktFor(lineId);
      await seedStudy(name: 'Current state', line: lineId);
      final idle = await idleWorkcenter();

      final input = await simulation.assembleRun(projectId);
      final result = runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
        scheduledWorkcenters: input.scheduledWorkcenters,
        scheduleHorizon: input.scheduleHorizon,
      );

      // Nothing ran on it, and it is on the chart anyway — which is the whole
      // point: occupation is demand against capacity, and a denominator
      // clipped to its own numerator cannot draw a plant with room to spare.
      expect(result.steps.every((step) => step.workcenterId != idle), isTrue);
      final months = result.openByWorkcenterMonth[idle];
      expect(months, isNotNull);
      expect(
        months!.keys,
        unorderedEquals([for (var m = 1; m <= 6; m++) DateTime(2026, m)]),
        reason: 'January to June, and the grid goes ragged after it',
      );
      expect(months.values.every((open) => open > Duration.zero), isTrue);

      // And the workcenters that do carry work span their own full schedule,
      // which outlasts the run rather than stopping with it.
      expect(
        result.openByWorkcenterMonth[claddingId]!.keys,
        unorderedEquals([for (var m = 1; m <= 12; m++) DateTime(2026, m)]),
      );
    });
  });

}
