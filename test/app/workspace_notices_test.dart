import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
import 'package:flowmap/src/features/projects/presentation/readiness_strip.dart';
import 'package:flowmap/src/features/schedules/presentation/capacity_tab.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_app.dart';

/// What a finished run's notice and the strip of what cannot run leave of the view
/// under them, above all in the smallest window (DESIGN.md §12.10).
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  String at(String place) => '/projects/${app.projectId}/$place';
  String flowOf(int study) => at('studies/${app.studies[study].id}/flow');

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  /// Opens a step under the map and closes it again.
  Future<void> passPanel(WidgetTester tester, String under) async {
    await app.openPanel(tester);
    expect(tester.takeException(), isNull, reason: '$under, panel');
    await app.closePanel(tester);
    // The page scrolled to show it, and what stands above the view is up there.
    Scrollable.of(tester.element(find.byType(FlowTab))).position.jumpTo(0);
    await app.settle(tester);
  }

  // **What stands above the view takes its room from it**, which is the strip of
  // what cannot run. At 150 % the smallest window has none to give. A run's notice
  // lies over the view and takes none (#119). A theme moves nothing, so one
  // language is enough for both.
  for (final (language, theme) in [
    ('en', ThemeMode.light),
    ('en', ThemeMode.dark),
    ('es', ThemeMode.light),
    ('pt', ThemeMode.dark),
  ]) {
    testWidgets('no view overflows with a run made or under the strip in '
        '$language, ${theme.name}', (tester) async {
      final locale = Locale(language);
      final l10n = lookupAppLocalizations(locale);
      final scale = AppScale.steps.last;
      await app.pump(
        tester,
        location: flowOf(0),
        window: WindowGeometry.minimumSizeAt(scale),
        scale: scale,
        widest: true,
        theme: theme,
        locale: locale,
      );
      final strip = find.text(l10n.simulationStudiesNotReady(1));

      for (final place in app.everyView) {
        await app.go(tester, at(place));
        if (place == app.everyView.first) await app.simulate(tester);
        expect(tester.takeException(), isNull, reason: 'run made, $place');
        if (place.endsWith('/flow')) {
          expect(find.byType(SnackBar), findsOneWidget);
          await passPanel(tester, 'run made');
        }
      }

      await app.removeOrders(app.studies.last);
      await app.settle(tester);
      for (final place in app.everyView) {
        await app.go(tester, at(place));
        expect(strip, findsOneWidget, reason: place);
        expect(tester.takeException(), isNull, reason: 'strip, $place');
        if (place.endsWith('/flow')) {
          await passPanel(tester, 'strip');
        }
      }
    });
  }

  /// Where the page under the header is scrolled to.
  ScrollPosition page(WidgetTester tester) => Scrollable.of(
    tester.element(find.byType(ReadinessStrip, skipOffstage: false)),
  ).position;

  testWidgets('the whole view is one scroll below what is said above it', (
    tester,
  ) async {
    final scale = AppScale.steps.last;
    await app.pump(
      tester,
      location: at('studies/${app.studies.first.id}/capacity'),
      window: WindowGeometry.minimumSizeAt(scale),
      scale: scale,
      widest: true,
    );
    final view = find.byType(CapacityTab);
    final bare = tester.getRect(view);
    expect(page(tester).maxScrollExtent, 0);

    // The most there can be: no study that can run.
    for (final study in app.studies) {
      await app.removeOrders(study);
    }
    await app.settle(tester);
    expect(find.text(l10n.simulationStudiesNotReady(3)), findsOneWidget);
    expect(tester.getRect(view).top, greaterThan(bare.top));
    expect(tester.takeException(), isNull);

    page(tester).jumpTo(page(tester).maxScrollExtent);
    await tester.pump();
    expect(tester.getRect(view), rectMoreOrLessEquals(bare, epsilon: 0.01));
  });

  testWidgets('the wheel zooms the map and does not scroll it away', (
    tester,
  ) async {
    final scale = AppScale.steps.last;
    await app.pump(
      tester,
      location: flowOf(0),
      window: WindowGeometry.minimumSizeAt(scale),
      scale: scale,
      widest: true,
    );
    await app.removeOrders(app.studies.last);
    await app.settle(tester);
    expect(page(tester).maxScrollExtent, greaterThan(0));

    final map = find.byType(InteractiveViewer);
    double zoom() => tester
        .widget<InteractiveViewer>(map)
        .transformationController!
        .value
        .getMaxScaleOnAxis();
    Future<void> wheel(Offset at) async {
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
      await tester.pump();
    }

    final before = zoom();
    await wheel(tester.getRect(map).topCenter + const Offset(0, 20));
    expect(zoom(), lessThan(before));
    expect(page(tester).pixels, 0);

    await wheel(tester.getCenter(find.byType(ReadinessStrip)));
    expect(page(tester).pixels, greaterThan(0));
  });

  testWidgets('the strip moves the view and does not build it again', (
    tester,
  ) async {
    await app.pump(tester, location: flowOf(0));
    final view = tester.state(find.byType(FlowTab));
    final top = tester.getRect(find.byType(FlowTab)).top;

    await app.removeOrders(app.studies.last);
    await app.settle(tester);
    expect(tester.getRect(find.byType(FlowTab)).top, greaterThan(top));
    // Whatever was half done in it is still there (§12.1).
    expect(tester.state(find.byType(FlowTab)), same(view));
    expect(page(tester).maxScrollExtent, 0);
  });

  group('a finished run', () {
    testWidgets('says so over the view, for a while', (tester) async {
      await app.pump(tester, location: flowOf(1));
      final before = tester.getRect(find.byType(FlowTab));

      await app.simulate(tester);
      expect(find.text(l10n.simulationRunFinished), findsOneWidget);
      expect(tester.getRect(find.byType(FlowTab)), before);

      await tester.pump(const Duration(seconds: 5));
      await app.settle(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(app.location, flowOf(1));
    });

    testWidgets('opens on the study it was made from', (tester) async {
      await app.pump(tester, location: flowOf(1));
      await app.simulate(tester);

      await app.tap(tester, find.byType(SnackBarAction));
      expect(
        app.location,
        '${at('simulation/overview')}?study=${app.studies[1].id}',
      );
    });

    testWidgets('has nowhere to send a reader of the results', (tester) async {
      await app.pump(tester, location: at('simulation/overview'));
      await app.simulate(tester);
      expect(find.text(l10n.simulationRunFinished), findsOneWidget);
      expect(find.byType(SnackBarAction), findsNothing);
    });

    testWidgets('that failed says so until it is closed', (tester) async {
      await app.db.customStatement(
        'CREATE TRIGGER no_run BEFORE INSERT ON simulation_runs '
        "BEGIN SELECT RAISE(ABORT, 'no room'); END",
      );
      await app.pump(tester, location: flowOf(0));
      await app.simulate(tester);
      await tester.pump(const Duration(minutes: 1));
      await app.settle(tester);
      expect(find.text(l10n.simulationRunFailed), findsOneWidget);
      // There is no run to go and look at.
      expect(find.byType(SnackBarAction), findsNothing);

      await app.tap(
        tester,
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(IconButton),
        ),
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('that failed is not mentioned once the next one starts', (
      tester,
    ) async {
      await app.db.customStatement(
        'CREATE TRIGGER no_run BEFORE INSERT ON simulation_runs '
        "BEGIN SELECT RAISE(ABORT, 'no room'); END",
      );
      await app.pump(tester, location: flowOf(0));
      await app.simulate(tester);
      expect(find.text(l10n.simulationRunFailed), findsOneWidget);

      await app.db.customStatement('DROP TRIGGER no_run');
      await tester.tap(find.byIcon(Icons.play_arrow));
      for (
        var i = 0;
        i < 2000 && find.text(l10n.simulationRunFinished).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      await app.settle(tester);
      expect(find.text(l10n.simulationRunFailed), findsNothing);
      expect(find.text(l10n.simulationRunFinished), findsOneWidget);
    });
  });
}
