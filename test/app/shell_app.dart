import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/drop_files.dart';
import 'package:flowmap/src/app/router.dart';
import 'package:flowmap/src/app/theme.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/documents/application/templates_providers.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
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

  /// The app at [location], in a window of [window] logical pixels.
  Future<void> pump(
    WidgetTester tester, {
    required String location,
    Size window = const Size(1440, 900),
    double scale = 1,
    ThemeMode theme = ThemeMode.light,
    Locale locale = const Locale('en'),
    bool withProject = true,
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
          builder: (context, child) => AppScale(scale: scale, child: child!),
        ),
      ),
    );
    await settle(tester);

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
    var written = false;
    unawaited(WindowGeometry.written.whenComplete(() => written = true));
    for (var i = 0; !written && i < 1000; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump();
    }
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }
}

/// A font with real widths under the names the theme may ask for, so that what
/// fits in a row here is what fits in the app. The test font's letters are
/// squares, about twice as wide.
Future<void> loadRealFont() async {
  final fonts = p.join(
    Platform.environment['FLUTTER_ROOT']!,
    'bin',
    'cache',
    'artifacts',
    'material_fonts',
  );
  Future<ByteData> bytes(String name) async =>
      ByteData.sublistView(File(p.join(fonts, name)).readAsBytesSync());
  for (final family in ['Roboto', 'Segoe UI', 'Inter']) {
    final loader = FontLoader(family)
      ..addFont(bytes('Roboto-Regular.ttf'))
      ..addFont(bytes('Roboto-Medium.ttf'))
      ..addFont(bytes('Roboto-Bold.ttf'));
    await loader.load();
  }
  await (FontLoader(
    'MaterialIcons',
  )..addFont(bytes('MaterialIcons-Regular.otf'))).load();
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
