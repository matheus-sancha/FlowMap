import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/flow/application/flow_layout.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_step_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view_builder.dart';
import 'package:flowmap/src/features/flow/application/takt_balance.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

/// The map's arithmetic, with no database and no widget tree — the seam that
/// makes "what does this box say" a unit test (DESIGN.md §5.4, §6.1).
void main() {
  final now = DateTime(2026, 8, 1);
  final asOf = DateTime(2026, 8, 1);

  final abc = ShiftPatternSpec(
    name: 'ABC',
    cycleType: ShiftCycleType.fixedWeekly,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
    shifts: const [
      ShiftWindow(
        label: 'A',
        position: 0,
        startMinute: 5 * 60 + 45,
        endMinute: 15 * 60 + 13,
        breakSeconds: 40 * 60,
      ),
      ShiftWindow(
        label: 'B',
        position: 1,
        startMinute: 14 * 60 + 26,
        endMinute: 23 * 60 + 40,
        breakSeconds: 40 * 60,
      ),
      ShiftWindow(
        label: 'C',
        position: 2,
        startMinute: 23 * 60 + 40,
        endMinute: 5 * 60 + 45,
        breakSeconds: 40 * 60,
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

  Workcenter workcenter(String id, {DateTime? archivedAt}) => Workcenter(
    id: id,
    plantId: 'plant-1',
    parallelCapacity: 1,
    name: id,
    archivedAt: archivedAt,
    createdAt: now,
    updatedAt: now,
  );

  FlowNode step(
    int position, {
    String? workcenterId,
    String? poolId,
    int changeoverSeconds = 0,
    bool? balanceDisabled,
    double? equivalentValue,
    TaktUnit? equivalentUnit,
  }) => FlowNode(
    id: 'node-$position',
    studyId: 'study-1',
    position: position,
    kind: FlowNodeKind.step,
    workcenterId: workcenterId,
    poolId: poolId,
    changeoverSeconds: changeoverSeconds,
    balanceDisabled: balanceDisabled,
    equivalentValue: equivalentValue,
    equivalentUnit: equivalentUnit,
    inventoryUsesWorkingTime: false,
    createdAt: now,
    updatedAt: now,
  );

  /// The queue in front of one dispatch target (§7.3).
  ///
  /// Keyed by target rather than carried on a node, which is the whole
  /// re-model: two steps feeding CLD-01 read this one row.
  ProjectQueue queue(
    String targetId, {
    DispatchRule? rule,
    int? capacity,
    InventoryMode mode = InventoryMode.quantity,
    int? quantity,
    int? seconds,
    DurationUnit? unit,
  }) => ProjectQueue(
    projectId: 'project-1',
    targetId: targetId,
    rule: rule,
    capacity: capacity,
    stockMode: mode,
    stockQuantity: quantity,
    stockSeconds: seconds,
    stockUnit: unit,
    createdAt: now,
    updatedAt: now,
  );

  /// A workcenter open [operators] and covered by one schedule period for 2026.
  WorkcenterContext context(
    String id, {
    List<int> operators = const [1, 1, 1],
    double availability = 1,
    double rework = 0,
    bool scheduled = true,
    DateTime? archivedAt,
    String? typeName,
    ShiftPatternSpec? pattern,
  }) {
    final schedule = WorkcenterScheduleSpec([
      if (scheduled)
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: operators,
          availability: availability,
          rework: rework,
        ),
    ]);
    return WorkcenterContext(
      workcenter: workcenter(id, archivedAt: archivedAt),
      calendar: WorkingCalendar.scheduled(
        pattern: pattern ?? abc,
        staffing: schedule,
      ),
      schedule: schedule,
      typeName: typeName,
    );
  }

  TaktScheduleSpec taktOf(double value, TaktUnit unit) => TaktScheduleSpec([
    TaktPeriodSpec(
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 12, 31),
      value: value,
      unit: unit,
    ),
  ]);

  FlowView build({
    required List<FlowNode> nodes,
    required Map<String, WorkcenterContext> contexts,
    TaktScheduleSpec? takt,
    Map<String, WorkcenterPool> pools = const {},
    Map<String, List<String>> members = const {},
    List<ProjectQueue> queues = const [],
    int? wipCap,
    Value<int?> inbound = const Value.absent(),
    Value<int?> outbound = const Value.absent(),
    FlowDataSource dataSource = FlowDataSource.flowEquivalent,
    FlowDemandInput demand = const FlowDemandInput(),
  }) => buildFlowView(
    dataSource: dataSource,
    demand: demand,
    study: study().copyWith(
      wipCap: wipCap == null ? const Value.absent() : Value(wipCap),
      inboundStock: inbound,
      outboundStock: outbound,
    ),
    nodes: nodes,
    contexts: contexts,
    pools: pools,
    poolMembers: members,
    queues: {for (final row in queues) row.targetId: row},
    taktSchedule: takt ?? taktOf(3, TaktUnit.days),
    asOf: asOf,
  );

  group('the flow equivalent', () {
    test('a step costs one takt of its own capacity', () {
      final view = build(
        nodes: [step(0, workcenterId: 'CLD-01')],
        contexts: {'CLD-01': context('CLD-01')},
      );

      // Three shifts of ABC = 22:40 a day; a 3-day takt is 68 hours of it.
      expect(view.steps.single.processTime, const Duration(hours: 68));
      expect(
        view.steps.single.openPerWorkingDay,
        const Duration(hours: 22, minutes: 40),
      );
    });

    test('the same takt costs less at a workcenter with fewer shifts', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'THREE'),
          step(1, workcenterId: 'ONE'),
        ],
        contexts: {
          'THREE': context('THREE', operators: [1, 1, 1]),
          'ONE': context('ONE', operators: [1, 0, 0]),
        },
      );

      final steps = view.steps.toList();
      expect(steps[0].processTime, const Duration(hours: 68));
      // 8:48 a day × 3 = 26:24 — the imbalance the method exists to expose.
      expect(steps[1].processTime, const Duration(hours: 26, minutes: 24));
    });

    test('a takt in hours resolves the same everywhere', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'THREE'),
          step(1, workcenterId: 'ONE'),
        ],
        contexts: {
          'THREE': context('THREE', operators: [1, 1, 1]),
          'ONE': context('ONE', operators: [1, 0, 0]),
        },
        takt: taktOf(4, TaktUnit.hours),
      );
      expect(
        view.steps.map((s) => s.processTime),
        everyElement(const Duration(hours: 4)),
      );
    });

    test("reproduces the reference sheet's workcenter capacity", () {
      // The worked example, row for row:
      //   Takt 3 days, ABC 3 shifts 1/1/1, availability 74 %
      //   Hours per day w/availability  22:40 × 0.74 = 16.77 h
      //   Process time                  3 × 16.77     = 50.32 h
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74, rework: 0.037)},
      );
      final only = view.steps.single;

      expect(
        only.openPerWorkingDay,
        const Duration(hours: 22, minutes: 40),
        reason: 'the raw calendar figure, before any loss',
      );
      expect(
        only.productivePerWorkingDay.inSeconds / 3600,
        closeTo(16.77, 0.01),
      );
      expect(only.processTime!.inSeconds / 3600, closeTo(50.32, 0.01));
    });

    test('availability is in the capacity; rework is not', () {
      // Availability belongs to the workcenter's capacity. Rework is a loss on the
      // work a *part* needs, so it attaches to demand process times (M3) and
      // must not move the equivalent.
      final derated = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74)},
      );
      final withRework = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74, rework: 0.037)},
      );

      expect(
        derated.steps.single.processTime!.inSeconds,
        closeTo(50.32 * 3600, 30),
      );
      expect(
        withRework.steps.single.processTime,
        derated.steps.single.processTime,
        reason: 'rework changes nothing on the capacity side',
      );
    });

    test('one takt reads as exactly the takt on the ladder', () {
      // Availability cancels: 50.32 h ÷ 16.77 h = 3.0 days. This is why a 3-day
      // takt must show 3 days however bad the workcenter's uptime.
      for (final availability in [1.0, 0.74, 0.5]) {
        final view = build(
          nodes: [step(0, workcenterId: 'WC')],
          contexts: {'WC': context('WC', availability: availability)},
        );
        final only = view.steps.single;
        expect(
          only.ladderTime.inSeconds / only.referenceWorkingDay!.inSeconds,
          closeTo(3, 0.001),
          reason: 'availability $availability',
        );
      }
    });

    test('a step may state the equivalent itself, in hours', () {
      // The inspection case: a full takt there would drag every real part's
      // equivalence at that step toward zero.
      final view = build(
        nodes: [
          step(0, workcenterId: 'WC'),
          step(
            1,
            workcenterId: 'WC',
            equivalentValue: 4,
            equivalentUnit: TaktUnit.hours,
          ),
        ],
        contexts: {'WC': context('WC', availability: 0.74)},
      );
      final steps = view.steps.toList();

      expect(steps[0].processTime!.inSeconds / 3600, closeTo(50.32, 0.01));
      expect(steps[0].usesLocalEquivalent, isFalse);

      expect(steps[1].processTime, const Duration(hours: 4));
      expect(steps[1].usesLocalEquivalent, isTrue);
    });

    test('a step equivalent with no unit is hours, whatever the takt is in', () {
      final own = step(0, equivalentValue: 2);
      expect(
        oneTaktAt(
          own,
          takt: (value: 3, unit: TaktUnit.days),
          productivePerDay: const Duration(hours: 10),
        ),
        const Duration(hours: 2),
      );
    });

    test('a step equivalent in days means productive days of that workcenter', () {
      // `1 day` equals one takt-day, so a step overridden to the takt's own
      // value reads identically to one left alone.
      final view = build(
        nodes: [
          step(0, workcenterId: 'WC'),
          step(
            1,
            workcenterId: 'WC',
            equivalentValue: 3,
            equivalentUnit: TaktUnit.days,
          ),
          step(
            2,
            workcenterId: 'WC',
            equivalentValue: 0.5,
            equivalentUnit: TaktUnit.days,
          ),
        ],
        contexts: {'WC': context('WC', availability: 0.74)},
      );
      final steps = view.steps.toList();

      // Overridden to the takt's own value: identical to the default.
      expect(steps[1].processTime, steps[0].processTime);
      // Half a day is half of one takt-day, so six of them make the 3-day takt.
      expect(
        steps[2].processTime!.inSeconds * 6,
        closeTo(steps[0].processTime!.inSeconds, 6),
      );
      expect(
        steps[2].processTime!.inSeconds / 3600,
        closeTo(16.77 / 2, 0.01),
      );
    });

    test('an override survives a missing takt', () {
      // A step that states its own time can still be costed when the line has
      // no takt for the period — it does not depend on one.
      final view = build(
        nodes: [
          step(
            0,
            workcenterId: 'WC',
            equivalentValue: 4,
            equivalentUnit: TaktUnit.hours,
          ),
        ],
        contexts: {'WC': context('WC')},
        takt: TaktScheduleSpec(const []),
      );
      expect(view.steps.single.processTime, const Duration(hours: 4));
    });

    test('a queue keeps using the line takt, not a step override', () {
      // Stock drains at the rate units leave the line; a step's equivalent is a
      // yardstick, not a local production rate.
      final withOverride = build(
        nodes: [
          step(
            0,
            workcenterId: 'WC',
            equivalentValue: 1,
            equivalentUnit: TaktUnit.hours,
          ),
        ],
        contexts: {'WC': context('WC')},
        queues: [queue('WC', quantity: 2)],
      );
      final without = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [queue('WC', quantity: 2)],
      );
      expect(
        withOverride.queues.single.wait,
        without.queues.single.wait,
      );
    });

    test('PCE compares like with like', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [
          queue(
            'WC',
            mode: InventoryMode.duration,
            seconds: 68 * 3600,
          ),
        ],
      );
      // Half process, half waiting: the box, the ladder and the totals all read
      // the one figure, so the ratio is of like with like.
      expect(view.processCycleEfficiency, closeTo(0.5, 0.0001));
    });

    test('one takt is one working day of the ladder, whatever the shifts', () {
      // The ladder renders days against the workcenter's own working day, so a
      // 1-day takt reads 1.0 d on a three-shift workcenter and on a one-shift one.
      for (final operators in [
        const [1, 1, 1],
        const [1, 0, 0],
      ]) {
        final view = build(
          nodes: [step(0, workcenterId: 'WC')],
          contexts: {'WC': context('WC', operators: operators)},
          takt: taktOf(1, TaktUnit.days),
        );
        final only = view.steps.single;
        expect(only.ladderTime, only.referenceWorkingDay);
      }
    });

    test('the capacity the takt is read against is open time, underated', () {
      // Availability is applied once — here, to the process time. The open
      // hours it is read against stay the raw calendar figure, or the loss
      // would be counted twice.
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.5)},
      );
      expect(
        view.steps.single.openPerWorkingDay,
        const Duration(hours: 22, minutes: 40),
      );
    });
  });

  group('a step that cannot be costed shows a dash, not a zero', () {
    test('unbound', () {
      final view = build(nodes: [step(0)], contexts: {});
      expect(view.steps.single.problems, contains(StepProblem.unbound));
      expect(view.steps.single.processTime, isNull);
      expect(view.hasBlockingProblems, isTrue);
    });

    test('the target workcenter is archived', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', archivedAt: now)},
      );
      expect(view.steps.single.problems, contains(StepProblem.archivedTarget));
      expect(view.steps.single.processTime, isNull);
    });

    test('no schedule period covers the month', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', scheduled: false)},
      );
      expect(view.steps.single.problems, contains(StepProblem.noSchedule));
      expect(view.steps.single.processTime, isNull);
    });

    test('a pool with no members', () {
      final view = build(
        nodes: [step(0, poolId: 'pool-1')],
        contexts: {},
        pools: {
          'pool-1': WorkcenterPool(
            id: 'pool-1',
            plantId: 'plant-1',
            name: 'Lathes',
            createdAt: now,
            updatedAt: now,
          ),
        },
      );
      expect(view.steps.single.problems, contains(StepProblem.emptyPool));
      expect(view.steps.single.processTime, isNull);
    });

    test('no takt covers the month', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        takt: TaktScheduleSpec(const []),
      );
      expect(view.taktMissing, isTrue);
      expect(view.steps.single.processTime, isNull);
      expect(view.hasBlockingProblems, isTrue);
    });
  });

  group('pools', () {
    test('a pool step reads its members capacity and shows the pool name', () {
      final view = build(
        nodes: [step(0, poolId: 'pool-1')],
        contexts: {
          'TRN-11': context('TRN-11', operators: [1, 1, 0]),
        },
        pools: {
          'pool-1': WorkcenterPool(
            id: 'pool-1',
            plantId: 'plant-1',
            name: 'Lathes',
            createdAt: now,
            updatedAt: now,
          ),
        },
        members: {
          'pool-1': ['TRN-11'],
        },
      );
      final step0 = view.steps.single;
      expect(step0.problems, isEmpty);
      expect(step0.title, 'Lathes');
      // Two shifts: 05:45 → 23:00 = 17:15 a day, × 3 days = 51:45.
      expect(step0.processTime, const Duration(hours: 51, minutes: 45));
      // How many workcenters stand behind the box, not a type — a pool has
      // none of its own.
      expect(step0.poolMemberCount, 1);
      expect(step0.typeName, isNull);
    });
  });

  group('what a box says about its target', () {
    test('a workcenter step carries its type, not its name twice', () {
      final view = build(
        nodes: [step(0, workcenterId: 'CLD-01')],
        contexts: {'CLD-01': context('CLD-01', typeName: 'Cladding')},
      );
      final step0 = view.steps.single;
      expect(step0.title, 'CLD-01');
      expect(step0.typeName, 'Cladding');
      expect(step0.poolMemberCount, isNull);
    });

    test('an untyped workcenter says nothing rather than repeating itself', () {
      final view = build(
        nodes: [step(0, workcenterId: 'CLD-01')],
        contexts: {'CLD-01': context('CLD-01')},
      );
      expect(view.steps.single.typeName, isNull);
    });
  });

  group('the queue in front of a step (§7.3)', () {
    test('a quantity is pieces times the takt of what drains it', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [queue('WC', quantity: 2)],
      );
      // 2 pieces × a 68-hour takt at that step.
      expect(view.queues.single.wait, const Duration(hours: 136));
      expect(view.queues.single.quantity, 2);
    });

    test('a fixed wait is exactly what was entered', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [
          queue('WC', mode: InventoryMode.duration, seconds: 24 * 3600),
        ],
      );
      expect(view.queues.single.wait, const Duration(hours: 24));
    });

    test('a fixed wait is measured in calendar days', () {
      // The bug this replaced: a 48-hour cooling wait was divided by the
      // workcenter's 16.77-hour productive day and read as 2.9 d, so the map
      // disagreed with the "2 days" that had been typed into it.
      //
      // **Every fixed wait is a calendar wait now.** `project_queues` carries no
      // working-time flag, and §5.5 leaves a genuine process delay open rather
      // than inventing the column inside a re-model.
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74)},
        queues: [
          queue('WC', mode: InventoryMode.duration, seconds: 48 * 3600),
        ],
      );

      expect(view.queues.single.isCalendarWait, isTrue);
      expect(
        view.queues.single.rungWorkingDay,
        isNull,
        reason: 'null makes the ladder fall back to 24-hour days',
      );
    });

    test('a quantity is measured in the productive days of what drains it', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74)},
        queues: [queue('WC', quantity: 2)],
      );

      expect(view.queues.single.isCalendarWait, isFalse);
      expect(
        view.queues.single.rungWorkingDay!.inSeconds / 3600,
        closeTo(16.77, 0.01),
      );
    });

    test('a one-piece queue reads the same as the step it feeds', () {
      // Both are one takt of the same workcenter, so the triangle and the box
      // beside it must agree.
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC', availability: 0.74)},
        queues: [queue('WC', quantity: 1)],
      );

      expect(view.queues.single.wait, view.steps.single.processTime);
      expect(
        view.queues.single.rungWorkingDay,
        view.steps.single.referenceWorkingDay,
      );
    });

    test('a step with no schedule has a queue that waits no time', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {},
        queues: [queue('WC', quantity: 5)],
      );
      expect(view.queues.single.wait, Duration.zero);
    });

    test('a target nobody has configured still has a queue', () {
      // Every step has one in front of it (§7.3); an absent row means unlimited
      // and empty, which is what a floor space nobody has described is. It is
      // also what gives the connector something to click before the first edit.
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
      );

      final queue = view.queues.single;
      expect(queue.targetId, 'WC');
      expect(queue.rule, isNull);
      expect(queue.capacity, isNull);
      expect(queue.hasStock, isFalse);
    });

    test('two steps on one workcenter share one queue, counted once', () {
      // The doubling the field reported, as arithmetic: the plant has one floor
      // space in front of CLD-01 and the ladder must not charge for two.
      final view = build(
        nodes: [
          step(0, workcenterId: 'WC'),
          step(1, workcenterId: 'WC'),
        ],
        contexts: {'WC': context('WC')},
        queues: [queue('WC', quantity: 1)],
      );

      expect(view.queues, hasLength(1));
      // Two steps of 68 h, one queue of 68 h — not two.
      expect(view.leadTime, const Duration(hours: 204));
    });

    test('a step targeting nothing has no queue', () {
      final view = build(nodes: [step(0)], contexts: {});
      expect(view.steps.single.queue, isNull);
      expect(view.queues, isEmpty);
    });

    test('a pool has one queue its members pull from', () {
      // Keyed by the pool, not by whichever member stands for it on the map
      // (§3.1): an order goes to whoever frees first, which only means anything
      // if they all wait in one line.
      final view = build(
        nodes: [step(0, poolId: 'POOL')],
        contexts: {'A': context('A'), 'B': context('B')},
        pools: {
          'POOL': WorkcenterPool(
            id: 'POOL',
            plantId: 'plant-1',
            name: 'CLD Pool',
            createdAt: now,
            updatedAt: now,
          ),
        },
        members: const {
          'POOL': ['A', 'B'],
        },
        queues: [queue('POOL', rule: DispatchRule.fifo)],
      );

      expect(view.queues.single.targetId, 'POOL');
      // **The pool's own name, which the caption is derived from** (#5, v27).
      // The queue used to carry `FIFO CLD`, typed by hand and free to disagree
      // with the pool it stood in front of; there is now one name in play.
      expect(view.queues.single.targetName, 'CLD Pool');
      expect(view.queues.single.rule, DispatchRule.fifo);
    });

    test('the inventory nodes a v18 database still holds are not drawn', () {
      // The fold left the rows in place as the recovery path for a name it
      // discarded (§7.3), and drawing them beside the queue on the connector
      // would show one floor space twice — which is the doubling the re-model
      // exists to undo.
      final view = build(
        nodes: [
          FlowNode(
            id: 'old-buffer',
            studyId: 'study-1',
            position: 0,
            kind: FlowNodeKind.inventory,
            changeoverSeconds: 0,
            inventoryMode: InventoryMode.quantity,
            inventoryQuantity: 9,
            inventoryUsesWorkingTime: false,
            createdAt: now,
            updatedAt: now,
          ),
          step(1, workcenterId: 'WC'),
        ],
        contexts: {'WC': context('WC')},
      );

      expect(view.nodes, hasLength(1));
      expect(view.leadTime, const Duration(hours: 68));
    });
  });

  group('the footer figures', () {
    test('lead time is process plus waiting; PCE is their ratio', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'ONE'),
          step(1, workcenterId: 'WC'),
        ],
        contexts: {'WC': context('WC'), 'ONE': context('ONE')},
        queues: [
          queue('WC', mode: InventoryMode.duration, seconds: 68 * 3600),
        ],
      );

      expect(view.processTime, const Duration(hours: 136));
      expect(view.leadTime, const Duration(hours: 204));
      expect(view.processCycleEfficiency, closeTo(2 / 3, 0.0001));
    });

    test('an empty flow has no lead time and no division by zero', () {
      final view = build(nodes: const [], contexts: {});
      expect(view.leadTime, Duration.zero);
      expect(view.processCycleEfficiency, 0);
      expect(view.leadTimeInDays, 0);
      expect(view.leadTimeWorkingDay, isNull);
    });

    test('the totals are the sum of the rungs above them', () {
      // Three steps, each one takt of its own workcenter: 3 + 3 + 3 = 9 days,
      // whatever the workcenters' hours (DESIGN.md §17.4).
      final view = build(
        nodes: [
          step(0, workcenterId: 'THREE'),
          step(1, workcenterId: 'ONE'),
          step(2, workcenterId: 'THREE'),
        ],
        contexts: {
          'THREE': context('THREE'),
          'ONE': context('ONE', operators: const [1, 0, 0]),
        },
      );

      expect(view.processTimeInDays, closeTo(9, 1e-9));
      expect(view.leadTimeInDays, closeTo(9, 1e-9));
      // Not any one workcenter's day: a weighted one that makes the total agree
      // with the rungs it totals.
      expect(
        view.leadTime.inSeconds / view.leadTimeWorkingDay!.inSeconds,
        closeTo(9, 1e-3),
      );
    });

    test('a calendar wait counts as the 24-hour days its rung reads', () {
      // 48 h of cooling is 2 days on the ladder, beside a step worth 3.
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [
          queue('WC', mode: InventoryMode.duration, seconds: 48 * 3600),
        ],
      );

      expect(view.leadTimeInDays, closeTo(5, 1e-9));
      expect(view.processTimeInDays, closeTo(3, 1e-9));
    });
  });

  group('the viewed period', () {
    test('each granularity snaps to the span containing the date', () {
      final august = DateTime(2026, 8, 17);
      expect(PeriodGranularity.month.startOf(august), DateTime(2026, 8));
      expect(PeriodGranularity.quarter.startOf(august), DateTime(2026, 7));
      expect(PeriodGranularity.semester.startOf(august), DateTime(2026, 7));
      expect(PeriodGranularity.year.startOf(august), DateTime(2026));

      expect(PeriodGranularity.month.endOf(august), DateTime(2026, 8, 31));
      expect(PeriodGranularity.quarter.endOf(august), DateTime(2026, 9, 30));
      expect(PeriodGranularity.semester.endOf(august), DateTime(2026, 12, 31));
      expect(PeriodGranularity.year.endOf(august), DateTime(2026, 12, 31));
    });

    test('the first half and first quarter land where they should', () {
      final february = DateTime(2026, 2, 3);
      expect(PeriodGranularity.quarter.startOf(february), DateTime(2026));
      expect(PeriodGranularity.quarter.endOf(february), DateTime(2026, 3, 31));
      expect(PeriodGranularity.semester.startOf(february), DateTime(2026));
      expect(PeriodGranularity.semester.endOf(february), DateTime(2026, 6, 30));
    });

    test('stepping moves a whole span and crosses the year end', () {
      expect(
        PeriodGranularity.month.shift(DateTime(2026, 12), 1),
        DateTime(2027),
      );
      expect(
        PeriodGranularity.quarter.shift(DateTime(2026, 8), 1),
        DateTime(2026, 10),
      );
      expect(
        PeriodGranularity.semester.shift(DateTime(2026, 8), 1),
        DateTime(2027),
      );
      expect(
        PeriodGranularity.year.shift(DateTime(2026, 8), -1),
        DateTime(2025),
      );
    });

    test('a uniform span is not flagged', () {
      final view = buildFlowView(
        study: study(),
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        pools: const {},
        poolMembers: const {},
        taktSchedule: taktOf(3, TaktUnit.days),
        asOf: DateTime(2026, 8),
        granularity: PeriodGranularity.year,
      );
      expect(view.scheduleVariesInPeriod, isFalse);
      expect(view.asOf, DateTime(2026));
      expect(view.periodEnd, DateTime(2026, 12, 31));
      // No takt change to caption when the takt holds all year (§7.7.3).
      expect(view.taktChange, isNull);
    });

    test('a takt change inside the span is flagged, not averaged', () {
      final view = buildFlowView(
        study: study(),
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        pools: const {},
        poolMembers: const {},
        taktSchedule: TaktScheduleSpec([
          TaktPeriodSpec(
            startDate: DateTime(2026, 1, 1),
            endDate: DateTime(2026, 6, 30),
            value: 3,
            unit: TaktUnit.days,
          ),
          TaktPeriodSpec(
            startDate: DateTime(2026, 7, 1),
            endDate: DateTime(2026, 12, 31),
            value: 4,
            unit: TaktUnit.days,
          ),
        ]),
        asOf: DateTime(2026, 3),
        granularity: PeriodGranularity.year,
      );

      expect(view.scheduleVariesInPeriod, isTrue);
      // The map still shows one real takt — the one in force on 1 January —
      // rather than an average the line never runs at.
      expect(view.takt!.value, 3);
      // And the caption can name it: from the shown takt, to the next, on the
      // day it moves (§7.7.3).
      expect(view.taktChange, isNotNull);
      expect(view.taktChange!.at, DateTime(2026, 7, 1));
      expect(view.taktChange!.from.value, 3);
      expect(view.taktChange!.to.value, 4);
    });

    test('a staffing change inside the span is flagged too', () {
      final schedule = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 6, 30),
          operatorsPerShift: const [1, 1, 1],
        ),
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 7, 1),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: const [1, 0, 0],
        ),
      ]);
      final view = buildFlowView(
        study: study(),
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {
          'WC': WorkcenterContext(
            workcenter: workcenter('WC'),
            calendar: WorkingCalendar.scheduled(
              pattern: abc,
              staffing: schedule,
            ),
            schedule: schedule,
          ),
        },
        pools: const {},
        poolMembers: const {},
        taktSchedule: taktOf(3, TaktUnit.days),
        asOf: DateTime(2026, 3),
        granularity: PeriodGranularity.year,
      );
      expect(view.scheduleVariesInPeriod, isTrue);
      // A staffing move has no single takt to name, so the caption falls back to
      // the icon (§7.7.3) and there is no takt change.
      expect(view.taktChange, isNull);
    });

    test('the same change is not flagged when the span sits inside it', () {
      final view = buildFlowView(
        study: study(),
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        pools: const {},
        poolMembers: const {},
        taktSchedule: TaktScheduleSpec([
          TaktPeriodSpec(
            startDate: DateTime(2026, 1, 1),
            endDate: DateTime(2026, 6, 30),
            value: 3,
            unit: TaktUnit.days,
          ),
          TaktPeriodSpec(
            startDate: DateTime(2026, 7, 1),
            endDate: DateTime(2026, 12, 31),
            value: 4,
            unit: TaktUnit.days,
          ),
        ]),
        asOf: DateTime(2026, 3),
        granularity: PeriodGranularity.quarter,
      );
      expect(view.scheduleVariesInPeriod, isFalse);
      // The change is on 1 July, outside Q1 — not this map's caveat (§7.7.3).
      expect(view.taktChange, isNull);
    });
  });

  group('the footer lead times', () {
    // The map is a **generic** view of the flow (§7.9): the calendar's only job
    // here is to say what a day is worth in this period, so neither figure
    // depends on which weekday the period happens to open on. Every case below
    // starts 1 August 2026 — a Saturday — and none of them cares.
    FlowView withNodes(
      List<FlowNode> nodes, {
      double availability = 1,
      List<ProjectQueue> queues = const [],
      ShiftPatternSpec? pattern,
    }) => buildFlowView(
      study: study(),
      nodes: nodes,
      contexts: {
        'WC': context('WC', availability: availability, pattern: pattern),
      },
      pools: const {},
      poolMembers: const {},
      queues: {for (final row in queues) row.targetId: row},
      taktSchedule: taktOf(1, TaktUnit.days),
      asOf: DateTime(2026, 8),
    );

    test('running days are the working-day lead time × 7 ÷ 5, Mon–Fri', () {
      final view = withNodes([
        for (var i = 0; i < 3; i++) step(i, workcenterId: 'WC'),
      ]);

      // A restatement rather than a measurement, and deliberately so: the field
      // asked for the seven-over-five convention after seeing a calendar walk
      // on screen and rejecting it. The two figures therefore cannot disagree,
      // which is what a planner reading a working-day lead time expects beside
      // it (§17.2).
      expect(
        view.leadTimeInRunningDays.inSeconds,
        (view.leadTime.inSeconds * 1.4).round(),
      );
      expect(view.runningDayFactor, 1.4);
    });

    test('a pattern that runs every day has only one kind of day', () {
      // On a rotating 24/7 pattern a working day *is* a running day, so the map
      // must not stretch the lead time by a weekend nobody takes (§17.2).
      final abcd = ShiftPatternSpec(
        name: 'ABCD',
        cycleType: ShiftCycleType.rotating,
        // Ignored on a rotating pattern, which runs every day by definition.
        workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
        shifts: const [
          ShiftWindow(
            label: 'Day (A/C)',
            position: 0,
            startMinute: 6 * 60,
            endMinute: 18 * 60,
          ),
          ShiftWindow(
            label: 'Night (B/D)',
            position: 1,
            startMinute: 18 * 60,
            endMinute: 6 * 60,
          ),
        ],
      );
      final everyDay = ShiftPatternSpec(
        name: 'Seven days',
        cycleType: ShiftCycleType.fixedWeekly,
        workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5, 6, 7]),
        shifts: abcd.shifts,
      );

      for (final pattern in [abcd, everyDay]) {
        final view = withNodes([step(0, workcenterId: 'WC')], pattern: pattern);
        expect(view.runningDayFactor, 1, reason: pattern.name);
        expect(view.leadTimeInRunningDays, view.leadTime, reason: pattern.name);
      }
    });

    test('a six-day week is 7 ÷ 6, and a week of none keeps 7 ÷ 5', () {
      FlowView on(List<int> weekdays) => withNodes(
        [step(0, workcenterId: 'WC')],
        pattern: ShiftPatternSpec(
          name: 'ABC',
          cycleType: ShiftCycleType.fixedWeekly,
          workingWeekdays: ShiftPatternSpec.weekdayMask(weekdays),
          shifts: abc.shifts,
        ),
      );
      expect(on([1, 2, 3, 4, 5, 6]).runningDayFactor, closeTo(1.1667, 0.0001));
      // The pattern editor lets every weekday be unticked, and dividing by none
      // of them would take the map down with it.
      expect(on([]).runningDayFactor, 1.4);
    });

    test('the lead time is work content, not an elapsed span', () {
      final view = withNodes([
        for (var i = 0; i < 6; i++) step(i, workcenterId: 'WC'),
      ]);

      // Six takt-days of working time, whatever the calendar does with them —
      // and the weekends those six days actually span are **not** in here. An
      // elapsed walk sat in this slot for a while under a label reading
      // `working days`, which is the regression §17.2 records.
      expect(view.leadTime, const Duration(hours: 136));
    });

    test('neither figure moves with the weekday the period opens on', () {
      // The same flow read at the start of two different months. A generic
      // figure cannot change because one month happens to open on a Saturday
      // and the other on a Tuesday; an elapsed walk would.
      FlowView at(DateTime asOf) => buildFlowView(
        study: study(),
        nodes: [for (var i = 0; i < 3; i++) step(i, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        pools: const {},
        poolMembers: const {},
        taktSchedule: taktOf(1, TaktUnit.days),
        asOf: asOf,
      );

      final saturday = at(DateTime(2026, 8));
      final tuesday = at(DateTime(2026, 9));

      expect(DateTime(2026, 8).weekday, DateTime.saturday);
      expect(DateTime(2026, 9).weekday, DateTime.tuesday);
      expect(saturday.leadTime, tuesday.leadTime);
      expect(saturday.leadTimeInRunningDays, tuesday.leadTimeInRunningDays);
    });

    test('queue stock is in the lead time and not in the process time', () {
      final bare = withNodes([step(0, workcenterId: 'WC')]);
      final stocked = withNodes(
        [step(0, workcenterId: 'WC')],
        queues: [queue('WC', quantity: 2)],
      );

      expect(stocked.processTime, bare.processTime);
      expect(stocked.leadTime, greaterThan(bare.leadTime));
      // And the running-days figure restates the lead time including it, so the
      // 7 ÷ 5 a reader checks on screen still holds.
      expect(
        stocked.leadTimeInRunningDays.inSeconds,
        (stocked.leadTime.inSeconds * 1.4).round(),
      );
    });
  });

  group('layout', () {
    test(
      'nodes are placed in sequence with an insertion point between each',
      () {
        final view = build(
          nodes: [
            step(0, workcenterId: 'A'),
            step(1, workcenterId: 'B'),
            step(2, workcenterId: 'C'),
          ],
          contexts: {'A': context('A'), 'B': context('B'), 'C': context('C')},
        );
        final layout = layoutFlow(view);

        expect(layout.nodes, hasLength(3));
        // One before each node, and one after the last, so a flow can be
        // extended at either end.
        expect(layout.insertionPoints, hasLength(4));
        expect(layout.insertionPoints.map((i) => i.position), [0, 1, 2, 3]);

        // Strictly left to right, in position order.
        final lefts = layout.nodes.map((n) => n.rect.left).toList();
        expect(lefts, orderedEquals([...lefts]..sort()));
        expect(layout.supplier.right, lessThan(layout.nodes.first.rect.left));
        expect(layout.customer.left, greaterThan(layout.nodes.last.rect.right));
      },
    );

    test('each process rung is centred on its own box', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'A'),
          step(1, workcenterId: 'B'),
          step(2, workcenterId: 'C'),
        ],
        contexts: {'A': context('A'), 'B': context('B'), 'C': context('C')},
      );
      final layout = layoutFlow(view);

      final processing = layout.ladder.where((r) => !r.isWaiting).toList();
      expect(processing, hasLength(3));
      for (var i = 0; i < layout.nodes.length; i++) {
        expect(
          processing[i].rect.center.dx,
          closeTo(layout.nodes[i].rect.center.dx, 0.01),
          reason: 'a rung offset from its node reads as the wrong step\'s time',
        );
      }
    });

    test('a queue rung sits over the link it belongs to', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'A'),
          step(1, workcenterId: 'B'),
        ],
        contexts: {'A': context('A'), 'B': context('B')},
        queues: [queue('B', quantity: 2)],
      );
      final layout = layoutFlow(view);

      // One per link into a box, alternating with the boxes' own rungs.
      final waiting = layout.ladder.where((r) => r.isWaiting).toList();
      expect(waiting, hasLength(2));
      // The link into B — the second connection, since the first runs from the
      // supplier into A.
      expect(waiting[1].rect.left, layout.connections[1].from.dx);
      expect(waiting[1].rect.right, layout.connections[1].to.dx);
      expect(waiting[1].duration, isNot(Duration.zero));
      // And the link into A, whose queue holds nothing, still has its rung.
      expect(waiting[0].duration, Duration.zero);
    });

    test('every rung is as wide as what it measures, and tiles edge to edge', () {
      // The defect this replaced: a queue rung spanned its 64 px gap while a
      // process rung reached half a gap either side of its box, so the two
      // overlapped by 32 px — and `LeadTimeLadderPainter` draws its riser at
      // each rung's `left`, so the path doubled back at every queue and the
      // teeth came out stubby and in the wrong place.
      final layout = layoutFlow(
        build(
          nodes: [
            step(0, workcenterId: 'A'),
            step(1, workcenterId: 'B'),
            step(2, workcenterId: 'C'),
          ],
          contexts: {'A': context('A'), 'B': context('B'), 'C': context('C')},
          queues: [queue('B', quantity: 2)],
        ),
      );

      // Strictly alternating: link, box, link, box, link, box.
      expect(
        layout.ladder.map((r) => r.isWaiting),
        [true, false, true, false, true, false],
      );
      // A link was as wide as a box until #117; its rung follows it (§5.2).
      for (final rung in layout.ladder) {
        expect(
          rung.rect.width,
          rung.isWaiting ? FlowMetrics.queueSlot : FlowMetrics.nodeWidth,
        );
      }
      for (var i = 0; i < layout.ladder.length - 1; i++) {
        expect(
          layout.ladder[i + 1].rect.left,
          closeTo(layout.ladder[i].rect.right, 0.01),
          reason: 'a rung overlapping the next makes the painter double back',
        );
      }
    });

    test('a workcenter visited twice is charged to the ladder once', () {
      // §17.4's rule is that the footer totals are the sum of the rungs, and
      // §7.3's is that one floor space is one queue — so the second link into a
      // workcenter reads zero rather than repeating the wait.
      final layout = layoutFlow(
        build(
          nodes: [
            step(0, workcenterId: 'WC'),
            step(1, workcenterId: 'WC'),
          ],
          contexts: {'WC': context('WC')},
          queues: [queue('WC', quantity: 1)],
        ),
      );

      final waiting = layout.ladder.where((r) => r.isWaiting).toList();
      expect(waiting[0].duration, const Duration(hours: 68));
      expect(waiting[1].duration, Duration.zero);
      expect(
        layout.ladder.fold(
          Duration.zero,
          (total, rung) => total + rung.duration,
        ),
        const Duration(hours: 204),
      );
    });

    test('a flow with nothing standing in it still alternates, at zero', () {
      // Alternation is what makes the comb regular. A queue that holds nothing
      // has a real answer — no time is spent there — rather than no answer, and
      // a missing rung would leave a hole in the timeline.
      final layout = layoutFlow(
        build(
          nodes: [step(0, workcenterId: 'A'), step(1, workcenterId: 'B')],
          contexts: {'A': context('A'), 'B': context('B')},
          queues: [queue('B')],
        ),
      );

      expect(layout.ladder, hasLength(4));
      expect(
        layout.ladder.where((r) => r.isWaiting).map((r) => r.duration),
        everyElement(Duration.zero),
      );
    });

    test('the rungs stay edge to edge, so the sawtooth is continuous', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'WC'),
          step(1, workcenterId: 'WC'),
          step(2, workcenterId: 'WC'),
        ],
        contexts: {'WC': context('WC')},
      );
      final layout = layoutFlow(view);

      for (var i = 0; i < layout.ladder.length - 1; i++) {
        expect(
          layout.ladder[i + 1].rect.left,
          closeTo(layout.ladder[i].rect.right, 0.01),
        );
      }
    });

    test('the ladder puts waiting high and processing low', () {
      final view = build(
        nodes: [step(0, workcenterId: 'WC')],
        contexts: {'WC': context('WC')},
        queues: [queue('WC', mode: InventoryMode.duration, seconds: 3600)],
      );
      final layout = layoutFlow(view);

      // The queue comes first: an order joins the line in front of the workcenter
      // before the workcenter touches it.
      final waiting = layout.ladder[0];
      final processing = layout.ladder[1];
      expect(processing.isWaiting, isFalse);
      expect(waiting.isWaiting, isTrue);
      expect(waiting.rect.top, lessThan(processing.rect.top));
    });

    test('every link takes a step, and only the last is narrow', () {
      final layout = layoutFlow(
        build(
          nodes: [
            step(0, workcenterId: 'CLD-01'),
            step(1, workcenterId: 'HBM-06'),
          ],
          contexts: {'CLD-01': context('CLD-01'), 'HBM-06': context('HBM-06')},
        ),
      );

      expect(layout.insertionPoints, hasLength(layout.connections.length));

      // A link into a box is a queue's slot. The last link runs into the
      // customer, which is not a workcenter and has no queue to make room for.
      expect(
        layout.connections.map((c) => c.to.dx - c.from.dx),
        [FlowMetrics.queueSlot, FlowMetrics.queueSlot, FlowMetrics.gap],
      );
    });

    test('a step goes in where the link is stored, not where it is drawn', () {
      // The rows between are inventory nodes §7.3 retired: kept, counted, and on
      // no map. The example has seven of them in one flow.
      final layout = layoutFlow(
        build(
          nodes: [
            step(1, workcenterId: 'A'),
            step(2, workcenterId: 'B'),
            step(5, workcenterId: 'C'),
          ],
          contexts: {'A': context('A'), 'B': context('B'), 'C': context('C')},
        ),
      );
      expect(layout.insertionPoints.map((i) => i.position), [1, 2, 5, 6]);

      // And the link after B is still where B already is.
      expect(dropTarget(from: 2, gap: 5), 4);
      expect(dropTarget(from: 2, gap: 5, previous: 2), isNull);
    });

    test('the map is fitted whole where that can be read, and no smaller', () {
      const content = Size(1000, 400);
      double fit(double width, double height) =>
          fitScale(viewport: Size(width, height), content: content);
      expect(fit(800, 900), 0.8);
      expect(fit(800, 240), 0.6);
      expect(fit(3000, 3000), 1);
      expect(fit(300, 900), 0.5);
      // Which is what the smaller of the two texts can be read at.
      expect(FlowDetail.brief.textSize * 0.5, FlowDetail.minTextOnScreen);
    });

    test('the lowest zoom shows all of the map, readable or not', () {
      const content = Size(1000, 400);
      double whole(double width, double height) =>
          wholeScale(viewport: Size(width, height), content: content);
      expect(whole(800, 900), 0.8);
      expect(whole(300, 900), 0.3);
      expect(whole(900, 40), 0.1);
      expect(whole(3000, 3000), 1);
      // A canvas not given any height yet has a zoom all the same.
      expect(whole(900, 0), greaterThan(0));
    });

    test('a map is moved no further past the canvas than it may be', () {
      const viewport = Size(1000, 600);
      const far = Offset(9000, 9000);
      Offset kept(Offset at, Size size, double past) =>
          keptNear(at, size: size, viewport: viewport, past: past);

      // Smaller than the canvas: 200 to spare along, and 300 down.
      const small = Size(800, 300);
      expect(kept(far, small, 0), const Offset(200, 300));
      expect(kept(-far, small, 0), Offset.zero);
      expect(kept(far, small, 50), const Offset(250, 350));
      expect(kept(-far, small, 50), const Offset(-50, -50));

      // Larger: 500 of it past the canvas along, and 100 down.
      const large = Size(1500, 700);
      expect(kept(far, large, 0), Offset.zero);
      expect(kept(-far, large, 0), const Offset(-500, -100));
      expect(kept(far, large, 50), const Offset(50, 50));
      expect(kept(-far, large, 50), const Offset(-550, -150));

      // Lower than the canvas and longer, as a flow is.
      expect(kept(far, const Size(1500, 300), 50), const Offset(50, 350));

      // And left alone up to there.
      expect(kept(const Offset(-549, 49), large, 50), const Offset(-549, 49));
    });

    test('a box says all it has from the zoom that can be read at', () {
      expect(FlowDetail.at(0.2), FlowDetail.brief);
      expect(FlowDetail.at(0.87), FlowDetail.brief);
      expect(FlowDetail.at(0.88), FlowDetail.full);
      expect(FlowDetail.at(3), FlowDetail.full);
    });

    test('an empty flow still lays out its endpoints', () {
      final layout = layoutFlow(build(nodes: const [], contexts: {}));
      expect(layout.nodes, isEmpty);
      expect(layout.insertionPoints, hasLength(1));
      expect(layout.size.width, greaterThan(0));
    });
  });

  group('what an arrow is (§5.2, §7.3)', () {
    /// Two workcenters, and the queue in front of the second. The rule lives on
    /// the queue now, keyed by the target the link runs into — which is the
    /// workcenter the reader can see it in front of.
    List<FlowConnectionKind> kinds({DispatchRule? rule, int? wipCap}) =>
        layoutFlow(
          build(
            nodes: [
              step(0, workcenterId: 'CLD-01'),
              step(1, workcenterId: 'HBM-06'),
            ],
            contexts: {
              'CLD-01': context('CLD-01'),
              'HBM-06': context('HBM-06'),
            },
            queues: [queue('HBM-06', rule: rule)],
            wipCap: wipCap,
          ),
        ).connections.map((c) => c.kind).toList();

    test('an uncapped flow is push all the way through', () {
      // Which is honest rather than lazy: with no supermarkets in the model
      // (§5.5) and no discipline set, nothing here is pulled and everything
      // piles up where it lands.
      expect(kinds(), everyElement(FlowConnectionKind.push));
    });

    test('a CONWIP cap pulls the whole spine', () {
      // A release requiring a completion (§7.3) is the only real pull lever
      // FlowMap has, and it is study-wide — so it reaches every link.
      expect(kinds(wipCap: 4), everyElement(FlowConnectionKind.pull));
    });

    test('each rule draws its own channel, labelled', () {
      // Supplier -> CLD-01 -> HBM-06 -> customer. Only the link into the workcenter
      // whose queue carries the rule is a channel, because that is the one the
      // rule describes.
      for (final (rule, expected, label) in [
        (DispatchRule.fifo, FlowConnectionKind.fifoLane, 'FIFO'),
        (DispatchRule.lifo, FlowConnectionKind.lifoLane, 'LIFO'),
        (DispatchRule.earliestDueDate, FlowConnectionKind.eddLane, 'EDD'),
        (DispatchRule.shortestProcessing, FlowConnectionKind.sptLane, 'SPT'),
      ]) {
        expect(kinds(rule: rule), [
          FlowConnectionKind.push,
          expected,
          FlowConnectionKind.push,
        ]);
        expect(expected.channelLabel, label);
      }
    });

    test('a queue nobody has given a rule draws no channel', () {
      // The whole point of not storing a default (§7.3): the engine takes a
      // pile in arrival order because something has to be first, so "is it
      // FIFO" would be true everywhere and a channel on every link would say
      // nothing. A push arrow is what an uncontrolled pile is.
      expect(kinds(), everyElement(FlowConnectionKind.push));
      expect(FlowConnectionKind.push.isChannel, isFalse);
      expect(FlowConnectionKind.pull.isChannel, isFalse);
    });

    test('a queue beats the cap on the link it marks', () {
      // The cap describes the flow; the queue describes one line in it. Where
      // both apply the more specific one is drawn, and the rest stay pull.
      expect(kinds(wipCap: 4, rule: DispatchRule.lifo), [
        FlowConnectionKind.pull,
        FlowConnectionKind.lifoLane,
        FlowConnectionKind.pull,
      ]);
    });

    test('a shared queue is drawn once, on the first link into it', () {
      // Two steps on one workcenter: the plant has one floor space there, and a
      // triangle on both links would be the doubling all over again.
      final layout = layoutFlow(
        build(
          nodes: [
            step(0, workcenterId: 'WC'),
            step(1, workcenterId: 'WC'),
          ],
          contexts: {'WC': context('WC')},
          queues: [queue('WC', quantity: 3)],
        ),
      );

      expect(layout.connections.map((c) => c.queue?.targetId), [
        'WC',
        null,
        null,
      ]);
      // The kind still follows the queue on every link into that workcenter: what
      // is deduplicated is the stock, not the discipline.
      expect(layout.connections.last.kind, FlowConnectionKind.push);
    });
  });

  group('refitting the canvas (§12.2)', () {
    const small = Size(800, 600);
    const wide = Size(1080, 600);
    const content = Size(1400, 900);

    final fitted = Matrix4.identity()..scaleByDouble(0.5, 0.5, 1, 1);
    final zoomed = Matrix4.identity()..scaleByDouble(2, 2, 1, 1);

    bool refit({
      Size viewport = wide,
      Size contentSize = content,
      Size? lastViewport = small,
      Size? lastContent = content,
      Matrix4? fittedMatrix,
      Matrix4? current,
    }) => shouldRefitCanvas(
      viewport: viewport,
      content: contentSize,
      lastViewport: lastViewport,
      lastContent: lastContent,
      fitted: fittedMatrix ?? fitted,
      current: current ?? fitted,
    );

    test('the first frame fits, having nothing to preserve', () {
      expect(
        refit(lastViewport: null, lastContent: null, fittedMatrix: null),
        isTrue,
      );
    });

    test('the sidebar collapsing refits an untouched map', () {
      // 280px of sidebar goes away and the viewport widens. Nobody has zoomed,
      // so the map is still the canvas's to arrange.
      expect(refit(), isTrue);
    });

    test('adding a step refits, because the drawing grew', () {
      expect(
        refit(viewport: small, contentSize: const Size(1600, 900)),
        isTrue,
      );
    });

    test('an unchanged size does not refit — this is the loop guard', () {
      // Fitting calls setState, which rebuilds, which asks this again. If the
      // answer at the same size were yes the canvas would never stop fitting,
      // and the app would hang rather than misdraw.
      expect(refit(viewport: small), isFalse);
    });

    test('a map the user has zoomed is left alone', () {
      // The complaint `_zoomBy` was written to answer, arriving from the other
      // direction: resizing the window must not throw away a deliberate zoom
      // onto the sixth step of a flow.
      expect(refit(current: zoomed), isFalse);
    });

    test('pressing Fit hands the map back', () {
      // Fit installs a new matrix as both `fitted` and `current`, so the two
      // agree again and later resizes resume following the viewport.
      expect(refit(fittedMatrix: zoomed, current: zoomed), isTrue);
    });

    test('a viewport with no width yet fits nothing', () {
      expect(refit(viewport: const Size(0, 600)), isFalse);
      expect(refit(viewport: const Size(double.infinity, 600)), isFalse);
    });
  });

  /// Rebalancing a run of like machines against the takt (§7.4), on the map.
  ///
  /// The rule itself is pinned in `takt_balance_test.dart`; what these ask is
  /// that the flow feeds it the right three things — the type, the measurement
  /// and one takt of each workcenter's capacity — and that the totals follow.
  group('the takt rebalances a group of like machines', () {
    /// Three cladding workcenters in a row, each measured at [each] hours.
    FlowView threeAlike({
      required List<int> measured,
      String type = 'Cladding',
      String lastType = 'Cladding',
    }) => build(
      nodes: [
        step(0, workcenterId: 'CLD-05'),
        step(1, workcenterId: 'CLD-06'),
        step(2, workcenterId: 'CLD-07'),
      ],
      contexts: {
        'CLD-05': context('CLD-05', typeName: type),
        'CLD-06': context('CLD-06', typeName: type),
        'CLD-07': context('CLD-07', typeName: lastType),
      },
      dataSource: FlowDataSource.singlePart,
      demand: FlowDemandInput(
        processTimes: {
          'p1': {
            // Keyed by the step, not the workcenter it aims at (§9).
            for (var i = 0; i < 3; i++) 'node-$i': Duration(hours: measured[i]),
          },
        },
        selectedPartId: 'p1',
      ),
    );

    test('each fills to takt and the last takes the remainder', () {
      // A 3-day takt at ABC three shifts is 68 hours, and there are 180 hours
      // of cladding to place: 68, 68, and 44 left on the last.
      final view = threeAlike(measured: [60, 60, 60]);

      expect(view.steps.map((s) => s.processTime), [
        const Duration(hours: 68),
        const Duration(hours: 68),
        const Duration(hours: 44),
      ]);
    });

    test('the measurement is kept beside the derived share', () {
      // §5.5's rule applied a third time: the rule never overwrites the
      // observation, so the demand grid still has something to show.
      final view = threeAlike(measured: [60, 60, 60]);

      expect(
        view.steps.map((s) => s.measuredProcessTime),
        List.filled(3, const Duration(hours: 60)),
      );
      expect(view.steps.map((s) => s.isBalanced), [true, true, true]);
    });

    test('no work is created or lost', () {
      // The whole point is a redistribution. `Process time` is the sum of the
      // rungs, so if the split invented work the footer would say so.
      final view = threeAlike(measured: [60, 60, 60]);

      expect(view.processTime, const Duration(hours: 180));
    });

    test('a different type at the end leaves it out of the group', () {
      // Two claddings and a furnace: only the first two share the work, so the
      // furnace keeps exactly what was measured at it.
      final view = threeAlike(measured: [60, 60, 60], lastType: 'Heat treat');

      expect(view.steps.map((s) => s.processTime), [
        const Duration(hours: 68),
        const Duration(hours: 52),
        const Duration(hours: 60),
      ]);
      expect(view.steps.last.isBalanced, isFalse);
    });

    test('changing the takt moves the balance with no other edit', () {
      // The ask, on the map: the same measurements read at two takts.
      FlowView at(double days) => build(
        nodes: [
          step(0, workcenterId: 'CLD-05'),
          step(1, workcenterId: 'CLD-06'),
        ],
        contexts: {
          'CLD-05': context('CLD-05', typeName: 'Cladding'),
          'CLD-06': context('CLD-06', typeName: 'Cladding'),
        },
        takt: taktOf(days, TaktUnit.days),
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {
              'node-0': Duration(hours: 40),
              'node-1': Duration(hours: 40),
            },
          },
          selectedPartId: 'p1',
        ),
      );

      // One takt is 22:40 a day. At three days the first fills to 68 and 12 is
      // left; at one day it fills to 22:40 and the rest piles on the last.
      expect(at(3).steps.first.processTime, const Duration(hours: 68));
      expect(at(3).steps.last.processTime, const Duration(hours: 12));
      expect(
        at(1).steps.first.processTime,
        const Duration(hours: 22, minutes: 40),
      );
      expect(
        at(1).steps.last.processTime,
        const Duration(hours: 57, minutes: 20),
      );
      // And neither takt changed the total.
      expect(at(3).processTime, at(1).processTime);
    });

    test('the flow equivalent is a fixed point of the balance', () {
      // Under the equivalent every step costs one takt of its own capacity by
      // construction (§6.1), so the split has nothing to move — and a map that
      // is not showing a real part must read exactly as it did before this rule
      // existed.
      final view = build(
        nodes: [
          step(0, workcenterId: 'CLD-05'),
          step(1, workcenterId: 'CLD-06'),
        ],
        contexts: {
          'CLD-05': context('CLD-05', typeName: 'Cladding'),
          'CLD-06': context('CLD-06', typeName: 'Cladding'),
        },
      );

      expect(view.steps.map((s) => s.processTime), [
        const Duration(hours: 68),
        const Duration(hours: 68),
      ]);
      expect(view.steps.map((s) => s.isBalanced), [false, false]);
    });

    test('and stays one where the workcenter does work again (#69)', () {
      // The dummy part pays no rework, so its takt of work is not over a takt.
      // Taking the rework out of the cap alone moved 2.4 h of it to the last.
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-04'),
          step(1, workcenterId: 'HBM-14'),
        ],
        contexts: {
          'HBM-04': context('HBM-04', typeName: 'HBM', rework: 0.037),
          'HBM-14': context('HBM-14', typeName: 'HBM', rework: 0.037),
        },
        demand: const FlowDemandInput(batchSize: 10),
      );

      expect(view.demandBatchSize, 1);
      expect(
        view.steps.map((s) => s.processTime),
        List.filled(2, const Duration(hours: 68)),
      );
      expect(view.steps.map((s) => s.isBalanced), [false, false]);
    });

    test('a workcenter with no schedule takes no share, and has none', () {
      // Its box is a dash. The two either side of it are still neighbours, and
      // the Summary's figure for each is the box's.
      const times = {
        'node-0': Duration(hours: 60),
        'node-1': Duration(hours: 60),
        'node-2': Duration(hours: 60),
      };
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-04'),
          step(1, workcenterId: 'HBM-11'),
          step(2, workcenterId: 'HBM-14'),
        ],
        contexts: {
          'HBM-04': context('HBM-04', typeName: 'HBM'),
          'HBM-11': context('HBM-11', typeName: 'HBM', scheduled: false),
          'HBM-14': context('HBM-14', typeName: 'HBM'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {'p1': times},
          selectedPartId: 'p1',
        ),
      );

      expect(view.steps.map((s) => s.processTime), [
        const Duration(hours: 68),
        null,
        const Duration(hours: 52),
      ]);
      // Its own 60 h are stated beside them, unshared: nobody decided they are
      // somebody else's.
      expect(view.orderWork(times, batchSize: 1), const {
        'node-0': Duration(hours: 68),
        'node-1': Duration(hours: 60),
        'node-2': Duration(hours: 52),
      });
    });

    test('the part on screen having no time here is not another part\'s (#69)', () {
      // The Summary asks for every part of the month whichever the map is showing,
      // and a dash on the map is about the one it is showing.
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-04'),
          step(1, workcenterId: 'HBM-14'),
        ],
        contexts: {
          'HBM-04': context('HBM-04', typeName: 'HBM'),
          'HBM-14': context('HBM-14', typeName: 'HBM'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {'node-0': Duration(hours: 5)},
          },
          selectedPartId: 'p1',
        ),
      );
      expect(view.steps.last.problems, [StepProblem.noProcessTime]);

      expect(
        view.orderWork(const {
          'node-0': Duration(hours: 50),
          'node-1': Duration(hours: 50),
        }, batchSize: 1),
        const {'node-0': Duration(hours: 68), 'node-1': Duration(hours: 32)},
      );
    });

    test('an order is asked for whole, shared or not (#69)', () {
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-04'),
          step(1, workcenterId: 'HBM-14'),
          step(2, workcenterId: 'INS-01'),
          step(3, workcenterId: 'TRN-06'),
        ],
        contexts: {
          'HBM-04': context('HBM-04', typeName: 'HBM', rework: 0.25),
          'HBM-14': context('HBM-14', typeName: 'HBM'),
          'INS-01': context('INS-01', rework: 0.25),
          'TRN-06': context('TRN-06'),
        },
      );

      // 68 h of takt holds 54.4 h that a quarter is done again of, out of 100 h
      // in ten pieces; the bench keeps its own ten, and nobody stated a time at
      // the last. None of it has its rework charged yet.
      expect(
        view.orderWork(const {
          'node-0': Duration(hours: 5),
          'node-1': Duration(hours: 5),
          'node-2': Duration(hours: 2),
        }, batchSize: 10),
        const {
          'node-0': Duration(hours: 54, minutes: 24),
          'node-1': Duration(hours: 45, minutes: 36),
          'node-2': Duration(hours: 20),
        },
      );
    });

    test('a workcenter this part does not run on keeps its zero (§7.7.1)', () {
      // The defect §7.4 shipped with, on the shape that found it: a zero is how
      // the plant says a part does not route through a workcenter, and this test
      // used to assert the opposite — that the takt could put work there.
      //
      // Against the real database, `PN-1043` stores 0 h at HBM-09 and 146 h
      // at HBM-12, and the map showed HBM-09 94.3 h.
      final view = threeAlike(measured: [60, 60, 0]);

      expect(view.steps.last.processTime, Duration.zero);
      expect(view.steps.last.isBalanced, isFalse);
      // The two that do run it still share their own work across each other.
      expect(view.steps.first.processTime, const Duration(hours: 68));
      expect(view.steps.elementAt(1).processTime, const Duration(hours: 52));
    });

    test('one workcenter of a pair at zero leaves the other whole', () {
      // The live case, exactly: one member is not a group, so nothing moves.
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-09'),
          step(1, workcenterId: 'HBM-12'),
        ],
        contexts: {
          'HBM-09': context('HBM-09', typeName: 'Machining - HBM'),
          'HBM-12': context('HBM-12', typeName: 'Machining - HBM'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {'node-0': Duration.zero, 'node-1': Duration(hours: 146)},
          },
          selectedPartId: 'p1',
        ),
      );

      expect(view.steps.first.processTime, Duration.zero);
      expect(view.steps.last.processTime, const Duration(hours: 146));
      expect(view.steps.every((s) => s.isBalanced), isFalse);
    });

    test('a pinned workcenter keeps its measurement (§7.7.4)', () {
      // The flag reaches the map. Pinning one of a pair means nothing moves at
      // all, which is the case the real plant will see — every group on it is
      // exactly two workcenters.
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-09', balanceDisabled: true),
          step(1, workcenterId: 'HBM-12'),
        ],
        contexts: {
          'HBM-09': context('HBM-09', typeName: 'Machining - HBM'),
          'HBM-12': context('HBM-12', typeName: 'Machining - HBM'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {
              'node-0': Duration(hours: 71),
              'node-1': Duration(hours: 167),
            },
          },
          selectedPartId: 'p1',
        ),
      );

      expect(view.steps.first.processTime, const Duration(hours: 71));
      expect(view.steps.last.processTime, const Duration(hours: 167));
      expect(view.steps.first.isPinned, isTrue);
      expect(view.steps.first.standing, BalanceStanding.pinned);
    });

    test('the map carries why a step is not sharing work', () {
      // The caption the step panel reads. Computed from the same walk as the
      // split, so it cannot disagree with the figure on the box.
      final view = threeAlike(measured: [60, 60, 60], lastType: 'Heat treat');

      expect(view.steps.first.standing, BalanceStanding.balanced);
      expect(view.steps.last.standing, BalanceStanding.noLikeNeighbour);
    });

    test('a blank blocks the step again (§7.7.1)', () {
      // §7.4 weakened this so a group member with no time could take a share.
      // A blank is an unanswered question, not a statement that the part skips
      // the workcenter — the two were collapsed and that is what caused the bug.
      final view = build(
        nodes: [
          step(0, workcenterId: 'HBM-09'),
          step(1, workcenterId: 'HBM-12'),
        ],
        contexts: {
          'HBM-09': context('HBM-09', typeName: 'Machining - HBM'),
          'HBM-12': context('HBM-12', typeName: 'Machining - HBM'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {'node-1': Duration(hours: 146)},
          },
          selectedPartId: 'p1',
        ),
      );

      expect(view.steps.first.problems, contains(StepProblem.noProcessTime));
      expect(view.steps.first.processTime, isNull);
    });

    test('two workcenters of a type that are not adjacent are two groups', () {
      // Adjacency is what makes the rule physical — work cannot move across an
      // intervening furnace — so neither cladding is balanced against the
      // other and both keep what was measured.
      final view = build(
        nodes: [
          step(0, workcenterId: 'CLD-05'),
          step(1, workcenterId: 'HTR-02'),
          step(2, workcenterId: 'CLD-06'),
        ],
        contexts: {
          'CLD-05': context('CLD-05', typeName: 'Cladding'),
          'HTR-02': context('HTR-02', typeName: 'Heat treat'),
          'CLD-06': context('CLD-06', typeName: 'Cladding'),
        },
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {
              'node-0': Duration(hours: 90),
              'node-1': Duration(hours: 10),
              'node-2': Duration(hours: 90),
            },
          },
          selectedPartId: 'p1',
        ),
      );

      expect(view.steps.map((s) => s.isBalanced), [false, false, false]);
      expect(view.steps.first.processTime, const Duration(hours: 90));
    });
  });

  /// Stock at the two ends of the flow (§7.3) — the raw material in front of
  /// the first box and the finished goods after the last.
  group('the flow ends carry stock', () {
    // One step on a three-shift workcenter under a 3-day takt, so a piece is 68
    // hours and the arithmetic below is checkable by hand.
    FlowView oneStep({
      Value<int?> inbound = const Value.absent(),
      Value<int?> outbound = const Value.absent(),
    }) => build(
      nodes: [step(0, workcenterId: 'CLD-01')],
      contexts: {'CLD-01': context('CLD-01')},
      inbound: inbound,
      outbound: outbound,
    );

    test('a study nobody has counted has no end stock at all', () {
      final view = oneStep();

      expect(view.inbound, isNull);
      expect(view.outbound, isNull);
      expect(view.endStock, isEmpty);
      // And the map is exactly what it was before the feature existed: no rung
      // for either end, and a lead time that is only the step.
      expect(view.leadTime, const Duration(hours: 68));
      expect(layoutFlow(view).ladder, hasLength(2));
    });

    test('pieces become days at the line takt', () {
      final view = oneStep(inbound: const Value(2));

      // Two pieces at one 3-day takt each, where a day at ABC three shifts is
      // 22:40 — the same conversion a quantity queue makes.
      expect(view.inbound!.quantity, 2);
      expect(view.inbound!.wait, const Duration(hours: 136));
      expect(view.inbound!.waitDays, closeTo(6, 0.001));
    });

    test('a batch of nothing is read as one piece', () {
      // The box says what a workcenter is occupied for, and no order holds none.
      final view = build(
        nodes: [step(0, workcenterId: 'HBM-04')],
        contexts: {'HBM-04': context('HBM-04')},
        dataSource: FlowDataSource.singlePart,
        demand: const FlowDemandInput(
          processTimes: {
            'p1': {'node-0': Duration(hours: 5)},
          },
          selectedPartId: 'p1',
          batchSize: 0,
        ),
      );

      expect(view.steps.single.processTime, const Duration(hours: 5));
    });

    test('stock is counted in orders of the size the study makes (#69)', () {
      // Twenty pieces in orders of ten are two orders, and a 3-day takt releases
      // one: 6 days, not 60. The batch the boxes are costed for is another
      // question and does not move it.
      final view = build(
        nodes: [step(0, workcenterId: 'HBM-04')],
        contexts: {'HBM-04': context('HBM-04')},
        queues: [queue('HBM-04', quantity: 20)],
        inbound: const Value(20),
        outbound: const Value(5),
        demand: const FlowDemandInput(batchSize: 4, stockBatchSize: 10),
      );

      expect(view.queues.single.wait, const Duration(hours: 136));
      expect(view.inbound!.wait, const Duration(hours: 136));
      // Half an order is half a takt.
      expect(view.outbound!.wait, const Duration(hours: 34));
    });

    test('both ends count towards the lead time and the days of stock', () {
      final view = oneStep(
        inbound: const Value(2),
        outbound: const Value(1),
      );

      expect(view.endStockInDays, closeTo(9, 0.001));
      // The step's 68 hours, plus three takts of stock across the two ends.
      expect(view.leadTime, const Duration(hours: 68 * 4));
      expect(view.leadTimeInDays, closeTo(12, 0.001));
      // Process time is untouched: stock is waiting, not work.
      expect(view.processTime, const Duration(hours: 68));
    });

    test('the footer still equals the rungs drawn above it (§17.4)', () {
      // The one invariant this feature could break: the ladder is where the
      // totals are read from, so an end that charges the lead time and draws no
      // rung would put a footer on screen that does not add up.
      final view = oneStep(
        inbound: const Value(2),
        outbound: const Value(1),
      );
      final ladder = layoutFlow(view).ladder;

      expect(
        ladder.fold(Duration.zero, (total, rung) => total + rung.duration),
        view.leadTime,
      );
    });

    test('a counted zero is not the same as nobody counting', () {
      final counted = oneStep(inbound: const Value(0));

      // It exists, so it draws its triangle and its rung — someone looked and
      // found the rack empty, which is a finding rather than silence.
      expect(counted.inbound, isNotNull);
      expect(counted.inbound!.quantity, 0);
      expect(counted.inbound!.wait, Duration.zero);
      expect(layoutFlow(counted).ladder, hasLength(3));
      expect(layoutFlow(counted).inboundStock, isNotNull);

      // Where nobody counted there is no rung and no triangle.
      expect(layoutFlow(oneStep()).inboundStock, isNull);
    });

    test('each end borrows the productive day of the box beside it', () {
      // A three-shift workcenter at one end and a one-shift workcenter at the other,
      // so a takt in `days` resolves differently at each — which is the whole
      // reason the day is borrowed rather than assumed.
      final view = build(
        nodes: [
          step(0, workcenterId: 'THREE'),
          step(1, workcenterId: 'ONE'),
        ],
        contexts: {
          'THREE': context('THREE'),
          'ONE': context('ONE', operators: [1, 0, 0]),
        },
        inbound: const Value(1),
        outbound: const Value(1),
      );

      expect(view.inbound!.referenceWorkingDay, view.steps.first.referenceWorkingDay);
      expect(view.outbound!.referenceWorkingDay, view.steps.last.referenceWorkingDay);
      // Different days, so the same one piece is a different span at each end.
      expect(view.inbound!.wait, isNot(view.outbound!.wait));
    });

    test('an empty flow has nothing to borrow a day from', () {
      // No step, so a takt in `days` cannot be resolved and the pile lands at
      // zero rather than being charged against a day nobody works.
      final view = build(
        nodes: const [],
        contexts: const {},
        inbound: const Value(5),
      );

      expect(view.inbound!.quantity, 5);
      expect(view.inbound!.wait, Duration.zero);
    });

    test('the triangles hang under their own endpoints', () {
      // Under the endpoint rather than on a link, so the inbound pile cannot be
      // read as the first step's queue — a different pile in a different place.
      final view = oneStep(
        inbound: const Value(2),
        outbound: const Value(1),
      );
      final layout = layoutFlow(view);

      expect(
        layout.inboundStock!.rect.center.dx,
        closeTo(layout.supplier.center.dx, 0.001),
      );
      expect(
        layout.outboundStock!.rect.center.dx,
        closeTo(layout.customer.center.dx, 0.001),
      );
      // Clear of the name printed under the factory symbol.
      expect(
        layout.inboundStock!.rect.top,
        greaterThan(layout.supplier.bottom + FlowMetrics.endpointLabelHeight),
      );
    });

    test('the end rungs bracket the comb', () {
      final layout = layoutFlow(
        oneStep(inbound: const Value(2), outbound: const Value(1)),
      );

      // Inbound, then the step's own pair, then outbound — in flow order, each
      // rung over the thing it measures.
      expect(layout.ladder.first.rect.left, layout.supplier.left);
      expect(layout.ladder.first.isWaiting, isTrue);
      expect(layout.ladder.last.rect.left, layout.customer.left);
      expect(layout.ladder.last.isWaiting, isTrue);
    });
  });
}
