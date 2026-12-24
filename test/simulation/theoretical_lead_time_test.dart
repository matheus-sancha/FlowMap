import 'dart:math';

import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/application/theoretical_lead_time.dart';
import 'package:flutter_test/flutter_test.dart';

/// What an order takes with the plant to itself (DESIGN.md §7.9), and where a
/// run therefore has to begin (§7.8).
void main() {
  /// Ten hours a day, Monday to Friday. Round numbers, and a weekend the walk
  /// has to step over.
  final weekdayTen = ShiftPatternSpec(
    name: 'Ten',
    cycleType: ShiftCycleType.fixedWeekly,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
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

  SimWorkcenter workcenter(
    String id, {
    double availability = 1,
    double rework = 0,
  }) {
    final schedule = WorkcenterScheduleSpec([
      WorkcenterSchedulePeriodSpec(
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: const [1],
        availability: availability,
        rework: rework,
      ),
    ]);
    return SimWorkcenter(
      id: id,
      name: id,
      calendar: WorkingCalendar.scheduled(
        pattern: weekdayTen,
        staffing: schedule,
      ),
      schedule: schedule,
    );
  }

  SimStep step(
    int position,
    String target, {
    Duration changeover = Duration.zero,
    Duration stock = Duration.zero,
  }) => SimStep(
    id: 'node-$position',
    position: position,
    title: target,
    candidates: [target],
    demandKey: target,
    queue: SimQueue(targetId: target),
    queueStock: stock,
    setupValue: changeover == Duration.zero
        ? null
        : changeover.inSeconds.toDouble(),
    setupUnit: TaktUnit.seconds,
  );

  SimPart part(Map<String, Duration> times) =>
      SimPart(id: 'p1', partNumber: 'PN1', processTimes: times);

  // Wednesday 5 August 2026, 06:00 — the start of a shift.
  final wednesday = DateTime(2026, 8, 5, 6);

  group('the walk', () {
    test('spends open time, and steps over a weekend', () {
      // 25 hours of work from Wednesday 06:00: 10 Wed, 10 Thu, 5 Fri, landing
      // Friday at 11:00.
      final result = theoreticalLeadTime(
        nodes: [step(0, 'CLD-01')],
        workcenters: {'CLD-01': workcenter('CLD-01')},
        part: part({'CLD-01': const Duration(hours: 25)}),
        batchSize: 1,
        from: wednesday,
      );

      expect(result!.end, DateTime(2026, 8, 7, 11));
      expect(result.workingTime, const Duration(hours: 25));
      // Elapsed is wall clock and longer than the work: that gap is the closed
      // time, and no ratio could produce it.
      expect(result.elapsed, const Duration(hours: 53));
    });

    test('batch size multiplies the work', () {
      final result = theoreticalLeadTime(
        nodes: [step(0, 'CLD-01')],
        workcenters: {'CLD-01': workcenter('CLD-01')},
        part: part({'CLD-01': const Duration(hours: 1)}),
        batchSize: 10,
        from: wednesday,
      );

      expect(result!.workingTime, const Duration(hours: 10));
    });

    test('and moves the start back by as much', () {
      // Ten hours is the whole of Wednesday, due when it closes.
      final start = coldStartDate(
        nodes: [step(0, 'TRN-06')],
        workcenters: {'TRN-06': workcenter('TRN-06')},
        part: part({'TRN-06': const Duration(hours: 1)}),
        batchSize: 10,
        needDate: DateTime(2026, 8, 5, 16),
      );

      expect(start, wednesday);
    });

    test('availability and rework inflate the occupancy exactly once', () {
      final result = theoreticalLeadTime(
        nodes: [step(0, 'CLD-01')],
        workcenters: {
          'CLD-01': workcenter('CLD-01', availability: 0.5, rework: 0.1),
        },
        part: part({'CLD-01': const Duration(hours: 10)}),
        batchSize: 1,
        from: wednesday,
      );

      // 10 × 1.1 ÷ 0.5 = 22 hours (§4.4). The calendar does not derate its own
      // open time, so this is the only place availability appears.
      expect(result!.workingTime, const Duration(hours: 22));
    });

    test('changeover is excluded — it belongs to what ran before', () {
      final withSetup = theoreticalLeadTime(
        nodes: [step(0, 'CLD-01', changeover: const Duration(hours: 3))],
        workcenters: {'CLD-01': workcenter('CLD-01')},
        part: part({'CLD-01': const Duration(hours: 5)}),
        batchSize: 1,
        from: wednesday,
      );

      expect(withSetup!.workingTime, const Duration(hours: 5));
    });

    test('a buffer costs nothing, because the run will not spend it', () {
      // **`workingTime` is work content and nothing else** — no changeover and
      // no stock, whatever `elapsed` beside it counts (§7.9). It is not a floor
      // under a run and nothing divides by it today; what it is, is the one
      // figure here that answers "how much work is in this order".
      //
      // Friday 06:00 and two hours of work. There is no buffer node to put
      // either side of it any more — a queue belongs to the step now — and the
      // point stands unchanged: what an order waits is not in this figure.
      final result = theoreticalLeadTime(
        nodes: [step(1, 'CLD-01')],
        workcenters: {'CLD-01': workcenter('CLD-01')},
        part: part({'CLD-01': const Duration(hours: 2)}),
        batchSize: 1,
        from: DateTime(2026, 8, 7, 6),
      );

      expect(result!.end, DateTime(2026, 8, 7, 8));
      expect(result.workingTime, const Duration(hours: 2));
    });

    test('a workcenter that never opens fails loudly rather than looping', () {
      final shut = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: const [0],
        ),
      ]);
      final workcenters = {
        'SHUT': SimWorkcenter(
          id: 'SHUT',
          name: 'SHUT',
          calendar: WorkingCalendar.scheduled(
            pattern: weekdayTen,
            staffing: shut,
          ),
          schedule: shut,
        ),
      };
      final problems = <TheoreticalLeadTimeProblem>[];

      final result = theoreticalLeadTime(
        nodes: [step(0, 'SHUT')],
        workcenters: workcenters,
        part: part({'SHUT': const Duration(hours: 1)}),
        batchSize: 1,
        from: wednesday,
        problems: problems,
      );

      expect(result, isNull);
      expect(problems, [TheoreticalLeadTimeProblem.neverOpen]);

      final back = coldStartDate(
        nodes: [step(0, 'SHUT')],
        workcenters: workcenters,
        part: part({'SHUT': const Duration(hours: 1)}),
        batchSize: 1,
        needDate: wednesday,
        problems: problems..clear(),
      );

      expect(back, isNull);
      expect(problems, [TheoreticalLeadTimeProblem.neverOpen]);
    });
  });

  group('coldStartDate', () {
    test('is the walk run backwards, and lands where it started', () {
      final nodes = [step(0, 'CLD-01'), step(2, 'HTR-02')];
      final workcenters = {
        'CLD-01': workcenter('CLD-01'),
        'HTR-02': workcenter('HTR-02'),
      };
      final pn1 = part({
        'CLD-01': const Duration(hours: 14),
        'HTR-02': const Duration(hours: 6),
      });

      final forward = theoreticalLeadTime(
        nodes: nodes,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        from: wednesday,
      )!;

      // The round trip is the property worth holding: a run begins where the
      // walk to the need date says it must (§7.8).
      final back = coldStartDate(
        nodes: nodes,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        needDate: forward.end,
      );

      expect(back, wednesday);
    });

    test('a weekend between is stepped over, not subtracted through', () {
      // 15 open hours ending Monday 11:00 is 5 on Monday and 10 on Friday, so
      // the walk begins Friday at 06:00 — not on the Saturday a wall-clock
      // subtraction would give.
      final start = coldStartDate(
        nodes: [step(0, 'CLD-01')],
        workcenters: {'CLD-01': workcenter('CLD-01')},
        part: part({'CLD-01': const Duration(hours: 15)}),
        batchSize: 1,
        needDate: DateTime(2026, 8, 10, 11),
      );

      expect(start, DateTime(2026, 8, 7, 6));
    });

    test('an order that cannot be costed has no start date', () {
      final problems = <TheoreticalLeadTimeProblem>[];
      final start = coldStartDate(
        nodes: [step(0, 'CLD-01')],
        workcenters: const {},
        part: part({'CLD-01': const Duration(hours: 1)}),
        batchSize: 1,
        needDate: wednesday,
        problems: problems,
      );

      expect(start, isNull);
      expect(problems, [TheoreticalLeadTimeProblem.unknownWorkcenter]);
    });
  });

  group('the two walks invert each other (§7.9)', () {
    /// Forward from [from] with this plant, or null if it cannot be walked.
    DateTime? endOf(List<SimStep> nodes, DateTime from) => theoreticalLeadTime(
      nodes: nodes,
      workcenters: {'A': workcenter('A'), 'B': workcenter('B')},
      part: part({
        'A': const Duration(hours: 5),
        'B': const Duration(hours: 5),
      }),
      batchSize: 1,
      from: from,
    )?.end;

    DateTime? startFor(List<SimStep> nodes, DateTime need) => coldStartDate(
      nodes: nodes,
      workcenters: {'A': workcenter('A'), 'B': workcenter('B')},
      part: part({
        'A': const Duration(hours: 5),
        'B': const Duration(hours: 5),
      }),
      batchSize: 1,
      needDate: need,
    );

    // Tuesday 11 August 2026, 11:00 — mid-shift, so neither walk starts on a
    // boundary that could hide a rounding difference.
    final need = DateTime(2026, 8, 11, 11);

    test('a straight flow round-trips to the need date', () {
      final nodes = [step(0, 'A'), step(1, 'B')];
      final start = startFor(nodes, need);

      expect(start, isNotNull);
      expect(endOf(nodes, start!), need);
    });

    test('a flow that revisits a workcenter round-trips too', () {
      // **The case the two walks used to disagree on.** `A → B → A` shares one
      // floor space at A, so the two days of stock there are charged once — and
      // the backward walk has to charge them at the step the forward walk does,
      // which is the *first* to reach A rather than the first it meets going
      // back. Charged at opposite ends, a wall-clock jump lands the following
      // work on a different side of the weekend and the walks come apart.
      final nodes = [
        step(0, 'A', stock: const Duration(days: 2)),
        step(1, 'B'),
        step(2, 'A', stock: const Duration(days: 2)),
      ];

      final start = startFor(nodes, need);

      expect(start, isNotNull);
      expect(
        endOf(nodes, start!),
        need,
        reason: 'the first order start date and its stated lead time have to '
            'add up to its need date, which is what row 1 of the plan shows',
      );
    });

    test('it holds wherever in the week the need date falls', () {
      // A weekend is what separates a wall-clock jump from an open-time one, so
      // the invariant is worth checking on every weekday rather than the one
      // that happened to be picked.
      final nodes = [
        step(0, 'A', stock: const Duration(days: 2)),
        step(1, 'B'),
        step(2, 'A', stock: const Duration(days: 2)),
      ];

      for (var day = 10; day <= 14; day++) {
        final target = DateTime(2026, 8, day, 11);
        final start = startFor(nodes, target);

        expect(start, isNotNull, reason: 'August $day');
        expect(endOf(nodes, start!), target, reason: 'August $day');
      }
    });

    test('the stock is charged once, not once per visit', () {
      // Two steps on one workcenter, and the plant has one pile in front of it —
      // the dedup both walks share (§7.3). Two days of it, so charging it twice
      // would move the start date by two more.
      final once = startFor([
        step(0, 'A', stock: const Duration(days: 2)),
        step(1, 'A', stock: const Duration(days: 2)),
      ], need);
      final bare = startFor([step(0, 'A'), step(1, 'A')], need);

      expect(once, isNotNull);
      expect(bare, isNotNull);
      expect(bare!.difference(once!), const Duration(days: 2));
    });
  });

  group('a step the part skips is not walked (§7.9)', () {
    /// `A → B → C` with two hours of setup, an hour of teardown and two days of
    /// stock at B, which is the step in the middle that this part goes around.
    SimStep bypassed() => SimStep(
      id: 'node-1',
      position: 1,
      title: 'B',
      candidates: const ['B'],
      demandKey: 'B',
      queue: const SimQueue(targetId: 'B'),
      queueStock: const Duration(days: 2),
      setupValue: 2,
      setupUnit: TaktUnit.hours,
      teardownValue: 1,
      teardownUnit: TaktUnit.hours,
    );
    final nodes = [step(0, 'A'), bypassed(), step(2, 'C')];
    final workcenters = {
      for (final id in ['A', 'B', 'C']) id: workcenter(id),
    };

    // The two ways a routing says "not here", and the engine reads them as one.
    final routings = {
      'a zero': part({
        'A': const Duration(hours: 1),
        'B': Duration.zero,
        'C': const Duration(hours: 1),
      }),
      'a blank': part({
        'A': const Duration(hours: 1),
        'C': const Duration(hours: 1),
      }),
    };

    for (final MapEntry(key: what, value: pn1) in routings.entries) {
      test('$what costs what the run charges for it: nothing', () {
        final result = theoreticalLeadTime(
          nodes: nodes,
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          from: wednesday,
        );
        final run = runSimulation(
          studies: [
            SimStudy(
              id: 's1',
              name: 'Current state',
              nodes: nodes,
              parts: {'p1': pn1},
              orders: [
                SimOrder(
                  id: 'o1',
                  sequence: 0,
                  partId: 'p1',
                  needDate: DateTime(2026, 8, 12),
                ),
              ],
              releaseInterval: const Duration(hours: 10),
            ),
          ],
          workcenters: workcenters,
          start: wednesday,
        );

        // An hour at A and an hour at C, 06:00 to 08:00 the same morning.
        expect(result?.end, DateTime(2026, 8, 5, 8));
        expect(result!.workingTime, const Duration(hours: 2));
        expect(result.elapsed, run.orders.single.leadTime);
      });

      test('$what does not pull the cold start earlier', () {
        final start = coldStartDate(
          nodes: nodes,
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          needDate: DateTime(2026, 8, 5, 8),
        );

        expect(start, wednesday);
      });
    }

    test('shared stock is charged at the first step the part visits', () {
      // `A → B → A` where this part skips the first visit to A. The run never
      // puts the order in A's queue until the second, so that is where the pile
      // in front of A is met. Charged at the skipped step instead, the two days
      // fall ahead of B and the walk ends at 16:00.
      final revisit = [
        SimStep(
          id: 'node-0',
          position: 0,
          title: 'A',
          candidates: const ['A'],
          demandKey: 'node-0',
          queue: const SimQueue(targetId: 'A'),
          queueStock: const Duration(days: 2),
        ),
        step(1, 'B'),
        step(2, 'A', stock: const Duration(days: 2)),
      ];
      final pn1 = part({
        'B': const Duration(hours: 5),
        'A': const Duration(hours: 5),
      });

      // Thursday 06:00: B to 11:00, two days of stock to Saturday 11:00, then
      // five hours at A from Monday 06:00.
      final result = theoreticalLeadTime(
        nodes: revisit,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        from: DateTime(2026, 8, 6, 6),
      );
      expect(result!.end, DateTime(2026, 8, 10, 11));

      // And back: Monday 06:00, over the stock to Saturday 06:00, and five
      // hours of B off the end of Friday.
      final start = coldStartDate(
        nodes: revisit,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        needDate: DateTime(2026, 8, 10, 11),
      );
      expect(start, DateTime(2026, 8, 7, 11));
    });

    test('the order\'s own takt decides which steps it has', () {
      // §6.2.1's balance empties B at a five-day takt and fills it at four. The
      // part's own hour there is what neither order is charged.
      const five = (value: 5.0, unit: TaktUnit.days);
      const four = (value: 4.0, unit: TaktUnit.days);
      final balanced = [
        step(0, 'A'),
        SimStep(
          id: 'node-1',
          position: 1,
          title: 'B',
          candidates: const ['B'],
          demandKey: 'B',
          queue: const SimQueue(targetId: 'B'),
          setupValue: 2,
          setupUnit: TaktUnit.hours,
          balancedWork: {
            five: const {(partId: 'p1', batchSize: 1): Duration.zero},
            four: const {(partId: 'p1', batchSize: 1): Duration(hours: 3)},
          },
        ),
      ];
      final pn1 = part({
        'A': const Duration(hours: 1),
        'B': const Duration(hours: 1),
      });

      // An hour at A, then either nothing or two hours of setup and three of
      // work.
      for (final (takt, done) in [(five, 7), (four, 12)]) {
        final end = DateTime(2026, 8, 5, done);
        expect(
          theoreticalLeadTime(
            nodes: balanced,
            workcenters: workcenters,
            part: pn1,
            batchSize: 1,
            from: wednesday,
            takt: takt,
          )!.end,
          end,
          reason: 'forward, takt ${takt.value}',
        );
        expect(
          coldStartDate(
            nodes: balanced,
            workcenters: workcenters,
            part: pn1,
            batchSize: 1,
            needDate: end,
            takt: takt,
          ),
          wednesday,
          reason: 'back, takt ${takt.value}',
        );
      }
    });
  });

  group('rates are read when the step starts (§7.9)', () {
    /// One of [crews] from each of its dates to the day before the next, on
    /// [pattern]. Labour-paced, so the crew is the rate.
    SimWorkcenter crewedFrom(
      Map<DateTime, List<int>> crews, {
      ShiftPatternSpec? pattern,
      double Function(DateTime)? availability,
    }) {
      final from = crews.keys.toList();
      final schedule = WorkcenterScheduleSpec([
        for (final (i, date) in from.indexed)
          WorkcenterSchedulePeriodSpec(
            startDate: date,
            endDate: i + 1 < from.length
                ? from[i + 1].subtract(const Duration(days: 1))
                : DateTime(2026, 12, 31),
            operatorsPerShift: crews[date]!,
            availability: availability?.call(date) ?? 1,
          ),
      ]);
      return SimWorkcenter(
        id: 'A',
        name: 'A',
        calendar: WorkingCalendar.scheduled(
          pattern: pattern ?? weekdayTen,
          staffing: schedule,
        ),
        schedule: schedule,
        labourPaced: true,
      );
    }

    /// Four people on days, two on lates and one on nights, every week.
    SimWorkcenter roundTheClock() => crewedFrom(
      {
        DateTime(2026, 1, 1): const [4, 2, 1],
      },
      pattern: ShiftPatternSpec(
        name: 'Three',
        cycleType: ShiftCycleType.fixedWeekly,
        workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
        shifts: const [
          ShiftWindow(
            label: 'Day',
            position: 0,
            startMinute: 6 * 60,
            endMinute: 14 * 60,
            breakSeconds: 0,
          ),
          ShiftWindow(
            label: 'Late',
            position: 1,
            startMinute: 14 * 60,
            endMinute: 22 * 60,
            breakSeconds: 0,
          ),
          ShiftWindow(
            label: 'Night',
            position: 2,
            startMinute: 22 * 60,
            endMinute: 6 * 60,
            breakSeconds: 0,
          ),
        ],
      ),
    );

    /// Where [labour] at [at] has to begin to be done by [need].
    DateTime startOf(SimWorkcenter at, Duration labour, DateTime need) =>
        coldStartDate(
          nodes: [step(0, 'A')],
          workcenters: {'A': at},
          part: part({'A': labour}),
          batchSize: 1,
          needDate: need,
        )!;

    /// And when it is done, begun at [from].
    DateTime endOf(SimWorkcenter at, Duration labour, DateTime from) =>
        theoreticalLeadTime(
          nodes: [step(0, 'A')],
          workcenters: {'A': at},
          part: part({'A': labour}),
          batchSize: 1,
          from: from,
        )!.end;

    /// A labour-paced workcenter on the same ten-hour weekday, crewed
    /// [before] up to Sunday 9 August and [after] from Monday the 10th.
    SimWorkcenter crewed(String id, {required int before, int? after}) {
      final schedule = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 8, 9),
          operatorsPerShift: [before],
        ),
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 8, 10),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: [after ?? before],
        ),
      ]);
      return SimWorkcenter(
        id: id,
        name: id,
        calendar: WorkingCalendar.scheduled(
          pattern: weekdayTen,
          staffing: schedule,
        ),
        schedule: schedule,
        labourPaced: true,
      );
    }

    test('a crew of three is costed at three, as the run costs it', () {
      final nodes = [step(0, 'A'), step(1, 'B')];
      final workcenters = {
        'A': crewed('A', before: 3),
        'B': crewed('B', before: 3),
      };
      final pn1 = part({
        'A': const Duration(hours: 30),
        'B': const Duration(hours: 6),
      });
      // Released at midnight, with the plant shut. A then finishes exactly at
      // 16:00, so B is reached at a closed instant as well.
      final released = DateTime(2026, 8, 5);
      final run = runSimulation(
        studies: [
          SimStudy(
            id: 's1',
            name: 'Current state',
            nodes: nodes,
            parts: {'p1': pn1},
            orders: [
              SimOrder(
                id: 'o1',
                sequence: 0,
                partId: 'p1',
                needDate: DateTime(2026, 8, 20),
              ),
            ],
            releaseInterval: const Duration(hours: 10),
          ),
        ],
        workcenters: workcenters,
        start: released,
      );

      final result = theoreticalLeadTime(
        nodes: nodes,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        from: released,
      );

      // Ten hours on Wednesday, two on Thursday morning.
      expect(result!.end, DateTime(2026, 8, 6, 8));
      expect(result.elapsed, run.orders.single.leadTime);
    });

    test('the stock is waited out before the crew is read', () {
      // Friday 06:00 and three days of stock: the work begins on Monday, under
      // Monday's crew of three, not Friday's one.
      final result = theoreticalLeadTime(
        nodes: [step(0, 'A', stock: const Duration(days: 3))],
        workcenters: {'A': crewed('A', before: 1, after: 3)},
        part: part({'A': const Duration(hours: 6)}),
        batchSize: 1,
        from: DateTime(2026, 8, 7, 6),
      );

      expect(result!.end, DateTime(2026, 8, 10, 8));
    });

    test('walking back from a closed instant reads the crew that did it', () {
      // Due at midnight, with the plant shut since 16:00.
      final start = coldStartDate(
        nodes: [step(0, 'A')],
        workcenters: {'A': crewed('A', before: 3)},
        part: part({'A': const Duration(hours: 6)}),
        batchSize: 1,
        needDate: DateTime(2026, 8, 6),
      );

      expect(start, DateTime(2026, 8, 5, 14));
    });

    test('the walks invert across a crew change, past a skipped step', () {
      // Due at 10:00 from the Thursday before the change to the Wednesday
      // after it. With the crew falling to one, the order due that Monday is at
      // A from Friday afternoon to Monday 07:00: a step begun under three
      // people and finished under one.
      for (final (before, after) in [(1, 3), (3, 1)]) {
        final nodes = [
          step(
            0,
            'A',
            changeover: const Duration(hours: 1),
            stock: const Duration(days: 1),
          ),
          step(
            1,
            'B',
            changeover: const Duration(hours: 2),
            stock: const Duration(days: 2),
          ),
          step(2, 'C'),
        ];
        final workcenters = {
          for (final id in ['A', 'B', 'C'])
            id: crewed(id, before: before, after: after),
        };
        final pn1 = part({
          'A': const Duration(hours: 6),
          'B': Duration.zero,
          'C': const Duration(hours: 3),
        });

        for (final day in [6, 7, 10, 11, 12]) {
          final need = DateTime(2026, 8, day, 10);
          final reason = 'crew $before then $after, August $day';
          final start = coldStartDate(
            nodes: nodes,
            workcenters: workcenters,
            part: pn1,
            batchSize: 1,
            needDate: need,
          );
          expect(start, isNotNull, reason: reason);
          final forward = theoreticalLeadTime(
            nodes: nodes,
            workcenters: workcenters,
            part: pn1,
            batchSize: 1,
            from: start!,
          );
          expect(forward!.end, need, reason: reason);
        }
      }
    });

    test('a step that straddles the change is costed at the crew it began '
        'under', () {
      // 45 hours of labour ending Monday 11:00. Three people from Friday 06:00
      // hold A for fifteen hours: ten on Friday, five on Monday. Read at the
      // Monday end instead it is one person for 45, and the order starts on
      // Tuesday the 4th.
      final workcenters = {'A': crewed('A', before: 3, after: 1)};
      final pn1 = part({'A': const Duration(hours: 45)});
      final need = DateTime(2026, 8, 10, 11);

      final start = coldStartDate(
        nodes: [step(0, 'A')],
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        needDate: need,
      );

      expect(start, DateTime(2026, 8, 7, 6));
      expect(
        theoreticalLeadTime(
          nodes: [step(0, 'A')],
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          from: start!,
        )!.end,
        need,
      );
    });

    test('availability, rework and the productive day are read there too', () {
      // Released on Friday once the plant has shut, so the work begins on
      // Monday: half available, a quarter redone.
      final schedule = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 8, 9),
          operatorsPerShift: const [1],
        ),
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2026, 8, 10),
          endDate: DateTime(2026, 12, 31),
          operatorsPerShift: const [1],
          availability: 0.5,
          rework: 0.25,
        ),
      ]);
      final workcenters = {
        'A': SimWorkcenter(
          id: 'A',
          name: 'A',
          calendar: WorkingCalendar.scheduled(
            pattern: weekdayTen,
            staffing: schedule,
          ),
          schedule: schedule,
        ),
      };
      final nodes = [
        const SimStep(
          id: 'node-0',
          position: 0,
          title: 'A',
          candidates: ['A'],
          demandKey: 'A',
          queue: SimQueue(targetId: 'A'),
          setupValue: 1,
          setupUnit: TaktUnit.days,
        ),
      ];
      final pn1 = part({'A': const Duration(hours: 2)});

      // One day of setup is 10 × 0.5 = 5 usable hours, which take all of Monday,
      // and the work is 2 × 1.25 ÷ 0.5 = 5: Tuesday until eleven.
      expect(
        theoreticalLeadTime(
          nodes: nodes,
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          from: DateTime(2026, 8, 7, 16),
        )!.end,
        DateTime(2026, 8, 11, 11),
      );
      expect(
        coldStartDate(
          nodes: nodes,
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          needDate: DateTime(2026, 8, 11, 11),
        ),
        DateTime(2026, 8, 10, 6),
      );
    });

    test('a setup is held for as long as the run holds it', () {
      // Five steps at five workcenters, whose availability, rework and crew
      // change every few days, each with a setup typed in a unit of its own. The
      // walk charges a teardown too, which an order that runs first never pays,
      // so none is typed here.
      for (var seed = 0; seed < 200; seed++) {
        final random = Random(seed);
        T any<T>(List<T> of) => of[random.nextInt(of.length)];
        final ids = ['A', 'B', 'C', 'D', 'E'];

        final workcenters = {
          for (final id in ids)
            id: () {
              final made = crewedFrom({
                for (var day = 1; day < 31; day += 3)
                  DateTime(2026, 8, day): [1 + random.nextInt(3)],
              }, availability: (_) => any([0.4, 0.74, 0.8, 1]));
              return SimWorkcenter(
                id: id,
                name: id,
                calendar: made.calendar,
                schedule: made.schedule,
                labourPaced: random.nextBool(),
              );
            }(),
        };
        final nodes = [
          for (final (i, id) in ids.indexed)
            SimStep(
              id: 'node-$i',
              position: i,
              title: id,
              candidates: [id],
              demandKey: id,
              queue: SimQueue(targetId: id),
              setupValue: any([null, 0.5, 1, 2]),
              setupUnit: any([TaktUnit.days, TaktUnit.hours]),
            ),
        ];
        final pn1 = part({
          for (final id in ids) id: Duration(minutes: 30 + random.nextInt(900)),
        });
        final released = DateTime(2026, 8, 3, random.nextInt(48));

        final walked = theoreticalLeadTime(
          nodes: nodes,
          workcenters: workcenters,
          part: pn1,
          batchSize: 1,
          from: released,
        )!;
        final run = runSimulation(
          studies: [
            SimStudy(
              id: 's1',
              name: 'Current state',
              nodes: nodes,
              parts: {'p1': pn1},
              orders: [
                SimOrder(
                  id: 'o1',
                  sequence: 0,
                  partId: 'p1',
                  needDate: DateTime(2026, 12, 20),
                ),
              ],
              releaseInterval: const Duration(hours: 10),
            ),
          ],
          workcenters: workcenters,
          start: released,
        );

        expect(run.orders.single.delivered, walked.end, reason: 'flow $seed');
      }
    });

    test('an exact start is found between two crews that both miss it', () {
      // Twenty hours of labour due at 04:00. One person takes twenty hours and
      // would start at 08:00, when there are four; four take five and would
      // start at 23:00, when there is one. The two on lates take ten, from
      // 18:00, and are done on the hour.
      final need = DateTime(2026, 8, 6, 4);
      const labour = Duration(hours: 20);

      final start = startOf(roundTheClock(), labour, need);

      expect(start, DateTime(2026, 8, 5, 18));
      expect(endOf(roundTheClock(), labour, start), need);
    });

    test('the latest exact start is the one taken, and no order is late', () {
      // One step, against every start there is. Each labour here divides by every crew
      // and each due time is on the hour, so an exact start is on the hour too.
      final plants = {
        'three crews a day': roundTheClock(),
        'a crew that changes by the day': crewedFrom({
          DateTime(2026, 1, 1): const [4],
          DateTime(2026, 8, 7): const [2],
          DateTime(2026, 8, 10): const [1],
          DateTime(2026, 8, 11): const [4],
        }),
      };
      var exact = 0;
      var early = 0;

      for (final MapEntry(key: name, value: plant) in plants.entries) {
        for (var hours = 4; hours <= 40; hours += 4) {
          final labour = Duration(hours: hours);
          // From a week before the first need date, which is further back than
          // forty hours of labour reaches.
          final ends = {
            for (var h = 0; h < 15 * 24; h++)
              if (DateTime(2026, 7, 28, h) case final from
                  when plant.calendar.isOpenAt(from))
                from: endOf(plant, labour, from),
          };

          for (var h = 0; h < 7 * 24; h++) {
            final need = DateTime(2026, 8, 5, h);
            final reason = '$name, $hours h due $need';
            final start = startOf(plant, labour, need);
            final done = endOf(plant, labour, start);
            final onTime = ends.entries.where((e) => !e.value.isAfter(need));
            final closest = onTime
                .map((e) => e.value)
                .reduce((a, b) => b.isAfter(a) ? b : a);
            expect(done.isAfter(need), isFalse, reason: reason);
            expect(done.isBefore(closest), isFalse, reason: reason);
            if (closest == need) {
              exact++;
              expect(
                start,
                onTime.lastWhere((e) => e.value == need).key,
                reason: reason,
              );
            } else {
              early++;
            }
          }
        }
      }

      // Both kinds of need date are really in there.
      expect(exact, greaterThan(500));
      expect(early, greaterThan(500));
    });

    test('and so it is across a whole flow', () {
      // Three steps whose rates change at different hours, with stock between
      // them. Any instant a start reaches is an instant a cold start must land
      // on. Settled one step at a time it did not: a step that ends early hands
      // the next one over early, which may be to a smaller crew, and so late.
      final nodes = [
        step(0, 'A'),
        step(1, 'B', stock: const Duration(hours: 20)),
        step(2, 'C'),
      ];
      final workcenters = {
        'A': crewedFrom({
          DateTime(2026, 1, 1): const [4],
          DateTime(2026, 8, 5): const [1],
          DateTime(2026, 8, 7): const [3],
          DateTime(2026, 8, 11): const [2],
        }),
        'B': roundTheClock(),
        'C': crewedFrom({
          DateTime(2026, 1, 1): const [1],
          DateTime(2026, 8, 6): const [4],
          DateTime(2026, 8, 10): const [2],
          DateTime(2026, 8, 12): const [5],
        }),
      };
      final pn1 = part({
        'A': const Duration(hours: 12),
        'B': const Duration(hours: 20),
        'C': const Duration(hours: 20),
      });
      DateTime end(DateTime from) => theoreticalLeadTime(
        nodes: nodes,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        from: from,
      )!.end;
      DateTime start(DateTime need) => coldStartDate(
        nodes: nodes,
        workcenters: workcenters,
        part: pn1,
        batchSize: 1,
        needDate: need,
      )!;

      for (var h = 0; h < 12 * 24; h++) {
        final from = DateTime(2026, 8, 1, h);
        final need = end(from);
        final cold = start(need);
        expect(end(cold), need, reason: 'begun $from');
        expect(cold.isBefore(from), isFalse, reason: 'begun $from');
        // And no need date, reachable or not, is ever missed on the late side.
        final any = from.add(const Duration(days: 7));
        expect(end(start(any)).isAfter(any), isFalse, reason: 'due $any');
      }
    });

    test('and across flows drawn at random', () {
      // The same promise, where nobody chose the numbers: rates that change
      // every few days, some at 0 %, and steps that return to a workcenter.
      for (var seed = 0; seed < 150; seed++) {
        final random = Random(seed);
        T any<T>(List<T> of) => of[random.nextInt(of.length)];

        final workcenters = {
          for (final id in ['A', 'B', 'C'])
            id: () {
              final dates = [
                DateTime(2026, 1, 1),
                for (var day = 1; day < 50; day += 1 + random.nextInt(9))
                  DateTime(2026, 7, day),
              ];
              final last = dates.last;
              return crewedFrom(
                {
                  for (final date in dates)
                    date: [for (var i = 0; i < 3; i++) 1 + random.nextInt(4)],
                },
                pattern: random.nextBool()
                    ? roundTheClock().calendar.pattern
                    : null,
                // The last period runs on for good, so it has to be workable.
                availability: (date) =>
                    date == last ? 1 : any([0, 0.5, 0.74, 0.8, 1, 1]),
              );
            }(),
        };
        final targets = [
          for (var i = 0; i < 2 + random.nextInt(3); i++) any(['A', 'B', 'C']),
        ];
        final nodes = [
          for (final (i, target) in targets.indexed)
            step(
              i,
              target,
              changeover: Duration(minutes: 30 * random.nextInt(4)),
              stock: Duration(hours: any([0, 0, 5, 30])),
            ),
        ];
        final pn1 = part({
          for (final id in ['A', 'B', 'C'])
            id: Duration(minutes: 30 + random.nextInt(1500)),
        });

        /// Null where a step would begin under a 0 %, which no order can.
        DateTime? end(DateTime from) {
          try {
            return theoreticalLeadTime(
              nodes: nodes,
              workcenters: workcenters,
              part: pn1,
              batchSize: 1,
              from: from,
            )!.end;
          } on ArgumentError {
            return null;
          }
        }

        final ends = {
          for (var h = 0; h < 12 * 24; h += 3)
            DateTime(2026, 7, 20, h): ?end(DateTime(2026, 7, 20, h)),
        };
        for (var i = 0; i < 12 && ends.isNotEmpty; i++) {
          final from = any(ends.keys.toList());
          // Every other need date is one that [from] is known to reach.
          final exact = i.isEven;
          final need = exact
              ? ends[from]!
              : DateTime(2026, 8, 1, random.nextInt(240));
          final reason = 'flow $seed due $need';

          final start = coldStartDate(
            nodes: nodes,
            workcenters: workcenters,
            part: pn1,
            batchSize: 1,
            needDate: need,
          )!;

          final done = end(start)!;
          expect(done.isAfter(need), isFalse, reason: reason);
          if (exact) {
            expect(done, need, reason: reason);
            expect(start.isBefore(from), isFalse, reason: reason);
          }
          for (final other in ends.values) {
            if (other.isAfter(need)) continue;
            expect(other.isAfter(done), isFalse, reason: reason);
          }
        }
      }
    });

    test('where no start lands on the need date, the order is early', () {
      // Fifteen hours of labour due Monday 11:00, three people up to Friday and
      // one from Monday. Begun on Friday it is five hours: the shift ends at
      // 16:00, so the last of those starts is done just before Monday 11:00.
      // The next start there is, Monday 06:00, is fifteen hours and done on
      // Tuesday at 11:00. Nothing ends in the day between, and late is the one
      // answer a cold start may not give.
      final plant = crewed('A', before: 3, after: 1);
      const labour = Duration(hours: 15);
      const instant = Duration(microseconds: 1);

      for (final need in [
        DateTime(2026, 8, 10, 11),
        DateTime(2026, 8, 11, 10),
      ]) {
        final start = startOf(plant, labour, need);

        expect(start, DateTime(2026, 8, 7, 16).subtract(instant));
        expect(
          endOf(plant, labour, start),
          DateTime(2026, 8, 10, 11).subtract(instant),
        );
      }
    });

    test('and by as little as it can be', () {
      // Three people, one on Friday, three again from Monday; 36 hours of
      // labour due Monday 16:00. Monday's three take twelve hours and Friday's
      // one takes thirty-six, both late, so Thursday is the last day to start:
      // twelve hours, an instant of it on Thursday. Friday's thirty-six counted
      // back from the need date is Wednesday 10:00, on time and more than a day
      // early for nothing.
      final plant = crewedFrom({
        DateTime(2026, 1, 1): const [3],
        DateTime(2026, 8, 7): const [1],
        DateTime(2026, 8, 10): const [3],
      });
      const labour = Duration(hours: 36);

      final start = startOf(plant, labour, DateTime(2026, 8, 10, 16));

      expect(start.isBefore(DateTime(2026, 8, 6, 16)), isTrue);
      expect(start.isAfter(DateTime(2026, 8, 6, 15, 59)), isTrue);
      expect(
        endOf(plant, labour, start).isAfter(DateTime(2026, 8, 10, 7, 59)),
        isTrue,
      );
    });

    test('no start is looked for in a period at 0 % availability', () {
      // The schedule grid takes a 0 %. Fifteen hours due Monday 16:00 would
      // begin on Friday at 11:00; with Friday at nothing it is Thursday's.
      final plant = crewedFrom({
        DateTime(2026, 1, 1): const [1],
        DateTime(2026, 8, 7): const [1],
        DateTime(2026, 8, 8): const [1],
      }, availability: (date) => date == DateTime(2026, 8, 7) ? 0 : 1);

      final start = startOf(
        plant,
        const Duration(hours: 15),
        DateTime(2026, 8, 10, 16),
      );

      expect(start.isBefore(DateTime(2026, 8, 6, 16)), isTrue);
      expect(start.isAfter(DateTime(2026, 8, 6, 15, 59)), isTrue);
    });

    test('nor one that would reach a 0 % step early', () {
      // B is due Friday 16:00 after ten hours, so by then it has to begin at
      // Friday 06:00 or during Wednesday: nothing can begin on its Thursday.
      // The last A that is done by Friday is done on Thursday at noon, with B
      // open and at 0 %. So it is Wednesday's: done at noon, and B four hours
      // on Wednesday and six on Thursday.
      final early = ShiftPatternSpec(
        name: 'Early',
        cycleType: ShiftCycleType.fixedWeekly,
        workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
        shifts: const [
          ShiftWindow(
            label: 'Early',
            position: 0,
            startMinute: 6 * 60,
            endMinute: 12 * 60,
            breakSeconds: 0,
          ),
        ],
      );

      final start = coldStartDate(
        nodes: [step(0, 'A'), step(1, 'B')],
        workcenters: {
          'A': crewedFrom({
            DateTime(2026, 1, 1): const [1],
          }, pattern: early),
          'B': crewedFrom({
            DateTime(2026, 1, 1): const [1],
            DateTime(2026, 8, 6): const [1],
            DateTime(2026, 8, 7): const [1],
          }, availability: (date) => date == DateTime(2026, 8, 6) ? 0 : 1),
        },
        part: part({
          'A': const Duration(hours: 2),
          'B': const Duration(hours: 10),
        }),
        batchSize: 1,
        needDate: DateTime(2026, 8, 7, 16),
      );

      expect(start, DateTime(2026, 8, 5, 10));
    });

    test('a start is looked for as far back as the slowest rate reaches', () {
      // Due Friday 21 August 08:00. From the 18th the step takes more than the
      // 32 open hours left, and begun on the 17th it is done early. Over the
      // week before it is slowest: 60 hours, which from Thursday the 13th 08:00
      // ends on the hour. A search that stopped short of 60 would settle for
      // the 17th.
      const slow = (rework: 4.0, availability: 1.0);
      for (final (:hours, :setup, :teardown, :rates) in [
        (
          hours: 12,
          setup: 0,
          teardown: 0,
          rates: [
            slow,
            (rework: 1.0, availability: 1.0),
            (rework: 2.0, availability: 1.0),
          ],
        ),
        (
          hours: 12,
          setup: 0,
          teardown: 0,
          rates: [
            (rework: 0.0, availability: 0.2),
            (rework: 0.0, availability: 0.5),
            (rework: 0.0, availability: 0.3),
          ],
        ),
        for (final setup in [15, 0])
          (
            hours: 9,
            setup: setup,
            teardown: 15 - setup,
            rates: [
              slow,
              (rework: 0.8, availability: 1.0),
              (rework: 2.0, availability: 1.0),
            ],
          ),
        // Twelve usable hours as in the second, most of them a changeover: it is
        // held as much longer at 20 % as the work is.
        for (final setup in [11, 0])
          (
            hours: 1,
            setup: setup,
            teardown: 11 - setup,
            rates: [
              (rework: 0.0, availability: 0.2),
              (rework: 0.0, availability: 0.5),
              (rework: 0.0, availability: 0.3),
            ],
          ),
      ]) {
        final schedule = WorkcenterScheduleSpec([
          for (final (i, (from, to)) in [(12, 14), (15, 17), (18, 31)].indexed)
            WorkcenterSchedulePeriodSpec(
              startDate: DateTime(2026, 8, from),
              endDate: DateTime(2026, 8, to),
              operatorsPerShift: const [1],
              availability: rates[i].availability,
              rework: rates[i].rework,
            ),
        ]);

        final start = coldStartDate(
          nodes: [
            SimStep(
              id: 'node-0',
              position: 0,
              title: 'A',
              candidates: const ['A'],
              demandKey: 'A',
              queue: const SimQueue(targetId: 'A'),
              setupValue: setup * 3600,
              setupUnit: TaktUnit.seconds,
              teardownValue: teardown * 3600,
              teardownUnit: TaktUnit.seconds,
            ),
          ],
          workcenters: {
            'A': SimWorkcenter(
              id: 'A',
              name: 'A',
              calendar: WorkingCalendar.scheduled(
                pattern: weekdayTen,
                staffing: schedule,
              ),
              schedule: schedule,
            ),
          },
          part: part({'A': Duration(hours: hours)}),
          batchSize: 1,
          needDate: DateTime(2026, 8, 21, 8),
        );

        expect(
          start,
          DateTime(2026, 8, 13, 8),
          reason: '$hours h, setup $setup, teardown $teardown, $rates',
        );
      }
    });
  });

  group('the cold start does a bounded amount of work (§7.9, §14)', () {
    // It runs where the app draws, so a flow it cannot start must not hold the
    // app while it finds that out. Counted in schedule reads rather than timed:
    // it takes several for each day of each step it looks at.
    late _Reads reads;
    setUp(() => reads = _Reads());

    final need = DateTime(2026, 8, 20);

    /// Ten hours of work at each of [schedules], in flow order.
    DateTime? startOf(
      List<List<WorkcenterSchedulePeriodSpec>> schedules, {
      List<TheoreticalLeadTimeProblem>? problems,
    }) => coldStartDate(
      nodes: [for (var i = 0; i < schedules.length; i++) step(i, 'W$i')],
      workcenters: {
        for (final (i, periods) in schedules.indexed)
          if (_CountedSchedule(periods, reads) case final schedule)
            'W$i': SimWorkcenter(
              id: 'W$i',
              name: 'W$i',
              calendar: WorkingCalendar.scheduled(
                pattern: weekdayTen,
                staffing: schedule,
              ),
              schedule: schedule,
            ),
      },
      part: part({
        for (var i = 0; i < schedules.length; i++)
          'W$i': const Duration(hours: 10),
      }),
      batchSize: 1,
      needDate: need,
      problems: problems,
    );

    WorkcenterSchedulePeriodSpec period(
      DateTime from,
      DateTime to, {
      int crew = 1,
      double availability = 1,
    }) => WorkcenterSchedulePeriodSpec(
      startDate: from,
      endDate: to,
      operatorsPerShift: [crew],
      availability: availability,
    );

    final newYear = DateTime(2024);
    final yearEnd = DateTime(2026, 12, 31);

    test('a step that cannot be done before the need date ends the search', () {
      final closed = {
        'no schedule yet': <WorkcenterSchedulePeriodSpec>[],
        'nobody on any shift': [period(newYear, yearEnd, crew: 0)],
        'a schedule that starts after the need date': [
          period(DateTime(2026, 9), yearEnd),
        ],
        'one that starts too late to finish': [
          period(DateTime(2026, 8, 19, 12), yearEnd, availability: 0.5),
        ],
        'no availability': [period(newYear, yearEnd, availability: 0)],
      };
      for (final MapEntry(key: name, value: schedule) in closed.entries) {
        for (final at in [0, 1, 3]) {
          reads.reset(limit: 5000, reason: '$name, step $at');
          final problems = <TheoreticalLeadTimeProblem>[];

          final start = startOf([
            for (var i = 0; i < 4; i++)
              i == at ? schedule : [period(newYear, yearEnd)],
          ], problems: problems);

          expect(start, isNull, reason: '$name, step $at');
          expect(problems, [TheoreticalLeadTimeProblem.neverOpen]);
        }
      }
    });

    test('and so does a long wait for the last day it can be', () {
      // One workcenter shut since the start of 2025, which is more than a year
      // and a half of starts at the others that all end at the same place.
      for (final at in [0, 1, 3]) {
        reads.reset(limit: 10000, reason: 'shut at step $at');

        final start = startOf([
          for (var i = 0; i < 4; i++)
            [
              period(newYear, DateTime(2024, 12, 31)),
              period(DateTime(2025), yearEnd, crew: i == at ? 0 : 1),
            ],
        ]);

        expect(start, isNotNull, reason: 'shut at step $at');
        expect(start!.isBefore(DateTime(2025)), isTrue);
        expect(start.isAfter(DateTime(2024, 12, 20)), isTrue);
      }
    });
  });
}

/// How often a schedule was asked anything, and a stop for a walk that asks
/// without end, which would otherwise hang the suite instead of failing it.
class _Reads {
  var _count = 0;
  var _limit = 0;
  var _reason = '';

  void reset({required int limit, required String reason}) {
    _count = 0;
    _limit = limit;
    _reason = reason;
  }

  void add() {
    if (++_count > _limit) fail('More than $_limit schedule reads: $_reason');
  }
}

class _CountedSchedule extends WorkcenterScheduleSpec {
  _CountedSchedule(super.periods, this.reads);

  final _Reads reads;

  @override
  List<int> operatorsOn(DateTime date) {
    reads.add();
    return super.operatorsOn(date);
  }

  @override
  double availabilityOn(DateTime date) {
    reads.add();
    return super.availabilityOn(date);
  }

  @override
  double reworkOn(DateTime date) {
    reads.add();
    return super.reworkOn(date);
  }
}
