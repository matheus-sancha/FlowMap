import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/demand/application/demand_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
import 'package:flowmap/src/features/projects/application/projects_providers.dart';
import 'package:flowmap/src/features/resources/application/resources_providers.dart';
import 'package:flowmap/src/features/schedules/application/schedules_providers.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stored_plant.dart';

/// Something the map watches, which a test can change.
///
/// In the place of a Drift stream, which leaves a timer pending when a widget
/// test ends (§16.5).
class Watched<T> {
  Watched(this._value);

  T _value;
  final _changes = StreamController<T>.broadcast(sync: true);

  T get value => _value;
  set value(T next) => _changes.add(_value = next);

  Stream<T> get stream => Stream.multi((listener) {
    listener.add(_value);
    final changes = _changes.stream.listen(listener.add);
    listener.onCancel = changes.cancel;
  });
}

/// What an edit redraws on the Flow tab, and that whatever it moves is redrawn
/// (DESIGN.md §16.25).
///
/// Every part of the map watches its own figures. So there is a test here for each
/// part being left alone, and one for each figure reaching the part that shows it.
void main() {
  late Study study;
  late List<String> steps;
  late String partId;

  late Watched<Study?> studyRow;
  late Watched<List<FlowNode>> nodes;
  late Watched<Map<String, ProjectQueue>> queues;
  late Watched<Map<String, Map<String, Duration>>> times;
  late Watched<List<DemandOrder>> orders;
  late List<Override> overrides;

  // The rows of a stored plant, read before the widgets are pumped.
  setUp(() async {
    final plant = await StoredPlant.create();
    await plant.queues.saveQueue(
      projectId: plant.projectId,
      targetId: plant.cld01,
      rule: DispatchRule.fifo,
      stockMode: InventoryMode.quantity,
      stockQuantity: 6,
    );
    await plant.studies.setFlowEnd(
      plant.studyId,
      inbound: true,
      name: 'Supplier 2',
      stock: 31,
    );
    final open = plant.open();
    final map = OpenMap(open, plant.studyId);
    open
      ..listen(processTimesProvider(plant.studyId), (_, _) {})
      ..listen(demandPartsProvider(plant.studyId), (_, _) {});
    await map.settled(plant.selects);
    final line = (projectId: plant.projectId, productionLineId: plant.line1);

    study = open.read(studyProvider(plant.studyId)).value!;
    steps = plant.steps;
    partId = plant.partId;
    studyRow = Watched(study);
    nodes = Watched(open.read(flowNodesProvider(plant.studyId)).value!);
    queues = Watched(open.read(projectQueuesProvider(plant.projectId)).value!);
    times = Watched(open.read(processTimesProvider(plant.studyId)).value!);
    orders = Watched(open.read(demandOrdersProvider(plant.studyId)).value!);
    Stream<T> same<T>(AsyncValue<T> read) => Stream.value(read.requireValue);
    final project = open.read(projectProvider(plant.projectId));
    final calendars = open.read(projectCalendarsProvider(plant.projectId));
    final workcenters = open.read(workcentersProvider(plant.plantId));
    final pools = open.read(poolsProvider(plant.plantId));
    final members = open.read(poolMembershipProvider(plant.plantId));
    final types = open.read(workcenterTypesProvider);
    final paced = open.read(labourPacedTypeIdsProvider);
    final takt = open.read(taktPeriodsProvider(line));
    final parts = open.read(demandPartsProvider(plant.studyId));
    overrides = [
      studyProvider(plant.studyId).overrideWith((ref) => studyRow.stream),
      flowNodesProvider(plant.studyId).overrideWith((ref) => nodes.stream),
      projectQueuesProvider(
        plant.projectId,
      ).overrideWith((ref) => queues.stream),
      processTimesProvider(plant.studyId).overrideWith((ref) => times.stream),
      demandOrdersProvider(plant.studyId).overrideWith((ref) => orders.stream),
      projectProvider(plant.projectId).overrideWith((ref) => same(project)),
      projectCalendarsProvider(plant.projectId).overrideWithValue(calendars),
      workcentersProvider(
        plant.plantId,
      ).overrideWith((ref) => same(workcenters)),
      poolsProvider(plant.plantId).overrideWith((ref) => same(pools)),
      poolMembershipProvider(
        plant.plantId,
      ).overrideWith((ref) => same(members)),
      workcenterTypesProvider.overrideWith((ref) => same(types)),
      labourPacedTypeIdsProvider.overrideWith((ref) => same(paced)),
      taktPeriodsProvider(line).overrideWith((ref) => same(takt)),
      demandPartsProvider(plant.studyId).overrideWith((ref) => same(parts)),
    ];
    open.dispose();
    await plant.db.close();
  });

  /// The parts of the map redrawn since the last time this was asked, by the name
  /// of their widget, and for a box or a queue the step it is of.
  final redrawn = <String>[];

  Future<ProviderContainer> pump(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: FlowTab(study: study)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FlowTab)),
    );
    // August 2026, which the plant is staffed for whenever this is run.
    final period = container.read(viewedPeriodProvider(study.id).notifier);
    while (container
        .read(viewedPeriodProvider(study.id))
        .anchor
        .isAfter(DateTime(2026, 8))) {
      period.previous();
    }
    await tester.pumpAndSettle();

    debugOnRebuildDirtyWidget = (element, _) {
      final widget = element.widget;
      switch ('${widget.runtimeType}') {
        case final part && ('_StepBox' || '_QueueNode'):
          final id = (widget as dynamic).nodeId as String;
          redrawn.add('$part ${steps.indexOf(id)}');
        case final part && '_RungLabel':
          redrawn.add('$part ${(widget as dynamic).rung}');
        case final part &&
            ('FlowTab' ||
                '_Canvas' ||
                '_Link' ||
                '_EndStock' ||
                '_FlowFigures'):
          redrawn.add(part);
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    redrawn.clear();
    return container;
  }

  /// Which of them [edit] redraws, each named as often as it was built.
  Future<List<String>> redrawnBy(
    WidgetTester tester,
    void Function() edit,
  ) async {
    redrawn.clear();
    edit();
    await tester.pumpAndSettle();
    return [...redrawn]..sort();
  }

  /// The step at [index] with [change] made to it.
  void editStep(int index, FlowNode Function(FlowNode step) change) =>
      nodes.value = [
        for (final (i, step) in nodes.value.indexed)
          i == index ? change(step) : step,
      ];

  Finder box(int index) => find.byWidgetPredicate(
    (widget) =>
        '${widget.runtimeType}' == '_StepBox' &&
        (widget as dynamic).nodeId == steps[index],
  );

  Finder within(Finder part, String text) =>
      find.descendant(of: part, matching: find.textContaining(text));

  Matrix4 zoom(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!
      .value
      .clone();

  group('an edit redraws', () {
    testWidgets('one box, its rung and the figures, for one step', (
      tester,
    ) async {
      await pump(tester);
      final by = await redrawnBy(
        tester,
        () => editStep(
          1,
          (step) => step.copyWith(
            equivalentValue: const Value(3),
            equivalentUnit: const Value(TaktUnit.hours),
          ),
        ),
      );
      // Rung 0 is the inbound pile, and each step has two: its wait, its work.
      expect(by, ['_FlowFigures', '_RungLabel 4', '_StepBox 1']);
      expect(within(box(1), '03:00:00'), findsWidgets);
    });

    testWidgets('no box for a queue counted again', (tester) async {
      await pump(tester);
      final row = queues.value.values.single;
      final by = await redrawnBy(
        tester,
        () => queues.value = {
          row.targetId: row.copyWith(stockQuantity: const Value(17)),
        },
      );
      expect(by, contains('_QueueNode 0'));
      expect(by, isNot(contains('_Canvas')));
      expect(by, isNot(contains('_StepBox 1')));
      expect(find.text('17'), findsOneWidget);
    });

    testWidgets('nothing for a study only touched', (tester) async {
      await pump(tester);
      final by = await redrawnBy(tester, () => nodes.value = [...nodes.value]);
      // The figures are read off the map as a whole.
      expect(by, ['_FlowFigures']);
    });
  });

  group('what it moves is on screen:', () {
    testWidgets('the note on a box', (tester) async {
      await pump(tester);
      await redrawnBy(
        tester,
        () => editStep(2, (s) => s.copyWith(notes: const Value('Two passes'))),
      );
      expect(find.byTooltip('Two passes'), findsOneWidget);
    });

    testWidgets('what the two ends are called', (tester) async {
      await pump(tester);
      expect(find.text('Supplier 2'), findsOneWidget);
      await redrawnBy(
        tester,
        () => studyRow.value = study.copyWith(
          supplierName: const Value('Supplier 1'),
          customerName: const Value('Assembly'),
        ),
      );
      expect(find.text('Supplier 1'), findsOneWidget);
      expect(find.text('Assembly'), findsOneWidget);
    });

    testWidgets('the pile at an end, and one that was not there', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('31'), findsOneWidget);
      await redrawnBy(
        tester,
        () => studyRow.value = study.copyWith(
          inboundStock: const Value(32),
          outboundStock: const Value(44),
        ),
      );
      expect(find.text('32'), findsOneWidget);
      expect(find.text('44'), findsOneWidget);
    });

    testWidgets('a queue where there was no target', (tester) async {
      final target = nodes.value[1].workcenterId;
      editStep(1, (step) => step.copyWith(workcenterId: const Value(null)));
      await pump(tester);
      expect(find.byTooltip(RegExp('· HBM-01')), findsNothing);
      await redrawnBy(
        tester,
        () => editStep(1, (step) => step.copyWith(workcenterId: Value(target))),
      );
      expect(find.byTooltip(RegExp('· HBM-01')), findsOneWidget);
    });

    testWidgets('how busy a workcenter is', (tester) async {
      await pump(tester);
      expect(within(box(0), '%'), findsWidgets);
      final before = tester
          .widgetList<Text>(within(box(0), '%'))
          .map((t) => t.data)
          .toList();
      final by = await redrawnBy(
        tester,
        () => times.value = {
          partId: {
            ...times.value[partId]!,
            steps.first: const Duration(hours: 90),
          },
        },
      );
      final after = tester
          .widgetList<Text>(within(box(0), '%'))
          .map((t) => t.data)
          .toList();
      expect(after, isNot(before));
      // Under the flow equivalent a process time is on no box but as this.
      expect(by, contains('_StepBox 0'));
      expect(by, isNot(contains('_StepBox 1')));
      expect(by, isNot(contains('_Canvas')));
    });

    testWidgets('steps in another order', (tester) async {
      await pump(tester);
      expect(
        tester.getCenter(box(0)).dx,
        lessThan(tester.getCenter(box(1)).dx),
      );
      await redrawnBy(tester, () {
        final [first, second, third] = nodes.value;
        nodes.value = [
          second.copyWith(position: 0),
          first.copyWith(position: 1),
          third,
        ];
      });
      expect(
        tester.getCenter(box(0)).dx,
        greaterThan(tester.getCenter(box(1)).dx),
      );
      expect(within(box(0), 'CLD-01'), findsWidgets);
      expect(within(box(1), 'HBM-01'), findsWidgets);
    });

    testWidgets('a step gone', (tester) async {
      await pump(tester);
      await redrawnBy(tester, () => nodes.value = nodes.value.sublist(0, 2));
      expect(box(1), findsOneWidget);
      expect(box(2), findsNothing);
    });

    testWidgets('a study gone, and back', (tester) async {
      await pump(tester);
      await redrawnBy(tester, () => studyRow.value = null);
      expect(box(0), findsNothing);
      await redrawnBy(tester, () => studyRow.value = study);
      expect(box(0), findsOneWidget);
    });
  });

  testWidgets('an edit leaves the view where it was zoomed to', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    final zoomed = zoom(tester);
    expect(zoomed.getMaxScaleOnAxis(), greaterThan(1));

    await redrawnBy(
      tester,
      () => editStep(1, (step) => step.copyWith(setupValue: const Value(4))),
    );
    expect(zoom(tester), zoomed);
  });

  for (final (from, target) in [
    ('a box', () => within(box(0), 'CLD-01')),
    ('its queue', () => find.byTooltip(RegExp('FIFO · CLD-01'))),
  ]) {
    testWidgets('the dialog of $from opens on the queue as it is now', (
      tester,
    ) async {
      await pump(tester);
      final row = queues.value.values.single;
      // A capacity the map does not draw, so nothing but the dialog can show it.
      await redrawnBy(
        tester,
        () => queues.value = {
          row.targetId: row.copyWith(capacity: const Value(73)),
        },
      );

      await tester.tap(target().first);
      await tester.pumpAndSettle();

      expect(find.text('73'), findsOneWidget);
    });
  }
}
