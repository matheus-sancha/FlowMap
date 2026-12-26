import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_app.dart';

/// What fits in the smallest window at every scale (DESIGN.md §12.10).
///
/// Apart from `shell_test.dart`, and `smallest_window_flow_test.dart` and
/// `workspace_notices_test.dart` from this, because they are the slowest of the
/// suite and one file's tests run one after another.
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  String at(String place) => '/projects/${app.projectId}/$place';
  String flowOf(int study) => at('studies/${app.studies[study].id}/flow');

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  testWidgets('has room for Resources in the longest words', (tester) async {
    await app.pump(
      tester,
      location: '/resources',
      window: WindowGeometry.minimumSizeAt(1.5),
      scale: 1.5,
      locale: const Locale('pt'),
      widest: true,
    );
    expect(tester.takeException(), isNull);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final scale in AppScale.steps) {
      testWidgets('overflows nowhere at $scale, ${theme.name}', (tester) async {
        final window = WindowGeometry.minimumSizeAt(scale);
        await app.storeRun();
        await app.pump(
          tester,
          location: flowOf(0),
          window: window,
          scale: scale,
          theme: theme,
        );
        // One place for each header there is, and at the scale that leaves
        // the least room every view of them.
        final places = scale == AppScale.steps.last
            ? app.everyView
            : [
                'studies/${app.studies.first.id}/flow',
                'simulation/occupation',
                'compare',
                'settings',
              ];
        for (final width in [...ShellApp.sidebarWidths(window, scale), null]) {
          if (width == null) {
            await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
          } else {
            await app.widenSidebar(tester, width);
          }
          for (final place in places) {
            await app.go(tester, at(place));
            expect(tester.takeException(), isNull, reason: place);
            if (place.endsWith('/flow')) {
              await app.openPanel(tester);
              expect(tester.takeException(), isNull, reason: 'panel');
              await app.closePanel(tester);
            }
          }
        }
      });
    }
  }
}
