import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:drift/drift.dart' show CustomExpression, OrderingTerm, Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/application/templates_providers.dart';
import 'package:flowmap/src/features/documents/data/flow_template.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_step_view.dart';
import 'package:flowmap/src/features/flow/application/open_step.dart';
import 'package:flowmap/src/features/flow/presentation/step_fields.dart';
import 'package:flowmap/src/features/flow/presentation/step_panel.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../app/shell_app.dart';

/// The panel under the example's own flow: how it is opened, moved along and
/// left, and what it does to the map above it (DESIGN.md §12.2).
///
/// Its fields are in `step_panel_test.dart`, and the room it has in the smallest
/// window in `test/app/smallest_window_flow_test.dart`.
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  final map = find.byType(InteractiveViewer);
  final panel = find.byType(StepPanel);
  Finder part(String name) => find.descendant(
    of: map,
    matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == name),
  );
  Finder box(int step) => part('_StepBox').at(step);
  Finder inPanel(Finder what) => find.descendant(of: panel, matching: what);

  Finder field(String label) => find.descendant(
    of: find.ancestor(
      of: inPanel(find.text(label)),
      matching: find.byType(NamedField),
    ),
    matching: find.byType(TextField),
  );

  List<FlowStepView> steps([int study = 0]) =>
      app.container.read(flowViewProvider(app.studies[study].id)).value!.nodes;
  List<String> titles([int study = 0]) => [
    for (final step in steps(study)) step.title,
  ];

  /// Opens a study's flow in October 2026, which the example has demand for.
  Future<void> open(
    WidgetTester tester, {
    int study = 0,
    ThemeMode theme = ThemeMode.light,
  }) async {
    final id = app.studies[study].id;
    await app.pump(
      tester,
      location: '/projects/${app.projectId}/studies/$id/flow',
      theme: theme,
    );
    final period = app.container.read(viewedPeriodProvider(id).notifier);
    while (app.container
        .read(viewedPeriodProvider(id))
        .anchor
        .isAfter(DateTime(2026, 10))) {
      period.previous();
    }
    await app.settle(tester);
  }

  /// The panel's own title, which is the step it is on.
  void expectOn(String title) => expect(
    inPanel(
          find.byWidgetPredicate(
            (w) => w is Semantics && (w.properties.header ?? false),
          ),
        ).evaluate().isNotEmpty &&
        inPanel(find.text(title)).evaluate().isNotEmpty,
    isTrue,
    reason: 'the panel is not on $title',
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  TransformationController viewOf(WidgetTester tester) =>
      tester.widget<InteractiveViewer>(map).transformationController!;

  /// What is stored of every step and every queue.
  Future<List<Object>> stored() async => [
    ...await app.db.select(app.db.flowNodes).get(),
    ...await app.db.select(app.db.projectQueues).get(),
  ];

  testWidgets('a click on a box opens the panel, and the map still moves', (
    tester,
  ) async {
    await open(tester);
    final barriers = find.byType(ModalBarrier, skipOffstage: false);
    final routes = barriers.evaluate().length;
    final before = tester.getRect(map);

    await app.tap(tester, box(1));

    expectOn('HTR-01');
    expect(inPanel(find.text('Step 2 of 7, Heat Treatment')), findsOneWidget);
    // Not a route: nothing was pushed over the screen.
    expect(barriers.evaluate(), hasLength(routes));
    expect(
      Navigator.of(tester.element(panel), rootNavigator: true).canPop(),
      isFalse,
    );
    // It took its room from the map, which is all still above it.
    expect(tester.getRect(map).bottom, lessThan(before.bottom));
    expect(tester.getRect(map).bottom, tester.getRect(panel).top);

    final controller = viewOf(tester);
    Offset at() => Offset(
      controller.value.getTranslation().x,
      controller.value.getTranslation().y,
    );
    double zoom() => controller.value.getMaxScaleOnAxis();

    // Panned, by a drag that starts on empty canvas.
    final pan = at();
    await tester.dragFrom(
      tester.getRect(map).topCenter + const Offset(0, 16),
      const Offset(-60, 20),
    );
    await app.settle(tester);
    expect(at(), isNot(pan));

    // Zoomed, by the wheel and by the button.
    final scale = zoom();
    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(box(3)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -40)));
    await app.settle(tester);
    expect(zoom(), greaterThan(scale));
    final wheeled = zoom();
    await app.tap(tester, find.byTooltip(l10n.flowZoomIn));
    expect(zoom(), greaterThan(wheeled));

    expectOn('HTR-01');
  });

  testWidgets('a queue on the map opens the panel of its step', (tester) async {
    await open(tester);
    await app.tap(tester, part('_QueueNode').at(1));
    expectOn('HTR-01');
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('the open box alone has its title bar inverted, '
        '${theme.name}', (tester) async {
      await open(tester, theme: theme);
      final scheme = Theme.of(tester.element(map)).colorScheme;

      /// The boxes whose title bar is ink with the ground written on it.
      List<int> inverted() => [
        for (var i = 0; i < 7; i++)
          if (tester
                  .widgetList<Container>(
                    find.descendant(
                      of: box(i),
                      matching: find.byType(Container),
                    ),
                  )
                  .any(
                    (bar) => switch (bar.decoration) {
                      BoxDecoration(:final color) => color == scheme.onSurface,
                      _ => false,
                    },
                  ) &&
              tester
                      .widget<Text>(
                        find.descendant(
                          of: box(i),
                          matching: find.text(titles()[i]),
                        ),
                      )
                      .style!
                      .color ==
                  scheme.surface)
            i,
      ];

      final semantics = tester.ensureSemantics();
      expect(inverted(), isEmpty);
      await app.tap(tester, box(1));
      expect(inverted(), [1]);
      // And said to a reader who cannot see it.
      for (final (step, selected) in [
        (1, Tristate.isTrue),
        (2, Tristate.none),
      ]) {
        expect(
          tester
              .getSemantics(find.text(titles()[step]).first)
              .flagsCollection
              .isSelected,
          selected,
        );
      }
      semantics.dispose();
      await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
      expect(inverted(), [2]);
      // A step that is not there yet is not one of them.
      await app.tap(tester, find.text(l10n.flowAddStep));
      expect(inverted(), isEmpty);
      await app.tap(tester, box(6));
      expect(inverted(), [6]);
      await app.tap(tester, find.byTooltip(l10n.stepPanelClose));
      expect(panel, findsNothing);
      expect(inverted(), isEmpty);
    });
  }

  testWidgets('Previous and Next go along the flow, as far as its ends', (
    tester,
  ) async {
    await open(tester);
    bool can(String label) =>
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip(label),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed !=
        null;

    await app.tap(tester, box(0));
    expect(can(l10n.stepPanelPrevious), isFalse);
    for (final title in titles().skip(1)) {
      expect(can(l10n.stepPanelNext), isTrue);
      await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
      expectOn(title);
    }
    expect(can(l10n.stepPanelNext), isFalse);
    for (final title in titles().reversed.skip(1)) {
      expect(can(l10n.stepPanelPrevious), isTrue);
      await app.tap(tester, find.byTooltip(l10n.stepPanelPrevious));
      expectOn(title);
    }
    expect(can(l10n.stepPanelPrevious), isFalse);

    // The fields went with it.
    await app.tap(tester, box(1));
    expect(
      tester.widget<TextField>(field(l10n.stepSetup)).controller!.text,
      '13',
    );
    await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
    expect(
      tester.widget<TextField>(field(l10n.stepSetup)).controller!.text,
      '',
    );
  });

  testWidgets('Save step stores the step and its queue, and closes', (
    tester,
  ) async {
    await open(tester);
    final id = steps()[1].id;
    final target = steps()[1].node.workcenterId!;
    final before = await stored();
    await app.tap(tester, box(1));
    await type(tester, l10n.stepSetup, '12');
    await type(tester, l10n.flowNodeNotes, 'Two shifts');
    await type(tester, l10n.laneCapacity, '4');
    expect(await stored(), before);

    await app.tap(tester, find.text(l10n.stepSave));

    expect(panel, findsNothing);
    final after = await stored();
    final changed = [
      for (final (i, row) in after.indexed)
        if (row != before[i]) row,
    ];
    expect(changed, hasLength(2));
    final step = changed.whereType<FlowNode>().single;
    expect(step.id, id);
    expect((step.setupValue, step.notes), (12, 'Two shifts'));
    final queue = changed.whereType<ProjectQueue>().single;
    expect((queue.targetId, queue.capacity), (target, 4));
  });

  // The queue is written second, so it is the one whose failure could leave half
  // of an edit behind.
  group('a step whose queue cannot be stored is not stored either:', () {
    Future<void> refuseQueues() => app.db.customStatement(
      'CREATE TRIGGER full BEFORE INSERT ON project_queues '
      "BEGIN SELECT RAISE(ABORT, 'no room on the disk'); END",
    );
    Future<void> takeQueues() => app.db.customStatement('DROP TRIGGER full');

    testWidgets('one of the flow', (tester) async {
      await open(tester);
      final before = await stored();
      await refuseQueues();
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, '12');
      await type(tester, l10n.laneCapacity, '4');
      await app.tap(tester, find.text(l10n.stepSave));

      expect(find.text(l10n.stepSaveFailed), findsOneWidget);
      expectOn('HTR-01');
      expect(await stored(), before);
    });

    testWidgets('a new one, which is then added once', (tester) async {
      await open(tester);
      final before = await stored();
      final flow = titles();
      await refuseQueues();
      await app.tap(tester, find.text(l10n.flowAddStep));
      await app.choose(
        tester,
        inPanel(find.byType(DropdownButtonFormField<String?>)),
        find.text('HTR-01'),
      );
      await type(tester, l10n.laneCapacity, '4');
      for (var i = 0; i < 2; i++) {
        await app.tap(tester, find.text(l10n.stepSave));
        expectOn(l10n.stepPanelNew);
        expect(await stored(), before);
      }

      await takeQueues();
      await app.tap(tester, find.text(l10n.stepSave));
      expect(panel, findsNothing);
      expect(titles(), [...flow, 'HTR-01']);
      expect(
        (await stored()).whereType<ProjectQueue>().where(
          (queue) => queue.capacity == 4,
        ),
        hasLength(1),
      );
    });
  });

  group('puts down what was typed, and asks nothing', () {
    for (final (name, leave) in [
      (
        'on Cancel',
        (WidgetTester tester) => app.tap(tester, find.text(l10n.actionCancel)),
      ),
      (
        'on Escape',
        (WidgetTester tester) async {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await app.settle(tester);
        },
      ),
      (
        'on Escape after a click on the map',
        (WidgetTester tester) async {
          await tester.tapAt(
            tester.getRect(map).topCenter + const Offset(0, 16),
          );
          await app.settle(tester);
          expect(panel, findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await app.settle(tester);
        },
      ),
    ]) {
      testWidgets(name, (tester) async {
        await open(tester);
        final before = await stored();
        await app.tap(tester, box(1));
        await type(tester, l10n.stepSetup, '99');

        await leave(tester);

        expect(find.byType(AlertDialog), findsNothing);
        expect(panel, findsNothing);
        expect(await stored(), before);
      });
    }
  });

  testWidgets('Escape closes a panel nothing has been clicked in', (
    tester,
  ) async {
    await open(tester);
    await app.tap(tester, find.text(l10n.flowAddStep));
    expect(panel, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await app.settle(tester);
    expect(panel, findsNothing);
  });

  group('leaving asks about what is not saved, and only then:', () {
    final asked = find.text(l10n.stepUnsavedTitle('HTR-01'));
    Finder inQuestion(String answer) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(answer),
    );

    /// Waits for what is done on an isolate or on the disk, in real time.
    Future<void> waitFor(WidgetTester tester, Finder said) async {
      for (var i = 0; i < 2000 && said.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(said, findsOneWidget);
      await app.settle(tester);
    }

    /// The ways away from HTR-01, and where each has arrived.
    final ways = <(String, Finder Function(), void Function())>[
      (
        'Previous',
        () => find.byTooltip(l10n.stepPanelPrevious),
        () => expectOn(titles().first),
      ),
      (
        'Next',
        () => find.byTooltip(l10n.stepPanelNext),
        () => expectOn('HBM-04'),
      ),
      ('another box', () => box(4), () => expectOn('DBR-02')),
      (
        "another box's queue",
        () => part('_QueueNode').at(3),
        () => expectOn('HBM-14'),
      ),
      (
        'Add step',
        () => find.text(l10n.flowAddStep),
        () => expectOn(l10n.stepPanelNew),
      ),
      (
        'Close',
        () => find.byTooltip(l10n.stepPanelClose),
        () => expect(panel, findsNothing),
      ),
      (
        'another view of the study',
        () => find.text(l10n.studyTabCapacity),
        () => expect(app.location, endsWith('/capacity')),
      ),
      (
        'another study',
        () => find.text(app.studies[1].name),
        () => expect(app.location, contains(app.studies[1].id)),
      ),
      (
        'the results',
        () => find.text(l10n.navResults),
        () => expect(app.location, contains('/simulation')),
      ),
      (
        'another part of the app',
        () => find.text(l10n.navResources),
        () => expect(app.location, '/resources'),
      ),
    ];

    for (final (name, way, arrived) in ways) {
      testWidgets(name, (tester) async {
        await open(tester);
        final started = app.location;
        final id = steps()[1].id;
        Future<String?> notes() async => (await stored())
            .whereType<FlowNode>()
            .singleWhere((node) => node.id == id)
            .notes;
        Future<void> back() async {
          await app.go(tester, started);
          app.container
              .read(openStepProvider(app.studies.first.id).notifier)
              .cancel();
          await app.settle(tester);
          await app.tap(tester, box(1));
          expectOn('HTR-01');
        }

        // Nothing typed, or typed and taken back again.
        await app.tap(tester, box(1));
        await type(tester, l10n.flowNodeNotes, 'x');
        await type(tester, l10n.flowNodeNotes, '');
        await app.tap(tester, way());
        expect(asked, findsNothing);
        arrived();

        // Not after all: everything is as it was, and it asks again.
        await back();
        await type(tester, l10n.flowNodeNotes, 'Half a thought');
        for (var i = 0; i < 2; i++) {
          await app.tap(tester, way());
          expect(asked, findsOneWidget);
          await app.tap(tester, find.text(l10n.stepUnsavedKeep));
          expect(asked, findsNothing);
          expectOn('HTR-01');
          expect(app.location, started);
          expect(find.text('Half a thought'), findsOneWidget);
        }

        // Without it.
        await app.tap(tester, way());
        await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
        arrived();
        expect(await notes(), isNull);

        // And with it.
        await back();
        await type(tester, l10n.flowNodeNotes, 'A whole one');
        await app.tap(tester, way());
        await app.tap(
          tester,
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(l10n.stepSave),
          ),
        );
        arrived();
        expect(await notes(), 'A whole one');
      });
    }

    testWidgets('a link', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'x');
      await app.tap(
        tester,
        find.bySemanticsLabel(l10n.flowInsertBefore('DBR-02')),
      );
      await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
      expectOn(l10n.stepPanelNew);
      expect(
        inPanel(find.text(l10n.stepPanelBefore('DBR-02'))),
        findsOneWidget,
      );
    });

    // A project opens on its own page, which shows its first study and stays
    // under any study opened from it.
    testWidgets("the project's own page", (tester) async {
      await open(tester);
      await app.go(tester, '/projects/${app.projectId}');
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'x');
      await app.tap(tester, find.text(app.studies[1].name));
      expect(find.text(l10n.stepUnsavedTitle('HTR-01')), findsOneWidget);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expect(app.location, '/projects/${app.projectId}');
      expect(find.text('x'), findsOneWidget);
      await app.tap(tester, find.text(app.studies[1].name));
      await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
      expect(app.location, contains(app.studies[1].id));

      // And from the same study over it, whose panel is the one that answers:
      // the page underneath has none.
      await app.go(tester, '/projects/${app.projectId}');
      await app.tap(tester, box(1));
      await app.go(
        tester,
        '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
      );
      expectOn('HTR-01');
      expect(find.byType(StepPanel, skipOffstage: false), findsOneWidget);
      await type(tester, l10n.flowNodeNotes, 'y');
      await app.tap(tester, find.text(l10n.navResults));
      expect(find.text(l10n.stepUnsavedTitle('HTR-01')), findsOneWidget);
    });

    testWidgets('and not the study it is already on', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'x');
      await app.tap(tester, find.text(app.studies.first.name).first);
      expect(find.byType(AlertDialog), findsNothing);
      expectOn('HTR-01');
      expect(find.text('x'), findsOneWidget);
    });

    testWidgets('a copy of the study, which has what was saved for it', (
      tester,
    ) async {
      await open(tester);
      final name = app.studies.first.name;
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'In both');
      await app.tap(tester, find.byTooltip(l10n.studyActions(name)));
      await app.tap(tester, find.text(l10n.actionDuplicate));
      await app.tap(tester, find.text(l10n.actionSave));
      await app.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l10n.stepSave),
        ),
      );
      expect(
        (await stored()).whereType<FlowNode>().where(
          (node) => node.notes == 'In both',
        ),
        hasLength(2),
      );
    });

    testWidgets('a copy of the project', (tester) async {
      // The system's own dialog, which names a file.
      const files = MethodChannel('plugins.flutter.io/file_selector');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        files,
        (call) async => 'Copy.flowmap',
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          files,
          null,
        ),
      );
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'x');
      await app.tap(tester, find.byTooltip(l10n.projectMenu));
      await app.tap(tester, find.text(l10n.documentsSaveAs));
      expect(find.text(l10n.stepUnsavedTitle('HTR-01')), findsOneWidget);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expectOn('HTR-01');
      expect(find.text('x'), findsOneWidget);
    });

    testWidgets('a template, which has what was saved for it', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'In the template');
      Future<List<TemplateOnDisk>> shelf() async => (await tester.runAsync(
        app.container.read(templatesRepositoryProvider).shelf,
      ))!;
      Future<void> save() async {
        await app.tap(
          tester,
          find.byTooltip(l10n.studyActions(app.studies.first.name)),
        );
        await app.tap(tester, find.text(l10n.templatesSaveStudy));
        await app.tap(tester, find.text(l10n.actionSave));
      }

      await save();
      expect(asked, findsOneWidget);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expectOn('HTR-01');
      expect(await shelf(), isEmpty);

      await save();
      await app.tap(tester, inQuestion(l10n.stepSave));
      await waitFor(tester, find.text(l10n.templatesSaved));
      final template = FlowTemplate.read(
        (await shelf()).single.file.readAsBytesSync(),
      );
      expect('${template.study}', contains('In the template'));
    });

    /// What the last run made of the second step of the first study.
    Future<List<(String, int?, int?)>> lastRun() async {
      final db = app.db;
      // As they were stored: what they are dated by is to the second.
      final runs =
          await (db.select(db.simulationRuns)..orderBy([
                (_) => OrderingTerm.desc(const CustomExpression<int>('rowid')),
              ]))
              .get();
      final rows =
          await (db.select(db.simulationRunSteps)
                ..where((s) => s.runId.equals(runs.first.id))
                ..where((s) => s.nodeId.equals(steps()[1].id))
                ..orderBy([(s) => OrderingTerm.asc(s.orderId)]))
              .get();
      return [
        for (final row in rows)
          (row.orderId, row.changeoverSeconds, row.processSeconds),
      ];
    }

    Future<int> runs() async =>
        (await app.db.select(app.db.simulationRuns).get()).length;

    final simulate = find.byIcon(Icons.play_arrow);

    testWidgets('a run, which is of what was saved for it', (tester) async {
      await open(tester);
      await tester.runAsync(app.storeRun);
      await app.settle(tester);
      final before = await lastRun();
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, '40');

      // Back to the step, and there is no run and nothing said of one.
      await app.tap(tester, simulate);
      expect(asked, findsOneWidget);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expectOn('HTR-01');
      expect(await runs(), 1);
      expect(find.byType(SnackBar), findsNothing);

      await app.tap(tester, simulate);
      await app.tap(tester, inQuestion(l10n.stepSave));
      await waitFor(tester, find.text(l10n.simulationRunFinished));
      expect(await runs(), 2);
      final ran = await lastRun();
      expect(ran, isNot(before));
      // The same as a run of what the database holds.
      await tester.runAsync(app.storeRun);
      expect(ran, await lastRun());
    });

    // It has a way to the results of its own, over a panel that is still open.
    testWidgets('the results, from the notice of a finished run', (
      tester,
    ) async {
      await open(tester);
      final started = app.location;
      final id = steps()[1].id;
      for (final (answer, note, leaves) in [
        (l10n.stepUnsavedKeep, null, false),
        (l10n.stepUnsavedDiscard, null, true),
        (l10n.stepSave, 'On the way', true),
      ]) {
        await app.tap(tester, box(1));
        await app.simulate(tester);
        // A run asks nothing where nothing is typed, and leaves the panel open.
        expect(asked, findsNothing);
        expectOn('HTR-01');
        await type(tester, l10n.flowNodeNotes, 'On the way');

        await app.tap(tester, find.byType(SnackBarAction));
        expect(asked, findsOneWidget);
        await app.tap(tester, inQuestion(answer));

        expect(
          app.location,
          leaves
              ? '/projects/${app.projectId}/simulation/overview'
                    '?study=${app.studies.first.id}'
              : started,
          reason: answer,
        );
        final node = (await stored()).whereType<FlowNode>().singleWhere(
          (node) => node.id == id,
        );
        expect(node.notes, note, reason: answer);
        if (!leaves) expect(find.text('On the way'), findsOneWidget);
        await app.go(tester, started);
        app.container
            .read(openStepProvider(app.studies.first.id).notifier)
            .cancel();
        await app.settle(tester);
      }
    });

    // Its notice stays until it is closed or the next run starts (§12.1).
    testWidgets('a run after one that failed, which stays said until then', (
      tester,
    ) async {
      await app.db.customStatement(
        'CREATE TRIGGER no_run BEFORE INSERT ON simulation_runs '
        "BEGIN SELECT RAISE(ABORT, 'no room on the disk'); END",
      );
      final failed = find.text(l10n.simulationRunFailed);
      await open(tester);
      await app.simulate(tester);
      expect(failed, findsOneWidget);

      // Back to the step: no run started. Nor does one by saving it.
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, '40');
      await app.tap(tester, simulate);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expect(failed, findsOneWidget);
      await app.tap(tester, find.text(l10n.stepSave));
      expect(panel, findsNothing);
      expect(failed, findsOneWidget);

      // It does not keep a later failure waiting behind it.
      await app.db.customStatement(
        'CREATE TRIGGER full BEFORE UPDATE ON flow_nodes '
        "BEGIN SELECT RAISE(ABORT, 'no room on the disk'); END",
      );
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, '41');
      await app.tap(tester, find.text(l10n.stepSave));
      expectOn('HTR-01');
      expect(find.text(l10n.stepSaveFailed), findsOneWidget);
      expect(failed, findsNothing);
    });

    testWidgets('a run, of what was there before what is discarded', (
      tester,
    ) async {
      await open(tester);
      await tester.runAsync(app.storeRun);
      await app.settle(tester);
      final before = await lastRun();
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, '40');
      await app.tap(tester, simulate);
      await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
      await waitFor(tester, find.text(l10n.simulationRunFinished));
      expect(await runs(), 2);
      expect(await lastRun(), before);
    });

    // The step just saved names no workcenter, so no study of it can run.
    testWidgets('a run that then cannot be made, which nothing claims it was', (
      tester,
    ) async {
      await open(tester);
      await tester.runAsync(app.storeRun);
      await app.settle(tester);
      await app.tap(tester, box(1));
      await app.choose(
        tester,
        inPanel(find.byType(DropdownButtonFormField<String?>)),
        find.text(l10n.valueNone),
      );
      await app.tap(tester, simulate);
      await app.tap(tester, inQuestion(l10n.stepSave));
      await waitFor(tester, find.text(l10n.simulationStudiesNotReady(1)));
      await app.settle(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(await runs(), 1);
    });

    testWidgets('the printed map, which has what was saved for it', (
      tester,
    ) async {
      final file = File(p.join(app.folder.path, 'Map.pdf'));
      const files = MethodChannel('plugins.flutter.io/file_selector');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        files,
        (call) async => file.path,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          files,
          null,
        ),
      );
      await open(tester);
      await app.tap(tester, box(1));
      // A letter that is nowhere else on the page: a printed page names the ones
      // it has, and not what they spell.
      await type(tester, l10n.flowNodeNotes, 'Ω');

      await app.tap(tester, find.text(l10n.exportPdf));
      expect(asked, findsOneWidget);
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expectOn('HTR-01');
      expect(file.existsSync(), isFalse);

      await app.tap(tester, find.text(l10n.exportPdf));
      await app.tap(tester, inQuestion(l10n.stepSave));
      await waitFor(tester, find.text(l10n.exportSaved(file.path)));
      expect(_letters(file.readAsBytesSync()), contains('Ω'));
    });

    testWidgets('closing the project', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'x');
      Future<void> close() async {
        await app.tap(tester, find.byTooltip(l10n.projectMenu));
        await app.tap(tester, find.text(l10n.documentsClose));
      }

      await close();
      await app.tap(tester, find.text(l10n.stepUnsavedKeep));
      expectOn('HTR-01');
      await close();
      await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
      expect(app.location, '/projects');
    });

    testWidgets('what cannot be saved can only be put right or discarded', (
      tester,
    ) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.stepSetup, 'soon');
      await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
      expect(find.text(l10n.stepUnsavedInvalid), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      // Escape answers the question, and does not close the panel under it.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expectOn('HTR-01');
      expect(find.text('soon'), findsOneWidget);
    });
  });

  testWidgets('a panel with nothing typed in it is there on coming back', (
    tester,
  ) async {
    await open(tester);
    final flow = app.location;
    await app.tap(tester, box(1));
    await app.tap(tester, find.text(l10n.studyTabCapacity));
    expect(panel, findsNothing);
    await app.go(tester, flow);
    expectOn('HTR-01');
  });

  for (final source in FlowDataSource.values) {
    testWidgets('works out what the box says, under ${source.name}', (
      tester,
    ) async {
      await open(tester);
      app.container
          .read(flowDataSourceSelectionProvider(app.studies.first.id).notifier)
          .select(source);
      await app.settle(tester);
      // As near as the box says everything.
      viewOf(tester).value = Matrix4.identity();
      await app.settle(tester);

      List<String> textOf(Finder of) => [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: of, matching: find.byType(Text)),
        ))
          text.data!,
      ];
      for (final step in [1, 2]) {
        app.container
            .read(openStepProvider(app.studies.first.id).notifier)
            .cancel();
        await app.settle(tester);
        await app.tap(tester, box(step));
        final rows = [
          for (final row
              in find
                  .descendant(
                    of: box(step),
                    matching: find.byWidgetPredicate(
                      (w) => '${w.runtimeType}' == '_DataRow',
                    ),
                  )
                  .evaluate())
            ...textOf(find.byElementPredicate((e) => e == row)),
        ];
        expect(rows, hasLength(source.isDemandPart ? 16 : 14));
        final group = textOf(
          inPanel(
            find.byWidgetPredicate(
              (w) =>
                  w is FieldGroup &&
                  w.label == l10n.stepPanelCalculated('Oct 2026'),
            ),
          ),
        );
        expect(group.skip(1), rows);
      }
    });
  }

  group('More', () {
    Future<void> more(WidgetTester tester, String action) async {
      await app.tap(tester, find.byTooltip(l10n.stepPanelMore));
      await app.tap(tester, find.text(action));
    }

    // Cell 2B is a flow from before queues belonged to steps, and keeps its
    // inventory rows: the step after HBM-04 is two positions on, and the one
    // after HBM-14 is five.
    testWidgets('moves a step past the one drawn next to it', (tester) async {
      await open(tester);
      final before = titles();
      final gaps = [
        for (final (i, step) in steps().skip(1).indexed)
          step.position - steps()[i].position,
      ];
      expect(gaps, contains(greaterThan(1)));

      for (var i = 0; i < before.length - 1; i++) {
        final swapped = [...before]
          ..[i] = before[i + 1]
          ..[i + 1] = before[i];
        await app.tap(tester, box(i));
        await more(tester, l10n.flowMoveRight);
        expect(titles(), swapped, reason: '${before[i]} later');
        // It stays open, on the step that moved.
        expectOn(before[i]);
        await more(tester, l10n.flowMoveLeft);
        expect(titles(), before, reason: '${before[i]} earlier');
      }
    });

    testWidgets('cannot move a step past either end', (tester) async {
      await open(tester);
      bool can(String label) =>
          tester
              .widget<MenuItemButton>(
                find.widgetWithText(MenuItemButton, label),
              )
              .onPressed !=
          null;
      for (final (step, earlier, later) in [
        (0, false, true),
        (3, true, true),
        (6, true, false),
      ]) {
        await app.tap(tester, box(step));
        await app.tap(tester, find.byTooltip(l10n.stepPanelMore));
        expect(can(l10n.flowMoveLeft), earlier, reason: '$step');
        expect(can(l10n.flowMoveRight), later, reason: '$step');
        await app.tap(tester, find.byTooltip(l10n.stepPanelMore));
      }
    });

    testWidgets('moving a step keeps what is typed', (tester) async {
      await open(tester);
      await app.tap(tester, box(2));
      await type(tester, l10n.flowNodeNotes, 'Still here');
      await more(tester, l10n.flowMoveRight);
      expect(titles()[3], 'HBM-04');
      expect(find.text('Still here'), findsOneWidget);
    });

    testWidgets('deletes the step once it is sure, and closes', (tester) async {
      await open(tester);
      final before = titles();
      await app.tap(tester, box(2));
      await more(tester, l10n.actionDelete);
      expect(find.text(l10n.flowDeleteNodeTitle), findsOneWidget);
      await app.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l10n.actionCancel),
        ),
      );
      expect(titles(), before);
      expectOn('HBM-04');

      await more(tester, l10n.actionDelete);
      await app.tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l10n.actionDelete),
        ),
      );
      expect(titles(), [...before]..removeAt(2));
      expect(panel, findsNothing);
    });
  });

  group('a change from elsewhere', () {
    Future<void> change(WidgetTester tester, FlowNodesCompanion to) async {
      await (app.db.update(
        app.db.flowNodes,
      )..where((node) => node.id.equals(steps()[1].id))).write(to);
      await app.settle(tester);
    }

    testWidgets('shows in a panel nothing is typed in', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await change(tester, const FlowNodesCompanion(notes: Value('Theirs')));
      expect(find.text('Theirs'), findsOneWidget);
    });

    testWidgets('does not write over what is typed', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await type(tester, l10n.flowNodeNotes, 'Mine');
      await change(tester, const FlowNodesCompanion(notes: Value('Theirs')));
      expect(find.text('Mine'), findsOneWidget);
    });

    testWidgets('that deletes the step closes the panel', (tester) async {
      await open(tester);
      await app.tap(tester, box(1));
      await (app.db.delete(
        app.db.flowNodes,
      )..where((node) => node.id.equals(steps()[1].id))).go();
      await app.settle(tester);
      expect(panel, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('the box the panel is on is in sight', () {
    void expectInSight(WidgetTester tester, int step) {
      final view = tester.getRect(map);
      expect(
        view.expandToInclude(tester.getRect(box(step))),
        view,
        reason: '$step',
      );
    }

    // Ten steps, which at the smallest size they can be read do not all fit.
    testWidgets('along a flow longer than the window', (tester) async {
      await open(tester, study: 2);
      final whole = viewOf(tester).value.clone();
      await app.tap(tester, box(0));
      for (var i = 1; i < 10; i++) {
        await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
        expectInSight(tester, i);
      }
      expect(viewOf(tester).value.getTranslation().x, lessThan(0));
      // Closed, the map is as it opened.
      await app.tap(tester, find.byTooltip(l10n.stepPanelClose));
      expect(viewOf(tester).value, whole);
    });

    testWidgets('where the panel takes the room it stood in', (tester) async {
      await open(tester);
      // Low in the canvas, at a zoom somebody chose.
      viewOf(tester).value = Matrix4.translationValues(-40, 420, 0);
      await app.settle(tester);
      expect(
        tester.getRect(box(1)).bottom,
        greaterThan(tester.getRect(map).bottom - 230),
      );
      await app.tap(tester, box(1));
      expectInSight(tester, 1);
      expect(viewOf(tester).value.getMaxScaleOnAxis(), 1);
    });

    testWidgets('at a zoom somebody chose, which is kept', (tester) async {
      await open(tester);
      viewOf(tester).value = Matrix4.translationValues(-40, -10, 0);
      await app.settle(tester);
      await app.tap(tester, box(1));
      for (var i = 2; i < 7; i++) {
        await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
        expectInSight(tester, i);
        expect(viewOf(tester).value.getMaxScaleOnAxis(), 1);
      }
      // Dragged out of sight again, it is left there.
      await tester.dragFrom(
        tester.getRect(map).topLeft + const Offset(20, 12),
        const Offset(900, 0),
      );
      await app.settle(tester);
      final chosen = viewOf(tester).value.clone();
      await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      expect(viewOf(tester).value, chosen);
    });
  });

  testWidgets('the view keeps to one filled button', (tester) async {
    await open(tester);
    await app.tap(tester, box(1));
    expect(find.byType(FilledButton), findsOneWidget);
    expect(inPanel(find.byType(FilledButton)), findsNothing);
  });
}

/// Every letter a PDF has, from the tables it carries for a reader to copy text
/// out of it with.
Set<String> _letters(Uint8List pdf) {
  const start = 'stream';
  final text = latin1.decode(pdf);
  final letters = <String>{};
  for (
    var at = text.indexOf(start);
    at >= 0;
    at = text.indexOf(start, at + start.length)
  ) {
    if (text.startsWith('end', at - 3)) continue;
    var from = at + start.length;
    while (pdf[from] == 0x0d || pdf[from] == 0x0a) {
      from++;
    }
    final to = text.indexOf('endstream', from);
    final String table;
    try {
      table = latin1.decode(zlib.decode(pdf.sublist(from, to)));
    } on FormatException {
      continue;
    }
    if (!table.contains('beginbfchar') && !table.contains('beginbfrange')) {
      continue;
    }
    for (final code in RegExp(
      '<[0-9A-F]{4}> <([0-9A-F]{4})>',
    ).allMatches(table)) {
      letters.add(String.fromCharCode(int.parse(code[1]!, radix: 16)));
    }
  }
  return letters;
}
