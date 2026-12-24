import 'dart:math';

import 'package:drift/native.dart';
import 'package:flowmap/src/common/period_granularity.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/demand/data/demand_repository.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/projects/data/projects_repository.dart';
import 'package:flowmap/src/features/resources/data/resources_repository.dart';
import 'package:flowmap/src/features/schedules/data/schedules_repository.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/occupation_grid.dart';
import 'package:flowmap/src/features/simulation/data/simulation_repository.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flowmap/src/features/summary/application/summary_providers.dart';
import 'package:flowmap/src/features/summary/application/summary_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// One plant, one demand, and the two surfaces that state its occupation: the
/// Summary before a run and the Occupation grid after it (DESIGN.md §7.5, §8.4).
///
/// Both are reached the way the app reaches them, from a stored project, because
/// what this guards is that each of them is told how a workcenter is paced. A
/// test that handed them the flag would pass with either one never asking.
void main() {
  late AppDatabase db;
  late ResourcesRepository resources;
  late SchedulesRepository schedules;
  late StudiesRepository studies;
  late DemandRepository demand;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    resources = ResourcesRepository(db);
    schedules = SchedulesRepository(db, resources);
    studies = StudiesRepository(db);
    demand = DemandRepository(db);
  });

  tearDown(() => db.close());

  /// August 2026 at one inspection bench, `INS-01`: ten orders of 40 h a piece
  /// between two parts, alternating unless [sequence] says which each one is, so
  /// every order pays its changeover.
  Future<({TargetOccupation summary, OccupationCell grid})> august({
    required bool labourPaced,
    List<int> crew = const [3, 3, 3],
    double availability = 1,
    double rework = 0.05,
    double setup = 0,
    TaktUnit setupUnit = TaktUnit.hours,
    double teardownHours = 0,
    double? samePartPercent,
    List<int> sequence = const [0, 1, 0, 1, 0, 1, 0, 1, 0, 1],
    List<Duration> times = const [Duration(hours: 40), Duration(hours: 40)],
    bool archiveType = false,
  }) async {
    final plantId = await resources.createPlant(name: 'Werk Nord');
    final cellId = await resources.createCell(plantId: plantId, name: 'Cell A');
    final lineId = await resources.createLine(cellId: cellId, name: 'Line 1');
    final typeId = await resources.createWorkcenterType(
      'Bench',
      labourPaced: labourPaced,
    );
    final benchId = await resources.createWorkcenter(
      plantId: plantId,
      name: 'INS-01',
      typeId: typeId,
      lineIds: {lineId},
    );
    final patterns = await resources.watchShiftPatterns().first;
    final projectId = await ProjectsRepository(db).createProject(
      name: 'H2 2026',
      plantId: plantId,
      shiftPatternId: patterns.firstWhere((p) => p.name == 'ABC').id,
    );
    await schedules.createWorkcenterSchedulePeriod(
      projectId: projectId,
      workcenterId: benchId,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      operatorsPerShift: crew,
      availability: availability,
      rework: rework,
    );
    await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: lineId,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      takt: 6,
      unit: TaktUnit.hours,
    );
    final studyId = await studies.createStudy(
      projectId: projectId,
      productionCellId: cellId,
      productionLineId: lineId,
      name: 'Current state',
    );
    final stepId = await studies.insertStep(
      studyId: studyId,
      atPosition: 0,
      workcenterId: benchId,
      setupValue: setup,
      setupUnit: setupUnit,
      teardownValue: teardownHours,
      teardownUnit: TaktUnit.hours,
      samePartPercent: samePartPercent,
    );
    final parts = [
      for (final number in ['PN1', 'PN2'])
        await demand.createPart(studyId: studyId, partNumber: number),
    ];
    for (final (i, partId) in parts.indexed) {
      await demand.setProcessTime(
        partId: partId,
        nodeId: stepId,
        time: times[i],
      );
    }
    // Due from the 12th, so every order both arrives and is due in August.
    for (final (i, part) in sequence.indexed) {
      await demand.createOrder(
        studyId: studyId,
        partId: parts[part],
        needDate: DateTime(2026, 8, 12 + i),
      );
    }
    await studies.setIncludedInSimulation(studyId, true);
    if (archiveType) await resources.setWorkcenterTypeArchived(typeId, true);

    // The Summary, as the tab reads it.
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        viewedPeriodProvider(studyId).overrideWithValue(
          ViewedPeriodState(DateTime(2026, 8), PeriodGranularity.month),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(summaryViewProvider(studyId), (_, _) {});
    // The rows arrive on streams, so it is polled until it has all of them.
    SummaryView? summary;
    for (
      var i = 0;
      i < 400 && summary?.ordersInPeriod != sequence.length;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      summary = container.read(summaryViewProvider(studyId));
    }

    // The grid, off a run stored and read back.
    final input = await SimulationRepository(
      db,
      resources,
      schedules,
      studies,
      demand,
    ).assembleRun(projectId);
    final runs = SimulationRunsRepository(db);
    final runId = await runs.saveRun(
      projectId: projectId,
      result: runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
        scheduledWorkcenters: input.scheduledWorkcenters,
        scheduleHorizon: input.scheduleHorizon,
      ),
      studies: input.studies,
      workcenters: input.workcenters,
    );
    final grid = occupationGrid(run: (await runs.loadRun(runId))!)!;

    return (
      summary: summary!.targets.single,
      grid: grid.rows.single.cells[DateTime(2026, 8)]!,
    );
  }

  test('a bench with a crew of three reads the same on both', () async {
    final (:summary, :grid) = await august(
      labourPaced: true,
      availability: 0.8,
    );

    // 21 working days of the ABC pattern's 22:40, by hand: 476 h open, so
    // 1,428 operator-hours, of which 80 % can be worked. Ten orders of 40 h at
    // 5 % rework are 420 h of one operator's work.
    expect(summary.work, const Duration(hours: 420));
    expect(summary.occupation, closeTo(420 / (1428 * 0.8), 0.0001));
    expect(summary.occupation, closeTo(grid.ratio!, 0.0001));
  });

  for (final availability in [1.0, 0.8]) {
    test(
      'its changeovers count for the whole crew on both, at $availability',
      () async {
        final (:summary, :grid) = await august(
          labourPaced: true,
          availability: availability,
          setup: 2,
        );

        // Ten changeovers of two hours, each holding three people. The Summary
        // counts usable hours and the run the hours they held, 75 of them at 80 %,
        // each over hours of its own kind (§8.4).
        expect(summary.changeovers, 10);
        expect(summary.changeoverTime, const Duration(hours: 60));
        expect(grid.changeover, summary.changeoverTime * (1 / availability));
        expect(
          summary.occupation,
          closeTo(480 / (1428 * availability), 0.0001),
        );
        expect(summary.occupation, closeTo(grid.ratio!, 0.0001));
      },
    );
  }

  test('archiving its type leaves it operator-paced on both', () async {
    final (:summary, :grid) = await august(
      labourPaced: true,
      archiveType: true,
    );

    expect(summary.occupation, closeTo(420 / 1428, 0.0001));
    expect(summary.occupation, closeTo(grid.ratio!, 0.0001));
  });

  for (final availability in [1.0, 0.8]) {
    test(
      'a machine with a crew of three is on the clock, at $availability',
      () async {
        final (:summary, :grid) = await august(
          labourPaced: false,
          availability: availability,
          setup: 2,
        );

        expect(summary.changeoverTime, const Duration(hours: 20));
        expect(grid.changeover, summary.changeoverTime * (1 / availability));
        expect(summary.occupation, closeTo(440 / (476 * availability), 0.0001));
        expect(summary.occupation, closeTo(grid.ratio!, 0.0001));
      },
    );
  }

  /// One workcenter, whatever is typed at it (#70). A pool is left out, because
  /// a run splits its orders between the members and so pays other changeovers
  /// than the sequence does.
  for (var seed = 0; seed < 40; seed++) {
    test(
      'any setup at any availability reads the same on both, $seed',
      () async {
        final random = Random(seed);
        T pick<T>(List<T> of) => of[random.nextInt(of.length)];

        final availability = pick([0.2, 0.55, 0.77, 0.8, 0.95, 1.0]);
        final teardown = pick([0.0, 0.0, 1.0, 2.5]);
        final crew = [for (var i = 0; i < 3; i++) 1 + random.nextInt(3)];
        final labourPaced = random.nextBool();
        final (:summary, :grid) = await august(
          labourPaced: labourPaced,
          // One crew size for the whole day at a bench: which shift a changeover
          // falls in is the run's to say and the Summary takes the average.
          crew: labourPaced ? List.filled(3, crew.first) : crew,
          availability: availability,
          rework: pick([0.0, 0.1]),
          setup: pick([0.25, 0.5, 1.0]),
          setupUnit: pick([TaktUnit.hours, TaktUnit.days]),
          teardownHours: teardown,
          samePartPercent: pick([null, 0, 0.4, 1]),
          sequence: [for (var i = 0; i < 10; i++) random.nextInt(2)],
          times: [
            for (var i = 0; i < 2; i++)
              Duration(minutes: 30 + random.nextInt(600)),
          ],
        );

        // The first order of all finds nothing to strip, which a run knows and
        // the Summary charges like any other.
        final people = labourPaced ? crew.first : 1;
        final unstripped = teardown * people;
        double hours(Duration of) => of.inSeconds / 3600;

        expect(
          hours(grid.changeover) * availability,
          closeTo(hours(summary.changeoverTime) - unstripped, 0.02),
        );
        expect(
          grid.ratio! * hours(summary.availableProductive),
          closeTo(hours(summary.required) - unstripped, 0.02),
        );
      },
    );
  }
}
