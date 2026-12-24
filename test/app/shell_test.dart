import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/sidebar.dart';
import 'package:flowmap/src/app/sidebar_entry.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/about/presentation/about_screen.dart';
import 'package:flowmap/src/features/demand/presentation/demand_tab.dart';
import 'package:flowmap/src/features/documents/presentation/documents_screen.dart';
import 'package:flowmap/src/features/documents/presentation/save_indicator.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
import 'package:flowmap/src/features/flow/presentation/period_control.dart';
import 'package:flowmap/src/features/projects/presentation/project_settings_screen.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_header.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_tabs.dart';
import 'package:flowmap/src/features/schedules/presentation/exceptions_view.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'shell_app.dart';

/// One sidebar and one header row around everything (DESIGN.md §12.1, #116).
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  /// The location of a study's view, or of part of the project.
  String at(String place) => '/projects/${app.projectId}/$place';
  String flowOf(int study) => at('studies/${app.studies[study].id}/flow');

  /// A line of the sidebar by its words.
  Finder entry(String label) => find.widgetWithText(SidebarEntry, label);

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(WorkspaceHeader), matching: finder);

  Finder inMenu(String label) => find.widgetWithText(MenuItemButton, label);

  bool isFilled(WidgetTester tester, String label) =>
      tester.widget<SidebarEntry>(entry(label)).selected;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  group('the sidebar and the header', () {
    testWidgets('leave the view all but the first 60 pixels', (tester) async {
      await app.pump(tester, location: flowOf(0));

      expect(find.byType(Sidebar), findsOneWidget);
      expect(find.byType(WorkspaceHeader), findsOneWidget);
      expect(tester.getTopLeft(find.byType(FlowTab)).dy, lessThanOrEqualTo(60));
      // Beside the sidebar and under the header, and nothing else.
      expect(tester.getRect(find.byType(Sidebar)).width, Sidebar.width);
      expect(tester.getRect(find.byType(WorkspaceHeader)).height, 56);
    });

    testWidgets('replace the rail, the mode switch and the strip of tabs', (
      tester,
    ) async {
      await app.storeRun();
      await app.pump(tester, location: flowOf(0));

      for (final (place, tabs) in [
        ('studies/${app.studies.first.id}/flow', 1),
        ('studies/${app.studies.first.id}/settings', 1),
        ('simulation/overview', 1),
        ('compare', 0),
        ('settings', 0),
      ]) {
        await app.go(tester, at(place));
        expect(find.byType(NavigationRail), findsNothing, reason: place);
        expect(find.byType(AppBar), findsNothing, reason: place);
        expect(find.byType(TabBar), findsNWidgets(tabs), reason: place);
        expect(inHeader(find.byType(TabBar)), findsNWidgets(tabs));
        expect(
          find.ancestor(
            of: find.text(l10n.navCompare),
            matching: find.byWidgetPredicate((w) => w is SegmentedButton),
          ),
          findsNothing,
          reason: place,
        );
      }
    });

    testWidgets('say where the reader is', (tester) async {
      await app.pump(tester, location: flowOf(1));
      expect(inHeader(find.text('FlowMap example')), findsOneWidget);
      expect(inHeader(find.text('Cell 2C')), findsOneWidget);
      expect(isFilled(tester, 'Cell 2C'), isTrue);
      expect(isFilled(tester, 'Cell 2B'), isFalse);

      await app.go(tester, at('settings'));
      expect(inHeader(find.text(l10n.projectSettings)), findsOneWidget);
      expect(isFilled(tester, 'Cell 2C'), isFalse);
    });
  });

  group('the studies', () {
    testWidgets('are listed, and choosing one opens it', (tester) async {
      await app.pump(tester, location: flowOf(0));
      for (final name in ['Cell 2B', 'Cell 2C', 'Cell 2D']) {
        expect(entry(name), findsOneWidget);
      }

      await app.tap(tester, entry('Cell 2D'));

      expect(app.location, flowOf(2));
      expect(
        tester.widget<FlowTab>(find.byType(FlowTab)).study.name,
        'Cell 2D',
      );
      expect(isFilled(tester, 'Cell 2D'), isTrue);
    });

    testWidgets('New study makes one on a line and opens it', (tester) async {
      await app.pump(tester, location: flowOf(0));

      await app.tap(tester, find.byTooltip(l10n.studyNew));
      await tester.enterText(find.byType(TextField).last, 'Cell 2E');
      await tester.pump();
      await app.tap(tester, find.widgetWithText(FilledButton, l10n.actionSave));

      expect(isFilled(tester, 'Cell 2E'), isTrue);
      expect(inHeader(find.text('Cell 2E')), findsOneWidget);
    });

    /// Opens a study's menu and chooses [action] from it.
    Future<void> choose(
      WidgetTester tester,
      String study,
      String action,
    ) async {
      await app.tap(tester, find.byTooltip(l10n.studyActions(study)));
      await app.tap(tester, find.text(action).last);
    }

    testWidgets('Duplicate copies one and opens the copy', (tester) async {
      await app.pump(tester, location: flowOf(0));

      await choose(tester, 'Cell 2B', l10n.actionDuplicate);
      await app.tap(tester, find.widgetWithText(FilledButton, l10n.actionSave));

      expect(isFilled(tester, 'Cell 2B (copy)'), isTrue);
    });

    testWidgets('Save as template puts one on the shelf', (tester) async {
      await app.pump(tester, location: flowOf(0));

      // From a study that is not the open one, whose menu shows on hover.
      await choose(tester, 'Cell 2C', l10n.templatesSaveStudy);
      await app.tap(tester, find.widgetWithText(FilledButton, l10n.actionSave));

      // The file is written in real time, however long that takes.
      for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isEmpty; i++) {
        await app.settle(tester);
      }
      expect(find.text(l10n.templatesSaved), findsOneWidget);
      expect(
        app.folder
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => p.extension(f.path) != '.json'),
        hasLength(1),
      );
    });

    testWidgets('Delete asks, and takes it off the list', (tester) async {
      await app.pump(tester, location: flowOf(0));

      await choose(tester, 'Cell 2D', l10n.actionDelete);
      expect(entry('Cell 2D'), findsOneWidget);
      await app.tap(
        tester,
        find.widgetWithText(FilledButton, l10n.actionDelete),
      );

      expect(entry('Cell 2D'), findsNothing);
    });

    testWidgets('show the menu of the open one and of the one pointed at', (
      tester,
    ) async {
      await app.pump(tester, location: flowOf(0));

      List<String> shown() => [
        for (final name in ['Cell 2B', 'Cell 2C', 'Cell 2D'])
          if (tester
                  .widget<Opacity>(
                    find.ancestor(
                      of: find.byTooltip(l10n.studyActions(name)),
                      matching: find.byType(Opacity),
                    ),
                  )
                  .opacity ==
              1)
            name,
      ];
      expect(shown(), ['Cell 2B']);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(entry('Cell 2D')));
      addTearDown(mouse.removePointer);
      await app.settle(tester);
      expect(shown(), ['Cell 2B', 'Cell 2D']);
    });

    testWidgets('say why there cannot be a new one without a line', (
      tester,
    ) async {
      await app.db.delete(app.db.studies).go();
      await app.db.delete(app.db.productionLines).go();
      await app.pump(tester, location: at('settings'));

      Finder reason() => find.descendant(
        of: find.byType(Sidebar),
        matching: find.byTooltip(l10n.studyNeedsLine),
      );
      expect(reason(), findsOneWidget);

      await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      await app.tap(tester, find.byTooltip(l10n.navStudies));
      expect(
        tester.widget<MenuItemButton>(inMenu(l10n.studyNew)).onPressed,
        isNull,
      );
      expect(
        find.ancestor(
          of: inMenu(l10n.studyNew),
          matching: find.byTooltip(l10n.studyNeedsLine),
        ),
        findsOneWidget,
      );
    });

    testWidgets('say which of them a run takes, and on which line they are', (
      tester,
    ) async {
      await app.pump(tester, location: flowOf(0));

      expect(find.byTooltip(l10n.studyInRun), findsNWidgets(3));
      expect(
        tester.widget<SidebarEntry>(entry('Cell 2B')).tooltip,
        'Cell 2 · Line 2B',
      );
    });

    testWidgets('are come back to where they were left', (tester) async {
      await app.pump(tester, location: flowOf(1));
      await app.tap(tester, inHeader(find.text(l10n.studyTabDemand)));
      await app.tap(tester, entry(l10n.navResources));
      expect(app.location, '/resources');

      await app.tap(tester, entry('Cell 2C'));
      expect(find.byType(DemandTab), findsOneWidget);

      // Another study, and the same one from inside the project, open on Flow.
      await app.tap(tester, entry('Cell 2C'));
      expect(app.location, flowOf(1));
    });
  });

  group('the results', () {
    testWidgets('and the comparison open, with how much was on time', (
      tester,
    ) async {
      await app.storeRun();
      await app.pump(tester, location: flowOf(0));

      // 156 of the example's 250 orders.
      final figure = find.descendant(
        of: entry(l10n.navResults),
        matching: find.text('62% on time'),
      );
      expect(figure, findsOneWidget);

      await app.tap(tester, entry(l10n.navResults));
      // The whole run, which is what the figure is about.
      expect(app.location, at('simulation/overview'));
      expect(find.text('On-time delivery: 62%'), findsOneWidget);
      expect(isFilled(tester, l10n.navResults), isTrue);

      await app.tap(tester, entry(l10n.navCompare));
      expect(app.location, at('compare'));
      expect(isFilled(tester, l10n.navCompare), isTrue);
      expect(isFilled(tester, l10n.navResults), isFalse);
    });

    testWidgets('have no figure while no run is stored', (tester) async {
      await app.pump(tester, location: flowOf(0));

      expect(entry(l10n.navResults), findsOneWidget);
      expect(
        tester.widget<SidebarEntry>(entry(l10n.navResults)).detail,
        isNull,
      );
      expect(find.textContaining('on time'), findsNothing);
    });
  });

  group('the header', () {
    int marked(WidgetTester tester) =>
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

    testWidgets('switches between the five views of a study', (tester) async {
      await app.pump(tester, location: flowOf(1));
      final study = at('studies/${app.studies[1].id}');

      for (final (index, (label, slug)) in [
        (l10n.studyTabFlow, 'flow'),
        (l10n.studyTabCapacity, 'capacity'),
        (l10n.studyTabDemand, 'demand'),
        (l10n.studyTabSummary, 'summary'),
        (l10n.studyTabSettings, 'settings'),
      ].indexed) {
        await app.tap(tester, inHeader(find.text(label)));
        expect(app.location, '$study/$slug');
        expect(marked(tester), index);
        expect(
          inHeader(find.byType(PeriodControl)),
          StudyTab.fromSlug(slug).hasPeriod ? findsOneWidget : findsNothing,
          reason: label,
        );
        expect(inHeader(find.text(l10n.simulationRun)), findsOneWidget);
      }
    });

    testWidgets('switches between the five views of the results', (
      tester,
    ) async {
      await app.storeRun();
      // A filter arrived with has to survive every one of them.
      final study = '?study=${app.studies[1].id}';
      await app.pump(tester, location: at('simulation$study'));

      for (final (index, (label, slug, help)) in [
        ('Overview', 'overview', l10n.simRankingsHelp),
        ('Production plan', 'plan', l10n.simProductionPlanHelp),
        ('Gantt', 'gantt', l10n.simGanttGapHelp),
        ('Occupation', 'occupation', null),
        ('Delivery float', 'float', l10n.floatMatrixHelp),
      ].indexed) {
        await app.tap(tester, inHeader(find.text(label)));
        expect(app.location, at('simulation/$slug$study'));
        expect(marked(tester), index);
        // The definition is beside the name of what it explains (§12.7b).
        if (help != null) {
          expect(inHeader(find.byTooltip(help)), findsOneWidget);
        }
      }
    });

    testWidgets('gives the tabs a row of their own when one is too narrow', (
      tester,
    ) async {
      await app.pump(tester, location: flowOf(0));
      Rect rectOf(Finder finder) => tester.getRect(inHeader(finder));
      final path = find.text('Cell 2B');
      final simulate = find.byType(FilledButton);
      final tabs = find.byType(TabBar);

      expect(rectOf(tabs).center.dy, rectOf(simulate).center.dy);
      expect(rectOf(tabs).left, greaterThan(rectOf(path).right));
      expect(rectOf(tabs).right, lessThan(rectOf(simulate).left));

      // Nothing reports it when these are laid over each other.
      tester.view.physicalSize = WindowGeometry.minimumSize;
      await app.settle(tester);
      expect(tester.getRect(find.byType(WorkspaceHeader)).height, 112);
      expect(rectOf(path).center.dy, rectOf(simulate).center.dy);
      expect(rectOf(path).right, lessThan(rectOf(simulate).left));
      expect(
        rectOf(tabs).top,
        greaterThanOrEqualTo(
          math.max(rectOf(path).bottom, rectOf(simulate).bottom),
        ),
      );
    });

    testWidgets('has one filled button', (tester) async {
      await app.pump(tester, location: flowOf(0));
      expect(inHeader(find.byType(FilledButton)), findsOneWidget);
    });
  });

  testWidgets('with no project open there is nothing of one to choose', (
    tester,
  ) async {
    await app.storeRun();
    await app.pump(tester, location: '/projects', withProject: false);

    for (final label in ['Cell 2B', l10n.navResults, l10n.navCompare]) {
      expect(entry(label), findsNothing);
    }
    expect(find.text(l10n.navStudies), findsNothing);
    expect(find.byTooltip(l10n.projectMenu), findsNothing);
    expect(
      [
        for (final e in tester.widgetList<SidebarEntry>(
          find.byType(SidebarEntry),
        ))
          e.label,
      ],
      ['All projects', 'Study templates', 'Resources', 'Settings'],
    );
    // The plant is the document, so there is none to show (#37).
    expect(tester.widget<SidebarEntry>(entry(l10n.navResources)).onTap, isNull);
    expect(find.byTooltip(l10n.resourcesNeedDocument), findsOneWidget);

    expect(find.text(l10n.documentsOpen), findsOneWidget);
    expect(find.text(l10n.documentsNew), findsOneWidget);
  });

  group('at most two clicks away', () {
    for (final collapsed in [false, true]) {
      testWidgets(collapsed ? 'collapsed' : 'open', (tester) async {
        // Short enough that the exceptions start below the fold.
        await app.pump(
          tester,
          location: flowOf(0),
          window: const Size(1440, 500),
        );
        if (collapsed) {
          await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
        }
        final menu = collapsed
            ? find.byTooltip('${l10n.projectMenu} · FlowMap example')
            : find.byTooltip(l10n.projectMenu);

        await app.tap(tester, menu);
        await app.tap(tester, inMenu(l10n.projectSettings));
        expect(find.byType(ProjectSettingsScreen), findsOneWidget);
        final exceptions = find.byType(CalendarExceptionsView);
        expect(tester.getRect(exceptions).top, greaterThan(500));

        // From the settings themselves, where the location does not change.
        await app.tap(tester, menu);
        await app.tap(tester, inMenu(l10n.projectCalendarExceptions));
        expect(tester.getRect(exceptions).bottom, lessThanOrEqualTo(500));
        tester.view.physicalSize = const Size(1440, 900);

        await app.tap(
          tester,
          collapsed
              ? find.byTooltip(l10n.navSettings)
              : entry(l10n.navSettings),
        );
        await app.tap(tester, find.text(l10n.navAbout));
        expect(find.byType(AboutScreen), findsOneWidget);

        await app.tap(tester, find.byTooltip(l10n.navScaleTooltip));
        expect(find.text('150%'), findsOneWidget);
      });
    }
  });

  testWidgets('Close project puts it down', (tester) async {
    await app.pump(tester, location: flowOf(0));

    await app.tap(tester, find.byTooltip(l10n.projectMenu));
    expect(find.text(l10n.documentsSaveAs), findsOneWidget);
    await app.tap(tester, find.text(l10n.documentsClose));

    expect(find.byType(DocumentsScreen), findsOneWidget);
    expect(entry('Cell 2B'), findsNothing);
  });

  testWidgets('no action is an icon that does not say what it is', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await app.storeRun();
    await app.pump(tester, location: flowOf(0));

    for (final collapsed in [false, true]) {
      if (collapsed) {
        await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      }
      final nodes = [
        for (final area in [Sidebar, WorkspaceHeader])
          ...actionsIn(tester, find.byType(area)),
      ];
      expect(nodes.length, greaterThan(15));
      for (final node in nodes) {
        expect(node.label, isNotEmpty, reason: '$node');
      }
      for (final button in tester.widgetList<IconButton>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is Sidebar || w is WorkspaceHeader,
          ),
          matching: find.byType(IconButton),
        ),
      )) {
        expect(button.tooltip, isNotEmpty);
      }
    }
    semantics.dispose();
  });

  testWidgets('the sidebar is collapsed still after a restart', (tester) async {
    await app.pump(tester, location: flowOf(0));
    await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));

    expect(tester.getSize(find.byType(Sidebar)).width, Sidebar.collapsedWidth);
    // A failed save has to be seen, names or no names.
    expect(find.byType(SaveIndicator), findsOneWidget);
    expect(find.byTooltip('Saved 13:38'), findsOneWidget);
    final stored = File(p.join(app.folder.path, WindowGeometry.fileName));
    expect(
      jsonDecode(stored.readAsStringSync()),
      containsPair('studiesPaneCollapsed', true),
    );

    // Everything the app held is gone, and the file is not.
    await tester.pumpWidget(const SizedBox());
    await app.pump(tester, location: flowOf(0));
    expect(tester.getSize(find.byType(Sidebar)).width, Sidebar.collapsedWidth);

    // The studies are one menu away.
    await app.tap(tester, find.byTooltip(l10n.navStudies));
    await app.tap(tester, find.text('Cell 2D'));
    expect(app.location, flowOf(2));
  });

  group('the smallest window', () {
    testWidgets('has room for Resources in the longest words', (tester) async {
      await app.pump(
        tester,
        location: '/resources',
        window: WindowGeometry.minimumSizeAt(1.5),
        scale: 1.5,
        locale: const Locale('pt'),
      );
      expect(tester.takeException(), isNull);
    });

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
              location: flowOf(0),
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

    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      for (final scale in AppScale.steps) {
        testWidgets('overflows nowhere at $scale, ${theme.name}', (
          tester,
        ) async {
          await app.storeRun();
          await app.pump(
            tester,
            location: flowOf(0),
            window: WindowGeometry.minimumSizeAt(scale),
            scale: scale,
            theme: theme,
          );
          // One place for each header there is, and at the scale that leaves
          // the least room every view of them.
          final all = scale == AppScale.steps.last;
          final places = [
            for (final tab in StudyTab.values)
              if (all || tab == StudyTab.flow)
                'studies/${app.studies.first.id}/${tab.slug}',
            for (final tab in SimulationTab.values)
              if (all || tab == SimulationTab.occupation)
                'simulation/${tab.slug}',
            'compare',
            'settings',
          ];
          for (final collapsed in [false, true]) {
            if (collapsed) {
              await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
            }
            for (final place in places) {
              await app.go(tester, at(place));
              expect(tester.takeException(), isNull, reason: place);
            }
          }
        });
      }
    }
  });
}

/// Everything that can be tapped inside [area], as a screen reader finds it.
List<SemanticsNode> actionsIn(WidgetTester tester, Finder area) {
  final bounds = tester.getRect(area);
  final found = <SemanticsNode>[];
  void visit(SemanticsNode node, Matrix4 toGlobal) {
    final transform = node.transform == null
        ? toGlobal
        : toGlobal.multiplied(node.transform!);
    final centre = MatrixUtils.transformRect(transform, node.rect).center;
    if (bounds.contains(centre) &&
        !node.isMergedIntoParent &&
        node.getSemanticsData().hasAction(SemanticsAction.tap)) {
      found.add(node);
    }
    node.visitChildren((child) {
      visit(child, transform);
      return true;
    });
  }

  visit(
    tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
        RendererBinding
            .instance
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
    Matrix4.identity(),
  );
  return found;
}
