import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
import 'package:flowmap/src/features/projects/presentation/project_workspace_screen.dart';
import 'package:flowmap/src/features/projects/presentation/readiness_strip.dart';
import 'package:flowmap/src/features/schedules/presentation/capacity_tab.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_app.dart';

/// What a run's banner and the strip of what cannot run leave of the view under
/// them, above all in the smallest window (DESIGN.md §12.10).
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

  // **What stands above the view takes its room from it**: the banner of a
  // finished run and the strip of what cannot run. At 150 % the smallest window
  // has none to give. A theme moves nothing, so one language is enough for both.
  for (final (language, theme) in [
    ('en', ThemeMode.light),
    ('en', ThemeMode.dark),
    ('es', ThemeMode.light),
    ('pt', ThemeMode.dark),
  ]) {
    testWidgets('no view overflows under the banner or the strip in '
        '$language, ${theme.name}', (tester) async {
      final locale = Locale(language);
      final l10n = lookupAppLocalizations(locale);
      final scale = AppScale.steps.last;
      await app.pump(
        tester,
        location: flowOf(0),
        window: WindowGeometry.minimumSizeAt(scale),
        scale: scale,
        theme: theme,
        locale: locale,
      );
      final strip = find.text(l10n.simulationStudiesNotReady(1));

      for (final place in app.everyView) {
        await app.go(tester, at(place));
        // It goes with the study, the results or the page it was raised on.
        if (find.byType(RunBanner).evaluate().isEmpty) {
          await app.simulate(tester);
        }
        expect(find.byType(RunBanner), findsOneWidget, reason: place);
        expect(tester.takeException(), isNull, reason: 'banner, $place');
        if (place.endsWith('/flow')) {
          await passPanel(tester, 'banner');
        }
      }

      await app.tap(tester, find.text(l10n.actionClose));
      await app.removeOrders(app.studies.last);
      await app.settle(tester);
      expect(find.byType(RunBanner), findsNothing);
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
    );
    final view = find.byType(CapacityTab);
    final bare = tester.getRect(view);
    expect(page(tester).maxScrollExtent, 0);

    // The most there can be: a run, and then no study that can make another.
    await app.simulate(tester);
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
    );
    await app.simulate(tester);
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

    await wheel(tester.getCenter(find.byType(RunBanner)));
    expect(page(tester).pixels, greaterThan(0));
  });

  testWidgets('a banner moves the view and does not build it again', (
    tester,
  ) async {
    await app.pump(tester, location: flowOf(0));
    final view = tester.state(find.byType(FlowTab));

    await app.simulate(tester);
    // Whatever was half done in it is still there (§12.1).
    expect(tester.state(find.byType(FlowTab)), same(view));
    expect(page(tester).maxScrollExtent, 0);
  });
}
