import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_app.dart';

/// Whether the Flow view's own row fits in the smallest window (DESIGN.md
/// §12.1, §12.10).
void main() {
  late ShellApp app;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  // **The Flow view's own row in every language and for every source**: it is
  // the widest there is, and a language or a source is what makes it wider.
  // Three scales, because below 100 % the window's floor shrinks with the
  // scale and what is laid out is the 100 % window again (§12.10).
  for (final language in ['en', 'es', 'pt']) {
    for (final scale in AppScale.steps.where((s) => s >= 1)) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('has room for Flow in $language at $scale, ${theme.name}', (
          tester,
        ) async {
          final locale = Locale(language);
          final l10n = lookupAppLocalizations(locale);
          await app.pump(
            tester,
            location:
                '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
            window: WindowGeometry.minimumSizeAt(scale),
            scale: scale,
            theme: theme,
            locale: locale,
          );
          for (final collapsed in [false, true]) {
            if (collapsed) {
              await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
            }
            for (final source in FlowDataSource.values) {
              app.container
                  .read(
                    flowDataSourceSelectionProvider(
                      app.studies.first.id,
                    ).notifier,
                  )
                  .select(source);
              await app.settle(tester);
              expect(tester.takeException(), isNull, reason: source.name);
            }
          }
        });
      }
    }
  }
}
