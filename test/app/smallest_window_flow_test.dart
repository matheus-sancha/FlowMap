import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/presentation/step_panel.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_header.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_app.dart';

/// Whether the Flow view's own row, and the panel under its map, fit in the
/// smallest window (DESIGN.md §12.1, §12.2, §12.10).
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
              // And with a step open under the map, which the source gives one
              // more figure (§12.2).
              await app.openPanel(tester);
              expect(tester.takeException(), isNull, reason: source.name);
              await app.closePanel(tester);
            }
            await app.openPanel(tester, onNew: true);
            expect(tester.takeException(), isNull);
            await app.closePanel(tester);
          }
        });
      }
    }
  }

  // The smallest window has the height for the map and the panel and not for the
  // row over them, which is one turn of the wheel up.
  testWidgets('shows the open step and its panel together', (tester) async {
    final scale = AppScale.steps.last;
    final window = WindowGeometry.minimumSizeAt(scale);
    await app.pump(
      tester,
      location:
          '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
      window: window,
      scale: scale,
    );
    final map = find.byType(InteractiveViewer);
    final header = tester.getRect(find.byType(WorkspaceHeader)).bottom;
    expect(tester.getRect(map).top, greaterThan(header));

    await app.openPanel(tester);
    final panel = tester.getRect(find.byType(StepPanel));
    expect(panel.bottom, lessThanOrEqualTo(window.height));
    expect(tester.getRect(map).bottom, panel.top);
    final view = tester.getRect(map);
    expect(view.top, greaterThanOrEqualTo(header));
    final box = tester.getRect(
      find
          .descendant(
            of: map,
            matching: find.byWidgetPredicate(
              (w) => '${w.runtimeType}' == '_StepBox',
            ),
          )
          .at(1),
    );
    expect(view.expandToInclude(box), view);

    // Closed, the row is back.
    await app.closePanel(tester);
    expect(tester.getRect(map).top, greaterThan(header));
  });

  testWidgets('asks about what is not saved in full', (tester) async {
    final scale = AppScale.steps.last;
    for (final locale in AppLocalizations.supportedLocales) {
      await app.pump(
        tester,
        location:
            '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
        window: WindowGeometry.minimumSizeAt(scale),
        scale: scale,
        locale: locale,
      );
      final l10n = lookupAppLocalizations(locale);
      await app.openPanel(tester);
      await tester.enterText(find.widgetWithText(TextField, '13'), 'x');
      await tester.pump();
      await app.tap(tester, find.byTooltip(l10n.stepPanelNext));
      expect(find.text(l10n.stepUnsavedInvalid), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$locale');
      await app.tap(tester, find.text(l10n.stepUnsavedDiscard));
    }
  });
}
