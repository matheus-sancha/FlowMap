import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/drop_files.dart';
import 'package:flowmap/src/app/router.dart';
import 'package:flowmap/src/app/sidebar_width.dart';
import 'package:flowmap/src/app/theme.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/common/date_style_scope.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/documents/application/templates_providers.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/open_step.dart';
import 'package:flowmap/src/features/flow/presentation/step_panel.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_tabs.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// The app's own router, shell and screens over the example project, for what
/// can only be seen with all of them standing (DESIGN.md §12.1).
///
/// What the machine would answer is stood in for: which document is open, the
/// folders, and the window, whose scale and size [pump] sets.
class ShellApp {
  ShellApp._(this.db, this.folder, this.projectId, this.studies);

  final AppDatabase db;

  /// Where `window.json` is, and everything else that would be the user's.
  final Directory folder;

  final String projectId;

  /// The example's studies, in the order it lists them.
  final List<Study> studies;

  /// Every view of the first study, every view of the run, and the rest, as
  /// places in the project.
  List<String> get everyView => [
    for (final tab in StudyTab.values)
      'studies/${studies.first.id}/${tab.slug}',
    for (final tab in SimulationTab.values) 'simulation/${tab.slug}',
    'compare',
    'settings',
  ];

  late ProviderContainer container;

  GoRouter get router => container.read(routerProvider);

  String get location => router.state.uri.toString();

  static Future<ShellApp> open() async {
    final document = FlowmapDocument.read(
      File(p.join('tool', 'drop', exampleFileName)).readAsBytesSync(),
    );
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        // Drift's own switch for widget tests: a query nobody listens to any
        // more is closed at once, not by a timer the test would trip over.
        closeStreamsSynchronously: true,
      ),
    );
    await DocumentStore(db).load(document);

    final folder = Directory.systemTemp.createTempSync('flowmap_shell');
    PathProviderPlatform.instance = _Folders(folder.path);

    return ShellApp._(
      db,
      folder,
      document.project['projects']!.single['id']! as String,
      await (db.select(db.studies)..orderBy([(s) => .asc(s.name)])).get(),
    );
  }

  Future<void> close() async {
    await db.close();
    folder.deleteSync(recursive: true);
  }

  /// Simulates the example and stores the run, as *Simulate* does.
  Future<void> storeRun() async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final input = await container
        .read(simulationRepositoryProvider)
        .assembleRun(projectId);
    await container
        .read(simulationRunsRepositoryProvider)
        .saveRun(
          projectId: projectId,
          result: runSimulation(
            studies: input.studies,
            workcenters: input.workcenters,
            scheduledWorkcenters: input.scheduledWorkcenters,
            scheduleHorizon: input.scheduleHorizon,
          ),
          studies: input.studies,
          workcenters: {...input.workcenters, ...input.scheduledWorkcenters},
        );
    container.dispose();
  }

  /// Takes a study's orders away, so that it cannot run.
  Future<void> removeOrders(Study study) async {
    await (db.delete(
      db.demandOrders,
    )..where((o) => o.studyId.equals(study.id))).go();
  }

  /// Presses *Simulate*, the header's or [press], and waits for what it says.
  Future<void> simulate(WidgetTester tester, {Finder? press}) async {
    await tester.tap(press ?? find.byIcon(Icons.play_arrow));
    await waitForSnackBar(tester);
    await settle(tester);
  }

  /// Waits, for 20 s at least, until the app says how something went: a run,
  /// whose engine is on an isolate of its own, or a file written.
  ///
  /// Both clocks go on: the isolate and the disk take real time, and the app's
  /// own pauses, such as before it tries a file in use again, the test's.
  Future<void> waitForSnackBar(WidgetTester tester) async {
    for (
      var i = 0;
      i < 2000 && find.byType(SnackBar).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  /// The width the sidebar opens at and the widest it can be made in a window of
  /// [window] at [scale], which leave a screen the most room and the least. One
  /// width where those are the same (§12.1).
  static Set<double> sidebarWidths(Size window, double scale) => {
    SidebarWidth.standard,
    SidebarWidth.maximumIn(window.width / scale),
  };

  Future<void> widenSidebar(WidgetTester tester, double width) async {
    container.read(sidebarWidthProvider.notifier).choose(width);
    await settle(tester);
  }

  /// The app at [location], in a window of [window] logical pixels, with the
  /// sidebar as it opens or, when [widest], as wide as it can be made there.
  Future<void> pump(
    WidgetTester tester, {
    required String location,
    Size window = const Size(1440, 900),
    double scale = 1,
    ThemeMode theme = ThemeMode.light,
    Locale locale = const Locale('en'),
    bool withProject = true,
    bool widest = false,
  }) async {
    tester.view
      ..physicalSize = window
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The one this pump made: a test may pump the app again.
    final container = this.container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        openDocumentProvider.overrideWith(
          () => ShellDocument(withProject ? ShellSession(projectId) : null),
        ),
        recentDocumentsProvider.overrideWith((ref) async => []),
        convertedDocumentsProvider.overrideWith((ref) async => []),
        templatesProvider.overrideWith((ref) async => []),
      ],
    );
    final router = this.router..go(location);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: FlowMapTheme.light(),
          darkTheme: FlowMapTheme.dark(),
          themeMode: theme,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (context, child) => AppScale(
            scale: scale,
            child: DateStyleProvider(child: child!),
          ),
        ),
      ),
    );
    await settle(tester);
    if (widest) await widenSidebar(tester, SidebarWidth.maximum);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
    });
  }

  /// Lets the streams answer and the pages finish moving.
  ///
  /// Not `pumpAndSettle`: a screen waiting on a file, which never comes while a
  /// test holds the clock, spins for ever. In real time in between, because
  /// `window.json` is a real file, and first until what was asked of it is
  /// done: on a busy machine that takes longer than any fixed number of turns.
  Future<void> settle(WidgetTester tester) async {
    await _written(tester);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 200));
    }
    // A sidebar that was only built meanwhile has asked the file for its collapse
    // and its width, and is drawn again with what it says.
    await _written(tester);
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> _written(WidgetTester tester) async {
    var written = false;
    unawaited(WindowGeometry.written.whenComplete(() => written = true));
    for (var i = 0; !written && i < 1000; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump();
    }
  }

  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await settle(tester);
  }

  /// Opens the panel under the map on the second step of the first study, or on a
  /// new one, and checks that all of its words are there in full.
  Future<void> openPanel(WidgetTester tester, {bool onNew = false}) async {
    final id = studies.first.id;
    final open = container.read(openStepProvider(id).notifier);
    final steps = container.read(flowViewProvider(id)).value!.nodes;
    unawaited(onNew ? open.add() : open.edit(steps[1].id));
    await settle(tester);
    expect(find.byType(StepPanel), findsOneWidget);
    expectWhole(tester, find.byType(StepPanel));
  }

  /// Checks that every word in [within] is there in full: no line of it left out,
  /// and none cut off by the room it was given.
  void expectWhole(WidgetTester tester, Finder within) {
    for (final text in tester.renderObjectList<RenderParagraph>(
      find.descendant(of: within, matching: find.byType(RichText)),
    )) {
      final said = text.text.toPlainText();
      expect(text.didExceedMaxLines, isFalse, reason: said);
      expect(
        text.getMaxIntrinsicHeight(text.size.width),
        lessThanOrEqualTo(text.size.height + 0.01),
        reason: said,
      );
    }
  }

  /// Chooses the first of [field]'s list that [name] finds, and checks that the
  /// list has it, and what is around it, in full.
  Future<void> choose(WidgetTester tester, Finder field, Finder name) async {
    await tester.ensureVisible(field);
    await tap(tester, field);
    final list = find.byType(ListView).last;
    final choices = find.descendant(of: list, matching: name);
    // From its start: it opens where what is chosen now is.
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position;
    position.jumpTo(0);
    await tester.pump();
    while (choices.evaluate().isEmpty && position.extentAfter > 0) {
      position.jumpTo(position.pixels + 60);
      await tester.pump();
    }
    await tester.ensureVisible(choices.first);
    await tester.pump();
    expectWhole(tester, list);
    await tap(tester, choices.first);
  }

  Future<void> closePanel(WidgetTester tester) async {
    container.read(openStepProvider(studies.first.id).notifier).cancel();
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }
}

/// The app's own font, so that what fits in a row here is what fits in the app.
/// The test font's letters are squares, about twice as wide.
Future<void> loadRealFont() async {
  Future<void> load(String family, String path) =>
      (FontLoader(family)..addFont(
            Future.value(File(path).readAsBytesSync().buffer.asByteData()),
          ))
          .load();
  await load(appFontFamily, p.join('assets', 'fonts', 'InterVariable.ttf'));
  await load(
    'MaterialIcons',
    p.join(
      Platform.environment['FLUTTER_ROOT']!,
      'bin',
      'cache',
      'artifacts',
      'material_fonts',
      'MaterialIcons-Regular.otf',
    ),
  );
}

/// Has a document open, or none, without a file behind it.
class ShellDocument extends OpenDocument {
  ShellDocument(this._session);

  final DocumentSession? _session;

  @override
  DocumentSession? build() => _session;

  @override
  Future<File?> close() async {
    state = null;
    return null;
  }
}

class ShellSession implements DocumentSession {
  ShellSession(this.projectId);

  @override
  final String projectId;

  @override
  String get projectName => 'FlowMap example';

  @override
  File get file => File('FlowMap example.flowmap');

  @override
  SaveState get state => SaveState.saved;

  @override
  Stream<SaveState> get states => const Stream.empty();

  @override
  DateTime? get savedAt => DateTime(2026, 10, 5, 13, 38);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Folders extends PathProviderPlatform {
  _Folders(this._path);

  final String _path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _path;

  @override
  Future<String?> getApplicationSupportPath() async => _path;
}
