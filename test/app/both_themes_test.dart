import 'dart:io';

import 'package:drift/native.dart';
import 'package:flowmap/src/app/app.dart';
import 'package:flowmap/src/app/drop_files.dart';
import 'package:flowmap/src/app/router.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/common/app_language.dart';
import 'package:flowmap/src/common/app_theme_mode.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_tabs.dart';
import 'package:flowmap/src/features/settings/application/settings_providers.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Every screen, in light and in dark, at the size of an ordinary laptop
/// (DESIGN.md §12.11).
///
/// The app itself, with the shipped example open and run once, so that a screen
/// has real rows to overflow with. In the real font, because the test font is
/// far wider than Inter and would overflow where the app does not.
void main() {
  late Directory dir;
  late AppDatabase db;
  late DocumentSession session;
  late String project;
  late String study;

  setUpAll(() async {
    final font = File('assets/fonts/InterVariable.ttf').readAsBytesSync();
    await (FontLoader(
      appFontFamily,
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('flowmap_themes');
    PathProviderPlatform.instance = _Folders(dir.path);
    final path = p.join(dir.path, exampleFileName);
    File(p.join('tool', 'drop', exampleFileName)).copySync(path);
    db = AppDatabase(NativeDatabase.memory());
    session = (await DocumentSession.open(
      path,
      db: db,
      user: 'alice',
      machine: 'PC-1',
    ))!;
    project = session.projectId;
    study = (await db.select(db.studies).get()).first.id;

    // A run, so that the results have something in them.
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final input = simRunInputProvider(project);
    final runner = simulationRunnerProvider(project);
    container
      ..listen(input, (_, _) {})
      ..listen(runner, (_, _) {});
    while (!(await container.read(input.future)).canRun) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await container.read(runner.notifier).run();
    expect(container.read(runner).value, isNotNull);
    container.dispose();
  });

  tearDown(() async {
    await session.close();
    await db.close();
    dir.deleteSync(recursive: true);
  });

  for (final mode in [AppThemeMode.light, AppThemeMode.dark]) {
    testWidgets('every screen fits in ${mode.name}', (tester) async {
      tester.view
        ..physicalSize = const Size(1440, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          openDocumentProvider.overrideWith(() => _Open(session)),
          themeModeSettingProvider.overrideWith((ref) => Stream.value(mode)),
          languageSettingProvider.overrideWith(
            (ref) => Stream.value(AppLanguage.system),
          ),
        ],
      );
      addTearDown(container.dispose);

      /// Lets the database answer and the screen draw what it said.
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FlowMapApp(),
        ),
      );
      await settle();

      for (final location in [
        '/projects',
        '/templates',
        '/resources',
        '/settings',
        '/about',
        for (final tab in StudyTab.values)
          '/projects/$project/studies/$study/${tab.slug}',
        for (final tab in SimulationTab.values)
          '/projects/$project/simulation/${tab.slug}',
        '/projects/$project/compare',
        '/projects/$project/settings',
      ]) {
        final router = container.read(routerProvider)..go(location);
        await settle();

        expect(tester.takeException(), isNull, reason: location);
        expect(router.state.uri.path, location);
        final screen = find.byType(Scaffold).last;
        expect(screen, findsOneWidget, reason: location);
        expect(
          Theme.of(tester.element(screen)).brightness.name,
          mode.name,
          reason: location,
        );
      }

      // Unmounted here, so that what the screens were listening to is let go of
      // before the test looks for timers left behind.
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(seconds: 1));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

/// A document that was open before the app was.
class _Open extends OpenDocument {
  _Open(this._session);

  final DocumentSession _session;

  @override
  DocumentSession? build() => _session;
}

class _Folders extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Folders(this._path);

  final String _path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _path;

  @override
  Future<String?> getApplicationSupportPath() async => _path;
}
