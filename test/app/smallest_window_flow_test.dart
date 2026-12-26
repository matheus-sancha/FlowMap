import 'dart:async';

import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/common/unit_labels.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/open_step.dart';
import 'package:flowmap/src/features/flow/presentation/step_fields.dart';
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
          final window = WindowGeometry.minimumSizeAt(scale);
          await app.pump(
            tester,
            location:
                '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
            window: window,
            scale: scale,
            theme: theme,
            locale: locale,
          );
          for (final width in [
            ...ShellApp.sidebarWidths(window, scale),
            null,
          ]) {
            if (width == null) {
              await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
            } else {
              await app.widenSidebar(tester, width);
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

  // **On every step, and in every list one is chosen from.** What a step runs on
  // is a name somebody typed, and a pool's says that it is one as well, so it is
  // the longest thing in the panel (#118).
  for (final language in ['en', 'es', 'pt']) {
    for (final (window, scale) in [
      (const Size(1440, 900), 1.0),
      for (final scale in AppScale.steps.where((s) => s >= 1))
        (WindowGeometry.minimumSizeAt(scale), scale),
    ]) {
      testWidgets('cuts nothing off any step in $language at $scale, '
          '${window.width.round()} wide', (tester) async {
        final locale = Locale(language);
        final l10n = lookupAppLocalizations(locale);
        final id = app.studies.first.id;
        await app.pump(
          tester,
          location: '/projects/${app.projectId}/studies/$id/flow',
          window: window,
          scale: scale,
          locale: locale,
        );
        final panel = find.byType(StepPanel);
        final steps = app.container.read(flowViewProvider(id)).value!.nodes;
        for (final width in ShellApp.sidebarWidths(window, scale)) {
          await app.widenSidebar(tester, width);
          for (final step in steps) {
            unawaited(
              app.container.read(openStepProvider(id).notifier).edit(step.id),
            );
            await app.settle(tester);
            app.expectWhole(tester, panel);
            expect(tester.takeException(), isNull, reason: step.title);
          }

          // A pool chosen from the list, as the first step's was.
          await app.openPanel(tester, onNew: true);
          Finder list<T>() => find.descendant(
            of: panel,
            matching: find.byType(DropdownButtonFormField<T>),
          );
          await app.choose(
            tester,
            list<String?>(),
            find.textContaining(' (${l10n.workcenterPool})'),
          );
          app.expectWhole(tester, panel);
          for (final rule in [
            DispatchRule.earliestDueDate,
            DispatchRule.shortestProcessing,
          ]) {
            await app.choose(
              tester,
              list<QueueTypeChoice>(),
              find.text(dispatchRuleLabel(l10n, rule)),
            );
            app.expectWhole(tester, panel);
            expect(tester.takeException(), isNull, reason: rule.name);
          }
          await app.closePanel(tester);
        }
      });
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
      widest: true,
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

  testWidgets('says that a step could not be saved in full, clear of the panel', (
    tester,
  ) async {
    final scale = AppScale.steps.last;
    await app.db.customStatement(
      'CREATE TRIGGER full BEFORE UPDATE ON flow_nodes '
      "BEGIN SELECT RAISE(ABORT, 'no room on the disk'); END",
    );
    for (final locale in AppLocalizations.supportedLocales) {
      final window = WindowGeometry.minimumSizeAt(scale);
      await app.pump(
        tester,
        location:
            '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
        window: window,
        scale: scale,
        widest: true,
        locale: locale,
      );
      final l10n = lookupAppLocalizations(locale);
      await app.openPanel(tester);
      await tester.enterText(find.widgetWithText(TextField, '13'), '12');
      await tester.pump();
      final save = find.text(l10n.stepSave);
      await app.tap(tester, save);

      final said = find.byType(SnackBar);
      expect(find.text(l10n.stepSaveFailed), findsOneWidget);
      app.expectWhole(tester, said);
      expect(tester.getRect(said).bottom, lessThanOrEqualTo(window.height));
      // It can be tried again at once.
      expect(tester.getRect(said).overlaps(tester.getRect(save)), isFalse);
      expect(tester.takeException(), isNull, reason: '$locale');
    }
  });

  // The one that stays until it is closed, and so has a button for it.
  testWidgets('says that a run failed in full, clear of the panel', (
    tester,
  ) async {
    final scale = AppScale.steps.last;
    await app.db.customStatement(
      'CREATE TRIGGER no_run BEFORE INSERT ON simulation_runs '
      "BEGIN SELECT RAISE(ABORT, 'no room on the disk'); END",
    );
    for (final locale in AppLocalizations.supportedLocales) {
      final window = WindowGeometry.minimumSizeAt(scale);
      await app.pump(
        tester,
        location:
            '/projects/${app.projectId}/studies/${app.studies.first.id}/flow',
        window: window,
        scale: scale,
        widest: true,
        locale: locale,
      );
      final l10n = lookupAppLocalizations(locale);
      await app.openPanel(tester);
      await app.simulate(tester);

      final said = find.byType(SnackBar);
      expect(find.text(l10n.simulationRunFailed), findsOneWidget);
      app.expectWhole(tester, said);
      expect(tester.getRect(said).bottom, lessThanOrEqualTo(window.height));
      expect(
        tester
            .getRect(said)
            .overlaps(tester.getRect(find.text(l10n.stepSave))),
        isFalse,
      );
      expect(tester.takeException(), isNull, reason: '$locale');
      await app.tap(
        tester,
        find.descendant(of: said, matching: find.byType(IconButton)),
      );
      expect(said, findsNothing);
    }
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
        widest: true,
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
