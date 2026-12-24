import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// Turning stored rows into a run (DESIGN.md §7, §5.5, §7.2).
void main() {
  final now = DateTime(2026, 8, 1);

  final study = Study(
    id: 'study-1',
    projectId: 'project-1',
    productionCellId: 'cell-1',
    productionLineId: 'line-1',
    name: 'Current state',
    includeInSimulation: true,
    startBufferDays: 0,
    wipCap: 3,
    createdAt: now,
    updatedAt: now,
  );

  FlowNode step(
    int position, {
    String? workcenterId,
    String? poolId,
    int changeover = 0,
    bool? pinned,
  }) => FlowNode(
    // **The workcenter's own id, since §9.** A process time is keyed by the flow
    // node now, so these fixtures would otherwise have to restate every
    // `processTimes` map as node positions and stop reading as a routing.
    // Giving the node the id of what it targets keeps them legible and keeps
    // what they are about — assembly, takt and balance — in view.
    id: workcenterId ?? poolId ?? 'node-$position',
    studyId: 'study-1',
    position: position,
    kind: FlowNodeKind.step,
    workcenterId: workcenterId,
    poolId: poolId,
    changeoverSeconds: 0,
    balanceDisabled: pinned,
    setupValue: changeover == 0 ? null : changeover.toDouble(),
    setupUnit: TaktUnit.seconds,
    inventoryUsesWorkingTime: false,
    createdAt: now,
    updatedAt: now,
  );

  FlowNode buffer(
    int position, {
    required InventoryMode mode,
    int? quantity,
    int? seconds,
    bool usesWorkingTime = false,
  }) => FlowNode(
    id: 'node-$position',
    studyId: 'study-1',
    position: position,
    kind: FlowNodeKind.inventory,
    changeoverSeconds: 0,
    inventoryMode: mode,
    inventoryQuantity: quantity,
    inventorySeconds: seconds,
    inventoryUsesWorkingTime: usesWorkingTime,
    createdAt: now,
    updatedAt: now,
  );

  DemandPart part(String id, String number, {String? description}) =>
      DemandPart(
        id: id,
        studyId: 'study-1',
        partNumber: number,
        description: description,
        createdAt: now,
        updatedAt: now,
      );

  DemandOrder order(
    int sequence,
    String partId, {
    int batch = 1,
    String? project,
  }) => DemandOrder(
    id: 'o$sequence',
    studyId: 'study-1',
    partId: partId,
    sequence: sequence,
    batchSize: batch,
    customerProject: project,
    needDate: DateTime(2026, 8, 20),
    createdAt: now,
    updatedAt: now,
  );

  TaktScheduleSpec taktOf(double value, TaktUnit unit) => TaktScheduleSpec([
    TaktPeriodSpec(
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      value: value,
      unit: unit,
    ),
  ]);

  SimResourceContext resources({
    Map<String, List<String>> pools = const {},
    Map<String, Duration> productive = const {
      'W': Duration(hours: 10),
      'X': Duration(hours: 10),
    },
    /// The open day, which is what a release cadence is measured in (§7.2).
    /// Defaults to the productive one so a test that does not care about the
    /// distinction reads as it always did — the tests that do care state both.
    Map<String, Duration>? open,
    Map<String, String> types = const {},
  }) => SimResourceContext(
    workcenterTypeNames: types,
    workcenterNames: const {
      'W': 'CLD-01',
      'X': 'HTR-02',
      'L1': 'TRN-11',
      'L2': 'TRN-12',
    },
    poolNames: const {'pool-1': 'CNC Lathes'},
    poolMembers: pools,
    productivePerWorkingDay: productive,
    openPerWorkingDay: open ?? productive,
    cellNames: const {'cell-1': 'Cell A'},
    lineNames: const {'line-1': 'Line 1'},
  );

  test('a plain flow assembles into steps, parts and a sequence', () {
    final built = assembleSimStudy(
      study: study,
      nodes: [
        step(0, workcenterId: 'W', changeover: 1800),
        step(1, workcenterId: 'X'),
      ],
      parts: [part('p1', 'PN1')],
      processTimes: {
        'p1': {'W': const Duration(hours: 2), 'X': const Duration(hours: 1)},
      },
      orders: [order(0, 'p1'), order(1, 'p1', batch: 4)],
      taktSchedule: taktOf(3, TaktUnit.hours),
      resources: resources(),
      asOf: now,
    );

    expect(built, isNotNull);
    expect(built!.steps.map((s) => s.title), ['CLD-01', 'HTR-02']);
    // The setup travels as a value and a unit rather than a duration, because
    // `days` would mean a different thing at each member of a pool (§7.6).
    expect(built.steps.first.setupValue, 1800);
    expect(built.steps.first.setupUnit, TaktUnit.seconds);
    expect(built.orders.map((o) => o.batchSize), [1, 4]);
    expect(built.parts['p1']!.timeAt('W'), const Duration(hours: 2));
    // The study's own dispatch key travels with it (§7.3). Priority was the
    // other one until v28 dropped it (#6).
    expect(built.wipCap, 3);

    // And where it sat in the plant, ids and names both, so §12.1's filters can
    // read a stored run without joining back to a study that may have moved
    // (§7.10). Assembled rather than looked up at save time, which is what
    // makes the run a record of the moment it ran (§8.5).
    expect(built.productionCellId, 'cell-1');
    expect(built.productionCellName, 'Cell A');
    expect(built.productionLineId, 'line-1');
    expect(built.productionLineName, 'Line 1');
  });

  group('release cadence (§7.2)', () {
    test('a takt in hours is that many hours between slots', () {
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W')],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 1)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(4, TaktUnit.hours),
        resources: resources(),
        asOf: now,
      );

      expect(built!.releaseInterval, const Duration(hours: 4));
    });

    test('a takt in days is that many OPEN days of the pace-setter', () {
      // W carries far more work than X, so it sets the pace. Its day is 12 open
      // hours of which 10 are productive, and the cadence is the open figure:
      // the engine spends this interval on `WorkingCalendar.advance`, which
      // consumes open time, so a takt resolved against the productive day comes
      // round *early* by exactly the availability.
      //
      // That is the defect this pins. On cell 2D a 4-day takt at 83.2 %
      // released every 3.33 working days rather than 4 — an order every 15 h
      // 13 min sooner than any workcenter filled to one takt could take one, which
      // stacked into a 55-day queue at the first cladding workcenter.
      final built = assembleSimStudy(
        study: study,
        nodes: [
          step(0, workcenterId: 'W'),
          step(1, workcenterId: 'X'),
        ],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 9), 'X': const Duration(hours: 1)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.days),
        resources: resources(
          productive: const {'W': Duration(hours: 10), 'X': Duration(hours: 4)},
          open: const {'W': Duration(hours: 12), 'X': Duration(hours: 5)},
        ),
        asOf: now,
      );

      expect(built!.releaseCalendarId, 'W');
      expect(built.releaseInterval, const Duration(hours: 36));
      // And emphatically not 30, which is three *productive* days.
      expect(built.releaseInterval, isNot(const Duration(hours: 30)));
      // The whole schedule moves with it, not just the interval in force at
      // the start (§7.9).
      expect(
        built.taktPeriods.map((p) => p.interval),
        [const Duration(hours: 36)],
      );
    });

    test('the pace setter is still chosen on productive work content', () {
      // The two days answer different questions and only one of them moved.
      // Which workcenter is busiest is a question about work, so it reads the
      // productive day; how often a slot opens is a question about the clock.
      final built = assembleSimStudy(
        study: study,
        nodes: [
          step(0, workcenterId: 'W'),
          step(1, workcenterId: 'X'),
        ],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 1), 'X': const Duration(hours: 9)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.days),
        resources: resources(
          productive: const {'W': Duration(hours: 10), 'X': Duration(hours: 4)},
          open: const {'W': Duration(hours: 12), 'X': Duration(hours: 5)},
        ),
        asOf: now,
      );

      expect(built!.releaseCalendarId, 'X');
      expect(built.releaseInterval, const Duration(hours: 15));
    });

    test('work content counts batch size, so the mix can move the pace', () {
      // Two parts that barely touch each other's workcenter. Which one is built
      // in larger batches decides where the work lands — batch size cannot
      // flip the ranking within a single order, because it scales every step
      // of that order alike.
      String? paceFor({required int pn1Batch, required int pn2Batch}) =>
          assembleSimStudy(
            study: study,
            nodes: [
              step(0, workcenterId: 'W'),
              step(1, workcenterId: 'X'),
            ],
            parts: [part('p1', 'PN1'), part('p2', 'PN2')],
            processTimes: {
              'p1': {'W': const Duration(hours: 10)},
              'p2': {'X': const Duration(hours: 10)},
            },
            orders: [
              order(0, 'p1', batch: pn1Batch),
              order(1, 'p2', batch: pn2Batch),
            ],
            taktSchedule: taktOf(1, TaktUnit.days),
            resources: resources(),
            asOf: now,
          )?.releaseCalendarId;

      expect(paceFor(pn1Batch: 5, pn2Batch: 1), 'W');
      expect(paceFor(pn1Batch: 1, pn2Batch: 5), 'X');
    });
  });

  group('buffers (§5.5)', () {
    /// A buffer node reaches the run as nothing at all.
    ///
    /// **This used to assert it arrived as a node carrying no time.** Since v19
    /// a queue belongs to what a step targets rather than to a study's spine,
    /// so an inventory node is not read at all — the rows are kept as the
    /// recovery path for what the fold discarded, and the engine walks steps.
    ///
    /// What the figure meant is unchanged: an observation of a current state,
    /// for the map's lead-time ladder, never a delay the run charges.
    void expectsNoTime(InventoryMode mode, {int? seconds, int? quantity}) {
      final built = assembleSimStudy(
        study: study,
        nodes: [
          step(0, workcenterId: 'W'),
          buffer(1, mode: mode, seconds: seconds, quantity: quantity),
          step(2, workcenterId: 'X'),
        ],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 1), 'X': const Duration(hours: 1)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(1, TaktUnit.days),
        resources: resources(
          productive: const {'W': Duration(hours: 10), 'X': Duration(hours: 4)},
        ),
        asOf: now,
      );

      // The two steps, and nothing between them: the buffer is not a node the
      // engine walks any more.
      expect(built!.nodes.map((n) => n.demandKey), ['W', 'X']);
    }

    test('a fixed wait reaches the run carrying no time', () {
      expectsNoTime(InventoryMode.duration, seconds: 48 * 3600);
    });

    test('a piece count reaches the run carrying no time', () {
      expectsNoTime(InventoryMode.quantity, quantity: 5);
    });
  });

  group('pools (§3.1)', () {
    test('a pool step offers every member, and keys on the pool', () {
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, poolId: 'pool-1')],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'pool-1': const Duration(hours: 2)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(1, TaktUnit.hours),
        resources: resources(
          pools: const {
            'pool-1': ['L2', 'L1'],
          },
          productive: const {
            'L1': Duration(hours: 10),
            'L2': Duration(hours: 10),
          },
        ),
        asOf: now,
      );

      final step0 = built!.steps.single;
      // Sorted, so two runs of the same study cannot disagree about which
      // member is tried first (§4.4).
      expect(step0.candidates, ['L1', 'L2']);
      expect(step0.demandKey, 'pool-1');
      expect(step0.title, 'CNC Lathes');
    });

    test('an empty pool is a refusal, not a step nobody can run', () {
      final problems = <SimAssemblyProblem>[];
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, poolId: 'pool-1')],
        parts: [part('p1', 'PN1')],
        processTimes: const {},
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(1, TaktUnit.hours),
        resources: resources(pools: const {'pool-1': []}),
        asOf: now,
        problems: problems,
      );

      expect(built, isNull);
      expect(problems, contains(SimAssemblyProblem.unboundStep));
    });
  });

  group('refusals', () {
    test('an unbound step stops the run rather than guessing', () {
      final problems = <SimAssemblyProblem>[];
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0)],
        parts: [part('p1', 'PN1')],
        processTimes: const {},
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(1, TaktUnit.hours),
        resources: resources(),
        asOf: now,
        problems: problems,
      );

      expect(built, isNull);
      expect(problems, contains(SimAssemblyProblem.unboundStep));
    });

    test('no takt is no cadence', () {
      final problems = <SimAssemblyProblem>[];
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W')],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 1)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: TaktScheduleSpec(const []),
        resources: resources(),
        asOf: now,
        problems: problems,
      );

      expect(built, isNull);
      expect(problems, [SimAssemblyProblem.noTakt]);
    });

    test('an empty sequence has nothing to release', () {
      final problems = <SimAssemblyProblem>[];
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W')],
        parts: [part('p1', 'PN1')],
        processTimes: const {},
        orders: const [],
        taktSchedule: taktOf(1, TaktUnit.hours),
        resources: resources(),
        asOf: now,
        problems: problems,
      );

      expect(built, isNull);
      expect(problems, [SimAssemblyProblem.noOrders]);
    });
  });

  test('the part carries its description, the order carries its project', () {
    // Two orders of **one** part for two different projects — the case that
    // could not exist before v14, when the project was half of what identified
    // a part and this would have been two parts with two sets of times (§9.3).
    final built = assembleSimStudy(
      study: study,
      nodes: [step(0, workcenterId: 'W')],
      parts: [
        part('p1', 'PN1', description: 'Body D S'),
        part('p2', 'PN2'),
      ],
      processTimes: {
        'p1': {'W': const Duration(hours: 2)},
        'p2': {'W': const Duration(hours: 1)},
      },
      orders: [
        order(0, 'p1', project: 'Project C'),
        order(1, 'p1', project: 'Project D'),
        order(2, 'p2'),
      ],
      taktSchedule: taktOf(3, TaktUnit.hours),
      resources: resources(),
      asOf: now,
    );

    // Passengers the engine never reads. They ride here so `saveRun` can copy
    // them into the run (§7.10) — the only moment they are still guaranteed to
    // describe the demand this run was assembled from.
    expect(built!.parts['p1']!.partNumber, 'PN1');
    expect(built.parts['p1']!.description, 'Body D S');
    expect(built.parts['p2']!.description, isNull);

    // Both orders point at the same part and its single set of process times,
    // and each says which project it is for.
    expect(built.orders.map((o) => o.partId), ['p1', 'p1', 'p2']);
    expect(built.orders.map((o) => o.customerProject), [
      'Project C',
      'Project D',
      null,
    ]);
  });

  test('a part with no time anywhere still assembles — §11 reports it', () {
    // The assembler is not the readiness panel. A part missing a process time
    // is a blocking error the panel names; here it simply arrives with an
    // empty map, and the engine leaves its orders undelivered.
    final built = assembleSimStudy(
      study: study,
      nodes: [step(0, workcenterId: 'W')],
      parts: [part('p1', 'PN1'), part('p2', 'PN2')],
      processTimes: {
        'p1': {'W': const Duration(hours: 1)},
      },
      orders: [order(0, 'p1'), order(1, 'p2')],
      taktSchedule: taktOf(1, TaktUnit.hours),
      resources: resources(),
      asOf: now,
    );

    expect(built!.parts['p2']!.processTimes, isEmpty);
    expect(built.orders, hasLength(2));
  });

  group('simWorkcenterPools — which pool a run says a workcenter ran in (§3.1)', () {
    SimStudy built({
      required List<FlowNode> nodes,
      Map<String, List<String>> pools = const {},
    }) => assembleSimStudy(
      study: study,
      nodes: nodes,
      parts: [part('p1', 'PN1')],
      processTimes: {
        'p1': {
          'W': const Duration(hours: 1),
          'pool-1': const Duration(hours: 1),
          'pool-2': const Duration(hours: 1),
        },
      },
      orders: [order(0, 'p1')],
      taktSchedule: taktOf(1, TaktUnit.hours),
      resources: resources(pools: pools),
      asOf: now,
    )!;

    test('a pool names every one of its members', () {
      final map = simWorkcenterPools([
        built(
          nodes: [step(0, poolId: 'pool-1')],
          pools: {
            'pool-1': ['L1', 'L2'],
          },
        ),
      ]);

      // Both members, under the name the reader typed — which is the whole
      // complaint: three loose machines where a pool was drawn.
      expect(map['L1']!.id, 'pool-1');
      expect(map['L1']!.name, 'CNC Lathes');
      expect(map['L2']!.id, 'pool-1');
    });

    test('a workcenter named directly is absent, not grouped under nothing', () {
      final map = simWorkcenterPools([
        built(nodes: [step(0, workcenterId: 'W')]),
      ]);

      // Absent rather than present-with-a-null-id: a workcenter that no step
      // reached through a pool has nothing to say, and a row saying "no pool"
      // would be a row the views have to skip.
      expect(map.containsKey('W'), isFalse);
    });

    test('two pools over one workcenter leave it ungrouped, naming both', () {
      // The case §7.7 makes reachable and `WorkcenterPoolMembers` allows: two
      // studies in one run, each reaching L1 through a different pool. There is
      // no correct single answer, so there is no grouping — and the names still
      // say why it is standing on its own.
      final map = simWorkcenterPools([
        built(
          nodes: [step(0, poolId: 'pool-1')],
          pools: {
            'pool-1': ['L1'],
          },
        ),
        built(
          nodes: [step(0, poolId: 'pool-2')],
          pools: {
            'pool-2': ['L1'],
          },
        ),
      ]);

      expect(map['L1']!.id, isNull);
      // Sorted, so the label cannot depend on the order the project happens to
      // list its studies in.
      expect(map['L1']!.name, 'CNC Lathes · pool-2');
    });
  });

  /// The takt rebalancing a run of like machines, as the engine gets it (§7.4).
  ///
  /// The rule is pinned in `takt_balance_test.dart`; what matters here is that
  /// assembly feeds it the run's takt and hands each step a *per part* share.
  group('a group of like machines is rebalanced (§7.4)', () {
    /// Two workcenters, both 10-hour productive days, under a 3-hour takt.
    SimStudy? twoWorkcenters({
      Map<String, String> types = const {'W': 'Cladding', 'X': 'Cladding'},
      Map<String, Map<String, Duration>> processTimes = const {
        'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
      },
      List<DemandPart>? parts,
    }) => assembleSimStudy(
      study: study,
      nodes: [step(0, workcenterId: 'W'), step(1, workcenterId: 'X')],
      parts: parts ?? [part('p1', 'PN1')],
      processTimes: processTimes,
      orders: [
        for (final (i, p) in (parts ?? [part('p1', 'PN1')]).indexed)
          order(i, p.id),
      ],
      taktSchedule: taktOf(3, TaktUnit.hours),
      resources: resources(types: types),
      asOf: now,
    );

    // The takt the fixture's schedule states, which is the key a balanced
    // figure has to be asked for by since §7.9 — an order carries the takt it
    // opened under, so a step cannot answer "what is this worth" without one.
    const takt3h = (value: 3.0, unit: TaktUnit.hours);

    test('the first fills to takt and the last takes the remainder', () {
      final built = twoWorkcenters()!;

      // Four hours of cladding at a 3-hour takt: 3 on the first, 1 on the last.
      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1, takt: takt3h),
        const Duration(hours: 3),
      );
      expect(
        built.steps.last.orderWork('p1', built.parts['p1'], batchSize: 1, takt: takt3h),
        const Duration(hours: 1),
      );
    });

    test('asked without a takt, a step is worth what was measured', () {
      // **Not a fallback nobody reaches** (§7.9): the map reads its own split
      // elsewhere, and every caller here that has no order in hand — a step
      // outside any group, a walk before a release instant exists — is asking
      // what the plant measured. A share belongs to an order, and an order
      // arrives with a takt.
      final built = twoWorkcenters()!;

      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1),
        const Duration(hours: 2),
      );
    });

    test('a takt the line never states has no split', () {
      // Keys are figures, so asking at 4 hours a line that only runs at 3 is
      // asking about a plant that does not exist. The measurement stands rather
      // than the nearest split being substituted for it.
      final built = twoWorkcenters()!;

      expect(
        built.steps.first.orderWork(
          'p1',
          built.parts['p1'],
          batchSize: 1,
          takt: (value: 4.0, unit: TaktUnit.hours),
        ),
        const Duration(hours: 2),
      );
    });

    test('the stored times are untouched — only the step carries the split', () {
      // §5.5's rule: the rule never overwrites the observation. `SimPart` is
      // what the run stores and what a reader gets back.
      final built = twoWorkcenters()!;

      expect(built.parts['p1']!.timeAt('W'), const Duration(hours: 2));
      expect(built.parts['p1']!.timeAt('X'), const Duration(hours: 2));
    });

    test('two workcenters of different types are not a group', () {
      // Which is every flow that existed before this rule, so it has to come
      // out byte for byte as it did.
      final built = twoWorkcenters(types: const {'W': 'Cladding', 'X': 'Testing'})!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1, takt: takt3h),
        const Duration(hours: 2),
      );
    });

    test('a run with no types at all balances nothing', () {
      final built = twoWorkcenters(types: const {})!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
    });

    test('two parts balance separately', () {
      // The work content being split is a part's, and two parts of one flow
      // legitimately balance differently — which is why the share is keyed by
      // part rather than folded into the step.
      final built = twoWorkcenters(
        parts: [part('p1', 'PN1'), part('p2', 'PN2')],
        processTimes: const {
          'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
          'p2': {'W': Duration(minutes: 30), 'X': Duration(minutes: 30)},
        },
      )!;

      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1, takt: takt3h),
        const Duration(hours: 3),
      );
      // One hour of work fits inside a 3-hour takt, so the first takes it all
      // and the last takes nothing.
      expect(
        built.steps.first.orderWork('p2', built.parts['p2'], batchSize: 1, takt: takt3h),
        const Duration(hours: 1),
      );
      expect(
        built.steps.last.orderWork('p2', built.parts['p2'], batchSize: 1, takt: takt3h),
        Duration.zero,
      );
    });

    test('a workcenter this part does not run on is not a member (§7.7.1)', () {
      // The engine reads the same rule as the map, so the defect had to be
      // fixed in one place — a run that put 94.3 h on a machine the part never
      // visits would have queued and costed an operation that does not exist.
      final built = twoWorkcenters(
        processTimes: const {
          'p1': {'W': Duration.zero, 'X': Duration(hours: 4)},
        },
      )!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1),
        Duration.zero,
      );
      expect(
        built.steps.last.orderWork('p1', built.parts['p1'], batchSize: 1),
        const Duration(hours: 4),
      );
    });

    test('a member whose working day nobody knows leaves the group as measured', () {
      // No day is no takt to fill to, which is not a takt of nothing: that would
      // empty the machine and hand its work to the next.
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W'), step(1, workcenterId: 'X')],
        parts: [part('p1', 'PN1')],
        processTimes: const {
          'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.hours),
        resources: resources(
          types: const {'W': 'Cladding', 'X': 'Cladding'},
          productive: const {'X': Duration(hours: 10)},
        ),
        asOf: now,
      )!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
    });

    test('a step with a takt of its own fills to that one (§6.1.1)', () {
      // What the map divides by at such a step. The run used to fill it to the
      // line's takt, and the two placed the same order differently.
      final own = step(0, workcenterId: 'W');
      Duration? firstShareAt(double value, TaktUnit? unit) => assembleSimStudy(
        study: study,
        nodes: [
          own.copyWith(
            equivalentValue: Value(value),
            equivalentUnit: Value(unit),
          ),
          step(1, workcenterId: 'X'),
        ],
        parts: [part('p1', 'PN1')],
        processTimes: const {
          'p1': {'W': Duration(hours: 8), 'X': Duration(hours: 8)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.hours),
        resources: resources(types: const {'W': 'Cladding', 'X': 'Cladding'}),
        asOf: now,
      )!.steps.first.orderWork('p1', null, batchSize: 1, takt: takt3h);

      expect(firstShareAt(2, TaktUnit.hours), const Duration(hours: 2));
      expect(firstShareAt(2, null), const Duration(hours: 2));
      // Productive days of its own workcenter, which has 10 h in one.
      expect(firstShareAt(1, TaktUnit.days), const Duration(hours: 10));
    });

    test('each batch a part is ordered in has a split of its own (#69)', () {
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W'), step(1, workcenterId: 'X')],
        parts: [part('p1', 'PN1')],
        processTimes: const {
          'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
        },
        orders: [order(0, 'p1'), order(1, 'p1', batch: 10)],
        taktSchedule: taktOf(3, TaktUnit.hours),
        resources: resources(types: const {'W': 'Cladding', 'X': 'Cladding'}),
        asOf: now,
      )!;
      List<Duration?> split(int batchSize) => [
        for (final step in built.steps)
          step.orderWork(
            'p1',
            built.parts['p1'],
            batchSize: batchSize,
            takt: takt3h,
          ),
      ];

      // 4 h and 40 h of work, and the first machine has 3 h for either.
      expect(split(1), const [Duration(hours: 3), Duration(hours: 1)]);
      expect(split(10), const [Duration(hours: 3), Duration(hours: 37)]);
    });

    test('a pinned step is honoured by the run too (§7.7.4)', () {
      // The map and the Gantt have to place work the same way, so the flag
      // cannot live only on the surface that draws it.
      final built = assembleSimStudy(
        study: study,
        nodes: [
          step(0, workcenterId: 'W', pinned: true),
          step(1, workcenterId: 'X'),
        ],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(hours: 2), 'X': const Duration(hours: 2)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.hours),
        resources: resources(types: const {'W': 'Cladding', 'X': 'Cladding'}),
        asOf: now,
      )!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
      expect(
        built.steps.first.orderWork('p1', built.parts['p1'], batchSize: 1),
        const Duration(hours: 2),
      );
    });

    test('a line that changes takt carries a split for each (§7.9)', () {
      // The round's whole point, at the assembly seam: a run spans as many
      // takts as its releases reach, so the split is resolved for every figure
      // the line states rather than for the one in force at the start.
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W'), step(1, workcenterId: 'X')],
        parts: [part('p1', 'PN1')],
        processTimes: const {
          'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: TaktScheduleSpec([
          TaktPeriodSpec(
            startDate: DateTime(2026),
            endDate: DateTime(2026, 6, 30),
            value: 3,
            unit: TaktUnit.hours,
          ),
          TaktPeriodSpec(
            startDate: DateTime(2026, 7),
            endDate: DateTime(2026, 12, 31),
            value: 5,
            unit: TaktUnit.hours,
          ),
        ]),
        resources: resources(types: const {'W': 'Cladding', 'X': 'Cladding'}),
        asOf: now,
      )!;

      // Four hours of work: 3 + 1 at the first takt, and all four on the first
      // workcenter at the second, where one takt is wider than the whole group.
      expect(
        built.steps.first.orderWork(
          'p1',
          built.parts['p1'],
          batchSize: 1,
          takt: (value: 3.0, unit: TaktUnit.hours),
        ),
        const Duration(hours: 3),
      );
      expect(
        built.steps.first.orderWork(
          'p1',
          built.parts['p1'],
          batchSize: 1,
          takt: (value: 5.0, unit: TaktUnit.hours),
        ),
        const Duration(hours: 4),
      );
      expect(
        built.steps.last.orderWork(
          'p1',
          built.parts['p1'],
          batchSize: 1,
          takt: (value: 5.0, unit: TaktUnit.hours),
        ),
        Duration.zero,
      );

      // And the cadence itself is resolved period by period, which is what the
      // engine walks instead of one interval.
      expect(built.taktPeriods, hasLength(2));
      expect(built.taktPeriods.first.interval, const Duration(hours: 3));
      expect(built.taktPeriods.last.interval, const Duration(hours: 5));
      expect(
        built.taktAt(DateTime(2026, 8, 1))?.takt,
        (value: 5.0, unit: TaktUnit.hours),
      );
    });

    test('two periods stating one figure are one key, not a change', () {
      // `TaktScheduleSpec.changeAfter` already decides that a boundary is not a
      // change where the number either side is the same, and the split is keyed
      // on the figure for that reason — so a schedule of two periods at 3 hours
      // holds one split, not two identical ones.
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, workcenterId: 'W'), step(1, workcenterId: 'X')],
        parts: [part('p1', 'PN1')],
        processTimes: const {
          'p1': {'W': Duration(hours: 2), 'X': Duration(hours: 2)},
        },
        orders: [order(0, 'p1')],
        taktSchedule: TaktScheduleSpec([
          TaktPeriodSpec(
            startDate: DateTime(2026),
            endDate: DateTime(2026, 6, 30),
            value: 3,
            unit: TaktUnit.hours,
          ),
          TaktPeriodSpec(
            startDate: DateTime(2026, 7),
            endDate: DateTime(2026, 12, 31),
            value: 3,
            unit: TaktUnit.hours,
          ),
        ]),
        resources: resources(types: const {'W': 'Cladding', 'X': 'Cladding'}),
        asOf: now,
      )!;

      expect(built.steps.first.balancedWork, hasLength(1));
    });

    test('a pool step is in no group', () {
      // Its members are interchangeable and it is one target with one queue
      // (§3.1), so "the first workcenter and the last of the same type in the
      // sequence" names nothing inside it.
      final built = assembleSimStudy(
        study: study,
        nodes: [step(0, poolId: 'pool-1'), step(1, workcenterId: 'X')],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {
            'pool-1': const Duration(hours: 2),
            'X': const Duration(hours: 2),
          },
        },
        orders: [order(0, 'p1')],
        taktSchedule: taktOf(3, TaktUnit.hours),
        resources: resources(
          pools: {
            'pool-1': ['L1'],
          },
          productive: const {
            'L1': Duration(hours: 10),
            'X': Duration(hours: 10),
          },
          types: const {'L1': 'Cladding', 'X': 'Cladding'},
        ),
        asOf: now,
      )!;

      expect(built.steps.every((s) => s.balancedWork.isEmpty), isTrue);
    });
  });

  test('stock is counted in orders of the study\'s average size (#69)', () {
    // What the map says of the same pile: 21 pieces in three orders are seven to
    // an order, so fourteen are two orders, and a 3 h takt opens one.
    final built = assembleSimStudy(
      study: study,
      nodes: [step(0, workcenterId: 'W')],
      parts: [part('p1', 'PN1'), part('p2', 'PN2')],
      processTimes: const {
        'p1': {'W': Duration(hours: 1)},
        'p2': {'W': Duration(hours: 1)},
      },
      orders: [
        order(0, 'p1'),
        order(1, 'p2', batch: 10),
        order(2, 'p2', batch: 10),
      ],
      taktSchedule: taktOf(3, TaktUnit.hours),
      resources: SimResourceContext(
        workcenterNames: const {'W': 'TRN-06'},
        poolNames: const {},
        poolMembers: const {},
        productivePerWorkingDay: const {'W': Duration(hours: 10)},
        openPerWorkingDay: const {'W': Duration(hours: 10)},
        queues: const {
          'W': SimQueue(
            targetId: 'W',
            stockMode: InventoryMode.quantity,
            stockQuantity: 14,
          ),
        },
      ),
      asOf: now,
    )!;

    expect(built.steps.single.queueStock, const Duration(hours: 6));
  });

  group('a takt period covers the whole of its last day (§7.2)', () {
    // Through the assembler *and* the engine, because the defect lived between
    // them: a period is stored as days, the engine compares instants, and each
    // half looked right on its own. So these start from the stored dates and
    // read the releases a run made.

    /// Open round the clock, so a slot falls exactly one takt after the last.
    final schedule = WorkcenterScheduleSpec([
      WorkcenterSchedulePeriodSpec(
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: const [1],
        availability: 1,
        rework: 0,
      ),
    ]);
    final workcenter = SimWorkcenter(
      id: 'W',
      name: 'CLD-10',
      schedule: schedule,
      calendar: WorkingCalendar.scheduled(
        pattern: ShiftPatternSpec(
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
        ),
        staffing: schedule,
      ),
    );

    TaktPeriodSpec period(DateTime first, DateTime last, double hours) =>
        TaktPeriodSpec(
          startDate: first,
          endDate: last,
          value: hours,
          unit: TaktUnit.hours,
        );

    /// When each order opened and at what takt, for ten orders over [periods].
    List<(DateTime?, double?)> releases(
      List<TaktPeriodSpec> periods, {
      required DateTime start,
    }) {
      final built = assembleSimStudy(
        study: study.copyWith(wipCap: const Value(null)),
        nodes: [step(0, workcenterId: 'W')],
        parts: [part('p1', 'PN1')],
        processTimes: {
          'p1': {'W': const Duration(minutes: 1)},
        },
        orders: [for (var i = 0; i < 10; i++) order(i, 'p1')],
        taktSchedule: TaktScheduleSpec(periods),
        resources: resources(),
        asOf: start,
      )!;
      final result = runSimulation(
        studies: [built],
        workcenters: {'W': workcenter},
        start: start,
      );
      return [for (final o in result.orders) (o.released, o.taktValue)];
    }

    test('every slot of the last day opens an order', () {
      final opened = releases([
        period(DateTime(2026, 8, 1), DateTime(2026, 8, 2), 6),
      ], start: DateTime(2026, 8, 1, 7));

      expect(opened, [
        (DateTime(2026, 8, 1, 7), 6.0),
        (DateTime(2026, 8, 1, 13), 6.0),
        (DateTime(2026, 8, 1, 19), 6.0),
        (DateTime(2026, 8, 2, 1), 6.0),
        (DateTime(2026, 8, 2, 7), 6.0),
        (DateTime(2026, 8, 2, 13), 6.0),
        (DateTime(2026, 8, 2, 19), 6.0),
        // 3 August is past the last period, so the line opens nothing more.
        (null, null),
        (null, null),
        (null, null),
      ]);
    });

    test('and at its own takt, up to the midnight the next one starts', () {
      final opened = releases([
        period(DateTime(2026, 8, 1), DateTime(2026, 8, 2), 6),
        period(DateTime(2026, 8, 3), DateTime(2026, 8, 31), 12),
      ], start: DateTime(2026, 8, 2));

      expect(opened.take(6), [
        (DateTime(2026, 8, 2), 6.0),
        (DateTime(2026, 8, 2, 6), 6.0),
        (DateTime(2026, 8, 2, 12), 6.0),
        (DateTime(2026, 8, 2, 18), 6.0),
        // Midnight belongs to the day it opens, so to the second period only.
        (DateTime(2026, 8, 3), 12.0),
        (DateTime(2026, 8, 3, 12), 12.0),
      ]);
    });
  });
}
