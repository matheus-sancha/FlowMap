import 'dart:math';

import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/demand/application/demand_table.dart';
import 'package:flowmap/src/features/demand/data/demand_repository.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view_builder.dart';
import 'package:flowmap/src/features/flow/data/flow_queues_repository.dart';
import 'package:flowmap/src/features/projects/data/projects_repository.dart';
import 'package:flowmap/src/features/resources/data/resources_repository.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/schedules/data/schedules_repository.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/data/simulation_repository.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flowmap/src/features/summary/application/summary_providers.dart';
import 'package:flowmap/src/features/summary/application/summary_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// One order, and the three places that say how a run of like machines shares it:
/// the map's boxes, the Summary's rows and the run's steps (DESIGN.md §6.2.1).
///
/// The rule is pinned in `takt_balance_test.dart`. What is asked here is that all
/// three are the same split: they once were not, whenever a machine did any of its
/// work again or an order was more than one piece (#69).
void main() {
  group('three like machines, 30 h a piece at each, one takt of 40 h', () {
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

    /// From a stored project, each surface reached the way the app reaches it, so
    /// that none of them can agree by being handed what it should have asked for.
    ///
    /// Hours of capacity spent at each machine, rework in them; and how long
    /// twenty pieces in front of the first machine and at goods-in last.
    Future<
      ({
        List<double> map,
        List<double> summary,
        List<double> run,
        List<Duration> stock,
      })
    >
    read({required double rework, required int batchSize}) async {
      final plantId = await resources.createPlant(name: 'Demo Plant');
      final cellId = await resources.createCell(
        plantId: plantId,
        name: 'Cell 1',
      );
      final lineId = await resources.createLine(cellId: cellId, name: 'Line 1');
      final typeId = await resources.createWorkcenterType('Lathe');
      final patterns = await resources.watchShiftPatterns().first;
      final projectId = await ProjectsRepository(db).createProject(
        name: 'Current state',
        plantId: plantId,
        shiftPatternId: patterns.firstWhere((p) => p.name == 'ABC').id,
      );
      await schedules.createTaktPeriod(
        projectId: projectId,
        productionLineId: lineId,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        takt: 40,
        unit: TaktUnit.hours,
      );
      final studyId = await studies.createStudy(
        projectId: projectId,
        productionCellId: cellId,
        productionLineId: lineId,
        name: 'Line 1',
      );
      final partId = await demand.createPart(
        studyId: studyId,
        partNumber: 'PN-1',
      );
      final lathes = <String>[];
      for (var i = 0; i < 3; i++) {
        final lathe = await resources.createWorkcenter(
          plantId: plantId,
          name: 'TRN-0$i',
          typeId: typeId,
          lineIds: {lineId},
        );
        lathes.add(lathe);
        await schedules.createWorkcenterSchedulePeriod(
          projectId: projectId,
          workcenterId: lathe,
          startDate: DateTime(2026),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: const [1, 1, 1],
          availability: 0.8,
          rework: rework,
        );
        await demand.setProcessTime(
          partId: partId,
          nodeId: await studies.insertStep(
            studyId: studyId,
            atPosition: i,
            workcenterId: lathe,
          ),
          time: const Duration(hours: 30),
        );
      }
      await FlowQueuesRepository(db).saveQueue(
        projectId: projectId,
        targetId: lathes.first,
        stockMode: InventoryMode.quantity,
        stockQuantity: 20,
      );
      await studies.setFlowEnd(
        studyId,
        inbound: true,
        name: 'Supplier',
        stock: 20,
      );
      await demand.createOrder(
        studyId: studyId,
        partId: partId,
        batchSize: batchSize,
        needDate: DateTime(2026, 8, 20),
      );
      await studies.setIncludedInSimulation(studyId, true);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          viewedPeriodProvider(studyId).overrideWithValue(
            ViewedPeriodState(DateTime(2026, 8), PeriodGranularity.month),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
        ..listen(flowViewProvider(studyId), (_, _) {})
        ..listen(summaryViewProvider(studyId), (_, _) {})
        ..listen(flowDataSourceSelectionProvider(studyId), (_, _) {})
        ..read(
          flowDataSourceSelectionProvider(studyId).notifier,
        ).select(FlowDataSource.singlePart);
      // The rows arrive on streams, so it is polled until it has all of them.
      SummaryView? summary;
      FlowView? map;
      for (
        var i = 0;
        i < 400 &&
            (summary?.ordersInPeriod != 1 ||
                (map?.steps.any((s) => s.processTime == null) ?? true) ||
                map?.demandBatchSize != batchSize);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        summary = container.read(summaryViewProvider(studyId));
        map = container.read(flowViewProvider(studyId)).value;
      }

      final input = await SimulationRepository(
        db,
        resources,
        schedules,
        studies,
        demand,
      ).assembleRun(projectId);
      final run = runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
      );

      return (
        map: [
          for (final step in map!.steps) step.processTime!.inSeconds / 3600,
        ],
        summary: [
          for (final lathe in lathes)
            summary!.targets
                    .firstWhere((t) => t.targetId == lathe)
                    .work
                    .inSeconds /
                3600,
        ],
        // The run stores the open time the work holds a machine for, and each of
        // these can work 80 % of it.
        run: [
          for (final lathe in lathes)
            run.steps
                    .firstWhere((s) => s.workcenterId == lathe)
                    .processSeconds! *
                0.8 /
                3600,
        ],
        stock: [
          map.queues.first.wait,
          input.studies.single.steps.first.queueStock,
          map.inbound!.wait,
        ],
      );
    }

    // Worked by hand. With 3.7 % rework one takt of 40 h holds 40 ÷ 1.037 =
    // 38.5728 h of measured work, so an order of one piece, 90 h, leaves
    // 12.8544 h for the last machine, and one of ten, 900 h, leaves it
    // 822.8544 h: 13.33 h and 853.30 h once charged.
    for (final (rework, batchSize, hours, taktsOfStock) in const [
      (0.0, 1, [40.0, 40.0, 10.0], 20),
      (0.037, 1, [40.0, 40.0, 13.33], 20),
      (0.0, 10, [40.0, 40.0, 820.0], 2),
      (0.037, 10, [40.0, 40.0, 853.30], 2),
    ]) {
      test('rework ${rework * 100} %, orders of $batchSize', () async {
        final (:map, :summary, :run, :stock) = await read(
          rework: rework,
          batchSize: batchSize,
        );
        final byHand = [for (final h in hours) closeTo(h, 0.005)];

        expect(map, byHand, reason: 'the map');
        expect(summary, byHand, reason: 'the Summary');
        expect(run, byHand, reason: 'the run');
        // Twenty pieces are two orders of ten, and one takt releases an order.
        expect(
          stock,
          List.filled(3, const Duration(hours: 40) * taktsOfStock),
          reason: 'the map\'s queue, the run\'s and goods-in',
        );
      });
    }
  });

  test('the three agree on random flows', () {
    // Everything that decides a split, mixed: types and gaps between them, pins,
    // steps with a takt of their own, steps the part skips, unequal machines.
    final random = Random(69);
    T oneOf<T>(List<T> from) => from[random.nextInt(from.length)];
    var shared = 0;
    var emptied = 0;

    for (var flow = 0; flow < 300; flow++) {
      final now = DateTime(2026, 8);
      final count = 2 + random.nextInt(6);
      final nodes = <FlowNode>[];
      final times = <String, Duration>{};
      final types = <String, String>{};
      final contexts = <String, WorkcenterContext>{};
      for (var i = 0; i < count; i++) {
        final id = 'W$i';
        final ownTakt = random.nextInt(6) == 0;
        nodes.add(
          FlowNode(
            id: 'n$i',
            studyId: 's',
            position: i,
            kind: FlowNodeKind.step,
            workcenterId: id,
            changeoverSeconds: 0,
            setupValue: 1,
            setupUnit: TaktUnit.minutes,
            balanceDisabled: random.nextInt(8) == 0 ? true : null,
            equivalentValue: ownTakt ? 1.0 + random.nextInt(20) : null,
            // No unit is hours, which is what the map has always read it as.
            equivalentUnit: ownTakt ? oneOf([null, TaktUnit.hours]) : null,
            inventoryUsesWorkingTime: false,
            createdAt: now,
            updatedAt: now,
          ),
        );
        if (random.nextInt(10) > 0) {
          times['n$i'] = random.nextInt(8) == 0
              ? Duration.zero
              : Duration(seconds: 1 + random.nextInt(oneOf([4, 40]) * 3600));
        }
        final type = oneOf(['Lathe', 'Lathe', 'Lathe', 'Mill', null]);
        if (type != null) types[id] = type;
        final schedule = WorkcenterScheduleSpec([
          WorkcenterSchedulePeriodSpec(
            startDate: DateTime(2026),
            endDate: DateTime(2026, 12, 31),
            operatorsPerShift: oneOf(const [
              [1, 1, 1],
              [1, 1, 0],
              [1, 0, 0],
            ]),
            availability: 0.6 + random.nextInt(41) / 100,
            rework: oneOf(const [0, 0, 0.025, 0.037, 0.2]),
          ),
        ]);
        contexts[id] = WorkcenterContext(
          workcenter: Workcenter(
            id: id,
            plantId: 'plant',
            parallelCapacity: 1,
            name: id,
            createdAt: now,
            updatedAt: now,
          ),
          calendar: WorkingCalendar.scheduled(
            pattern: _threeShifts,
            staffing: schedule,
          ),
          schedule: schedule,
          typeName: type,
        );
      }
      final study = Study(
        id: 's',
        projectId: 'p',
        productionCellId: 'c',
        productionLineId: 'l',
        name: 'Line 1',
        includeInSimulation: true,
        startBufferDays: 0,
        createdAt: now,
        updatedAt: now,
      );
      final takt = TaktScheduleSpec([
        TaktPeriodSpec(
          startDate: DateTime(2026),
          endDate: DateTime(2026, 12, 31),
          value: 1.0 + random.nextInt(4),
          unit: oneOf([TaktUnit.days, TaktUnit.hours]),
        ),
      ]);
      final part = DemandPart(
        id: 'p1',
        studyId: 's',
        partNumber: 'PN-1',
        createdAt: now,
        updatedAt: now,
      );
      final order = DemandOrder(
        id: 'o1',
        studyId: 's',
        partId: 'p1',
        sequence: 0,
        batchSize: oneOf(const [1, 1, 2, 7, 10]),
        needDate: DateTime(2026, 8, 20),
        createdAt: now,
        updatedAt: now,
      );

      final map = buildFlowView(
        study: study,
        nodes: nodes,
        contexts: contexts,
        pools: const {},
        poolMembers: const {},
        taktSchedule: takt,
        asOf: now,
        dataSource: FlowDataSource.singlePart,
        demand: FlowDemandInput(
          processTimes: {'p1': times},
          selectedPartId: 'p1',
          batchSize: order.batchSize,
        ),
      );
      final summary = buildSummary(
        flow: map,
        demand: DemandTable(
          parts: [part],
          columns: const [],
          times: {'p1': times},
        ),
        orders: [order],
      );
      final assembled = assembleSimStudy(
        study: study,
        nodes: nodes,
        parts: [part],
        processTimes: {'p1': times},
        orders: [order],
        taktSchedule: takt,
        resources: SimResourceContext(
          workcenterNames: {for (final id in contexts.keys) id: id},
          poolNames: const {},
          poolMembers: const {},
          workcenterTypeNames: types,
          productivePerWorkingDay: {
            for (final MapEntry(:key, :value) in contexts.entries)
              key:
                  value.calendar.openTimePerWorkingDay(now) *
                  value.schedule.availabilityOn(now),
          },
          openPerWorkingDay: {
            for (final MapEntry(:key, :value) in contexts.entries)
              key: value.calendar.openTimePerWorkingDay(now),
          },
          rework: {
            for (final MapEntry(:key, :value) in contexts.entries)
              key: value.schedule.reworkOn(now),
          },
        ),
        asOf: now,
      )!;
      final run = runSimulation(
        studies: [assembled],
        workcenters: {
          for (final MapEntry(:key, :value) in contexts.entries)
            key: SimWorkcenter(
              id: key,
              name: key,
              calendar: value.calendar,
              schedule: value.schedule,
            ),
        },
      );

      for (final (i, step) in map.steps.indexed) {
        final reason = 'flow $flow, step $i of $count';
        final row = summary.targets.firstWhere((t) => t.targetId == 'W$i');
        final work = step.processTime ?? Duration.zero;
        expect(row.work, work, reason: '$reason, Summary');

        final stored = run.steps.where((s) => s.workcenterId == 'W$i');
        expect(
          stored,
          hasLength(work == Duration.zero ? 0 : 1),
          reason: reason,
        );
        expect(row.changeovers, stored.length, reason: '$reason, changeovers');
        if (stored.firstOrNull case final spent?) {
          expect(
            spent.processSeconds! * step.availability!,
            closeTo(work.inSeconds, 1.5),
            reason: '$reason, run',
          );
        }
        if (step.isBalanced) shared++;
        if (step.isBalanced && work == Duration.zero) emptied++;
      }
    }

    // That it was not all flows with nothing to share.
    expect(shared, greaterThan(300));
    expect(emptied, greaterThan(30));
  });
}

final _threeShifts = ShiftPatternSpec(
  name: 'Three',
  cycleType: ShiftCycleType.rotating,
  workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5, 6, 7]),
  shifts: const [
    ShiftWindow(
      label: 'A',
      position: 0,
      startMinute: 6 * 60,
      endMinute: 14 * 60,
      breakSeconds: 1800,
    ),
    ShiftWindow(
      label: 'B',
      position: 1,
      startMinute: 14 * 60,
      endMinute: 22 * 60,
      breakSeconds: 1800,
    ),
    ShiftWindow(
      label: 'C',
      position: 2,
      startMinute: 22 * 60,
      endMinute: 6 * 60,
      breakSeconds: 0,
    ),
  ],
);
