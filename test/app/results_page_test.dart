import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/common/date_input.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_header.dart';
import 'package:flowmap/src/features/settings/data/settings_repository.dart';
import 'package:flowmap/src/features/simulation/application/gantt_chart.dart';
import 'package:flowmap/src/features/simulation/application/run_filter.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/simulation/presentation/gantt_painter.dart';
import 'package:flowmap/src/features/simulation/presentation/gantt_view.dart';
import 'package:flowmap/src/features/simulation/presentation/occupation_view.dart';
import 'package:flowmap/src/features/simulation/presentation/order_squares.dart';
import 'package:flowmap/src/features/simulation/presentation/run_bar.dart';
import 'package:flowmap/src/features/simulation/presentation/run_filter_control.dart';
import 'package:flowmap/src/features/simulation/presentation/run_overview.dart';
import 'package:flowmap/src/features/simulation/presentation/run_report_pdf.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../common/pdf_support.dart';
import 'shell_app.dart';

/// What the results page says first, and how it is narrowed (DESIGN.md §8.1.3,
/// §12.1), over the example's own run: 156 of its 250 orders are on time.
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  String at(String place) => '/projects/${app.projectId}/$place';
  Finder inPage(Finder finder) =>
      find.descendant(of: find.byType(RunOverview), matching: finder);
  Finder inPanel(Finder finder) =>
      find.descendant(of: find.byKey(runFilterPanelKey), matching: finder);

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  Future<void> open(
    WidgetTester tester, {
    String place = 'simulation/overview',
    Locale locale = const Locale('en'),
    ThemeMode theme = ThemeMode.light,
  }) async {
    await app.storeRun();
    await app.pump(tester, location: at(place), locale: locale, theme: theme);
  }

  void expectAnswerFirst(WidgetTester tester, AppLocalizations l10n) {
    final figure = inPage(find.text('62%'));
    expect(figure, findsOneWidget);
    expect(tester.getRect(figure).top, lessThanOrEqualTo(140));
    for (final label in [
      l10n.simDelivered,
      l10n.simAverageFloat,
      l10n.simAverageLeadTime,
      l10n.simTheoreticalLeadTime,
      l10n.simLeadTimeEfficiency,
      l10n.simEmptySlots,
    ]) {
      // The parts table further down heads a column with some of them.
      final row = tester.getRect(inPage(find.text(label)).first);
      expect(row.bottom, lessThan(450), reason: label);
    }
  }

  bool isCut(WidgetTester tester, Finder words) => tester
      .renderObject<RenderParagraph>(
        find.descendant(of: words, matching: find.byType(RichText)),
      )
      .didExceedMaxLines;

  group('the answer', () {
    testWidgets('is on screen as soon as a run is made', (tester) async {
      await app.pump(tester, location: at('simulation/overview'));
      await app.simulate(tester);

      expectAnswerFirst(tester, l10n);
      expect(find.text(l10n.simOnTimeOfAll), findsOneWidget);
      final late = find.text('94 of 250 orders were late');
      expect(late, findsOneWidget);
      final critical = FlowStatus.forBrightness(Brightness.light).critical.ink;
      expect(tester.widget<Text>(late).style!.color, critical);
      expect(
        tester.widget<Icon>(inPage(find.byIcon(Icons.warning_amber))).color,
        critical,
      );
      expect(find.byType(MaterialBanner), findsNothing);
      expect(find.textContaining(l10n.simOnTimeDelivery), findsNothing);
    });

    for (final language in ['es', 'pt']) {
      testWidgets('is as high in $language', (tester) async {
        final locale = Locale(language);
        await open(tester, locale: locale);
        expectAnswerFirst(tester, lookupAppLocalizations(locale));
      });
    }

    // Where the notice of a finished run leads. The words beside *Filter* are at
    // their longest there: a study and the months, with *Clear* after them.
    for (final language in ['en', 'es', 'pt']) {
      testWidgets('is as high for whoever comes from a study in $language', (
        tester,
      ) async {
        final locale = Locale(language);
        final l10n = lookupAppLocalizations(locale);
        final study = app.studies.first;
        await app.pump(
          tester,
          location: at('studies/${study.id}/flow'),
          locale: locale,
        );
        await app.simulate(tester);
        await app.tap(tester, find.byType(SnackBarAction));
        expect(app.location, endsWith('?study=${study.id}'));

        double top() => tester
            .getRect(inPage(find.textContaining(RegExp(r'^\d+%$'))).first)
            .top;
        expect(top(), lessThanOrEqualTo(140));
        final words = find.textContaining('${study.name}, ');
        expect(words, findsOneWidget);
        expect(tester.widget<Text>(words).data, endsWith(' 2026'));
        expect(
          isCut(tester, words),
          isFalse,
          reason: 'the study and its months are cut',
        );

        // And back from the Gantt, with a workcenter among them.
        await app.tap(tester, inPage(find.textContaining('Gantt')));
        expect(app.location, contains('simulation/gantt'));
        await app.tap(tester, find.text(l10n.simTabOverview));
        expect(top(), lessThanOrEqualTo(140));
      });
    }

    // A mixed run says so in words of its own, on the same one line.
    for (final language in ['en', 'es', 'pt']) {
      for (final dates in [
        DateFormatSetting.locale,
        DateFormatSetting.isoDate,
      ]) {
        testWidgets('is as high over mixed dispatch rules in $language, '
            '${dates.name}', (tester) async {
          final locale = Locale(language);
          final l10n = lookupAppLocalizations(locale);
          await SettingsRepository(app.db).setDateFormat(dates);
          await app.storeRun();
          await app.db.customStatement(
            "UPDATE simulation_run_workcenters SET queue_type = 'lifo' "
            "WHERE name = 'INS-01'",
          );
          await app.pump(
            tester,
            location: at('simulation/overview'),
            locale: locale,
          );
          expect(find.textContaining(l10n.simRunRulesMixed), findsOneWidget);
          expectAnswerFirst(tester, l10n);
          expect(isCut(tester, find.textContaining(' → ')), isFalse);
        });
      }
    }

    testWidgets('has the six figures of the run', (tester) async {
      await open(tester);
      // And what the run ran at, which left the row above the tabs (§12.1).
      expect(inPage(find.textContaining('Ran at ')), findsOneWidget);
      for (final (label, value) in [
        (l10n.simDelivered, '250 of 250'),
        (l10n.simAverageFloat, '7.4 d'),
        (l10n.simAverageLeadTime, '57.8 d'),
        (l10n.simTheoreticalLeadTime, '43.2 d'),
        (l10n.simLeadTimeEfficiency, '72%'),
        (l10n.simEmptySlots, '0'),
      ]) {
        final figure = find.ancestor(
          of: inPage(find.text(label)).first,
          matching: find.byType(Column),
        );
        expect(
          find.descendant(of: figure.first, matching: find.text(value)),
          findsOneWidget,
          reason: label,
        );
      }
    });

    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('draws a square an order in ${theme.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester, theme: theme);

        final paint = tester.widget<CustomPaint>(find.byKey(orderSquaresKey));
        final canvas = _Squares();
        paint.painter!.paint(canvas, paint.size);
        final status = FlowStatus.forBrightness(
          theme == ThemeMode.dark ? Brightness.dark : Brightness.light,
        );
        expect(canvas.drawn, hasLength(250));
        // A `Paint` keeps its colour in fewer digits than it was given.
        bool isIn(Color color, Color ink) =>
            isSameColorAs(ink).matches(color, {});
        // Told apart by the shape as well as by the colour.
        expect(
          canvas.drawn.where(
            (s) =>
                s.style == PaintingStyle.fill && isIn(s.color, status.good.ink),
          ),
          hasLength(156),
        );
        expect(
          canvas.drawn.where(
            (s) =>
                s.style == PaintingStyle.stroke &&
                isIn(s.color, status.critical.ink),
          ),
          hasLength(94),
        );
        expect({for (final s in canvas.drawn) s.at}, hasLength(250));
        expect(find.text('One square is one order.'), findsOneWidget);
        expect(
          find.bySemanticsLabel('250 orders: 156 on time, 94 late'),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }
  });

  group('the bottleneck', () {
    testWidgets('opens in the Gantt, which shows it alone', (tester) async {
      await open(tester);
      // Others already chosen are not what the link says it opens.
      await app.tap(tester, find.text(l10n.simFilter));
      await app.tap(
        tester,
        inPanel(find.text('${l10n.occupationWorkcenter} · all')),
      );
      for (final name in ['INS-01', 'HTR-01']) {
        await app.tap(tester, find.widgetWithText(CheckboxMenuButton, name));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(tester);
      expect(find.textContaining('Workcenter: 2, '), findsOneWidget);
      expect(find.text('The bottleneck is INS-01, at 35%.'), findsOneWidget);

      await app.tap(tester, find.text('Open INS-01 in the Gantt'));
      expect(app.location, at('simulation/gantt'));
      final chart =
          (tester.widget<CustomPaint>(find.byKey(ganttCanvasKey)).painter!
                  as GanttPainter)
              .layout
              .chart;
      final run = app.container
          .read(simulationRunnerProvider(app.projectId))
          .value!;
      final workcenter = run.metrics.bottleneck!;
      expect(workcenter.name, 'INS-01');
      expect(
        {for (final row in chart.rows.whereType<GanttRow>()) row.workcenterId},
        {workcenter.workcenterId},
      );
      expect(find.textContaining('INS-01, '), findsOneWidget);
    });

    testWidgets('leads to the occupation by month', (tester) async {
      await open(tester);
      await app.tap(tester, find.text(l10n.simSeeOccupation));
      expect(app.location, at('simulation/occupation'));
      expect(find.byType(OccupationView), findsOneWidget);
    });

    testWidgets('keeps the study the results were opened on', (tester) async {
      final study = '?study=${app.studies.first.id}';
      await open(tester, place: 'simulation/overview$study');
      await app.tap(tester, find.text(l10n.simSeeOccupation));
      expect(app.location, '${at('simulation/occupation')}$study');
    });
  });

  testWidgets('the run line writes its dates as Settings says', (tester) async {
    await SettingsRepository(app.db).setDateFormat(DateFormatSetting.isoDate);
    await open(tester);
    expect(
      find.textContaining('Orders from 2025-07-28 to 2026-11-19.'),
      findsOneWidget,
    );
  });

  group('the Filter button', () {
    testWidgets('opens every filter there is', (tester) async {
      await open(tester);
      expect(find.byKey(orderFilterFieldKey), findsNothing);

      await app.tap(tester, find.text(l10n.simFilter));
      for (final label in [
        l10n.simFilterStudies,
        l10n.simFilterCells,
        l10n.simFilterLines,
        l10n.occupationType,
        l10n.occupationWorkcenter,
        l10n.simFilterProjects,
        l10n.simFilterParts,
      ]) {
        expect(inPanel(find.text('$label · all')), findsOneWidget);
      }
      expect(inPanel(find.byKey(orderFilterFieldKey)), findsOneWidget);
      expect(inPanel(find.byType(RangeSlider)), findsOneWidget);
    });

    testWidgets('says beside it what is filtered, until Clear', (tester) async {
      await open(tester);
      // The months the plant is busy, which the results open on (#31).
      expect(find.text('Jul 2025 → Nov 2026'), findsOneWidget);
      await app.tap(tester, find.text(l10n.simFilterReset));
      expect(find.text('All studies, all parts'), findsOneWidget);
      expect(find.text(l10n.simFilterReset), findsNothing);

      Future<void> pick(String label, List<String> names) async {
        await app.tap(tester, inPanel(find.text('$label · all')));
        for (final name in names) {
          await app.tap(tester, find.widgetWithText(CheckboxMenuButton, name));
        }
        // Shuts the menu and not the panel it hangs from.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await app.settle(tester);
        expect(find.byKey(runFilterPanelKey), findsOneWidget);
      }

      await app.tap(tester, find.text(l10n.simFilter));
      await pick(l10n.simFilterStudies, ['Cell 2B (Cell 2 · Line 2B)']);
      await pick(l10n.occupationWorkcenter, ['INS-01', 'HTR-01']);
      await tester.enterText(find.byKey(orderFilterFieldKey), '12, 5');
      await app.settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(tester);

      expect(find.byKey(runFilterPanelKey), findsNothing);
      expect(
        find.text('Cell 2B, Workcenter: 2, Orders: 5, 12'),
        findsOneWidget,
      );
      expect(
        find.byTooltip(
          'Cell 2B (Cell 2 · Line 2B), Workcenter: 2, Orders: 5, 12',
        ),
        findsOneWidget,
      );
      expect(inPage(find.text('2 of 2')), findsOneWidget);

      await app.tap(tester, find.text(l10n.simFilterReset));
      expect(find.text('All studies, all parts'), findsOneWidget);
      expect(inPage(find.text('250 of 250')), findsOneWidget);
    });

    testWidgets('closes on a press beside it and not on one in it', (
      tester,
    ) async {
      await open(tester);
      await app.tap(tester, find.text(l10n.simFilter));

      // A calendar, which is a page of its own over the panel.
      await app.tap(tester, inPanel(find.text('Jul 2025')));
      await app.tap(tester, find.text('OK'));
      expect(find.byKey(runFilterPanelKey), findsOneWidget);

      await tester.tapAt(const Offset(300, 800));
      await app.settle(tester);
      expect(find.byKey(runFilterPanelKey), findsNothing);
    });

    testWidgets('is worked by the keyboard', (tester) async {
      await open(tester);
      final button = find.widgetWithText(OutlinedButton, l10n.simFilter);
      Focus.of(tester.element(find.text(l10n.simFilter))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await app.settle(tester);

      final seen = <String>{};
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        var inside = false;
        primaryFocus!.context!.visitAncestorElements((element) {
          inside = element.widget.key == runFilterPanelKey;
          return !inside;
        });
        expect(
          inside,
          isTrue,
          reason: 'the page under the panel took the focus',
        );
        seen.add('${primaryFocus!.hashCode}');
      }
      expect(seen.length, greaterThan(8));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(tester);
      expect(find.byKey(runFilterPanelKey), findsNothing);
      expect(
        Focus.of(tester.element(find.text(l10n.simFilter))).hasFocus,
        isTrue,
      );
      expect(button, findsOneWidget);
    });

    for (final language in ['en', 'es', 'pt']) {
      testWidgets('has room in the smallest window in $language', (
        tester,
      ) async {
        final scale = AppScale.steps.last;
        final locale = Locale(language);
        final l10n = lookupAppLocalizations(locale);
        await app.storeRun();
        await app.pump(
          tester,
          location: at('simulation/overview'),
          window: WindowGeometry.minimumSizeAt(scale),
          scale: scale,
          widest: true,
          locale: locale,
        );
        await app.tap(tester, find.text(l10n.simFilter));
        expect(tester.takeException(), isNull);

        // The last of it is a scroll away.
        await tester.ensureVisible(find.text(l10n.simFilterClear));
        await app.tap(tester, find.text(l10n.simFilterClear));
        expect(tester.takeException(), isNull);
        expect(find.text(l10n.simFilterNothing), findsOneWidget);
      });
    }
  });

  group('Earlier runs', () {
    /// A run of 5 January 2025, older than any other here. Returns its id.
    Future<String> storeOlderRun() async {
      final db = app.db;
      await app.storeRun();
      final run = await db.select(db.simulationRuns).getSingle();
      await (db.update(
        db.simulationRuns,
      )..where((r) => r.id.equals(run.id))).write(
        SimulationRunsCompanion(createdAt: Value(DateTime(2025, 1, 5, 9, 30))),
      );
      return run.id;
    }

    // In the menu a run goes by its studies and the time too.
    final rows = find.byType(PopupMenuItem<({String runId, bool delete})>);
    final inMenu = find.ancestor(
      of: find.textContaining(' · 1/5/2025 09:30'),
      matching: rows,
    );
    final onScreen = find.textContaining('Run of 1/5/2025.');

    testWidgets('opens one, and deletes it', (tester) async {
      final older = await storeOlderRun();
      await open(tester);
      expect(onScreen, findsNothing);

      await app.tap(tester, find.text(l10n.simEarlierRuns));
      expect(rows, findsNWidgets(2));
      await app.tap(tester, inMenu);
      expect(onScreen, findsOneWidget);
      expect(inPage(find.text('62%')), findsOneWidget);

      await app.tap(tester, find.text(l10n.simEarlierRuns));
      await app.tap(
        tester,
        find.descendant(of: inMenu, matching: find.byTooltip('Delete')),
      );
      // Asks first, by the name it had in the menu.
      Future<List<String>> stored() async => [
        for (final run in await app.db.select(app.db.simulationRuns).get())
          run.id,
      ];
      expect(find.textContaining('· 1/5/2025 09:30?'), findsOneWidget);
      expect(await stored(), contains(older));
      await app.tap(tester, find.widgetWithText(FilledButton, 'Delete'));
      expect(await stored(), allOf(hasLength(1), isNot(contains(older))));
      expect(onScreen, findsNothing);
      expect(inPage(find.text('62%')), findsOneWidget);
    });

    /// The page over a newest run that cannot be read, which has the menu alone.
    /// What it holds instead of a number is an error Riverpod does not try again.
    Future<void> openUnreadable(WidgetTester tester) async {
      final older = await storeOlderRun();
      await app.storeRun();
      await app.db.customStatement(
        "UPDATE simulation_run_orders SET takt_value = 'none' WHERE run_id <> ?",
        [older],
      );
      await app.pump(tester, location: at('simulation/overview'));
      expect(find.byType(RunBar), findsNothing);
    }

    testWidgets('is the way out of a run that cannot be read', (tester) async {
      await openUnreadable(tester);
      await app.tap(tester, find.text(l10n.simEarlierRuns));
      await app.tap(tester, inMenu);
      expect(onScreen, findsOneWidget);
      expect(inPage(find.text('62%')), findsOneWidget);
    });

    testWidgets('may be open when a run finishes', (tester) async {
      await openUnreadable(tester);
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      await tester.tap(find.text(l10n.simEarlierRuns));
      await tester.pump();
      for (var i = 0; i < 2000 && find.byType(RunBar).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      await app.settle(tester);

      // The page it was opened from is gone, and the new run stays.
      await app.tap(tester, inMenu);
      expect(tester.takeException(), isNull);
      expect(onScreen, findsNothing);
      expect(inPage(find.text('62%')), findsOneWidget);
    });
  });

  testWidgets('a filter nothing matches says so, and not 0%', (tester) async {
    await open(tester);
    await app.tap(tester, find.text(l10n.simFilter));
    await tester.enterText(find.byKey(orderFilterFieldKey), '9999');
    await app.settle(tester);
    expect(inPage(find.text(l10n.simFilterNoOrders)), findsOneWidget);
    expect(inPage(find.text('0%')), findsNothing);
  });

  testWidgets('PDF report is of what the page is filtered to', (tester) async {
    const files = MethodChannel('plugins.flutter.io/file_selector');
    final file = File(p.join(app.folder.path, 'report.pdf'));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      files,
      (call) async => file.path,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        files,
        null,
      ),
    );
    await open(tester);
    await app.tap(tester, find.text(l10n.simFilterReset));
    await app.tap(tester, find.text(l10n.simFilter));
    await tester.enterText(find.byKey(orderFilterFieldKey), '12, 5');
    await app.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await app.settle(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(WorkspaceHeader),
        matching: find.text(l10n.simReportExport),
      ),
    );
    // Built on another isolate, in real time.
    for (var i = 0; i < 2000 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(find.text(l10n.exportSaved(file.path)), findsOneWidget);

    /// How much the report on [filter] has to say.
    Future<int> texts(RunFilter filter) async {
      final run = app.container
          .read(simulationRunnerProvider(app.projectId))
          .value!;
      final bytes = await tester.runAsync(
        () => buildRunReportPdfInBackground(
          fonts: testPdfFonts(),
          report: runReportFor(
            slice: filterRun(run, filter),
            projectName: 'FlowMap example',
            l10n: l10n,
            locale: 'en',
            date: const DateStyle(locale: 'en').format,
            now: '12/24/2026 09:41',
          ),
        ),
      );
      return operatorCount(contentStreams(bytes!), 'BT');
    }

    final saved = operatorCount(contentStreams(file.readAsBytesSync()), 'BT');
    expect(saved, await texts(const RunFilter(orderNumbers: {5, 12})));
    expect(saved, lessThan(await texts(const RunFilter())));
  });

  testWidgets('with no run it says so and makes one', (tester) async {
    await app.pump(tester, location: at('simulation/overview'));
    expect(find.text(l10n.simulationNeverRun), findsOneWidget);
    expect(find.text(l10n.simFilter), findsNothing);
    final report = find.descendant(
      of: find.byType(WorkspaceHeader),
      matching: find.widgetWithText(TextButton, l10n.simReportExport),
    );
    expect(tester.widget<TextButton>(report).onPressed, isNull);

    await app.simulate(
      tester,
      press: find.widgetWithText(OutlinedButton, l10n.simulationRun),
    );
    expect(inPage(find.text('62%')), findsOneWidget);
    expect(tester.widget<TextButton>(report).onPressed, isNotNull);
  });

  testWidgets('with no run and a study that cannot, it offers none', (
    tester,
  ) async {
    await app.removeOrders(app.studies.last);
    await app.pump(tester, location: at('simulation/overview'));
    expect(find.text(l10n.simulationNeverRun), findsOneWidget);
    expect(find.text(l10n.simulationStudiesNotReady(1)), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, l10n.simulationRun),
      findsNothing,
    );
  });
}

/// The squares a painter draws.
class _Squares extends Fake implements Canvas {
  final drawn = <({Offset at, PaintingStyle style, Color color})>[];

  @override
  void drawRect(Rect rect, ui.Paint paint) =>
      drawn.add((at: rect.center, style: paint.style, color: paint.color));
}
