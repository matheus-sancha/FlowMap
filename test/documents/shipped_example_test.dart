import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flowmap/src/app/drop_files.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The example every drop carries, opened the way *Open the example* opens it.
///
/// **The file is frozen, and anonymised.** It began as the developer's own plant
/// and was rewritten once, by hand and outside the repository, so that nothing
/// in a public zip names a real part, customer or site (2.1.4). There is no tool
/// that rebuilds it: to change it, open it in FlowMap and Save As. So this test
/// is the only thing standing between a schema change and a first screen whose
/// one inviting button opens nothing — `package_windows.ps1` copies the file
/// without reading it.
void main() {
  test('the shipped example opens clean and runs on arrival', () async {
    final file = File(p.join('tool', 'drop', exampleFileName));
    expect(file.existsSync(), isTrue, reason: 'the drop copies this file');

    final document = FlowmapDocument.read(file.readAsBytesSync());
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DocumentStore(db);
    await store.load(document);
    expect(await store.checkIntegrity(), isEmpty);

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final projectId = document.project['projects']!.single['id']! as String;
    final input = await container
        .read(simulationRepositoryProvider)
        .assembleRun(projectId);
    expect(
      input.canRun,
      isTrue,
      reason: [
        for (final study in input.readiness)
          if (!study.isReady) '${study.name}: ${study.problems}',
      ].join('\n'),
    );

    final result = runSimulation(
      studies: input.studies,
      workcenters: input.workcenters,
      scheduledWorkcenters: input.scheduledWorkcenters,
      scheduleHorizon: input.scheduleHorizon,
    );
    expect(result.orders, hasLength(document.project['demand_orders']!.length));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('opening the shipped example is one transaction', () async {
    final dir = Directory.systemTemp.createTempSync('flowmap_example');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, exampleFileName);
    File(p.join('tool', 'drop', exampleFileName)).copySync(path);
    final writes = _CountedWrites();
    final db = AppDatabase(NativeDatabase.memory().interceptWith(writes));
    addTearDown(db.close);
    await db.customSelect('SELECT 1').get();
    writes
      ..transactions = 0
      ..outside.clear();

    final session = await DocumentSession.open(
      path,
      db: db,
      user: 'u',
      machine: 'm',
    );
    addTearDown(session!.close);

    expect(writes.transactions, 1);
    expect(writes.outside, isEmpty, reason: 'each of these is a transaction as well');
  });
}

/// Counts the transactions begun, and keeps what was written outside one.
class _CountedWrites extends QueryInterceptor {
  int transactions = 0;
  final outside = <String>[];

  void _note(QueryExecutor executor, String statement) {
    if (executor is! TransactionExecutor) outside.add(statement);
  }

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    transactions++;
    return super.beginTransaction(parent);
  }

  @override
  Future<void> runBatched(QueryExecutor executor, BatchedStatements batch) {
    for (final sql in batch.statements) {
      _note(executor, sql);
    }
    return super.runBatched(executor, batch);
  }

  @override
  Future<void> runCustom(QueryExecutor executor, String sql, List<Object?> a) {
    _note(executor, sql);
    return super.runCustom(executor, sql, a);
  }

  @override
  Future<int> runInsert(QueryExecutor executor, String sql, List<Object?> a) {
    _note(executor, sql);
    return super.runInsert(executor, sql, a);
  }
}
