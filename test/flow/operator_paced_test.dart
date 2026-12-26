import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/demand/application/demand_table.dart';
import 'package:flowmap/src/features/demand/application/mm3.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view_builder.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/application/theoretical_lead_time.dart';
import 'package:flowmap/src/features/summary/application/summary_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// A process time where the operators set the pace is one operator's work, and
/// the crew on shift divides it (DESIGN.md §6.1, §6.2, §7.5, #132). A run always
/// did; this holds the map, MM3 and the demand takt to the same.
///
/// `INS-01` is a bench and `HBM-04` a machine, both on two shifts of eight hours
/// with nothing lost, under a takt of two days: 32 h at either.
void main() {
  final now = DateTime(2026, 8);

  /// Works every day, so a working day is a day of the calendar and the map's
  /// lead time can be read against a run's.
  final twoShifts = ShiftPatternSpec(
    name: 'Two',
    cycleType: ShiftCycleType.rotating,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5, 6, 7]),
    shifts: const [
      ShiftWindow(
        label: 'Early',
        position: 0,
        startMinute: 6 * 60,
        endMinute: 14 * 60,
      ),
      ShiftWindow(
        label: 'Late',
        position: 1,
        startMinute: 14 * 60,
        endMinute: 22 * 60,
      ),
    ],
  );

  WorkcenterContext context(
    String id, {
    required bool labourPaced,
    List<int> crew = const [3, 3],
    double availability = 1,
    double rework = 0,
    String? type,
  }) {
    final schedule = WorkcenterScheduleSpec([
      WorkcenterSchedulePeriodSpec(
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: crew,
        availability: availability,
        rework: rework,
      ),
    ]);
    return WorkcenterContext(
      workcenter: Workcenter(
        id: id,
        plantId: 'plant-1',
        parallelCapacity: 1,
        name: id,
        createdAt: now,
        updatedAt: now,
      ),
      calendar: WorkingCalendar.scheduled(
        pattern: twoShifts,
        staffing: schedule,
      ),
      schedule: schedule,
      labourPaced: labourPaced,
      typeName: type,
    );
  }

  FlowNode step(
    int position, {
    String? workcenterId,
    String? poolId,
    double setupHours = 0,
  }) => FlowNode(
    id: 'node-$position',
    studyId: 'study-1',
    position: position,
    kind: FlowNodeKind.step,
    workcenterId: workcenterId,
    poolId: poolId,
    changeoverSeconds: 0,
    setupValue: setupHours,
    setupUnit: TaktUnit.hours,
    inventoryUsesWorkingTime: false,
    createdAt: now,
    updatedAt: now,
  );

  /// The map of [contexts] in order, for a part taking [hours] a piece at each.
  FlowView mapOf(
    List<WorkcenterContext> contexts, {
    required List<int> hours,
    int batchSize = 1,
    double setupHours = 0,
    FlowDataSource dataSource = FlowDataSource.singlePart,
  }) => buildFlowView(
    study: Study(
      id: 'study-1',
      projectId: 'project-1',
      productionCellId: 'cell-1',
      productionLineId: 'line-1',
      name: 'Current state',
      includeInSimulation: true,
      startBufferDays: 0,
      createdAt: now,
      updatedAt: now,
    ),
    nodes: [
      for (final (i, context) in contexts.indexed)
        step(i, workcenterId: context.workcenter.id, setupHours: setupHours),
    ],
    contexts: {for (final c in contexts) c.workcenter.id: c},
    pools: const {},
    poolMembers: const {},
    taktSchedule: TaktScheduleSpec([
      TaktPeriodSpec(
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        value: 2,
        unit: TaktUnit.days,
      ),
    ]),
    asOf: now,
    dataSource: dataSource,
    demand: FlowDemandInput(
      processTimes: {
        'p1': {
          for (final (i, h) in hours.indexed) 'node-$i': Duration(hours: h),
        },
      },
      selectedPartId: 'p1',
      piecesDueInPeriod: const {'p1': 1},
      batchSize: batchSize,
    ),
  );

  final bench = context('INS-01', labourPaced: true);
  final machine = context('HBM-04', labourPaced: false);

  group('72 h of labour at a bench with a crew of three', () {
    for (final source in [
      FlowDataSource.singlePart,
      FlowDataSource.weightedVariants,
    ]) {
      test('holds it for 24 h, three quarters of a takt: ${source.name}', () {
        final view = mapOf(
          [bench, machine],
          hours: [72, 72],
          dataSource: source,
        );

        final [atBench, atMachine] = view.nodes;
        expect(atBench.processTime, const Duration(hours: 24));
        expect(atBench.equivalence, closeTo(0.75, 1e-9));
        expect(atBench.ladderDays, closeTo(1.5, 1e-9));
        // What was measured there is still the 72, and the difference is the
        // crew's and not a rebalancing.
        expect(atBench.measuredProcessTime, const Duration(hours: 72));
        expect(atBench.isBalanced, isFalse);

        // The machine beside it has the same three people and is no faster for
        // them.
        expect(atMachine.processTime, const Duration(hours: 72));
        expect(atMachine.equivalence, closeTo(2.25, 1e-9));
        expect(atMachine.ladderDays, closeTo(4.5, 1e-9));

        expect(view.processTime, const Duration(hours: 96));
        expect(view.flowEquivalence, closeTo(96 / 64, 1e-9));
      });
    }

    test('the takt it is measured against is one of the clock', () {
      final view = mapOf([bench], hours: [72]);

      // The dummy part is one takt of the workcenter's own capacity, and no crew
      // makes a takt shorter (§6.1).
      expect(
        view.nodes.single.equivalentProcessTime,
        const Duration(hours: 32),
      );
      final dummy = mapOf(
        [bench],
        hours: [72],
        dataSource: FlowDataSource.flowEquivalent,
      ).nodes.single;
      expect(dummy.processTime, const Duration(hours: 32));
      expect(dummy.isBalanced, isFalse);
    });

    test('its batch and rework are divided, and its setup is not', () {
      final view = mapOf(
        [context('INS-01', labourPaced: true, rework: 0.25)],
        hours: [12],
        batchSize: 4,
        setupHours: 2,
      );

      // 12 h x 4 x 1.25 is 60 h of labour, 20 h for three people. A setup holds
      // the whole crew for as long as it takes (§7.5).
      expect(view.nodes.single.processTime, const Duration(hours: 20));
      expect(view.nodes.single.ladderTime, const Duration(hours: 22));
    });

    test('the demand takt is not read three times too short', () {
      final view = mapOf([bench], hours: [72]);
      final part = DemandPart(
        id: 'p1',
        studyId: 'study-1',
        partNumber: 'PN-1001',
        createdAt: now,
        updatedAt: now,
      );
      final table = DemandTable(
        parts: [part],
        columns: const [
          DemandColumn(nodeId: 'node-0', targetId: 'INS-01', title: 'INS-01'),
        ],
        times: const {
          'p1': {'node-0': Duration(hours: 72)},
        },
      );
      final orders = [
        for (var i = 0; i < 4; i++)
          DemandOrder(
            id: 'o$i',
            studyId: 'study-1',
            partId: 'p1',
            sequence: i,
            batchSize: 1,
            needDate: DateTime(2026, 8, 10 + i),
            createdAt: now,
            updatedAt: now,
          ),
      ];

      final takt = buildSummary(
        flow: view,
        demand: table,
        orders: orders,
      ).demandTakt!;
      // Four orders of three quarters. 31 days of 16 h over three takts of work.
      expect(takt.equivalents, closeTo(3, 1e-9));
      expect(takt.adjusted, Duration(seconds: (31 * 16 * 3600 / 3).round()));

      final mm3 = computeMm3(
        scope: const Mm3Scope(targetId: null, title: 'Flow'),
        orders: orders,
        table: table,
        steps: mm3StepsOf(view),
      );
      expect(
        mm3.points.map((p) => p.partEquivalence),
        everyElement(closeTo(0.75, 1e-9)),
      );
    });
  });

  test('two like benches share labour, and each is held for its share of it', () {
    // One takt of labour, 32 h, stays at the first and 8 h go to the second. The
    // run splits it the same way and divides both by its crew (§6.2.1).
    final view = mapOf(
      [
        context('INS-01', labourPaced: true, crew: const [2, 2], type: 'Bench'),
        context('INS-02', labourPaced: true, crew: const [4, 4], type: 'Bench'),
      ],
      hours: [20, 20],
    );

    expect(view.nodes.map((s) => s.processTime), const [
      Duration(hours: 16),
      Duration(hours: 2),
    ]);
    expect(view.nodes.map((s) => s.isBalanced), [true, true]);
    // What the tooltip says was measured is what the demand table holds.
    expect(
      view.nodes.map((s) => s.measuredProcessTime),
      everyElement(const Duration(hours: 20)),
    );
  });

  test('a pool is costed at the crew of the member it is read from', () {
    // As its day is, and as §7.9 walks it: the first.
    FlowView poolOf(List<WorkcenterContext> members) => buildFlowView(
      study: mapOf([bench], hours: [1]).study,
      nodes: [step(0, poolId: 'pool-1')],
      contexts: {for (final c in members) c.workcenter.id: c},
      pools: {
        'pool-1': WorkcenterPool(
          id: 'pool-1',
          plantId: 'plant-1',
          name: 'Inspection',
          createdAt: now,
          updatedAt: now,
        ),
      },
      poolMembers: {
        'pool-1': [for (final c in members) c.workcenter.id],
      },
      taktSchedule: TaktScheduleSpec(const []),
      asOf: now,
      dataSource: FlowDataSource.singlePart,
      demand: const FlowDemandInput(
        processTimes: {
          'p1': {'node-0': Duration(hours: 72)},
        },
        selectedPartId: 'p1',
      ),
    );

    expect(
      poolOf([bench, machine]).nodes.single.processTime,
      const Duration(hours: 24),
    );
    expect(
      poolOf([machine, bench]).nodes.single.processTime,
      const Duration(hours: 72),
    );
  });

  group('with no queues, the map and the run give one lead time', () {
    /// The working days of an order's theoretical lead time (§7.9) when it is
    /// released as the day opens, for the same part on the same workcenters.
    double runDays(
      List<WorkcenterContext> contexts, {
      required List<int> hours,
      required int batchSize,
      required double setupHours,
    }) {
      final released = DateTime(2026, 8, 3, 6);
      final walked = theoreticalLeadTime(
        nodes: [
          for (final (i, c) in contexts.indexed)
            SimStep(
              id: 'node-$i',
              position: i,
              title: c.workcenter.name,
              candidates: [c.workcenter.id],
              demandKey: 'node-$i',
              queue: SimQueue(targetId: c.workcenter.id),
              setupValue: setupHours,
              setupUnit: TaktUnit.hours,
            ),
        ],
        workcenters: {
          for (final c in contexts)
            c.workcenter.id: SimWorkcenter(
              id: c.workcenter.id,
              name: c.workcenter.name,
              calendar: c.calendar,
              schedule: c.schedule,
              labourPaced: c.labourPaced,
            ),
        },
        part: SimPart(
          id: 'p1',
          partNumber: 'PN-1001',
          processTimes: {
            for (final (i, h) in hours.indexed) 'node-$i': Duration(hours: h),
          },
        ),
        batchSize: batchSize,
        from: released,
      )!;
      final open = contexts.first.calendar.openTimeBetween(
        walked.start,
        walked.end,
      );
      return open.inSeconds / const Duration(hours: 16).inSeconds;
    }

    for (final (name, contexts, hours, batchSize, setupHours, days) in [
      ('the example', [bench, machine], [72, 72], 1, 0.0, 6.0),
      (
        'a batch, a setup and losses',
        [
          context('HBM-04', labourPaced: false, availability: 0.8, rework: 0.1),
          context(
            'INS-01',
            labourPaced: true,
            crew: const [2, 2],
            availability: 0.5,
            rework: 0.25,
          ),
        ],
        [8, 16],
        2,
        1.0,
        // (17.6 + 1) ÷ 12.8 at the machine and (20 + 1) ÷ 8 at the bench.
        18.6 / 12.8 + 21 / 8,
      ),
      (
        // Begun by the three on the early shift, and a run holds that crew's rate
        // for the whole job (§7.5).
        'shifts with different crews',
        [
          context('INS-01', labourPaced: true, crew: const [3, 1]),
        ],
        [72],
        1,
        0.0,
        1.5,
      ),
    ]) {
      test(name, () {
        final view = mapOf(
          contexts,
          hours: hours,
          batchSize: batchSize,
          setupHours: setupHours,
        );

        expect(view.leadTimeInDays, closeTo(days, 1e-3));
        expect(
          view.leadTimeInDays,
          closeTo(
            runDays(
              contexts,
              hours: hours,
              batchSize: batchSize,
              setupHours: setupHours,
            ),
            1e-3,
          ),
        );
      });
    }
  });
}
