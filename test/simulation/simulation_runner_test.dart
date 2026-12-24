import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flowmap/src/app/drop_files.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';
import 'package:flowmap/src/features/simulation/data/stored_run.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'run_dump.dart';

/// Pressing Simulate, and what it leaves behind (DESIGN.md §7.10), on the example
/// every drop carries.
///
/// A real database and a real isolate: what is being asked is what reaches the
/// disk and how often, which no stand-in would know.
void main() {
  late _Statements statements;
  late AppDatabase db;
  late ProviderContainer container;
  late String projectId;

  setUp(() async {
    statements = _Statements();
    db = AppDatabase(NativeDatabase.memory().interceptWith(statements));
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final document = FlowmapDocument.read(
      File(p.join('tool', 'drop', exampleFileName)).readAsBytesSync(),
    );
    await DocumentStore(db).load(document);
    projectId = document.project['projects']!.single['id']! as String;
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Presses Simulate the way the app does: with the tab open, and once what it
  /// needs has loaded.
  Future<StoredRun> simulate() async {
    container
      ..listen(simulationRunnerProvider(projectId), (_, _) {})
      ..listen(simRunInputProvider(projectId), (_, _) {});
    while (!(await container.read(
      simRunInputProvider(projectId).future,
    )).canRun) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await container.read(simulationRunnerProvider(projectId).notifier).run();
    return container.read(simulationRunnerProvider(projectId)).value!;
  }

  /// Waits for the list of runs to show [runId], and for the runner that watches
  /// it to have answered.
  Future<StoredRun?> settled(String runId) async {
    while (container
            .read(projectRunsProvider(projectId))
            .value
            ?.firstOrNull
            ?.run
            .id !=
        runId) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return container.read(simulationRunnerProvider(projectId).future);
  }

  test('Simulate writes the run once and does not read it back', () async {
    final run = await simulate();
    final afterTheList = await settled(run.id);

    expect(run.result.steps, isNotEmpty);
    expect(afterTheList, same(run), reason: 'the list names the run it made');
    expect(statements.written('simulation_run_steps'), 1);
    expect(statements.read('simulation_run_steps'), 0);
    expect(statements.read('simulation_run_workcenter_months'), 0);

    // And it shows what opening the same run tomorrow will.
    final reloaded = await SimulationRunsRepository(db).loadRun(run.id);
    expect(dumpRun(run), dumpRun(reloaded!));
  });

  test('a run made since is read, not mistaken for the one made here', () async {
    final made = await simulate();
    await settled(made.id);

    // Straight to the repository, as another window on the same file would, and
    // dated later: the list is to the second and ties break by id.
    final other = await SimulationRunsRepository(db).saveRun(
      projectId: projectId,
      result: SimRunResult(
        start: DateTime(2026, 8),
        end: DateTime(2026, 9),
        guard: DateTime(2026, 9),
        steps: const [],
        orders: const [],
        emptySlots: const [],
        busyByWorkcenter: const {},
        openByWorkcenter: const {},
      ),
      studies: const [],
      workcenters: const {},
    );
    await (db.update(
      db.simulationRuns,
    )..where((r) => r.id.equals(other))).write(
      SimulationRunsCompanion(
        createdAt: Value(DateTime.now().add(const Duration(hours: 1))),
      ),
    );

    expect((await settled(other))!.id, other);

    // And back to the one made here when that run is deleted.
    await container
        .read(simulationRunnerProvider(projectId).notifier)
        .delete(other);
    expect((await settled(made.id))!.id, made.id);
  });

  test('the example is stored as the engine reported it', () async {
    final input = await container
        .read(simulationRepositoryProvider)
        .assembleRun(projectId);
    final workcenters = {...input.workcenters, ...input.scheduledWorkcenters};
    final result = runSimulation(
      studies: input.studies,
      workcenters: input.workcenters,
      scheduledWorkcenters: input.scheduledWorkcenters,
      scheduleHorizon: input.scheduleHorizon,
    );

    final runs = SimulationRunsRepository(db);
    final runId = await runs.saveRun(
      projectId: projectId,
      result: result,
      studies: input.studies,
      workcenters: workcenters,
    );
    final stored = (await runs.loadRun(runId))!;

    // The engine lists what happened in the order it happened and a stored run
    // by key, so the two are held against each other as sets of rows. It also
    // names only the workcenters that were busy, where a stored run says zero.
    final engine = dumpResult(result);
    final zero = {
      for (final id in result.openByWorkcenter.keys) id: Duration.zero,
    };
    expect(
      _byKey(dumpResult(stored.result)),
      _byKey({
        ...engine,
        'busy': {...zero, ...result.busyByWorkcenter},
        'blocked': {...zero, ...result.blockedByWorkcenter},
      }),
    );

    // What the result does not name: whose each figure is.
    final orders = {
      for (final study in input.studies)
        for (final order in study.orders) order.id: (study, order),
    };
    final rows = stored.plan.whereType<ProductionPlanRow>().toList();
    expect(rows, hasLength(orders.length));
    expect(result.theoreticalByOrder, isNotEmpty);
    for (final row in rows) {
      final (study, order) = orders[row.outcome.orderId]!;
      final part = study.parts[order.partId]!;
      expect(row.partNumber, part.partNumber);
      expect(row.partDescription, part.description);
      expect(row.customerProject, order.customerProject);
      expect(row.batchNumber, order.batchNumber);
      expect(row.batchSize, order.batchSize);
      expect(row.materialDate, order.materialDate);
      expect(
        row.theoreticalLeadTime?.inSeconds,
        result.theoreticalByOrder[order.id]?.inSeconds,
      );
    }
    for (final row in stored.metrics.workcenters) {
      final workcenter = workcenters[row.workcenterId]!;
      expect(row.name, workcenter.name);
      expect(row.typeName, workcenter.typeName);
    }
    expect(
      stored.studies.map((study) => study.name),
      unorderedEquals(input.studies.map((study) => study.name)),
    );
  });
}

/// [dump] with every list of rows sorted and every time cut to the second, which
/// is what the database keeps.
Object? _byKey(Object? dump) => switch (dump) {
  final Map<Object?, Object?> map => {
    for (final entry in map.entries) _byKey(entry.key): _byKey(entry.value),
  },
  final List<Object?> list when list.isNotEmpty && list.first is List => [
    for (final row in list) (row! as List<Object?>).map(_byKey).toList(),
  ]..sort((a, b) => '$a'.compareTo('$b')),
  final DateTime t => t.millisecondsSinceEpoch ~/ 1000,
  final Duration d => d.inSeconds,
  _ => dump,
};

/// The SQL that reached the database.
class _Statements extends QueryInterceptor {
  final List<String> _selects = [];
  final List<String> _batches = [];

  int read(String table) => _count(_selects, table);

  /// How many times rows were written to [table], however many each time.
  int written(String table) => _count(_batches, table);

  static int _count(List<String> statements, String table) =>
      statements.where((sql) => sql.contains('"$table"')).length;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    _selects.add(statement);
    return super.runSelect(executor, statement, args);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) {
    _batches.addAll(statements.statements);
    return super.runBatched(executor, statements);
  }
}
