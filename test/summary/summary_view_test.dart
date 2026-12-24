import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/demand/application/demand_table.dart';
import 'package:flowmap/src/features/demand/application/mm3.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view_builder.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/summary/application/summary_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// Occupation, operators and demand takt (DESIGN.md §8).
void main() {
  final now = DateTime(2026, 8, 1);

  /// A pattern open exactly ten hours on every day of the week, so a month's
  /// available hours are a number that can be checked by hand.
  final tenHoursDaily = ShiftPatternSpec(
    name: 'Ten',
    cycleType: ShiftCycleType.rotating,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5, 6, 7]),
    shifts: const [
      ShiftWindow(
        label: 'Day',
        position: 0,
        startMinute: 6 * 60,
        endMinute: 16 * 60,
        breakSeconds: 0,
      ),
    ],
  );

  Study study() => Study(
    id: 'study-1',
    projectId: 'project-1',
    productionCellId: 'cell-1',
    productionLineId: 'line-1',
    name: 'Current state',
    includeInSimulation: false,
    startBufferDays: 0,
    createdAt: now,
    updatedAt: now,
  );

  FlowNode step(
    int position,
    String workcenterId, {
    int changeover = 0,
    double? samePartPercent,
  }) =>
      FlowNode(
        id: 'node-$position',
        studyId: 'study-1',
        position: position,
        kind: FlowNodeKind.step,
        workcenterId: workcenterId,
        changeoverSeconds: 0,
        setupValue: changeover == 0 ? null : changeover.toDouble(),
        setupUnit: TaktUnit.seconds,
        samePartPercent: samePartPercent,
        inventoryUsesWorkingTime: false,
        createdAt: now,
        updatedAt: now,
      );

  WorkcenterContext context(
    String id, {
    List<int> operators = const [1],
    double availability = 1,
    double rework = 0,
    int units = 1,
    bool labourPaced = false,
    ShiftPatternSpec? pattern,
    String? typeName,
  }) {
    final schedule = WorkcenterScheduleSpec([
      WorkcenterSchedulePeriodSpec(
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: operators,
        availability: availability,
        rework: rework,
      ),
    ]);
    return WorkcenterContext(
      workcenter: Workcenter(
        id: id,
        plantId: 'plant-1',
        parallelCapacity: units,
        name: id,
        createdAt: now,
        updatedAt: now,
      ),
      calendar: WorkingCalendar.scheduled(
        pattern: pattern ?? tenHoursDaily,
        staffing: schedule,
      ),
      schedule: schedule,
      labourPaced: labourPaced,
      typeName: typeName,
    );
  }

  FlowView flowOf({
    required List<FlowNode> nodes,
    required Map<String, WorkcenterContext> contexts,
    Map<String, WorkcenterPool> pools = const {},
    Map<String, List<String>> poolMembers = const {},
  }) => buildFlowView(
    study: study(),
    nodes: nodes,
    contexts: contexts,
    pools: pools,
    poolMembers: poolMembers,
    taktSchedule: TaktScheduleSpec([
      TaktPeriodSpec(
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 12, 31),
        value: 1,
        unit: TaktUnit.days,
      ),
    ]),
    // August 2026: 31 days, ten open hours each = 310 hours.
    asOf: DateTime(2026, 8, 1),
  );

  DemandPart part(String id, String number) => DemandPart(
    id: id,
    studyId: 'study-1',
    partNumber: number,
    createdAt: now,
    updatedAt: now,
  );

  DemandOrder order(
    String id,
    int sequence,
    String partId, {
    int batch = 1,
    int day = 15,
    int month = 8,
  }) => DemandOrder(
    id: id,
    studyId: 'study-1',
    partId: partId,
    sequence: sequence,
    batchSize: batch,
    needDate: DateTime(2026, month, day),
    createdAt: now,
    updatedAt: now,
  );

  const oneColumn = [
    DemandColumn(nodeId: 'node-0', targetId: 'CLD-01', title: 'CLD-01'),
  ];

  group('occupation', () {
    test('required over available productive hours', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [
          for (var i = 0; i < 20; i++) order('o$i', i, 'p1'),
        ],
      );

      final target = summary.targets.single;
      // 31 days x 10 h = 310 available; 20 orders x 10 h = 200 required.
      expect(target.availableProductive, const Duration(hours: 310));
      expect(target.required, const Duration(hours: 200));
      expect(target.occupation, closeTo(200 / 310, 0.0001));
      expect(target.isOverloaded, isFalse);
    });

    test('a second unit doubles the hours, as a second pool member does', () {
      SummaryView summaryWith(int units) => buildSummary(
        flow: flowOf(
          nodes: [step(0, 'HTR-02')],
          contexts: {'HTR-02': context('HTR-02', units: units)},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [
          for (var i = 0; i < 31; i++) order('o$i', i, 'p1'),
        ],
      );

      final alone = summaryWith(1).targets.single;
      final pair = summaryWith(2).targets.single;

      // 31 days x 10 h against 31 orders x 10 h: exactly full on one unit.
      expect(alone.availableProductive, const Duration(hours: 310));
      expect(alone.occupation, closeTo(1.0, 0.0001));

      // A second unit is the same arithmetic a second pool member gets, and it
      // has to be — otherwise the Summary calls HTR-02 overloaded while the run
      // has it idle half the time.
      expect(pair.availableProductive, const Duration(hours: 620));
      expect(pair.occupation, closeTo(0.5, 0.0001));

      // The work itself is untouched. Units are capacity, not a discount on
      // what a part needs — §4.4's oldest trap, arriving from a new direction.
      expect(pair.required, alone.required);
    });

    test('availability derates the hours once, never twice', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01', availability: 0.5)},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      final target = summary.targets.single;
      expect(target.availableProductive, const Duration(hours: 155));
      // The part's own time is untouched: dividing by availability here as
      // well is §4.4's oldest trap.
      expect(target.required, const Duration(hours: 10));
    });

    test('rework is charged against the work, not the hours', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01', rework: 0.037)},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 100)},
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      expect(
        summary.targets.single.work,
        Duration(seconds: (100 * 3600 * 1.037).round()),
      );
    });

    test('batch size multiplies the work', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 1)},
          },
        ),
        orders: [order('o0', 0, 'p1', batch: 10)],
      );

      expect(summary.targets.single.work, const Duration(hours: 10));
    });

    test('only orders due in the period count', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [
          order('o0', 0, 'p1', month: 7),
          order('o1', 1, 'p1', month: 8),
          order('o2', 2, 'p1', month: 9),
        ],
      );

      expect(summary.ordersInPeriod, 1);
      expect(summary.targets.single.work, const Duration(hours: 10));
    });

    test('a workcenter two steps visit carries both visits', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [
            step(0, 'CLD-01'),
            step(1, 'HTR-02'),
            step(2, 'CLD-01'),
          ],
          contexts: {
            'CLD-01': context('CLD-01'),
            'HTR-02': context('HTR-02'),
          },
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'CLD-01', title: 'CLD-01'),
            DemandColumn(nodeId: 'node-1', targetId: 'HTR-02', title: 'HTR-02'),
            DemandColumn(nodeId: 'node-2', targetId: 'CLD-01', title: 'CLD-01'),
          ],
          times: {
            'p1': {
              // **Two passes, and since §9 they may cost different amounts.**
              // Twelve and eight rather than ten twice, so the total could not
              // come out right by doubling either one of them.
              'node-0': const Duration(hours: 12),
              'node-1': const Duration(hours: 1),
              'node-2': const Duration(hours: 8),
            },
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      final cladding = summary.targets.firstWhere((t) => t.targetId == 'CLD-01');
      expect(cladding.visits, 2);
      // One machine, two passes, each charged its own work.
      expect(cladding.work, const Duration(hours: 20));
      expect(summary.bottleneck?.title, 'CLD-01');
    });

    test('a workcenter with no hours is not ranked as the bottleneck', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'OPEN'), step(1, 'SHUT')],
          contexts: {
            'OPEN': context('OPEN'),
            'SHUT': context('SHUT', operators: const [0]),
          },
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'OPEN', title: 'OPEN'),
            DemandColumn(nodeId: 'node-1', targetId: 'SHUT', title: 'SHUT'),
          ],
          times: {
            'p1': {
              'node-0': const Duration(hours: 10),
              'node-1': const Duration(hours: 10),
            },
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      // A division by zero dressed up as "infinitely busy" would rank a shut
      // workcenter first and hide the real constraint.
      final shut = summary.targets.firstWhere((t) => t.targetId == 'SHUT');
      expect(shut.occupation, isNull);
      expect(summary.bottleneck?.targetId, 'OPEN');
    });

    test('a part with no time here is reported, not treated as free', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1'), part('p2', 'PN2')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [order('o0', 0, 'p1'), order('o1', 1, 'p2')],
      );

      expect(summary.targets.single.partsWithoutTimes, 1);
    });
  });

  test('like machines side by side carry each order\'s balanced share (#69)', () {
    // A takt here is one day of ten hours, and the first machine takes that much of
    // each order, however large: 12 h of work splits 10 + 2, ten pieces of it
    // 10 + 110, and the 7 h of the other part all fit on the first.
    final summary = buildSummary(
      flow: flowOf(
        nodes: [
          step(0, 'HBM-04', changeover: 3600),
          step(1, 'HBM-14', changeover: 3600),
        ],
        contexts: {
          'HBM-04': context('HBM-04', typeName: 'HBM'),
          'HBM-14': context('HBM-14', typeName: 'HBM'),
        },
      ),
      demand: DemandTable(
        parts: [part('p1', 'PN-1015'), part('p2', 'PN-1016')],
        columns: const [
          DemandColumn(nodeId: 'node-0', targetId: 'HBM-04', title: 'HBM-04'),
          DemandColumn(nodeId: 'node-1', targetId: 'HBM-14', title: 'HBM-14'),
        ],
        times: const {
          'p1': {'node-0': Duration(hours: 6), 'node-1': Duration(hours: 6)},
          'p2': {'node-0': Duration(hours: 3), 'node-1': Duration(hours: 4)},
        },
      ),
      orders: [
        order('o1', 0, 'p1'),
        order('o2', 1, 'p1', batch: 10),
        order('o3', 2, 'p2'),
      ],
    );
    TargetOccupation at(String id) =>
        summary.targets.firstWhere((t) => t.targetId == id);

    expect(at('HBM-04').work, const Duration(hours: 10 + 10 + 7));
    expect(at('HBM-14').work, const Duration(hours: 2 + 110));
    // The last order never reaches the second machine, so it is not set up for it.
    expect(at('HBM-04').changeoverTime, const Duration(hours: 2));
    expect(at('HBM-14').changeoverTime, const Duration(hours: 1));
  });

  group('changeover', () {
    Duration requiredWith(
      List<String> sequence, {
      int changeover = 3600,
      double? samePartPercent,
    }) {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [
            step(
              0,
              'CLD-01',
              changeover: changeover,
              samePartPercent: samePartPercent,
            ),
          ],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1'), part('p2', 'PN2')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 1)},
            'p2': {'node-0': const Duration(hours: 1)},
          },
        ),
        orders: [
          for (var i = 0; i < sequence.length; i++)
            order('o$i', i, sequence[i]),
        ],
      );
      return summary.targets.single.changeoverTime;
    }

    test('is charged only when the part changes', () {
      // Like with like is genuinely cheaper, which is what makes the sequence
      // worth optimising (§7.6, §6.3). Both sequences pay one setup for the
      // cold start — an empty workcenter is set up for nothing — so what the
      // sequence buys is the two changes it avoids, not all three setups.
      expect(requiredWith(['p1', 'p1', 'p1']), const Duration(hours: 1));
      expect(requiredWith(['p1', 'p2', 'p1']), const Duration(hours: 3));
    });

    test('a repeat pays a percentage of it rather than nothing (§7.6)', () {
      // The lever the field asked for: like-with-like need not be *free*, and
      // saying it is free is only right for a workcenter that keeps its tooling.
      // At 50 % the two repeats cost half a setup each, which is what makes
      // this the Summary agreeing with the engine rather than a second opinion.
      expect(
        requiredWith(['p1', 'p1', 'p1'], samePartPercent: 50),
        const Duration(hours: 2),
      );
      // 100 % is the pathological end: batching buys nothing at all, and the
      // smooth sequence costs exactly what the mixed one does.
      expect(
        requiredWith(['p1', 'p1', 'p1'], samePartPercent: 100),
        const Duration(hours: 3),
      );
    });

    test('the first order of the period is compared with the one before it', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01', changeover: 3600)],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1'), part('p2', 'PN2')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 1)},
            'p2': {'node-0': const Duration(hours: 1)},
          },
        ),
        orders: [
          // July's last order, then August's — a different part, so August
          // pays for the change even though July is out of the period.
          order('o0', 0, 'p1', month: 7),
          order('o1', 1, 'p2', month: 8),
        ],
      );

      expect(summary.targets.single.changeovers, 1);
    });

    test('a part with a zero time is not set up for, and breaks no repeat', () {
      // A zero says *does not route here* (§6.2.1, §9.7), so p2 never reaches
      // the workcenter: the p1 either side of it are consecutive there, and all
      // that is paid is the first setup.
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-10', changeover: 3600)],
          contexts: {'CLD-10': context('CLD-10')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN-1001-1'), part('p2', 'PN-1022-1')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'CLD-10', title: 'CLD-10'),
          ],
          times: {
            'p1': {'node-0': const Duration(hours: 1)},
            'p2': {'node-0': Duration.zero},
          },
        ),
        orders: [order('o0', 0, 'p1'), order('o1', 1, 'p2'), order('o2', 2, 'p1')],
      );

      expect(summary.targets.single.changeovers, 1);
      expect(summary.targets.single.changeoverTime, const Duration(hours: 1));
    });

    test('a workcenter visited twice charges only the steps a part takes', () {
      // Rough and finish on one machine. p1 takes both passes and p2 only the
      // first, so p2 pays the first step's hour and never the second's four.
      final summary = buildSummary(
        flow: flowOf(
          nodes: [
            step(0, 'CLD-10', changeover: 3600),
            step(1, 'CLD-10', changeover: 4 * 3600),
          ],
          contexts: {'CLD-10': context('CLD-10')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN-1001-1'), part('p2', 'PN-1022-1')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'CLD-10', title: 'CLD-10'),
            DemandColumn(nodeId: 'node-1', targetId: 'CLD-10', title: 'CLD-10'),
          ],
          times: {
            'p1': {
              'node-0': const Duration(hours: 1),
              'node-1': const Duration(hours: 1),
            },
            'p2': {'node-0': const Duration(hours: 1), 'node-1': Duration.zero},
          },
        ),
        orders: [order('o0', 0, 'p1'), order('o1', 1, 'p2')],
      );

      expect(summary.targets.single.changeovers, 3);
      expect(summary.targets.single.changeoverTime, const Duration(hours: 6));
    });
  });

  group('operators', () {
    test('needed is allocated at this load', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {
            'CLD-01': context('CLD-01', operators: const [2]),
          },
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 310)},
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      final target = summary.targets.single;
      expect(target.operatorsAllocated, 2);
      // Exactly full: the crew it has is the crew it needs.
      expect(target.occupation, closeTo(1.0, 0.0001));
      expect(target.operatorsNeeded, closeTo(2.0, 0.0001));
    });
  });

  group('demand takt', () {
    test('raw counts orders, adjusted counts equivalents', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1'), part('p2', 'PN2')],
          columns: oneColumn,
          times: {
            // The takt is one day = 10 productive hours here, so PN1 is worth
            // one equivalent and PN2 three.
            'p1': {'node-0': const Duration(hours: 10)},
            'p2': {'node-0': const Duration(hours: 30)},
          },
        ),
        orders: [order('o0', 0, 'p1'), order('o1', 1, 'p2')],
      );

      final takt = summary.demandTakt!;
      expect(takt.paceSetterTitle, 'CLD-01');
      expect(takt.available, const Duration(hours: 310));
      expect(takt.orders, 2);
      expect(takt.equivalents, closeTo(4.0, 0.0001));

      // What a visitor expects: 310 h for two orders.
      expect(takt.raw, const Duration(hours: 155));
      // What actually matters: 310 h for four takts of work.
      expect(takt.adjusted, const Duration(minutes: 4650));
      expect(takt.configured, const Duration(hours: 10));
    });

    test('no orders due means no demand takt to state', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'CLD-01')],
          contexts: {'CLD-01': context('CLD-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: oneColumn,
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [order('o0', 0, 'p1', month: 9)],
      );

      expect(summary.demandTakt!.raw, isNull);
      expect(summary.demandTakt!.adjusted, isNull);
    });

    test('an equivalent has the rework in it, as MM3 measures it (#70)', () {
      final flow = flowOf(
        nodes: [step(0, 'HBM-04'), step(1, 'HTR-01')],
        contexts: {
          'HBM-04': context('HBM-04', rework: 0.25),
          'HTR-01': context('HTR-01'),
        },
      );
      final demand = DemandTable(
        parts: [part('p1', 'PN-1001'), part('p2', 'PN-1008')],
        columns: const [
          DemandColumn(nodeId: 'node-0', targetId: 'HBM-04', title: 'HBM-04'),
          DemandColumn(nodeId: 'node-1', targetId: 'HTR-01', title: 'HTR-01'),
        ],
        times: {
          'p1': {
            'node-0': const Duration(hours: 20),
            'node-1': const Duration(hours: 5),
          },
          'p2': {'node-0': const Duration(hours: 8)},
        },
      );
      final orders = [order('o0', 0, 'p1', batch: 3), order('o1', 1, 'p2')];

      final takt = buildSummary(
        flow: flow,
        demand: demand,
        orders: orders,
      ).demandTakt!;

      // One takt is ten hours at each of the two. PN-1001 is 20 h with a
      // quarter again and 5 h, 30 of 20, three times; PN-1008 is 8 h with a
      // quarter, 10 of 20. Without the rework they were 1.25 and 0.4.
      expect(takt.equivalents, closeTo(3 * 1.5 + 0.5, 1e-9));
      // And the sequence chart's own figure for the same two orders.
      final mm3 = computeMm3(
        table: demand,
        orders: orders,
        steps: mm3StepsOf(flow),
        scope: const Mm3Scope(targetId: null, title: 'Flow'),
      );
      expect(
        takt.equivalents,
        closeTo(mm3.points.fold(0.0, (sum, p) => sum + p.slotLoad!), 1e-9),
      );
    });

    test('a part with no time anywhere is worth no takts', () {
      final takt = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'HTR-01')],
          contexts: {'HTR-01': context('HTR-01')},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN-1001'), part('p2', 'PN-1008')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'HTR-01', title: 'HTR-01'),
          ],
          times: {
            'p1': {'node-0': const Duration(hours: 10)},
          },
        ),
        orders: [order('o0', 0, 'p1'), order('o1', 1, 'p2')],
      ).demandTakt!;

      expect(takt.orders, 2);
      expect(takt.equivalents, closeTo(1, 1e-9));
    });

    /// Ten orders of 31 h at one step, sent to [members] as one pool, and of an
    /// hour at the machine [then].
    SummaryView pooled(
      Map<String, WorkcenterContext> members, {
      Map<String, WorkcenterContext> then = const {},
    }) => buildSummary(
      flow: flowOf(
        nodes: [
          FlowNode(
            id: 'node-0',
            studyId: 'study-1',
            position: 0,
            kind: FlowNodeKind.step,
            poolId: 'pool-1',
            changeoverSeconds: 0,
            inventoryUsesWorkingTime: false,
            createdAt: now,
            updatedAt: now,
          ),
          for (final id in then.keys) step(1, id),
        ],
        contexts: {...members, ...then},
        pools: {
          'pool-1': WorkcenterPool(
            id: 'pool-1',
            plantId: 'plant-1',
            name: 'Lathes',
            createdAt: now,
            updatedAt: now,
          ),
        },
        poolMembers: {'pool-1': members.keys.toList()},
      ),
      demand: DemandTable(
        parts: [part('p1', 'PN-1001')],
        columns: const [
          DemandColumn(nodeId: 'node-0', targetId: 'pool-1', title: 'Lathes'),
        ],
        times: {
          'p1': {
            'node-0': const Duration(hours: 31),
            'node-1': const Duration(hours: 1),
          },
        },
      ),
      orders: [for (var i = 0; i < 10; i++) order('o$i', i, 'p1')],
    );

    test('a pool of three is measured on one machine\'s time (#70)', () {
      final one = pooled({'TRN-01': context('TRN-01', availability: 0.8)});
      final three = pooled({
        for (final id in ['TRN-01', 'TRN-02', 'TRN-03'])
          id: context(id, availability: 0.8),
      });

      // 310 h open at 80 %. The three share the load, which the occupation says,
      // and the takt is still between two orders on one of them, as the
      // configured takt it is read against is.
      const machine = Duration(hours: 248);
      expect(three.targets.single.availableProductive, machine * 3);
      for (final summary in [one, three]) {
        final takt = summary.demandTakt!;
        expect(takt.available, machine);
        expect(takt.raw, const Duration(minutes: 1488));
        expect(takt.adjusted, one.demandTakt!.adjusted);
        expect(takt.configured, const Duration(hours: 8));
      }
      // The page is told when its row adds up more than that.
      expect(one.demandTakt!.paceSetterIsOneOfSeveral, isFalse);
      expect(three.demandTakt!.paceSetterIsOneOfSeveral, isTrue);
    });

    test('so is a workcenter of two units, which is a pool by itself', () {
      final summary = buildSummary(
        flow: flowOf(
          nodes: [step(0, 'HTR-01')],
          contexts: {'HTR-01': context('HTR-01', units: 2)},
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN-1001')],
          columns: const [
            DemandColumn(nodeId: 'node-0', targetId: 'HTR-01', title: 'HTR-01'),
          ],
          times: {
            'p1': {'node-0': const Duration(hours: 31)},
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );

      expect(
        summary.targets.single.availableProductive,
        const Duration(hours: 620),
      );
      expect(summary.demandTakt!.available, const Duration(hours: 310));
      expect(summary.demandTakt!.paceSetterIsOneOfSeveral, isTrue);
    });

    test('a first member with no hours leaves no takt, rather than zero', () {
      final summary = pooled(
        {
          'TRN-01': context('TRN-01', operators: const [0]),
          'TRN-02': context('TRN-02'),
        },
        then: {'HBM-04': context('HBM-04')},
      );

      // The pool is the busiest on its second machine's hours alone, and the
      // orders are still worth something at the machine after it.
      expect(summary.bottleneck!.title, 'Lathes');
      expect(summary.bottleneck!.occupation, closeTo(1, 1e-9));
      expect(summary.demandTakt!.equivalents, greaterThan(0));
      expect(summary.demandTakt!.raw, isNull);
      expect(summary.demandTakt!.adjusted, isNull);
    });
  });

  test('a flow with no bound steps has nothing to rank', () {
    final summary = buildSummary(
      flow: flowOf(nodes: const [], contexts: const {}),
      demand: const DemandTable(parts: [], columns: [], times: {}),
      orders: const [],
    );

    expect(summary.targets, isEmpty);
    expect(summary.bottleneck, isNull);
    expect(summary.demandTakt, isNull);
  });

  group('a pool is measured against the whole pool (§3.1)', () {
    /// Two lathes behind one step, and enough work to fill one of them.
    SummaryView poolSummary({required int members}) {
      final ids = [for (var i = 0; i < members; i++) 'TRN-1$i'];
      return buildSummary(
        flow: buildFlowView(
          study: study(),
          nodes: [
            FlowNode(
              id: 'node-0',
              studyId: 'study-1',
              position: 0,
              kind: FlowNodeKind.step,
              poolId: 'pool-1',
              changeoverSeconds: 0,
              inventoryUsesWorkingTime: false,
              createdAt: now,
              updatedAt: now,
            ),
          ],
          contexts: {for (final id in ids) id: context(id)},
          pools: {
            'pool-1': WorkcenterPool(
              id: 'pool-1',
              plantId: 'plant-1',
              name: 'CNC Lathes',
              createdAt: now,
              updatedAt: now,
            ),
          },
          poolMembers: {'pool-1': ids},
          taktSchedule: TaktScheduleSpec([
            TaktPeriodSpec(
              startDate: DateTime(2026, 1, 1),
              endDate: DateTime(2026, 12, 31),
              value: 1,
              unit: TaktUnit.days,
            ),
          ]),
          asOf: DateTime(2026, 8, 1),
        ),
        demand: DemandTable(
          parts: [part('p1', 'PN1')],
          columns: const [
            DemandColumn(
              nodeId: 'node-0',
              targetId: 'pool-1',
              title: 'CNC Lathes',
            ),
          ],
          times: {
            // Keyed by the step, and the step targets the pool - so the two
            // lathes still share one time (§3.1, §9).
            'p1': {'node-0': const Duration(hours: 310)},
          },
        ),
        orders: [order('o0', 0, 'p1')],
      );
    }

    test('two lathes carry the load of two lathes, not of one', () {
      // 310 h of work against a month of 31 ten-hour days.
      final alone = poolSummary(members: 1);
      expect(alone.targets.single.occupation, closeTo(1.0, 0.0001));

      // Adding a second lathe halves the occupation. Measuring the pool
      // against one member read a full pool as twice as busy as it is —
      // reported from the field.
      final pair = poolSummary(members: 2);
      expect(pair.targets.single.availableProductive, const Duration(hours: 620));
      expect(pair.targets.single.occupation, closeTo(0.5, 0.0001));
    });

    test('operators are summed across the members too', () {
      expect(poolSummary(members: 1).targets.single.operatorsAllocated, 1);
      expect(poolSummary(members: 3).targets.single.operatorsAllocated, 3);
    });

    test('the flow equivalent still measures one machine', () {
      // FE_pt is one takt of a *machine's* capacity (§6.1): the dummy part is
      // one piece, and one piece runs on one lathe however many there are.
      final view = buildFlowView(
        study: study(),
        nodes: [
          FlowNode(
            id: 'node-0',
            studyId: 'study-1',
            position: 0,
            kind: FlowNodeKind.step,
            poolId: 'pool-1',
            changeoverSeconds: 0,
            inventoryUsesWorkingTime: false,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        contexts: {'TRN-10': context('TRN-10'), 'TRN-11': context('TRN-11')},
        pools: {
          'pool-1': WorkcenterPool(
            id: 'pool-1',
            plantId: 'plant-1',
            name: 'CNC Lathes',
            createdAt: now,
            updatedAt: now,
          ),
        },
        poolMembers: const {
          'pool-1': ['TRN-10', 'TRN-11'],
        },
        taktSchedule: TaktScheduleSpec([
          TaktPeriodSpec(
            startDate: DateTime(2026, 1, 1),
            endDate: DateTime(2026, 12, 31),
            value: 1,
            unit: TaktUnit.days,
          ),
        ]),
        asOf: DateTime(2026, 8, 1),
      );

      expect(
        view.steps.single.equivalentProcessTime,
        const Duration(hours: 10),
      );
      // But the capacity behind it is both lathes'.
      expect(view.steps.single.capacityInPeriod, const Duration(hours: 620));
    });
  });

  group('a workcenter the operators set the pace of (§7.5)', () {
    /// `INS-01`, a bench, and `HBM-04`, a machine, each asked for [orders] of
    /// 31 h with [changeover] on every one of them.
    SummaryView summaryOf({
      required WorkcenterContext bench,
      WorkcenterContext? machine,
      Duration changeover = Duration.zero,
      int orders = 10,
    }) => buildSummary(
      flow: flowOf(
        nodes: [
          step(0, 'INS-01', changeover: changeover.inSeconds),
          if (machine != null) step(1, 'HBM-04'),
        ],
        contexts: {'INS-01': bench, 'HBM-04': ?machine},
      ),
      demand: DemandTable(
        parts: [part('p1', 'PN1'), part('p2', 'PN2')],
        columns: const [
          DemandColumn(nodeId: 'node-0', targetId: 'INS-01', title: 'INS-01'),
        ],
        times: {
          for (final id in ['p1', 'p2'])
            id: {
              for (final node in ['node-0', 'node-1'])
                node: const Duration(hours: 31),
            },
        },
      ),
      orders: [
        for (var i = 0; i < orders; i++) order('o$i', i, 'p${i % 2 + 1}'),
      ],
    );

    test('is measured in operator-hours, and needs the crew that load needs', () {
      final bench = summaryOf(
        bench: context('INS-01', operators: const [3], labourPaced: true),
      ).targets.single;

      // 31 days x 10 h x 3 people, against ten orders of 31 h of one's work.
      expect(bench.availableProductive, const Duration(hours: 930));
      expect(bench.required, const Duration(hours: 310));
      expect(bench.occupation, closeTo(1 / 3, 0.0001));
      // One of the three could carry it.
      expect(bench.operatorsNeeded, closeTo(1, 0.0001));
    });

    test('is not the bottleneck for having a crew', () {
      // The machine is full and the bench about a third full. Measured against its
      // open time alone the bench read 111 % and took the headline from it.
      final summary = summaryOf(
        bench: context(
          'INS-01',
          operators: const [3],
          labourPaced: true,
          availability: 0.9,
        ),
        machine: context('HBM-04', operators: const [3]),
      );

      expect(summary.bottleneck!.targetId, 'HBM-04');
      expect(summary.bottleneck!.occupation, closeTo(1, 0.0001));
      expect(summary.demandTakt!.paceSetterTitle, 'HBM-04');
    });

    test('a changeover fills the time it holds the bench for', () {
      final bench = summaryOf(
        bench: context('INS-01', operators: const [3], labourPaced: true),
        changeover: const Duration(hours: 1),
      ).targets.single;

      // Ten hours of ten-hour days, three people each time.
      expect(bench.changeovers, 10);
      expect(bench.changeoverTime, const Duration(hours: 30));
      expect(bench.required, const Duration(hours: 340));
    });

    test('shifts with different crews weigh each hour by its own', () {
      // Six hours of three people and four of one: 22 operator-hours in ten.
      final bench = summaryOf(
        bench: context(
          'INS-01',
          operators: const [3, 1],
          labourPaced: true,
          availability: 0.5,
          pattern: ShiftPatternSpec(
            name: 'Two',
            cycleType: ShiftCycleType.rotating,
            workingWeekdays: tenHoursDaily.workingWeekdays,
            shifts: const [
              ShiftWindow(
                label: 'Early',
                position: 0,
                startMinute: 6 * 60,
                endMinute: 12 * 60,
                breakSeconds: 0,
              ),
              ShiftWindow(
                label: 'Late',
                position: 1,
                startMinute: 12 * 60,
                endMinute: 16 * 60,
                breakSeconds: 0,
              ),
            ],
          ),
        ),
        changeover: const Duration(hours: 1),
      ).targets.single;

      expect(bench.availableProductive, const Duration(hours: 31 * 11));
      // Which shift a changeover falls in is a run's to say, so the average
      // crew of 2.2 pays for all ten.
      expect(bench.changeoverTime, const Duration(hours: 22));
    });

    test('units do not multiply a crew they share', () {
      WorkcenterContext bench(int units) => context(
        'INS-01',
        operators: const [3],
        labourPaced: true,
        units: units,
      );

      // The run's own rule: two benches with one crew between them are not two
      // crews.
      final summary = summaryOf(
        bench: bench(2),
        changeover: const Duration(hours: 1),
      );
      expect(
        summary.targets.single.availableProductive,
        const Duration(hours: 930),
      );
      // Nor are they half a crew each: a changeover still holds three people,
      // and the clock the takt is read off is one bench's.
      expect(summary.targets.single.changeoverTime, const Duration(hours: 30));
      expect(summary.demandTakt!.available, const Duration(hours: 310));
    });

    /// The same ten orders, sent to a pool of [members] instead.
    TargetOccupation poolOf(Map<String, WorkcenterContext> members) =>
        buildSummary(
          flow: flowOf(
            nodes: [
              FlowNode(
                id: 'node-0',
                studyId: 'study-1',
                position: 0,
                kind: FlowNodeKind.step,
                poolId: 'pool-1',
                changeoverSeconds: 0,
                setupValue: 1,
                setupUnit: TaktUnit.hours,
                inventoryUsesWorkingTime: false,
                createdAt: now,
                updatedAt: now,
              ),
            ],
            contexts: members,
            pools: {
              'pool-1': WorkcenterPool(
                id: 'pool-1',
                plantId: 'plant-1',
                name: 'Inspection',
                createdAt: now,
                updatedAt: now,
              ),
            },
            poolMembers: {'pool-1': members.keys.toList()},
          ),
          demand: DemandTable(
            parts: [part('p1', 'PN1'), part('p2', 'PN2')],
            columns: const [
              DemandColumn(
                nodeId: 'node-0',
                targetId: 'pool-1',
                title: 'Inspection',
              ),
            ],
            times: {
              for (final id in ['p1', 'p2'])
                id: {'node-0': const Duration(hours: 31)},
            },
          ),
          orders: [
            for (var i = 0; i < 10; i++) order('o$i', i, 'p${i % 2 + 1}'),
          ],
        ).targets.single;

    test('a pool of benches has the hours of every crew in it', () {
      final pool = poolOf({
        for (final id in ['INS-01', 'INS-02'])
          id: context(id, operators: const [3], labourPaced: true),
      });

      // Two crews of three for 310 h each. A changeover holds the one bench it
      // is on, so it takes that bench's three and not all six.
      expect(pool.labourPaced, isTrue);
      expect(pool.availableProductive, const Duration(hours: 1860));
      expect(pool.changeoverTime, const Duration(hours: 30));
      expect(pool.occupation, closeTo(340 / 1860, 0.0001));
      expect(pool.operatorsNeeded, closeTo(6 * 340 / 1860, 0.0001));
    });

    test('a machine in a pool with a bench keeps its own clock', () {
      // The machine first, because the first member is the one a pool's other
      // figures are read off.
      final pool = poolOf({
        'HBM-04': context('HBM-04', operators: const [3]),
        'INS-01': context('INS-01', operators: const [3], labourPaced: true),
      });

      // 310 h of the machine, whatever its crew, and 930 h of the bench's three.
      expect(pool.labourPaced, isTrue);
      expect(pool.availableProductive, const Duration(hours: 1240));
      // Which of them a changeover lands on is a run's to say. One hour on the
      // machine and three on the bench average two.
      expect(pool.changeoverTime, const Duration(hours: 20));
      expect(pool.occupation, closeTo(330 / 1240, 0.0001));
    });

    test('the demand takt it sets is time on the clock', () {
      final summary = summaryOf(
        bench: context('INS-01', operators: const [3], labourPaced: true),
        orders: 31,
      );

      // One order a day against a takt of one ten-hour day. In operator-hours
      // it would have read thirty, and the line three times slower than it is.
      final takt = summary.demandTakt!;
      expect(takt.available, const Duration(hours: 310));
      expect(takt.raw, const Duration(hours: 10));
      expect(takt.configured, const Duration(hours: 10));
      // And the page is told its row reads differently.
      expect(takt.paceSetterLabourPaced, isTrue);
      // By its crew, not by there being more than one of it.
      expect(takt.paceSetterIsOneOfSeveral, isFalse);
    });

    test('a machine with the same crew is still measured on the clock', () {
      final machine = summaryOf(
        bench: context('INS-01', operators: const [3]),
        changeover: const Duration(hours: 1),
      ).targets.single;

      expect(machine.availableProductive, const Duration(hours: 310));
      expect(machine.changeoverTime, const Duration(hours: 10));
    });
  });

}
