import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/run_plan.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flutter_test/flutter_test.dart';

/// The discrete-event engine (DESIGN.md §7).
void main() {
  /// Open round the clock, every day. Removes the calendar from the picture so
  /// a test about dispatch is about dispatch.
  final always = ShiftPatternSpec(
    name: 'Continuous',
    cycleType: ShiftCycleType.rotating,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5, 6, 7]),
    shifts: const [
      ShiftWindow(
        label: 'All day',
        position: 0,
        startMinute: 0,
        endMinute: 24 * 60,
        breakSeconds: 0,
      ),
    ],
  );

  /// Ten hours a day, weekdays only — for the tests that are about the clock.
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
    ShiftPatternSpec? pattern,
    double availability = 1,
    double rework = 0,
    int units = 1,
    int crew = 1,
    bool labourPaced = false,
  }) {
    final schedule = WorkcenterScheduleSpec([
      WorkcenterSchedulePeriodSpec(
        startDate: DateTime(2020),
        endDate: DateTime(2030),
        operatorsPerShift: [crew],
        availability: availability,
        rework: rework,
      ),
    ]);
    return SimWorkcenter(
      id: id,
      name: id,
      calendar: WorkingCalendar.scheduled(
        pattern: pattern ?? always,
        staffing: schedule,
      ),
      schedule: schedule,
      units: units,
      labourPaced: labourPaced,
    );
  }

  /// [changeover] is the **setup**, in seconds, which is what these tests meant
  /// by a changeover before it had two halves. Teardown and the repeat
  /// percentage get their own fixtures rather than being threaded through every
  /// caller here.
  SimStep step(
    int position,
    List<String> candidates, {
    Duration changeover = Duration.zero,
    Duration teardown = Duration.zero,
    double samePartFraction = 0,
    String? demandKey,
    DispatchRule rule = DispatchRule.fifo,
    int? capacity,
  }) => SimStep(
    id: 'node-$position',
    position: position,
    title: candidates.first,
    candidates: candidates,
    demandKey: demandKey ?? candidates.first,
    // The queue belongs to what the step targets, so two steps naming one
    // target share it (§5.5) — which is what these tests can now express and
    // could not when a lane was a node of its own.
    queue: SimQueue(
      targetId: demandKey ?? candidates.first,
      rule: rule,
      capacity: capacity,
    ),
    setupValue: changeover == Duration.zero
        ? null
        : changeover.inSeconds.toDouble(),
    setupUnit: TaktUnit.seconds,
    teardownValue: teardown == Duration.zero
        ? null
        : teardown.inSeconds.toDouble(),
    teardownUnit: TaktUnit.seconds,
    samePartFraction: samePartFraction,
  );

  SimOrder order(
    int sequence,
    String partId, {
    int batch = 1,
    int needDay = 30,
    DateTime? material,
  }) => SimOrder(
    id: 'o$sequence',
    sequence: sequence,
    partId: partId,
    batchSize: batch,
    needDate: DateTime(2026, 8, needDay),
    materialDate: material,
  );

  SimStudy study({
    required List<SimStep> nodes,
    required Map<String, SimPart> parts,
    required List<SimOrder> orders,
    Duration release = const Duration(hours: 10),
    List<SimTaktPeriod> taktPeriods = const [],
    String? releaseCalendarId,
    String? paceSetterNodeId,
    Duration startBuffer = Duration.zero,
    int? wipCap,
    String id = 'study-1',
  }) => SimStudy(
    id: id,
    name: id,
    nodes: nodes,
    parts: parts,
    orders: orders,
    releaseInterval: release,
    taktPeriods: taktPeriods,
    releaseCalendarId: releaseCalendarId,
    paceSetterNodeId: paceSetterNodeId,
    startBuffer: startBuffer,
    wipCap: wipCap,
  );

  SimPart part(String id, Map<String, Duration> times) =>
      SimPart(id: id, partNumber: id, processTimes: times);

  final aug1 = DateTime(2026, 8, 1);

  /// One order in a study of its own, reaching the first of [nodes] [after]
  /// hours into 1 August: its need date is past, so it starts when its material
  /// lands (§7.8). What it takes for several orders to arrive at one instant.
  SimStudy single(
    String id,
    List<SimStep> nodes, {
    required List<int> hours,
    int needDay = 30,
    int after = 0,
    int batch = 1,
    int sequence = 0,
  }) => study(
    id: id,
    nodes: nodes,
    parts: {
      id: part(id, {
        for (final (i, node) in nodes.indexed)
          node.demandKey: Duration(hours: hours[i]),
      }),
    },
    orders: [
      SimOrder(
        id: id,
        sequence: sequence,
        partId: id,
        batchSize: batch,
        needDate: DateTime(2026, 6, needDay),
        materialDate: aug1.add(Duration(hours: after)),
      ),
    ],
  );

  SimTaktPeriod taktPeriod(
    DateTime from,
    DateTime to,
    double value,
    Duration interval,
  ) => SimTaktPeriod(
    start: from,
    end: to,
    value: value,
    unit: TaktUnit.hours,
    interval: interval,
  );

  group('a step worth zero is not a step the order visits (§8.1)', () {
    // Found by driving 0.1.0-2026-08-27a on 2026-08-29. Zero is what a routing
    // records where a part does not go through a workcenter — `processSeconds`'
    // own doc says so — and the engine used to queue the order there anyway.
    // Nothing in 892 tests said otherwise, which is why this group exists.

    const early = (value: 4.0, unit: TaktUnit.hours);
    const late = (value: 10.0, unit: TaktUnit.hours);
    final lastEarly = DateTime(2026, 8, 1, 11);
    final firstLate = DateTime(2026, 8, 1, 12);

    test('no step row is stored for a workcenter the part does not visit', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['A']),
              step(1, ['B']),
              step(2, ['C']),
            ],
            parts: {
              // B is explicitly zero: the part goes A -> C and the routing says
              // so by charging nothing in between.
              'p1': part('p1', {
                'A': const Duration(hours: 2),
                'B': Duration.zero,
                'C': const Duration(hours: 2),
              }),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {
          'A': workcenter('A'),
          'B': workcenter('B'),
          'C': workcenter('C'),
        },
        start: aug1,
      );

      expect(
        result.steps.map((s) => s.workcenterId).toList(),
        ['A', 'C'],
        reason: 'B is worth nothing to this part, so it is not a visit',
      );
    });

    test('a zero step does not hold a slot on a capped lane', () {
      // The half of §8.1 that nothing on screen shows, and the reason it is an
      // engine fix rather than a drawing one. B's lane holds one order. Both
      // orders skip B, so neither should ever be in that lane and neither
      // should wait for the other there.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['A']),
              step(1, ['B'], capacity: 1),
              step(2, ['C']),
            ],
            parts: {
              'p1': part('p1', {
                'A': const Duration(hours: 1),
                'B': Duration.zero,
                'C': const Duration(hours: 1),
              }),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {
          'A': workcenter('A'),
          'B': workcenter('B'),
          'C': workcenter('C'),
        },
        start: aug1,
      );

      expect(
        result.steps.any((s) => s.workcenterId == 'B'),
        isFalse,
        reason: 'the capped lane in front of B was never entered',
      );
      expect(
        result.steps.every((s) => s.blocked == Duration.zero),
        isTrue,
        reason: 'a phantom order in a capped lane is what manufactures blocking',
      );
      expect(result.orders.where((o) => o.delivered != null).length, 2);
    });

    test('a step with no time at all is skipped, exactly as a zero is', () {
      // **This asserted the opposite until 2026-08-29**, and the change was the
      // field's: a blank stopped the order dead so that a forgotten figure
      // could not pass unnoticed. §9 then gave a flow a second visit to one
      // workcenter and left fifteen parts to be told, one cell at a time, that
      // they cost `00:00:00` there — *"if it is empty consider 0"*.
      //
      // So a blank and a zero are one thing now, and the order delivers rather
      // than vanishing. **What that costs is the point of keeping this test
      // rather than deleting it**: a cell nobody typed and a workcenter a part
      // genuinely skips are indistinguishable, so the run below is shorter than
      // its author may have meant and nothing says so.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['A']),
              step(1, ['B']),
            ],
            parts: {
              // No entry for B at all, as against an entry of zero.
              'p1': part('p1', {'A': const Duration(hours: 2)}),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {'A': workcenter('A'), 'B': workcenter('B')},
        start: aug1,
      );

      expect(result.steps.map((s) => s.workcenterId), ['A']);
      expect(
        result.orders.single.delivered,
        isNotNull,
        reason: 'the order finishes the flow it does have',
      );
    });

    test('which steps an order has follows the takt it opened under', () {
      // Zero-ness is not a property of the step. §7.4's rebalance is free to
      // empty a workcenter out of a routing at one takt and fill it at another,
      // and §7.9 measured exactly that on the real plant: HBM-12 at 0.0 h under
      // a five-day takt and busy under four. So two orders of one part, on one
      // flow, legitimately visit different workcenters.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              SimStep(
                id: 'n0',
                position: 0,
                queue: SimQueue(targetId: 'W'),
                title: 'W',
                candidates: const ['W'],
                demandKey: 'W',
                balancedWork: {
                  early: const {(partId: 'p1', batchSize: 1): Duration(hours: 6)},
                  late: const {(partId: 'p1', batchSize: 1): Duration.zero},
                },
              ),
              step(1, ['X']),
            ],
            parts: {
              'p1': part('p1', {
                'W': const Duration(hours: 9),
                'X': const Duration(hours: 1),
              }),
            },
            // Four, so the last one opens at noon under the late takt —
            // the first three go at 00:00, 04:00 and 08:00 while the early
            // one is still in force.
            orders: [
              order(0, 'p1'),
              order(1, 'p1'),
              order(2, 'p1'),
              order(3, 'p1'),
            ],
            taktPeriods: [
              taktPeriod(aug1, lastEarly, 4, const Duration(hours: 4)),
              taktPeriod(
                firstLate,
                DateTime(2026, 12, 31),
                10,
                const Duration(hours: 10),
              ),
            ],
          ),
        ],
        workcenters: {'W': workcenter('W'), 'X': workcenter('X')},
        start: aug1,
      );

      final visited = <String, List<String>>{};
      for (final row in result.steps) {
        visited.putIfAbsent(row.orderId, () => []).add(row.workcenterId);
      }
      expect(
        visited['o0'],
        ['W', 'X'],
        reason: 'opened under the early takt, where W is worth six hours',
      );
      expect(
        visited['o3'],
        ['X'],
        reason: 'opened under the late takt, which empties W out of its routing',
      );
    });
  });

  group('the takt belongs to the order (§7.9)', () {
    // A line that opens an order every 4 hours until noon on 1 August and every
    // 10 after it, over a workcenter whose work is worth one figure at the first
    // takt and another at the second. Nothing here is a balance group — the
    // split arrives already resolved from the assembler — so what these pin is
    // the engine's half: which takt each order is costed at, and when slots
    // come round.
    const early = (value: 4.0, unit: TaktUnit.hours);
    const late = (value: 10.0, unit: TaktUnit.hours);

    // The first period stops at 11:00 and the second opens at noon, so a slot
    // placed four hours after 08:00 lands under the *new* takt. The hour between
    // them is a gap no slot falls in: a period runs up to its end and not
    // including it, so a slot exactly on a boundary is the next period's.
    final lastEarly = DateTime(2026, 8, 1, 11);
    final firstLate = DateTime(2026, 8, 1, 12);

    SimStep splitStep() => SimStep(
      id: 'n0',
      position: 0,
      queue: SimQueue(targetId: 'W'),
      title: 'W',
      candidates: const ['W'],
      demandKey: 'W',
      balancedWork: {
        early: const {(partId: 'p1', batchSize: 1): Duration(hours: 6)},
        late: const {(partId: 'p1', batchSize: 1): Duration(hours: 3)},
      },
    );

    test('an order costs what its own takt says, not the run start s', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [splitStep()],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 9)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1'), order(3, 'p1')],
            taktPeriods: [
              taktPeriod(aug1, lastEarly, 4, const Duration(hours: 4)),
              taktPeriod(
                firstLate,
                DateTime(2026, 12, 31),
                10,
                const Duration(hours: 10),
              ),
            ],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // Released at 00:00, 04:00 and 08:00 under the 4-hour takt, then the
      // cadence widens and the fourth opens at noon under the 10-hour one. The
      // first three are worth six hours each and the last three — the same
      // part, the same workcenter, different work, which is exactly what the field
      // could not get out of a run.
      final byOrder = {
        for (final row in result.steps) row.orderId: row.processSeconds,
      };
      expect(byOrder['o0'], const Duration(hours: 6).inSeconds);
      expect(byOrder['o1'], const Duration(hours: 6).inSeconds);
      expect(byOrder['o2'], const Duration(hours: 6).inSeconds);
      expect(byOrder['o3'], const Duration(hours: 3).inSeconds);
    });

    test('an order keeps the takt it opened under all the way down', () {
      // §18.3 as it was always meant: work already in flight is never
      // re-cadenced. The third order opens at 08:00 under the 4-hour takt and
      // queues behind the two before it, so it does not reach the workcenter until
      // the 10-hour takt is in force — and it is still worth six hours there,
      // not the three the clock around it now says.
      final result = runSimulation(
        studies: [
          study(
            nodes: [splitStep()],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 9)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1')],
            taktPeriods: [
              taktPeriod(aug1, lastEarly, 4, const Duration(hours: 4)),
              taktPeriod(
                firstLate,
                DateTime(2026, 12, 31),
                10,
                const Duration(hours: 10),
              ),
            ],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      final third = result.steps.firstWhere((row) => row.orderId == 'o2');
      expect(third.processStart.isBefore(firstLate), isFalse);
      expect(third.processSeconds, const Duration(hours: 6).inSeconds);
    });

    test('no takt from here on and the line opens nothing more', () {
      // §7.9.2: an instant no period covers has no cadence, so there is no next
      // slot to bring an order round — the same thing a workcenter whose
      // schedule has run out already does, which is go dark rather than carry
      // its last staffing forward.
      final result = runSimulation(
        studies: [
          study(
            nodes: [splitStep()],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 9)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1')],
            taktPeriods: [
              taktPeriod(aug1, aug1.add(const Duration(hours: 5)), 4,
                  const Duration(hours: 4)),
            ],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // Two slots fall inside the period — 00:00 and 04:00 — and the third
      // comes round at 08:00, where the line has no takt at all.
      expect(result.steps.map((row) => row.orderId), ['o0', 'o1']);
      expect(result.undelivered.map((o) => o.orderId), contains('o2'));
      // Nothing aborted it, and it still did not finish what it was given.
      expect(result.abort, isNull);
      expect(result.completed, isFalse);
    });

    test('a gap is waited out, not filled in', () {
      // The cadence resumes at the next period's first instant rather than an
      // interval past where it stopped: a new takt starts when its period does.
      final resumes = DateTime(2026, 8, 3);
      final result = runSimulation(
        studies: [
          study(
            nodes: [splitStep()],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 9)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            taktPeriods: [
              taktPeriod(aug1, aug1.add(const Duration(hours: 2)), 4,
                  const Duration(hours: 4)),
              taktPeriod(resumes, DateTime(2026, 12, 31), 10,
                  const Duration(hours: 10)),
            ],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      final second = result.steps.firstWhere((row) => row.orderId == 'o1');
      expect(second.queueStart, resumes);
      expect(result.undelivered, isEmpty);
      // And it opened under the takt that resumed, not the one that lapsed.
      expect(second.processSeconds, const Duration(hours: 3).inSeconds);
    });
  });

  group('a single workcenter', () {
    test('runs the sequence in order, one order at a time', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 2)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1')],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      expect(result.completed, isTrue);
      expect(result.steps, hasLength(3));
      // A workcenter is a single server (§7.5): the three runs do not overlap.
      final ends = result.steps.map((s) => s.processEnd).toList();
      final starts = result.steps.map((s) => s.processStart).toList();
      expect(starts[1].isBefore(ends[0]), isFalse);
      expect(starts[2].isBefore(ends[1]), isFalse);
      expect(result.orders.every((o) => o.delivered != null), isTrue);
    });

    test('releases on takt slots and no faster', () {
      // Work takes an hour; slots are ten hours apart. The workcenter idles.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1')],
            release: const Duration(hours: 10),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      final starts = result.steps.map((s) => s.processStart).toList()..sort();
      expect(starts[0], aug1);
      expect(starts[1], aug1.add(const Duration(hours: 10)));
      expect(starts[2], aug1.add(const Duration(hours: 20)));
    });

    test('batch, rework and availability all reach the occupancy', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1', batch: 4)],
          ),
        ],
        workcenters: {'W': workcenter('W', availability: 0.5, rework: 0.25)},
        start: aug1,
      );

      // 1 h × 4 × 1.25 ÷ 0.5 = 10 h, and the workcenter is open round the clock.
      expect(result.steps.single.occupied, const Duration(hours: 10));
    });

    test('an order of no pieces stops the run instead of being delivered', () {
      // No screen stores one, but a project file changed outside the app can.
      // No pieces are no work, and an order with no work anywhere passes every
      // step and is delivered the moment it opens: a plausible wrong answer.
      for (final batch in [0, -1]) {
        final lot = (partId: 'p1', batchSize: batch);
        final measured = step(0, ['W']);
        // Where like machines share the work, the share is found and is zero.
        final shared = measured.withBalance({
          (value: 3, unit: TaktUnit.hours): {lot: Duration.zero},
        });
        for (final node in [measured, shared]) {
          expect(
            () => runSimulation(
              studies: [
                study(
                  nodes: [node],
                  parts: {
                    'p1': part('p1', {'W': const Duration(hours: 1)}),
                  },
                  orders: [order(0, 'p1', batch: batch)],
                  taktPeriods: [
                    taktPeriod(
                      aug1,
                      DateTime(2027),
                      3,
                      const Duration(hours: 3),
                    ),
                  ],
                ),
              ],
              workcenters: {'W': workcenter('W')},
              start: aug1,
            ),
            throwsA(
              isA<ArgumentError>().having((e) => e.name, 'name', 'batchSize'),
            ),
          );
        }
      }
    });

    test('busy time over open time is utilization (§8.3)', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            release: const Duration(hours: 4),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // Two one-hour jobs over a run that ends when the second finishes: five
      // hours of clock, two of work.
      expect(result.busyByWorkcenter['W'], const Duration(hours: 2));
      expect(result.openByWorkcenter['W'], const Duration(hours: 5));
      expect(result.utilization['W'], closeTo(0.4, 0.0001));
    });
  });

  group('a lane holds only so many (§5.5)', () {
    /// Two workcenters with a lane between them. The first is quick and the
    /// second is slow, so orders pile into the lane and the capacity bites.
    SimRunResult twoWorkcenters({int? capacity}) => runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['FAST']),
            step(2, ['SLOW'], capacity: capacity),
          ],
          parts: {
            'p1': part('p1', {
              'FAST': const Duration(hours: 1),
              'SLOW': const Duration(hours: 6),
            }),
          },
          orders: [for (var i = 0; i < 5; i++) order(i, 'p1')],
          release: const Duration(hours: 1),
        ),
      ],
      workcenters: {'FAST': workcenter('FAST'), 'SLOW': workcenter('SLOW')},
      start: aug1,
    );

    test('an uncapped lane holds as many as arrive', () {
      final result = twoWorkcenters();
      expect(result.completed, isTrue);
      // Nothing is ever held back, so the quick workcenter never waits to unload.
      expect(result.blockedByWorkcenter['FAST'], Duration.zero);
      expect(result.steps.every((s) => s.blocked == Duration.zero), isTrue);
    });

    test('a full lane blocks the workcenter behind it', () {
      final result = twoWorkcenters(capacity: 1);
      expect(result.completed, isTrue);

      // FAST can only put an order down when the lane has room, so it spends
      // most of the run holding finished work. This is the behaviour the whole
      // item exists for: congestion at SLOW reaches back up the line instead
      // of piling into an inventory nobody has floor space for.
      expect(result.blockedByWorkcenter['FAST'], greaterThan(Duration.zero));
      expect(result.steps.any((s) => s.blocked > Duration.zero), isTrue);

      // And the lane never held more than it was told to. Counted as orders
      // that had entered but not yet been pulled, at each instant one entered.
      final atSlow = result.steps.where((s) => s.laneNodeId == 'lane').toList();
      for (final probe in atSlow) {
        final standing = atSlow
            .where(
              (s) =>
                  !s.queueStart.isAfter(probe.queueStart) &&
                  s.processStart.isAfter(probe.queueStart),
            )
            .length;
        expect(standing, lessThanOrEqualTo(1));
      }
    });

    test('a blocked step keeps the work it already measured', () {
      // **The fault this exists for was a rebuild that copied most fields.**
      // Recording a block replaces the whole row, and it used to omit
      // `processSeconds`, `processSecondsBeforeRework` and
      // `changeoverSeconds` — so a step whose workcenter was ever blocked
      // discarded work the engine had already computed, *after* computing it.
      //
      // It reached the Occupation view, which reads demand out of exactly
      // these columns: on the live database, 201 steps of one run's 1,871
      // carried a block and therefore contributed nothing at all to the load.
      // Null and "was blocked" correlated perfectly, with no exceptions either
      // way, which is what a dropped field looks like from the data.
      final result = twoWorkcenters(capacity: 1);

      final held = result.steps.where((s) => s.blocked > Duration.zero);
      expect(held, isNotEmpty, reason: 'the fixture must actually block');

      for (final step in held) {
        expect(
          step.processSeconds,
          isNotNull,
          reason: 'a blocked step forgot what its work cost',
        );
        expect(
          step.processSecondsBeforeRework,
          isNotNull,
          reason: 'a blocked step forgot its work before rework',
        );
        // FAST does one-hour jobs, blocked or not: holding a finished order is
        // not work, and must not change what the work cost.
        expect(step.processSeconds, const Duration(hours: 1).inSeconds);
      }

      // And the whole run agrees: no step is a hybrid of two moments (§7.10).
      final some = result.steps.where((s) => s.processSeconds != null).length;
      expect(some, result.steps.length);
    });

    test('blocked time is not busy time', () {
      final result = twoWorkcenters(capacity: 1);

      // The jam must not read as output (§8.3). FAST does five one-hour jobs
      // however long it stands holding them, so its busy total is the work and
      // nothing else — which is what keeps utilization a measure of running.
      expect(result.busyByWorkcenter['FAST'], const Duration(hours: 5));
      expect(
        result.busyByWorkcenter['FAST']!.inSeconds,
        lessThan(result.openByWorkcenter['FAST']!.inSeconds),
      );
    });

    test('a jam the guard cut short is on the step as well as the total', () {
      // SLOW never finishes its first order inside the guard, so FAST is still
      // holding one when the run stops. The workcenter's total closes that span
      // at the end of the run, and the ranking by share of the flow reads the
      // steps — so the step has to carry it too, or the worst jam of all is the
      // one the ranking cannot see.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['FAST']),
              step(1, ['SLOW'], capacity: 1),
            ],
            parts: {
              'p1': part('p1', {
                'FAST': const Duration(hours: 1),
                'SLOW': const Duration(hours: 5000),
              }),
            },
            orders: [for (var i = 0; i < 5; i++) order(i, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {'FAST': workcenter('FAST'), 'SLOW': workcenter('SLOW')},
        start: aug1,
        // Past the last slot and well short of SLOW's first finish.
        guard: aug1.add(const Duration(days: 30)),
      );

      expect(result.abort, SimAbortReason.horizonExceeded);
      final held = result.steps
          .where((s) => s.workcenterId == 'FAST')
          .fold(Duration.zero, (sum, s) => sum + s.blocked);
      expect(held, greaterThan(Duration.zero));
      expect(held, result.blockedByWorkcenter['FAST']);
    });

    test('a queue two studies share is reported by the first of them', () {
      // One row per target (§5.5), and `studyId` and `position` can only be one
      // study's. The first to name it, so the run says the same thing however
      // many studies come after.
      SimStudy line(String id, List<SimStep> nodes) => study(
        id: id,
        nodes: nodes,
        parts: {
          'p1': part('p1', {
            'A': const Duration(hours: 1),
            'SHARED': const Duration(hours: 1),
          }),
        },
        orders: const [],
      );
      final result = runSimulation(
        studies: [
          line('first', [
            step(3, ['SHARED']),
          ]),
          line('second', [
            step(0, ['A']),
            step(7, ['SHARED']),
          ]),
        ],
        workcenters: {'A': workcenter('A'), 'SHARED': workcenter('SHARED')},
        start: aug1,
      );

      expect(
        result.lanes.map((l) => (l.nodeId, l.studyId, l.position)),
        [('SHARED', 'first', 3), ('A', 'second', 0)],
      );
    });

    /// Two workcenters finish an order for C while its lane, which holds one, is
    /// full. C takes the next one from it at 10:00 and at 20:00.
    ///
    /// Returns who got the room, and how long each had been blocked.
    Map<String, Duration> blockedOnC(
      List<String> workcenters, {
      required int a,
      required int b,
      int aStarts = 0,
    }) {
      SimStep toC(int position) => step(position, ['C'], capacity: 1);
      final result = runSimulation(
        studies: [
          single('running', [toC(0)], hours: [10]),
          single('standing', [toC(0)], hours: [10], after: 1),
          single(
            'from A',
            [step(0, ['A']), toC(1)],
            hours: [a, 10],
            after: aStarts,
          ),
          single('from B', [step(0, ['B']), toC(1)], hours: [b, 10]),
        ],
        workcenters: {for (final id in workcenters) id: workcenter(id)},
      );
      final atC = result.steps.where((s) => s.workcenterId == 'C').skip(2);
      return {
        for (final next in atC)
          next.orderId: result.steps
              .singleWhere(
                (s) => s.orderId == next.orderId && s.workcenterId != 'C',
              )
              .blocked,
      };
    }

    test('room goes to whoever has been blocked longest', () {
      // A is first by name and first in the plant, and B has waited an hour more.
      final result = blockedOnC(['A', 'B', 'C'], a: 3, b: 2);
      expect(result.keys, ['from B', 'from A']);
      // Each the moment C took the order that was in the way.
      expect(result['from B'], const Duration(hours: 8));
      expect(result['from A'], const Duration(hours: 17));
    });

    test('and between two blocked together, by workcenter', () {
      // Whichever way round the plant was loaded, and though B's order was
      // started first (§4.4).
      for (final plant in [
        ['A', 'B', 'C'],
        ['C', 'B', 'A'],
      ]) {
        final result = blockedOnC(plant, a: 1, aStarts: 1, b: 2);
        expect(result.keys, ['from A', 'from B']);
      }
    });

    test('what is left standing is reported in the order it queued', () {
      // Across lanes, and whatever a lane's own rule would serve first.
      SimStep a() => step(0, ['A']);
      SimStep b() => step(0, ['B'], rule: DispatchRule.lifo);
      final result = runSimulation(
        studies: [
          single('at A', [a()], hours: [50]),
          single('at B', [b()], hours: [50]),
          single('fourth', [b()], hours: [1], after: 4),
          single('second', [a()], hours: [1], after: 2),
          single('first', [b()], hours: [1], after: 1),
          single('third', [b()], hours: [1], after: 3),
        ],
        workcenters: {'A': workcenter('A'), 'B': workcenter('B')},
        guard: aug1.add(const Duration(hours: 10)),
      );

      expect(
        [for (final visit in result.openLaneVisits) visit.orderId],
        ['first', 'second', 'third', 'fourth'],
      );
    });

    test('a full lane at the head of the flow sends the slot out empty', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(1, ['SLOW'], capacity: 1),
            ],
            parts: {
              'p1': part('p1', {'SLOW': const Duration(hours: 8)}),
            },
            orders: [for (var i = 0; i < 4; i++) order(i, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {'SLOW': workcenter('SLOW')},
        start: aug1,
      );

      // Nothing upstream can be blocked, so the only thing that can be held
      // back is the release — and §7.2's slots are strict, so the slot is
      // spent rather than deferred.
      expect(
        result.emptySlots.map((s) => s.reason),
        contains(EmptySlotReason.laneFull),
      );
      // Distinct from a WIP cap on purpose: this study has none.
      expect(
        result.emptySlots.map((s) => s.reason),
        isNot(contains(EmptySlotReason.wipCap)),
      );
    });

    test('a linear line with full lanes still drains', () {
      // §5.5 rejected capacity-limited buffers partly over deadlock. On §5.1's
      // spine it cannot happen: the last workcenter has an unlimited sink ahead of
      // it, so the head of the chain always moves and the jam unwinds
      // backwards. Three workcenters, every lane holding one.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['A']),
              step(2, ['B'], capacity: 1),
              step(4, ['C'], capacity: 1),
            ],
            parts: {
              'p1': part('p1', {
                'A': const Duration(hours: 1),
                'B': const Duration(hours: 4),
                'C': const Duration(hours: 2),
              }),
            },
            orders: [for (var i = 0; i < 6; i++) order(i, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {
          'A': workcenter('A'),
          'B': workcenter('B'),
          'C': workcenter('C'),
        },
        start: aug1,
      );

      expect(result.completed, isTrue);
      expect(result.orders.every((o) => o.delivered != null), isTrue);
    });
  });

  group('the pacemaker gates the release (§7.2)', () {
    /// A quick first workcenter and a slow third, with a lane in front of the
    /// slow one. Gating on the pacemaker holds the release at the front of the
    /// line rather than letting orders pile up in front of the constraint.
    SimRunResult line({String? pacemaker, int? laneCapacity}) => runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['FAST']),
            step(2, ['SLOW'], capacity: laneCapacity),
          ],
          parts: {
            'p1': part('p1', {
              'FAST': const Duration(hours: 1),
              'SLOW': const Duration(hours: 6),
            }),
          },
          orders: [for (var i = 0; i < 5; i++) order(i, 'p1')],
          release: const Duration(hours: 1),
          paceSetterNodeId: pacemaker,
        ),
      ],
      workcenters: {'FAST': workcenter('FAST'), 'SLOW': workcenter('SLOW')},
      start: aug1,
    );

    test('a full lane at the pacemaker holds the release back', () {
      final gated = line(pacemaker: 'node-2', laneCapacity: 1);

      // The slot is spent rather than deferred (§7.2), and it says which of the
      // two reasons it was: the flow has no WIP cap, so this can only be room.
      expect(
        gated.emptySlots.map((s) => s.reason),
        contains(EmptySlotReason.laneFull),
      );
    });

    test('naming no pacemaker leaves the release ungated', () {
      // Which is what every study did before lanes had capacity, and what a
      // study with no capacity anywhere still does.
      final ungated = line(laneCapacity: 1);
      final gated = line(pacemaker: 'node-2', laneCapacity: 1);
      expect(
        ungated.emptySlots.length,
        lessThan(gated.emptySlots.length),
      );
    });

    test('a lane with no capacity gates nothing', () {
      expect(line(pacemaker: 'node-2').emptySlots, isEmpty);
    });

    test('a pacemaker that is not in the flow is ignored, not fatal', () {
      // A node deleted from the map must not stop the study running: the
      // cadence is still defensible and the Flow tab already shows that
      // nothing is highlighted.
      final result = line(pacemaker: 'node-does-not-exist', laneCapacity: 1);
      expect(result.completed, isTrue);
      expect(
        result.emptySlots.map((s) => s.reason),
        isNot(contains(EmptySlotReason.laneFull)),
      );
    });
  });

  group('one cold start per study (§7.8)', () {
    /// Two lines on their own workcenters, wanted a fortnight apart. `early` is
    /// due on the 10th and `late` on the 24th, each needing four hours of work
    /// on a workcenter open round the clock — so their cold starts are two weeks
    /// apart and nothing else differs.
    List<SimStudy> lines() => [
      study(
        id: 'early',
        nodes: [
          step(0, ['W']),
        ],
        parts: {
          'p1': part('p1', {'W': const Duration(hours: 4)}),
        },
        orders: [order(0, 'p1', needDay: 10)],
      ),
      study(
        id: 'late',
        nodes: [
          step(0, ['X']),
        ],
        parts: {
          'p2': part('p2', {'X': const Duration(hours: 4)}),
        },
        // Sequence 1, so the two studies' orders do not share an id: the
        // engine keys its release and delivery instants by order id, which the
        // database makes unique across the project (`DemandOrders.primaryKey`)
        // but this fixture would otherwise not.
        orders: [order(1, 'p2', needDay: 24)],
      ),
    ];

    final plant = {'W': workcenter('W'), 'X': workcenter('X')};

    DateTime releaseOf(SimRunResult result, String studyId) =>
        result.orders.firstWhere((o) => o.studyId == studyId).released!;

    final earlyStart = DateTime(2026, 8, 10).subtract(const Duration(hours: 4));
    final lateStart = DateTime(2026, 8, 24).subtract(const Duration(hours: 4));

    test('planRun keeps each study\'s own start beside the run\'s', () {
      final plan = planRun(studies: lines(), workcenters: plant);

      expect(plan.startByStudy, {'early': earlyStart, 'late': lateStart});
      // The run's clock is the earliest of them, because it has to begin
      // somewhere — but the fold is only for the clock.
      expect(plan.start, earlyStart);
    });

    test('a later study waits for its own start, not the run\'s', () {
      final result = runSimulation(studies: lines(), workcenters: plant);

      // Each is four hours ahead of its own need date, which is what §7.8's
      // derivation says and what the single-study case has always done.
      expect(releaseOf(result, 'early'), earlyStart);
      expect(releaseOf(result, 'late'), lateStart);

      // **The two are a fortnight apart**, which is the whole point. Collapsed
      // to the earliest — as this was — `late` released on the 9th and sat
      // finished for two weeks, reporting float it did not have and holding a
      // shared workcenter through time it would never have been there.
      expect(
        releaseOf(result, 'late').difference(releaseOf(result, 'early')),
        const Duration(days: 14),
      );
    });

    test('the run clock still begins at the earliest of them', () {
      expect(runSimulation(studies: lines(), workcenters: plant).start, earlyStart);
    });

    test('an explicit start moves the run and keeps the offsets', () {
      // A caller overriding the start says where the *run* begins, not that
      // every line begins together — so the fortnight between them survives.
      final shifted = runSimulation(
        studies: lines(),
        workcenters: plant,
        start: DateTime(2026, 8),
      );

      expect(releaseOf(shifted, 'early'), DateTime(2026, 8));
      expect(
        releaseOf(shifted, 'late').difference(releaseOf(shifted, 'early')),
        const Duration(days: 14),
      );
    });
  });

  group('the start buffer (§7.8)', () {
    /// No explicit start, so §7.8's derivation is what is under test: the need
    /// date, back through the theoretical walk, then back again by the buffer.
    SimRunResult withBuffer(Duration buffer) => runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['W']),
          ],
          parts: {
            'p1': part('p1', {'W': const Duration(hours: 4)}),
          },
          orders: [order(0, 'p1', needDay: 20)],
          startBuffer: buffer,
        ),
      ],
      workcenters: {'W': workcenter('W')},
    );

    test('it moves the cold start earlier by exactly its length', () {
      // Calendar days, on the wall clock: ten days is ten days whether or not
      // the plant was open for them (§17.4).
      expect(
        withBuffer(Duration.zero).start.difference(
          withBuffer(const Duration(days: 10)).start,
        ),
        const Duration(days: 10),
      );
    });

    test('no buffer leaves §7.8 exactly as it was', () {
      // The derived start is the need date less the theoretical walk: four
      // hours of work against a need date of the 20th, on a workcenter open round
      // the clock.
      expect(
        withBuffer(Duration.zero).start,
        DateTime(2026, 8, 20).subtract(const Duration(hours: 4)),
      );
    });

    test('the order gains the margin against its need date', () {
      final none = withBuffer(Duration.zero).orders.single.delivered!;
      final ten = withBuffer(const Duration(days: 10)).orders.single.delivered!;

      // It finishes ten days earlier against the same need date, which is what
      // a safety margin is: the same work, started sooner.
      expect(none.difference(ten), const Duration(days: 10));
      expect(ten.isBefore(DateTime(2026, 8, 20)), isTrue);
    });
  });

  group('parallel units (§3.1)', () {
    /// Four orders alternating between two parts, released faster than one
    /// unit can absorb them, so a queue forms and the units have a choice.
    SimStudy alternating({Duration process = const Duration(hours: 2)}) => study(
      nodes: [
        step(0, ['W'], changeover: const Duration(hours: 1)),
      ],
      parts: {
        'p1': part('p1', {'W': process}),
        'p2': part('p2', {'W': process}),
      },
      orders: [
        order(0, 'p1'),
        order(1, 'p2'),
        order(2, 'p1'),
        order(3, 'p2'),
      ],
      release: const Duration(hours: 1),
    );

    test('two units run two orders at the same time', () {
      final result = runSimulation(
        studies: [alternating(process: const Duration(hours: 5))],
        workcenters: {'W': workcenter('W', units: 2)},
        start: aug1,
      );

      expect(result.completed, isTrue);
      expect(result.steps, hasLength(4));

      // The first two overlap, which a single server could not do. This is the
      // whole claim: HTR-02 holds two orders at once.
      final byOrder = {for (final s in result.steps) s.orderId: s};
      expect(byOrder['o1']!.processStart.isBefore(byOrder['o0']!.processEnd),
          isTrue);
    });

    test('each unit keeps its own last part, so it pays its own changeovers',
        () {
      final two = runSimulation(
        studies: [alternating()],
        workcenters: {'W': workcenter('W', units: 2)},
        start: aug1,
      );
      final one = runSimulation(
        studies: [alternating()],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // One unit alternating p1/p2/p1/p2 changes over on all four: three part
      // changes, plus the cold start, which pays in full because an empty
      // workcenter is set up for nothing (§7.6). Two units settle one part each,
      // so each pays only its own cold start and never changes over again —
      // which is only true because `lastPartId` lives on the unit rather than
      // on the workcenter.
      expect(one.steps.where((s) => s.changeoverIncurred), hasLength(4));
      expect(two.steps.where((s) => s.changeoverIncurred), hasLength(2));
    });

    test('open time counts every unit, so utilization stays a fraction', () {
      final two = runSimulation(
        studies: [alternating()],
        workcenters: {'W': workcenter('W', units: 2)},
        start: aug1,
      );

      // The denominator is unit-hours, because the numerator is summed across
      // units. Counting one clock against two servers' work is how a busy
      // workcenter comes to report 200 %.
      final elapsed = two.end.difference(two.start);
      expect(two.openByWorkcenter['W'], elapsed * 2);
      expect(
        two.busyByWorkcenter['W']!.inSeconds,
        lessThanOrEqualTo(two.openByWorkcenter['W']!.inSeconds),
      );
    });

    test('one unit is exactly what it was before the column existed', () {
      final explicit = runSimulation(
        studies: [alternating()],
        workcenters: {'W': workcenter('W', units: 1)},
        start: aug1,
      );
      final defaulted = runSimulation(
        studies: [alternating()],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      expect(
        explicit.steps.map((s) => (s.orderId, s.processStart, s.processEnd)),
        defaulted.steps.map((s) => (s.orderId, s.processStart, s.processEnd)),
      );
    });
  });

  group('changeover (§7.6)', () {
    SimRunResult runSequence(List<String> partIds) => runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['W'], changeover: const Duration(hours: 1)),
          ],
          parts: {
            'p1': part('p1', {'W': const Duration(hours: 1)}),
            'p2': part('p2', {'W': const Duration(hours: 1)}),
          },
          orders: [
            for (var i = 0; i < partIds.length; i++) order(i, partIds[i]),
          ],
          release: const Duration(hours: 5),
        ),
      ],
      workcenters: {'W': workcenter('W')},
      start: aug1,
    );

    test('the first order of a run pays a setup in full', () {
      // Cold start. This reverses what the engine did before v17, and the
      // reason is physical rather than tidy: a workcenter that has run nothing is
      // set up for nothing, so there is no sense in which the first order
      // arrives to a machine already rigged for it.
      //
      // It also removes the rule's only special case. `no previous order` now
      // reads as `not the same part`, so setup is charged unless the part
      // repeated — one sentence, no exception (§7.6).
      final result = runSequence(['p1']);
      expect(result.steps.single.changeoverIncurred, isTrue);
      expect(result.steps.single.changeoverSeconds, 3600);
      expect(result.steps.single.occupied, const Duration(hours: 2));
    });

    test('like with like is genuinely cheaper', () {
      final same = runSequence(['p1', 'p1', 'p1']);
      final mixed = runSequence(['p1', 'p2', 'p1']);

      // Both pay the cold start; only the mixed sequence pays for its changes.
      expect(same.steps.where((s) => s.changeoverIncurred), hasLength(1));
      expect(mixed.steps.where((s) => s.changeoverIncurred), hasLength(3));
      // Which is what makes a smooth sequence worth chasing (§6.3).
      expect(
        mixed.busyByWorkcenter['W']! - same.busyByWorkcenter['W']!,
        const Duration(hours: 2),
      );
    });

    test('a repeat pays the percentage, not nothing', () {
      SimRunResult atPercent(double fraction) => runSimulation(
        studies: [
          study(
            nodes: [
              step(
                0,
                ['W'],
                changeover: const Duration(hours: 1),
                samePartFraction: fraction,
              ),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            release: const Duration(hours: 5),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // The second order repeats the part. At 0 % it is free, which is what
      // this app did before v17; at 50 % it pays half a setup; at 100 % it pays
      // as much as a change would, and batching buys nothing.
      final seconds = [0.0, 0.5, 1.0]
          .map((f) => atPercent(f).steps.last.changeoverSeconds)
          .toList();
      expect(seconds, [0, 1800, 3600]);

      // The first order is unaffected by the percentage: it repeated nothing.
      expect(atPercent(1).steps.first.changeoverSeconds, 3600);
    });

    test('the teardown is paid by whoever comes next', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(
                0,
                ['W'],
                changeover: const Duration(hours: 1),
                teardown: const Duration(minutes: 30),
              ),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
              'p2': part('p2', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p2'), order(2, 'p1')],
            release: const Duration(hours: 5),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      final charged = result.steps
          .map((s) => s.changeoverSeconds)
          .toList();

      // **The first order pays a setup and no teardown.** There is nothing on
      // the workcenter to strip: a teardown is a debt left by a previous order and
      // at cold start there is no previous order.
      //
      // Every order after it pays the teardown the one before left plus its own
      // setup — 30 min + 60 min — which is what a changeover is.
      expect(charged, [3600, 5400, 5400]);

      // **And the last order's teardown is never paid at all.** Nothing waits
      // on it, so charging it would extend the run past its final delivery for
      // something no figure reads. Three orders, three charges, and the fourth
      // teardown simply does not happen.
      expect(charged, hasLength(3));
    });

    test('a setup and the work share the hours the machine can be used', () {
      // The case Matheus was shown (#70). Down 20 % of the time, a ten-hour day
      // is eight usable hours. An hour of setup and eight of work are nine of
      // them: all of Monday and one of Tuesday's, and a usable hour takes an
      // hour and a quarter of the clock.
      final tenFromEight = ShiftPatternSpec(
        name: 'Ten from eight',
        cycleType: ShiftCycleType.fixedWeekly,
        workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
        shifts: const [
          ShiftWindow(
            label: 'Day',
            position: 0,
            startMinute: 8 * 60,
            endMinute: 18 * 60,
            breakSeconds: 0,
          ),
        ],
      );
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W'], changeover: const Duration(hours: 1)),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 8)}),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {
          'W': workcenter('W', pattern: tenFromEight, availability: 0.8),
        },
        // A Monday.
        start: DateTime(2026, 8, 3, 8),
      );

      expect(result.steps.single.processEnd, DateTime(2026, 8, 4, 9, 15));
      expect(
        result.busyByWorkcenter['W'],
        const Duration(hours: 11, minutes: 15),
      );
      // Stored on the open clock, as the work beside it is, so the two add up to
      // the time the machine was held.
      expect(result.steps.single.changeoverSeconds, 75 * 60);
      expect(result.steps.single.processSeconds, 10 * 3600);
    });

    test('a teardown and a repeat are usable hours too', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(
                0,
                ['W'],
                changeover: const Duration(hours: 1),
                teardown: const Duration(hours: 2),
                samePartFraction: 0.5,
              ),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
              'p2': part('p2', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p2'), order(2, 'p2')],
          ),
        ],
        workcenters: {'W': workcenter('W', availability: 0.5)},
        start: aug1,
      );

      // One hour, then three, then half of three, each twice as long on the
      // clock of a machine that is down half the time.
      expect(
        [for (final s in result.steps) s.changeoverSeconds! / 3600],
        [2, 6, 3],
      );
    });

    test('it costs the availability of the day it starts', () {
      final schedule = WorkcenterScheduleSpec([
        for (final (from, to, availability) in [(1, 9, 1.0), (10, 31, 0.5)])
          WorkcenterSchedulePeriodSpec(
            startDate: DateTime(2026, 8, from),
            endDate: DateTime(2026, 8, to),
            operatorsPerShift: const [1],
            availability: availability,
          ),
      ]);
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W'], changeover: const Duration(hours: 1)),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 2)}),
              'p2': part('p2', {'W': const Duration(hours: 2)}),
            },
            orders: [
              // Begun an hour before the 10th and held to the rate of the 9th.
              order(0, 'p1', material: DateTime(2026, 8, 9, 23)),
              order(1, 'p2'),
            ],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {
          'W': SimWorkcenter(
            id: 'W',
            name: 'W',
            calendar: WorkingCalendar.scheduled(
              pattern: always,
              staffing: schedule,
            ),
            schedule: schedule,
          ),
        },
        start: DateTime(2026, 8, 9, 23),
      );

      expect(result.steps.first.processEnd, DateTime(2026, 8, 10, 2));
      expect(result.steps.first.changeoverSeconds, 3600);
      expect(result.steps.last.changeoverSeconds, 2 * 3600);
      expect(result.steps.last.processEnd, DateTime(2026, 8, 10, 8));
    });

    test('it holds the whole crew where the operators set the pace (§7.5)', () {
      SimOrderStep at({required bool labourPaced, double availability = 1}) =>
          runSimulation(
            studies: [
              study(
                nodes: [
                  step(0, ['W'], changeover: const Duration(hours: 1)),
                ],
                parts: {
                  'p1': part('p1', {'W': const Duration(hours: 6)}),
                },
                orders: [order(0, 'p1')],
              ),
            ],
            workcenters: {
              'W': workcenter(
                'W',
                crew: 3,
                labourPaced: labourPaced,
                availability: availability,
              ),
            },
            start: aug1,
          ).steps.single;

      // On the clock the setup is the hour that was typed, whoever is there: one
      // hour of it, then six hours of work between three people.
      final bench = at(labourPaced: true);
      expect(bench.occupied, const Duration(hours: 3));
      // And it spends that hour once per person, so what the step stores is what
      // three people had to give while it was held: nine operator-hours.
      expect(bench.changeoverSeconds, 3 * 3600);
      expect(bench.changeoverSeconds! + bench.processSeconds!, 9 * 3600);

      // Usable half the time, it is held twice as long, all three of them.
      final half = at(labourPaced: true, availability: 0.5);
      expect(half.occupied, const Duration(hours: 6));
      expect(half.changeoverSeconds, 6 * 3600);
      expect(half.processSeconds, 12 * 3600);

      // A machine's crew only opens the shift, so there is nothing to multiply.
      final machine = at(labourPaced: false);
      expect(machine.occupied, const Duration(hours: 7));
      expect(machine.changeoverSeconds, 3600);
    });

    test('a setup of one day is one day of the calendar, whatever is lost', () {
      // **Counted once.** `1 day` is this workcenter's productive day, eight
      // usable hours of ten, and eight usable hours are what a day of this
      // calendar gives. Charged against the open day as well it would read a day
      // and a quarter.
      for (final availability in [1.0, 0.8, 0.74, 0.4]) {
        final result = runSimulation(
          studies: [
            study(
              nodes: [
                SimStep(
                  id: 'node-0',
                  position: 0,
                  title: 'W',
                  candidates: const ['W'],
                  demandKey: 'W',
                  queue: const SimQueue(targetId: 'W'),
                  setupValue: 1,
                  setupUnit: TaktUnit.days,
                ),
              ],
              parts: {
                'p1': part('p1', {'W': const Duration(hours: 1)}),
              },
              orders: [order(0, 'p1')],
            ),
          ],
          workcenters: {
            'W': workcenter(
              'W',
              pattern: weekdayTen,
              availability: availability,
            ),
          },
          start: DateTime(2026, 8, 3, 6),
        );

        expect(
          result.steps.single.changeoverSeconds,
          closeTo(10 * 3600, 1),
          reason: '$availability',
        );
      }
    });

    test('a setup in days is that server’s productive day', () {
      // Two workcenters of very different capacity running the same step, so the
      // resolution cannot be done once at assembly: `1 day` is ten hours at the
      // weekday workcenter and twenty-four at the round-the-clock one. This is why
      // the step carries a value and a unit rather than a duration (§7.6).
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              SimStep(
                id: 'node-0',
                position: 0,
                title: 'pool',
                candidates: const ['DAY', 'ALL'],
                demandKey: 'pool',
                queue: const SimQueue(targetId: 'pool'),
                setupValue: 1,
                setupUnit: TaktUnit.days,
              ),
            ],
            parts: {
              'p1': part('p1', {'pool': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {
          'DAY': workcenter('DAY', pattern: weekdayTen),
          'ALL': workcenter('ALL'),
        },
        // A Monday morning with both workcenters open. `aug1` is a Saturday, and
        // starting there sent both orders to the round-the-clock workcenter —
        // which is correct pool behaviour and useless for this assertion.
        start: DateTime(2026, 8, 3, 8),
      );

      final byWorkcenter = {
        for (final s in result.steps) s.workcenterId: s.changeoverSeconds,
      };
      expect(byWorkcenter['DAY'], const Duration(hours: 10).inSeconds);
      expect(byWorkcenter['ALL'], const Duration(hours: 24).inSeconds);
    });
  });

  group('release (§7.2)', () {
    test('a slot with no material goes out empty, and the head waits', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [
              order(0, 'p1', material: aug1.add(const Duration(hours: 15))),
              order(1, 'p1'),
            ],
            release: const Duration(hours: 10),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // Material lands at hour 15, so the slots at 0 and 10 both go out empty
      // and the head waits for the one at 20. The sequence is not reordered to
      // fill them — that is the whole point of §7.2.
      expect(result.emptySlots.map((s) => s.at), [
        aug1,
        aug1.add(const Duration(hours: 10)),
      ]);
      expect(
        result.emptySlots.every(
          (s) => s.reason == EmptySlotReason.awaitingMaterial,
        ),
        isTrue,
      );
      expect(result.orders.first.released, aug1.add(const Duration(hours: 20)));
    });

    test('a CONWIP cap holds orders out until one completes (§7.3)', () {
      final capped = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 25)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1'), order(2, 'p1')],
            release: const Duration(hours: 5),
            wipCap: 1,
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      expect(
        capped.emptySlots.where((s) => s.reason == EmptySlotReason.wipCap),
        isNotEmpty,
      );
      // Nothing is lost — a release just waits for a completion.
      expect(capped.orders.every((o) => o.delivered != null), isTrue);
    });

    test('slots stop once the sequence is exhausted', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      // An idle plant does not accumulate empty slots for orders that do not
      // exist.
      expect(result.emptySlots, isEmpty);
    });
  });

  group('dispatch (§7.4)', () {
    /// Two orders queued behind a long first one, so the rule decides which of
    /// the two runs second.
    /// **The rule is on the workcenter's queue, not on the run** (§7.4). It was a
    /// run-level setting with a per-lane override until v19; the queue type
    /// replaced it outright, so one place decides and the map draws it.
    SimRunResult contend(DispatchRule rule) => runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['W'], rule: rule),
          ],
          parts: {
            'slow': part('slow', {'W': const Duration(hours: 8)}),
            'quick': part('quick', {'W': const Duration(hours: 1)}),
            'blocker': part('blocker', {'W': const Duration(hours: 10)}),
          },
          orders: [
            order(0, 'blocker', needDay: 30),
            // Arrives second, wanted first.
            order(1, 'slow', needDay: 20),
            order(2, 'quick', needDay: 25),
          ],
          release: const Duration(hours: 1),
        ),
      ],
      workcenters: {'W': workcenter('W')},
      start: aug1,
    );

    String secondPart(SimRunResult result) {
      final ordered = [...result.steps]
        ..sort((a, b) => a.processStart.compareTo(b.processStart));
      return ordered[1].orderId;
    }

    test('FIFO takes them in arrival order', () {
      expect(secondPart(contend(DispatchRule.fifo)), 'o1');
    });

    test('EDD takes the one wanted soonest', () {
      expect(secondPart(contend(DispatchRule.earliestDueDate)), 'o1');
    });

    test('SPT takes the shortest job', () {
      expect(secondPart(contend(DispatchRule.shortestProcessing)), 'o2');
    });

    test('LIFO takes the last to arrive', () {
      expect(secondPart(contend(DispatchRule.lifo)), 'o2');
    });

    test('a long queue comes out in its lane’s order, first to last', () {
      // Due in a scrambled order, so nothing about arriving helps.
      final days = [for (var i = 0; i < 25; i++) (i * 7) % 25 + 1];
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W'], rule: DispatchRule.earliestDueDate),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 30)}),
            },
            orders: [
              order(0, 'p1'),
              for (var i = 0; i < days.length; i++)
                order(i + 1, 'p1', needDay: days[i]),
            ],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
        guard: DateTime(2027),
      );

      final due = {
        for (var i = 0; i < days.length; i++) 'o${i + 1}': days[i],
      };
      expect(
        [for (final s in result.steps.skip(1)) due[s.orderId]],
        [for (var day = 1; day <= 25; day++) day],
      );
    });

    test('SPT goes by the whole batch, not the piece', () {
      final spt = step(0, ['W'], rule: DispatchRule.shortestProcessing);
      final result = runSimulation(
        studies: [
          single('five of 1h', [spt], hours: [1], batch: 5),
          single('one of 2h', [spt], hours: [2]),
        ],
        workcenters: {'W': workcenter('W')},
      );
      expect(
        [for (final s in result.steps) s.orderId],
        ['one of 2h', 'five of 1h'],
      );
    });

    for (final rule in DispatchRule.values) {
      test('what ${rule.name} cannot settle goes by need date, sequence, id', () {
        // Two orders alike in all but one thing, whichever is let in first.
        final node = step(0, ['W'], rule: rule);
        SimStudy waiting(String id, {int needDay = 20, int sequence = 5}) =>
            single(
              id,
              [node],
              hours: [2],
              needDay: needDay,
              sequence: sequence,
            );
        for (final (second, first) in [
          (waiting('a', needDay: 21), waiting('b')),
          (waiting('a', sequence: 6), waiting('b')),
          (waiting('b'), waiting('a')),
        ]) {
          for (final studies in [
            [first, second],
            [second, first],
          ]) {
            final result = runSimulation(
              studies: studies,
              workcenters: {'W': workcenter('W')},
            );
            expect(
              [for (final s in result.steps) s.studyId],
              [first.id, second.id],
            );
          }
        }
      });
    }

    group('a workcenter on two lanes', () {
      // W answers for its own lane and for the pool's (§3.1).
      SimStep own(DispatchRule rule) => step(0, ['W'], rule: rule);
      SimStep pool(DispatchRule rule) =>
          step(0, ['W'], demandKey: 'pool', rule: rule);

      List<String> served(List<SimStudy> studies) => [
        for (final s in runSimulation(
          studies: studies,
          workcenters: {'W': workcenter('W')},
        ).steps)
          s.orderId,
      ];

      test('keeps to each lane’s own rule', () {
        // Three orders reach W together: 1 h and 2 h in its own lane, which runs
        // the shortest first, and 3 h in the pool's, which is FIFO. Judging each
        // order by its own lane's rule let the 3 h job stand between the other
        // two, and W ran the 2 h job before the 1 h one.
        const spt = DispatchRule.shortestProcessing;
        const fifo = DispatchRule.fifo;
        expect(
          served([
            single('1h', [own(spt)], hours: [1], needDay: 20),
            single('3h', [pool(fifo)], hours: [3], needDay: 10),
            single('2h', [own(spt)], hours: [2], needDay: 25),
          ]),
          ['3h', '1h', '2h'],
        );
      });

      // Four orders that reach W while it is busy. No two rules agree on them.
      const inOrder = {
        DispatchRule.fifo: ['first in', 'due first', 'shortest', 'last in'],
        DispatchRule.lifo: ['last in', 'shortest', 'due first', 'first in'],
        DispatchRule.earliestDueDate: [
          'due first',
          'last in',
          'shortest',
          'first in',
        ],
        DispatchRule.shortestProcessing: [
          'shortest',
          'last in',
          'due first',
          'first in',
        ],
      };
      for (final MapEntry(key: rule, value: order) in inOrder.entries) {
        test('goes by ${rule.name} between two lanes that are both on it', () {
          for (final (one, other) in [(own, pool), (pool, own)]) {
            expect(
              served([
                single('running', [own(rule)], hours: [10]),
                single('first in', [one(rule)], hours: [4], needDay: 9, after: 1),
                single('due first', [other(rule)], hours: [3], needDay: 5, after: 2),
                single('shortest', [one(rule)], hours: [1], needDay: 8, after: 3),
                single('last in', [other(rule)], hours: [2], needDay: 7, after: 4),
              ]),
              ['running', ...order],
            );
          }
        });
      }

      test('goes by arrival between two lanes on different rules', () {
        // Every rule but FIFO would send the later one first: it is shorter, due
        // sooner and last in.
        for (final one in DispatchRule.values) {
          for (final other in DispatchRule.values) {
            if (one == other) continue;
            expect(
              served([
                single('running', [own(one)], hours: [10]),
                single('late', [pool(other)], hours: [1], needDay: 5, after: 2),
                single('early', [own(one)], hours: [3], needDay: 9, after: 1),
              ]),
              ['running', 'early', 'late'],
              reason: '${one.name} and ${other.name}',
            );
          }
        }
      });

      test('counts every lane it serves, whoever is standing in it', () {
        // Two due-date lanes, and a FIFO one in some of the runs.
        const edd = DispatchRule.earliestDueDate;
        List<String> withThird(List<SimStudy> third) => served([
          single('running', [own(edd)], hours: [10]),
          single('late', [pool(edd)], hours: [1], needDay: 5, after: 2),
          single('early', [own(edd)], hours: [3], needDay: 9, after: 1),
          ...third,
        ]);
        SimStudy fifo({required int after}) => single(
          'other',
          [step(0, ['W'], demandKey: 'second pool')],
          hours: [1],
          after: after,
        );

        expect(withThird([]), ['running', 'late', 'early']);
        // Waiting beside them, or not there until both are gone: which of the
        // two goes first does not turn on it.
        expect(
          withThird([fifo(after: 3)]),
          ['running', 'early', 'late', 'other'],
        );
        expect(
          withThird([fifo(after: 30)]),
          ['running', 'early', 'late', 'other'],
        );
      });
    });

    test('the queue the workcenter pulls from is what decides', () {
      // **This replaced three tests about a lane override beating a run-level
      // default, and about a step with no lane falling back to it.** There is no
      // run-level default now and there is no step without a queue — the queue
      // type replaced both. What is left to assert is that each rule genuinely
      // reaches the workcenter, in both directions: a queue held to arrival order
      // and one held to shortest-first must disagree about the same three
      // orders.
      expect(secondPart(contend(DispatchRule.fifo)), 'o1');
      expect(secondPart(contend(DispatchRule.shortestProcessing)), 'o2');
    });
  });

  group('pools (§3.1)', () {
    test('two members run two orders at once', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['TRN-11', 'TRN-12'], demandKey: 'pool'),
            ],
            parts: {
              'p1': part('p1', {'pool': const Duration(hours: 4)}),
            },
            orders: [order(0, 'p1'), order(1, 'p1')],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {
          'TRN-11': workcenter('TRN-11'),
          'TRN-12': workcenter('TRN-12'),
        },
        start: aug1,
      );

      // Real parallel capacity comes from a pool, not from operators (§7.5).
      expect(result.steps.map((s) => s.workcenterId).toSet(), {
        'TRN-11',
        'TRN-12',
      });
      expect(result.end, aug1.add(const Duration(hours: 5)));
    });

    test('the least busy member takes it, then by name, then by id', () {
      // Listed last to first, so nothing but the rule can pick them.
      List<String> ran(Map<String, String> names, List<SimStudy> studies) {
        final result = runSimulation(
          studies: studies,
          workcenters: {
            for (final MapEntry(key: id, value: name) in names.entries)
              id: SimWorkcenter(
                id: id,
                name: name,
                calendar: workcenter(id).calendar,
                schedule: workcenter(id).schedule,
              ),
          },
        );
        return [for (final s in result.steps) s.workcenterId];
      }

      SimStep pool() => step(0, ['M3', 'M2', 'M1'], demandKey: 'pool');
      final apart = [
        single('first', [pool()], hours: [1]),
        single('second', [pool()], hours: [1], after: 2),
        single('third', [pool()], hours: [1], after: 4),
      ];
      expect(ran({'M3': 'x', 'M2': 'y', 'M1': 'z'}, apart), ['M3', 'M2', 'M1']);
      expect(ran({'M3': 'z', 'M2': 'y', 'M1': 'x'}, apart), ['M1', 'M2', 'M3']);
      expect(ran({'M3': 'x', 'M2': 'x', 'M1': 'x'}, apart), ['M1', 'M2', 'M3']);
    });

    test('a pool step reads the pool\'s process time, not a member\'s', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['TRN-11', 'TRN-12'], demandKey: 'pool'),
            ],
            parts: {
              'p1': part('p1', {
                'pool': const Duration(hours: 3),
                'TRN-11': const Duration(hours: 99),
              }),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {
          'TRN-11': workcenter('TRN-11'),
          'TRN-12': workcenter('TRN-12'),
        },
        start: aug1,
      );

      expect(result.steps.single.occupied, const Duration(hours: 3));
    });
  });

  group('contention between studies (§7.7)', () {
    test('two studies share one queue, and its capacity', () {
      // **The bug this round exists to fix, as arithmetic.** A queue used to be
      // a node on one study's spine, so two lines feeding CLD-05 each got a
      // floor space of their own — the Gantt drew two and the engine contended
      // over two, when the plant has one.
      //
      // The numbers are chosen so one line alone is comfortable: an 8 h job
      // released every 10 h never leaves two orders waiting, so a queue capped
      // at two is never full. Put a second line through the same workcenter and it
      // is — which can only happen if the capacity is shared.
      final shared = {'W': workcenter('W')};
      final capped = [
        step(0, ['W'], capacity: 2),
      ];
      final parts = {
        'p1': part('p1', {'W': const Duration(hours: 8)}),
      };
      SimStudy line(String id) => study(
        id: id,
        nodes: capped,
        parts: parts,
        orders: [for (var i = 0; i < 4; i++) order(i, 'p1')],
        release: const Duration(hours: 10),
      );

      Iterable<SimEmptySlot> blocked(SimRunResult r) =>
          r.emptySlots.where((s) => s.reason == EmptySlotReason.laneFull);

      final alone = runSimulation(
        studies: [line('a')],
        workcenters: shared,
        start: aug1,
      );
      final together = runSimulation(
        studies: [line('a'), line('b')],
        workcenters: shared,
        start: aug1,
      );

      expect(
        blocked(alone),
        isEmpty,
        reason: 'one line alone never fills a queue of two',
      );
      expect(
        blocked(together),
        isNotEmpty,
        reason: 'the second line fills slots the first can then not have — '
            'which is only true if the queue is one, not one each',
      );
    });

    test('one workcenter, two studies, and the queue is shared', () {
      final shared = {'W': workcenter('W')};
      final nodes = [
        step(0, ['W']),
      ];
      final parts = {
        'p1': part('p1', {'W': const Duration(hours: 6)}),
      };

      final result = runSimulation(
        studies: [
          study(
            id: 'A',
            nodes: nodes,
            parts: parts,
            orders: [order(0, 'p1')],
          ),
          study(
            id: 'B',
            nodes: nodes,
            parts: parts,
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: shared,
        start: aug1,
      );

      // Line A's order genuinely delays line B's — which is the reason a run
      // is a plant-level object rather than a study-level one.
      final byStudy = {
        for (final row in result.steps) row.studyId: row.processStart,
      };
      expect(byStudy['A'], aug1);
      expect(byStudy['B'], aug1.add(const Duration(hours: 6)));
    });

    test('the need date breaks a tie on arrival, reproducibly (§7.4)', () {
      // **The slot study priority used to hold** (#6, v28). Priority sat *below*
      // arrival, so it never expedited anything — what it actually decided was
      // this: two orders that reach one workcenter at the same instant. On the live
      // database that happened 78 times in 189,623 step rows, and **27 of them
      // fell through to comparing two UUIDs**, so "why did this order go first?"
      // had no answer a third of the time.
      //
      // Both orders here are sequence 0 and so share an id, and neither study
      // types a rule, so the need date is the only key left that can separate
      // them. Which is the point: this test fails if the slot is left empty.
      SimRunResult runWith({required int dueDayOfB}) => runSimulation(
        studies: [
          study(
            id: 'A',
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 3)}),
            },
            orders: [order(0, 'p1', needDay: 20)],
          ),
          study(
            id: 'B',
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 3)}),
            },
            orders: [order(0, 'p1', needDay: dueDayOfB)],
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      String firstStudy(SimRunResult r) {
        final ordered = [...r.steps]
          ..sort((a, b) => a.processStart.compareTo(b.processStart));
        return ordered.first.studyId;
      }

      expect(
        firstStudy(runWith(dueDayOfB: 25)),
        'A',
        reason: 'the earlier-due order runs first',
      );
      expect(firstStudy(runWith(dueDayOfB: 15)), 'B');
    });
  });

  group('the calendar', () {
    test('work spills across a closed night onto the next shift', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 15)}),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {'W': workcenter('W', pattern: weekdayTen)},
        // Wednesday at the start of the shift.
        start: DateTime(2026, 8, 5, 6),
      );

      // Ten hours Wednesday, five Thursday.
      expect(result.steps.single.processEnd, DateTime(2026, 8, 6, 11));
    });

    test('an order a workcenter can never finish goes to the next that can', () {
      // A is staffed for one more day and the job takes two. It is tried first,
      // so the order has to be back in the lane when B is.
      final retiring = WorkcenterScheduleSpec([
        for (final (from, to, crew) in [
          (DateTime(2020), aug1, 1),
          (DateTime(2026, 8, 2), DateTime(2030), 0),
        ])
          WorkcenterSchedulePeriodSpec(
            startDate: from,
            endDate: to,
            operatorsPerShift: [crew],
          ),
      ]);
      SimRunResult run(List<String> pool) => runSimulation(
        studies: [
          single('o', [step(0, pool, demandKey: 'pool')], hours: [48]),
        ],
        workcenters: {
          'A': SimWorkcenter(
            id: 'A',
            name: 'A',
            calendar: WorkingCalendar.scheduled(
              pattern: always,
              staffing: retiring,
            ),
            schedule: retiring,
          ),
          'B': workcenter('B'),
        },
      );

      final shared = run(['A', 'B']).steps.single;
      expect(shared.workcenterId, 'B');
      expect(shared.processStart, aug1);

      // And with nobody else to take it, it stays where it is.
      final alone = run(['A']);
      expect(alone.steps, isEmpty);
      expect(alone.openLaneVisits.single.orderId, 'o');
    });

    test('an order arriving at night waits for the shift to open', () {
      // Twice, because the second night is not the one the workcenter last
      // looked up. 3 August is a Monday; the shift is 06:00 to 16:00.
      final result = runSimulation(
        studies: [
          for (final day in [3, 4])
            single('$day', [step(0, ['W'])], hours: [1], after: day * 24 - 4),
        ],
        workcenters: {'W': workcenter('W', pattern: weekdayTen)},
      );
      expect(
        [for (final s in result.steps) s.processStart],
        [DateTime(2026, 8, 4, 6), DateTime(2026, 8, 5, 6)],
      );
    });

    test('a workcenter shut for the whole run delivers nothing, and says so', () {
      final shut = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: DateTime(2020),
          endDate: DateTime(2030),
          operatorsPerShift: const [0],
        ),
      ]);

      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['SHUT']),
            ],
            parts: {
              'p1': part('p1', {'SHUT': const Duration(hours: 1)}),
            },
            orders: [order(0, 'p1')],
          ),
        ],
        workcenters: {
          'SHUT': SimWorkcenter(
            id: 'SHUT',
            name: 'SHUT',
            calendar: WorkingCalendar.scheduled(
              pattern: weekdayTen,
              staffing: shut,
            ),
            schedule: shut,
          ),
        },
        start: aug1,
      );

      expect(result.steps, isEmpty);
      expect(result.undelivered, hasLength(1));
      // The other way a run drains with work outstanding: the order opened and
      // its workcenter never does.
      expect(result.abort, isNull);
      expect(result.completed, isFalse);
    });
  });

  group('the horizon guard (§7.8)', () {
    test('demand beyond capacity aborts rather than looping', () {
      // A slot every hour against a workcenter that takes fifty hours an order:
      // the queue can only grow.
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 50)}),
            },
            orders: [
              for (var i = 0; i < 40; i++) order(i, 'p1', needDay: 2 + i ~/ 4),
            ],
            release: const Duration(hours: 1),
          ),
        ],
        workcenters: {'W': workcenter('W')},
        start: aug1,
      );

      expect(result.abort, SimAbortReason.horizonExceeded);
      expect(result.undelivered, isNotEmpty);
      expect(result.end.isAfter(result.guard), isFalse);
    });

    test('nothing to run is said plainly', () {
      final result = runSimulation(
        studies: [
          study(
            nodes: [
              step(0, ['W']),
            ],
            parts: {
              'p1': part('p1', {'W': const Duration(hours: 1)}),
            },
            orders: const [],
          ),
        ],
        workcenters: {'W': workcenter('W')},
      );

      expect(result.abort, SimAbortReason.nothingToRun);
    });
  });

  group('determinism (§4.4)', () {
    test('the same inputs give the same run, every time', () {
      SimRunResult once() => runSimulation(
        studies: [
          study(
            id: 'A',
            nodes: [
              step(0, ['TRN-11', 'TRN-12'], demandKey: 'pool'),
              step(2, ['W'], changeover: const Duration(minutes: 30)),
            ],
            parts: {
              'p1': part('p1', {
                'pool': const Duration(hours: 2),
                'W': const Duration(hours: 1),
              }),
              'p2': part('p2', {
                'pool': const Duration(hours: 1),
                'W': const Duration(hours: 3),
              }),
            },
            orders: [
              order(0, 'p1'),
              order(1, 'p2'),
              order(2, 'p1'),
              order(3, 'p2'),
            ],
            release: const Duration(hours: 2),
          ),
        ],
        workcenters: {
          'TRN-11': workcenter('TRN-11'),
          'TRN-12': workcenter('TRN-12'),
          'W': workcenter('W', pattern: weekdayTen),
        },
        start: aug1,
      );

      final a = once();
      final b = once();

      // Two runs of the same study must not disagree — the output is a
      // headcount decision.
      expect(
        a.steps.map((s) => '${s.orderId}@${s.workcenterId}:${s.processStart}'),
        b.steps.map((s) => '${s.orderId}@${s.workcenterId}:${s.processStart}'),
      );
      expect(a.end, b.end);
    });
  });

  test('a buffer costs an order nothing to pass through (§5.5)', () {
    // It used to hold the order for its stored figure. That figure is an
    // observation of a current state, and how long an order really waits is
    // what the run is for — so imposing it charged the order twice, once for
    // the fixed wait and again for the queue at the workcenter behind it. On the
    // real cell 2B run it was 14 of the 39.8 days, held whether or not the
    // next workcenter was free.
    final result = runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['W']),
            step(2, ['X']),
          ],
          parts: {
            'p1': part('p1', {
              'W': const Duration(hours: 1),
              'X': const Duration(hours: 1),
            }),
          },
          orders: [order(0, 'p1')],
        ),
      ],
      workcenters: {'W': workcenter('W'), 'X': workcenter('X')},
      start: aug1,
    );

    // An hour of work and an hour of work, with nothing in between: X is free,
    // so the order goes straight to it.
    expect(result.orders.single.delivered, aug1.add(const Duration(hours: 2)));
    expect(result.busyByWorkcenter['W'], const Duration(hours: 1));
    expect(result.busyByWorkcenter['X'], const Duration(hours: 1));
  });

  test('an order behind another still waits, at the workcenter', () {
    // The other half of the same rule: taking the fixed wait out does not make
    // a flow instant, it moves the waiting to where the engine measures it.
    //
    // Two orders half an hour apart, an hour at W and three at X. The second
    // clears W at 02:00 and X is busy until 04:00, so it waits two hours —
    // against X, which is the workcenter that made it wait, rather than against
    // the lane it passed through on the way.
    final result = runSimulation(
      studies: [
        study(
          nodes: [
            step(0, ['W']),
            step(2, ['X']),
          ],
          parts: {
            'p1': part('p1', {
              'W': const Duration(hours: 1),
              'X': const Duration(hours: 3),
            }),
          },
          orders: [order(0, 'p1'), order(1, 'p1')],
          release: const Duration(minutes: 30),
        ),
      ],
      workcenters: {'W': workcenter('W'), 'X': workcenter('X')},
      start: aug1,
    );

    final second = result.steps
        .where(
          (s) =>
              s.orderId == result.orders.last.orderId && s.workcenterId == 'X',
        )
        .single;

    expect(second.wait, const Duration(hours: 2));
  });
}
