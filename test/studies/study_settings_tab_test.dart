import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/projects/application/projects_providers.dart';
import 'package:flowmap/src/features/resources/application/resources_providers.dart';
import 'package:flowmap/src/features/resources/data/resources_repository.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flowmap/src/features/studies/presentation/study_settings_tab.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The pacemaker field of Study Settings (DESIGN.md §7.2, §12.1).
///
/// The repositories are fakes that keep their rows in memory and emit on every
/// write, so a choice made here comes back to the field the way it does in the
/// app: a dropdown handed a value that is not among its items throws in a debug
/// build, and what decides that is the order these streams arrive in.
void main() {
  const automatic = 'Automatic — the busiest step';
  const lost = 'HBM-04 — no longer in this flow';
  const deleted = 'Deleted workcenter or pool — no longer in this flow';

  final now = DateTime(2026, 8);

  final project = Project(
    id: 'project-1',
    name: 'FlowMap example',
    plantId: 'plant-1',
    shiftPatternId: 'pattern-abc',
    createdAt: now,
    updatedAt: now,
    floatRedDays: 0,
    floatGreenDays: 30,
    occupationAmberPct: 85,
    occupationRedPct: 100,
  );

  Study study({String? paceSetter}) => Study(
    id: 'study-1',
    projectId: 'project-1',
    productionCellId: 'cell-1',
    productionLineId: 'line-1',
    name: 'Current state',
    includeInSimulation: true,
    startBufferDays: 0,
    paceSetterTargetId: paceSetter,
    createdAt: now,
    updatedAt: now,
  );

  Workcenter workcenter(String id, String name, {DateTime? archivedAt}) =>
      Workcenter(
        id: id,
        plantId: 'plant-1',
        name: name,
        parallelCapacity: 1,
        archivedAt: archivedAt,
        createdAt: now,
        updatedAt: now,
      );

  FlowNode step(int position, {String? workcenterId, String? poolId}) =>
      FlowNode(
        id: 'node-$position',
        studyId: 'study-1',
        position: position,
        kind: FlowNodeKind.step,
        workcenterId: workcenterId,
        poolId: poolId,
        changeoverSeconds: 0,
        inventoryUsesWorkingTime: false,
        createdAt: now,
        updatedAt: now,
      );

  final pool = WorkcenterPool(
    id: 'pool-cld',
    plantId: 'plant-1',
    name: 'Cladding pool',
    createdAt: now,
    updatedAt: now,
  );

  late _FakeStudies studies;
  late _FakeResources resources;

  /// A flow of a lathe and the cladding pool, in a plant that also has a boring
  /// mill no step of it reaches.
  setUp(() {
    studies = _FakeStudies(study(), [
      step(0, workcenterId: 'trn'),
      step(1, poolId: 'pool-cld'),
    ]);
    resources = _FakeResources(
      [workcenter('hbm', 'HBM-04'), workcenter('trn', 'TRN-06')],
      [pool],
    );
  });

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        projectProvider(
          'project-1',
        ).overrideWith((ref) => Stream.value(project)),
        plantLinesProvider(
          'plant-1',
        ).overrideWith((ref) => Stream.value(const <PlantLine>[])),
        studiesRepositoryProvider.overrideWith((ref) => studies),
        resourcesRepositoryProvider.overrideWith((ref) => resources),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => switch (ref
                .watch(studyProvider('study-1'))
                .value) {
              final study? => StudySettingsTab(project: project, study: study),
              null => const SizedBox.shrink(),
            },
          ),
        ),
      ),
    ),
  );

  Future<void> pump(WidgetTester tester) async {
    await mount(tester);
    await tester.pumpAndSettle();
  }

  Finder field() => find.byType(DropdownButtonFormField<String?>);
  Finder shown(String text) =>
      find.descendant(of: field(), matching: find.text(text)).hitTestable();

  Future<void> choose(WidgetTester tester, String text) async {
    await tester.tap(field());
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// The menu's entries, in order.
  List<String?> choices(WidgetTester tester) => [
    for (final item
        in tester
            .widget<DropdownButton<String?>>(
              find.byType(DropdownButton<String?>),
            )
            .items!)
      (item.child as Text).data,
  ];

  testWidgets('a pacemaker no step reaches is named, and marked', (
    tester,
  ) async {
    studies.study = study(paceSetter: 'hbm');
    await pump(tester);

    expect(tester.takeException(), isNull);
    expect(shown(lost), findsOne);
    expect(shown(automatic), findsNothing);
  });

  testWidgets('one whose workcenter was deleted says so without a name', (
    tester,
  ) async {
    studies.study = study(paceSetter: 'gone');
    await pump(tester);

    expect(tester.takeException(), isNull);
    expect(shown(deleted), findsOne);
  });

  testWidgets('and so does one deleted while a step still points at it', (
    tester,
  ) async {
    // The workcenter's row goes first and the step it unbinds follows, so for a
    // frame the flow reaches something the plant no longer has.
    studies.study = study(paceSetter: 'trn');
    await pump(tester);
    expect(shown('TRN-06'), findsOne);

    resources.workcenters = [workcenter('hbm', 'HBM-04')];
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(shown(deleted), findsOne);
  });

  testWidgets('an archived one is still named', (tester) async {
    // Archiving hides a row from the lists and changes nothing about the run
    // (§3), so a step still pointing at it is still the pacemaker.
    resources
      ..workcenters = [
        workcenter('hbm', 'HBM-04', archivedAt: now),
        workcenter('trn', 'TRN-06', archivedAt: now),
      ]
      ..pools = [pool.copyWith(archivedAt: Value(now))];

    for (final (target, text) in [
      ('trn', 'TRN-06'),
      ('pool-cld', 'Cladding pool (Workcenter pool)'),
      ('hbm', lost),
    ]) {
      studies.study = study(paceSetter: target);
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(shown(text), findsOne);
    }
  });

  testWidgets('one in the flow carries no mark, and the list is the flow', (
    tester,
  ) async {
    // Offering a target no step reaches would offer a pacemaker the run ignores.
    studies.study = study(paceSetter: 'trn');
    await pump(tester);

    expect(shown('TRN-06'), findsOne);
    expect(choices(tester), [
      automatic,
      'TRN-06',
      'Cladding pool (Workcenter pool)',
    ]);
  });

  testWidgets('nothing is said until the flow and the plant have been read', (
    tester,
  ) async {
    // Each of the three has to be waited for: a field drawn without one would
    // call a good choice lost, or deleted, for as long as the read takes.
    studies.study = study(paceSetter: 'trn');
    for (final (held, hold) in [
      ('nothing', () {}),
      ('the flow', () => studies.holdNodes = true),
      ('the workcenters', () => resources.holdWorkcenters = true),
      ('the pools', () => resources.holdPools = true),
    ]) {
      hold();
      await mount(tester);
      // A spinner never settles, so by a count of frames: enough for the field
      // to be there when nothing is held.
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }

      final waiting = held != 'nothing';
      expect(
        find.byType(CircularProgressIndicator),
        waiting ? findsOne : findsNothing,
        reason: 'holding $held',
      );
      expect(
        field(),
        waiting ? findsNothing : findsOne,
        reason: 'holding $held',
      );

      studies.holdNodes = false;
      resources
        ..holdWorkcenters = false
        ..holdPools = false;
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('editing another field keeps the lost choice', (tester) async {
    studies.study = study(paceSetter: 'hbm');
    await pump(tester);

    for (final (label, text) in [
      ('Name', 'Future state'),
      ('Start buffer (calendar days)', '7'),
      ('WIP cap', '3'),
    ]) {
      await tester.enterText(find.widgetWithText(TextField, label), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    expect(studies.study.name, 'Future state');
    expect(studies.study.startBufferDays, 7);
    expect(studies.study.wipCap, 3);
    expect(studies.study.paceSetterTargetId, 'hbm');
    expect(shown(lost), findsOne);
  });

  testWidgets('choosing Automatic replaces it', (tester) async {
    studies.study = study(paceSetter: 'hbm');
    await pump(tester);
    await choose(tester, automatic);

    expect(tester.takeException(), isNull);
    expect(studies.study.paceSetterTargetId, isNull);
    expect(shown(automatic), findsOne);
    expect(choices(tester), isNot(contains(lost)));
  });

  testWidgets('and so does choosing another target', (tester) async {
    studies.study = study(paceSetter: 'hbm');
    await pump(tester);
    await choose(tester, 'Cladding pool (Workcenter pool)');

    expect(tester.takeException(), isNull);
    expect(studies.study.paceSetterTargetId, 'pool-cld');
    expect(shown('Cladding pool (Workcenter pool)'), findsOne);
    expect(choices(tester), isNot(contains(lost)));
  });

  testWidgets('the mark comes and goes with the step', (tester) async {
    studies
      ..study = study(paceSetter: 'hbm')
      ..nodes = [step(0, workcenterId: 'trn'), step(1, workcenterId: 'hbm')];
    await pump(tester);
    expect(shown('HBM-04'), findsOne);

    studies.nodes = [step(0, workcenterId: 'trn')];
    await tester.pumpAndSettle();
    expect(shown(lost), findsOne);

    studies.nodes = [
      step(0, workcenterId: 'trn'),
      step(1, workcenterId: 'hbm'),
    ];
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(shown('HBM-04'), findsOne);
  });
}

/// A value that says so when it is set, and answers a new listener with where
/// it stands — what a Drift query stream does.
class _Watched<T> {
  _Watched(this._value);

  T _value;
  final _changes = StreamController<T>.broadcast();

  T get value => _value;
  set value(T next) {
    _value = next;
    _changes.add(next);
  }

  Stream<T> watch() async* {
    yield _value;
    yield* _changes.stream;
  }
}

/// A query the database has not answered yet.
Stream<T> _unanswered<T>() => StreamController<T>().stream;

class _FakeStudies implements StudiesRepository {
  _FakeStudies(Study study, List<FlowNode> nodes)
    : _study = _Watched(study),
      _nodes = _Watched(nodes);

  final _Watched<Study> _study;
  final _Watched<List<FlowNode>> _nodes;

  /// Leaves the flow unread, as it is until the database answers.
  bool holdNodes = false;

  Study get study => _study.value;
  set study(Study next) => _study.value = next;
  set nodes(List<FlowNode> next) => _nodes.value = next;

  @override
  Stream<Study?> watchStudy(String id) => _study.watch();

  @override
  Stream<List<FlowNode>> watchNodes(String studyId) =>
      holdNodes ? _unanswered() : _nodes.watch();

  @override
  Future<void> updateStudy(
    String id, {
    required String name,
    String? supplierName,
    String? customerName,
    int? wipCap,
    int? startBufferDays,
    String? paceSetterTargetId,
    bool paceSetterGiven = false,
    String? notes,
  }) async => study = study.copyWith(
    name: name,
    wipCap: Value(wipCap),
    startBufferDays: startBufferDays,
    paceSetterTargetId: paceSetterGiven
        ? Value(paceSetterTargetId)
        : const Value.absent(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

class _FakeResources implements ResourcesRepository {
  _FakeResources(List<Workcenter> workcenters, List<WorkcenterPool> pools)
    : _workcenters = _Watched(workcenters),
      _pools = _Watched(pools);

  final _Watched<List<Workcenter>> _workcenters;
  final _Watched<List<WorkcenterPool>> _pools;

  bool holdWorkcenters = false;
  bool holdPools = false;

  set workcenters(List<Workcenter> next) => _workcenters.value = next;
  set pools(List<WorkcenterPool> next) => _pools.value = next;

  @override
  Stream<List<Workcenter>> watchWorkcenters(
    String plantId, {
    bool includeArchived = false,
  }) => holdWorkcenters
      ? _unanswered()
      : _workcenters.watch().map(
          (rows) => [
            for (final row in rows)
              if (includeArchived || row.archivedAt == null) row,
          ],
        );

  @override
  Stream<List<WorkcenterPool>> watchPools(
    String plantId, {
    bool includeArchived = false,
  }) => holdPools
      ? _unanswered()
      : _pools.watch().map(
          (rows) => [
            for (final row in rows)
              if (includeArchived || row.archivedAt == null) row,
          ],
        );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}
