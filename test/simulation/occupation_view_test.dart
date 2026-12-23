import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/simulation/application/run_filter.dart';
import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';
import 'package:flowmap/src/features/simulation/presentation/occupation_view.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Occupation pane at the two ends of its height (#54, DESIGN.md §10.3).
///
/// **Mounted directly, at the pane's own size**, because what #52's sweep found
/// is a fact about this `Column` and the height it is handed — ~150 logical
/// pixels at 150 % in a 1280x720 window. Driving the whole app there to reach it
/// would be testing `AppScale`, which `app_scale_test.dart` already does.
void main() {
  final now = DateTime(2026, 8, 1);

  final project = Project(
    id: 'project-1',
    name: 'H2 2026',
    plantId: 'plant-1',
    shiftPatternId: 'pattern-1',
    createdAt: now,
    updatedAt: now,
    floatRedDays: 0,
    floatGreenDays: 30,
    occupationAmberPct: 85,
    occupationRedPct: 100,
  );

  /// A run carrying monthly capacity — the v25 column without which the pane
  /// says it cannot draw rather than drawing anything to overflow.
  ///
  /// **Twenty workcenters**, so the grid is taller than any pane here and there
  /// is something to scroll at both heights.
  ///
  /// [shutWithLoad] is one more, `HBM-04`: shut in August and asked for forty
  /// hours in it. [loadPastSchedule] asks for those hours in October instead,
  /// when every schedule here has ended.
  FilteredRun slice({bool shutWithLoad = false, bool loadPastSchedule = false}) {
    final ids = [for (var i = 0; i < 20; i++) 'wc-$i'];
    final result = SimRunResult(
      start: DateTime(2026, 8, 3),
      end: DateTime(2026, 9, 28),
      guard: DateTime(2027),
      steps: [
        if (shutWithLoad || loadPastSchedule)
          SimOrderStep(
            studyId: 'study-1',
            orderId: 'order-1',
            nodeId: 'node-1',
            workcenterId: loadPastSchedule ? 'wc-0' : 'HBM-04',
            queueStart: DateTime(2026, loadPastSchedule ? 10 : 8, 10),
            processStart: DateTime(2026, loadPastSchedule ? 10 : 9, 11),
            processEnd: DateTime(2026, loadPastSchedule ? 10 : 9, 13),
            changeoverIncurred: false,
            changeoverSeconds: 0,
            processSeconds: 40 * 3600,
            processSecondsBeforeRework: 40 * 3600,
          ),
      ],
      orders: const [],
      emptySlots: const [],
      busyByWorkcenter: {for (final id in ids) id: const Duration(hours: 60)},
      openByWorkcenter: {for (final id in ids) id: const Duration(hours: 200)},
      openByWorkcenterMonth: {
        for (final id in ids)
          id: {
            DateTime(2026, 8): const Duration(hours: 100),
            DateTime(2026, 9): const Duration(hours: 100),
          },
        if (shutWithLoad)
          'HBM-04': {
            DateTime(2026, 8): Duration.zero,
            DateTime(2026, 9): const Duration(hours: 100),
          },
      },
    );
    final run = StoredRun(
      id: 'run-1',
      projectId: project.id,
      createdAt: now,
      queues: const RunQueues([]),
      studies: const [],
      result: result,
      plan: const [],
      metrics: summariseRun(
        result: result,
        partNumbers: const {},
        workcenterNames: const {},
        theoreticalByOrder: const {},
      ),
    );
    return filterRun(run, const RunFilter());
  }

  /// Four workcenters open a hundred hours a month from July to October, loaded
  /// so that **no two orders the tests can meet are the same**: each month's and
  /// Q3's, worst or least first, and the default order of every period shown and
  /// of the wider columns. A sort that moved to another month, or fell back to
  /// the default, shows. Four, because three have only six orders to share out.
  FilteredRun ranked({DateTime? from, DateTime? to}) {
    const hours = {
      //       Jul Aug Sep Oct
      'wc-0': [90, 10, 20, 50],
      'wc-1': [20, 80, 30, 10],
      'wc-2': [30, 20, 60, 70],
      'wc-3': [10, 40, 10, 20],
    };
    final result = SimRunResult(
      start: DateTime(2026, 7, 1),
      end: DateTime(2026, 10, 31),
      guard: DateTime(2027),
      steps: [
        for (final MapEntry(key: id, value: load) in hours.entries)
          for (final (i, asked) in load.indexed)
            SimOrderStep(
              studyId: 'study-1',
              orderId: 'order-1',
              nodeId: 'node-1',
              workcenterId: id,
              queueStart: DateTime(2026, 7 + i, 10),
              processStart: DateTime(2026, 7 + i, 11),
              processEnd: DateTime(2026, 7 + i, 13),
              changeoverIncurred: false,
              changeoverSeconds: 0,
              processSeconds: asked * 3600,
              processSecondsBeforeRework: asked * 3600,
            ),
      ],
      orders: const [],
      emptySlots: const [],
      busyByWorkcenter: {
        for (final id in hours.keys) id: const Duration(hours: 160),
      },
      openByWorkcenter: {
        for (final id in hours.keys) id: const Duration(hours: 400),
      },
      openByWorkcenterMonth: {
        for (final id in hours.keys)
          id: {
            for (var month = 7; month <= 10; month++)
              DateTime(2026, month): const Duration(hours: 100),
          },
      },
    );
    return filterRun(
      StoredRun(
        id: 'run-1',
        projectId: project.id,
        createdAt: now,
        queues: const RunQueues([]),
        studies: const [],
        result: result,
        plan: const [],
        metrics: summariseRun(
          result: result,
          partNumbers: const {},
          workcenterNames: const {},
          theoreticalByOrder: const {},
        ),
      ),
      RunFilter(from: from, to: to),
    );
  }

  /// [of] mounted a second time is the same pane handed another slice, which is
  /// what moving the period slicer does to it.
  Future<void> mount(
    WidgetTester tester,
    Size pane, {
    bool shutWithLoad = false,
    bool loadPastSchedule = false,
    FilteredRun? of,
  }) async {
    // The width #52 measured at 150 % — narrow enough that the controls'
    // `Wrap` takes a second run, which is what made the header 197 — and at
    // least that window's height, so a taller pane is not clipped by the view.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(853, pane.height < 480 ? 480 : pane.height);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: pane,
              child: OccupationView(
                slice:
                    of ??
                    slice(
                      shutWithLoad: shutWithLoad,
                      loadPastSchedule: loadPastSchedule,
                    ),
                project: project,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, Finder finder) =>
      tester.getTopLeft(finder).dy;

  final grouping = find.text('Per Workcenter');

  testWidgets('a pane too short for its header scrolls as one, and fits', (
    tester,
  ) async {
    // #52's check 12: `BOTTOM OVERFLOWED BY 47 PIXELS`. A debug overflow is a
    // reported exception, so reaching the expectations is the first assertion.
    await mount(tester, const Size(700, 150));
    expect(tester.takeException(), isNull);

    // **Reachable, not pinned.** The controls scroll away with the grid here —
    // but they are still directly above it, which is the adjacency #16 argued
    // for, and a drag brings the grid under them.
    expect(grouping, findsOne);
    final before = top(tester, grouping);
    await tester.drag(find.byType(OccupationView), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(
      top(tester, grouping),
      lessThan(before),
      reason: 'below the threshold the controls scroll with the grid',
    );
  });

  testWidgets('a pane with room pins the controls, as it always has', (
    tester,
  ) async {
    await mount(tester, const Size(700, 700));
    expect(tester.takeException(), isNull);

    final before = top(tester, grouping);
    await tester.drag(find.text('wc-0').first, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(
      top(tester, grouping),
      before,
      reason: 'anywhere that fits today behaves exactly as it did',
    );
  });

  testWidgets('the legend sits with the chart it keys, not the controls', (
    tester,
  ) async {
    // It keys the bars' three colours and counts the workcenters they
    // aggregate — so when the chart scrolls away, so does its key.
    await mount(tester, const Size(700, 700));
    final legend = find.text('Process');
    final before = top(tester, legend);
    await tester.drag(find.text('wc-0').first, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(top(tester, legend), lessThan(before));
  });

  testWidgets('load in a month with no hours reads as over capacity', (
    tester,
  ) async {
    await mount(tester, const Size(700, 700), shutWithLoad: true);

    final over = find.text('>100%');
    expect(over, findsOne);
    final status = FlowStatus.of(tester.element(over));
    expect(tester.widget<Text>(over).style?.color, status.critical.ink);

    // Sorted by August, it is the worst there and not an absence.
    await tester.tap(find.text('Aug/26'));
    await tester.pumpAndSettle();
    expect(
      top(tester, find.text('HBM-04')),
      lessThan(top(tester, find.text('wc-0'))),
    );

    await tester.tap(find.text('Gap'));
    await tester.pumpAndSettle();
    expect(find.text('-40'), findsOne);
  });

  testWidgets('the chart marks its month as over too', (tester) async {
    // Every workcenter's schedule ends in September and the load is October's,
    // so the month has no capacity anywhere in view.
    await mount(tester, const Size(900, 700), loadPastSchedule: true);

    expect(find.text('Oct/26'), findsOne);
    final plot = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint && '${w.painter.runtimeType}' == '_OccupationPainter',
    );
    // Three month names, and a figure over each: 0%, 0% and >100%.
    expect(plot, paintsExactlyCountTimes(#drawParagraph, 6));
  });

  /// The rows of [ranked], top to bottom.
  List<String> order(WidgetTester tester) {
    final names = ['wc-0', 'wc-1', 'wc-2', 'wc-3'];
    return names..sort(
      (a, b) => top(tester, find.text(a)).compareTo(top(tester, find.text(b))),
    );
  }

  final arrow = find.byWidgetPredicate(
    (w) =>
        w is Icon &&
        (w.icon == Icons.arrow_upward || w.icon == Icons.arrow_downward),
  );

  /// The heading the arrow is on, or null where no column claims the sort.
  String? sortedBy(WidgetTester tester) {
    if (arrow.evaluate().isEmpty) return null;
    final heading = find.ancestor(of: arrow, matching: find.byType(InkWell));
    return tester
        .widget<Text>(
          find.descendant(of: heading.first, matching: find.byType(Text)),
        )
        .data;
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  group('the sort is by a month, not by a position (#94)', () {
    const pane = Size(850, 700);

    testWidgets('narrowed past its month, the grid is in its default order', (
      tester,
    ) async {
      await mount(tester, pane, of: ranked());
      await press(tester, 'Oct/26');
      expect(sortedBy(tester), 'Oct/26');
      expect(order(tester), ['wc-2', 'wc-0', 'wc-3', 'wc-1']);

      await mount(tester, pane, of: ranked(to: DateTime(2026, 8, 31)));
      expect(tester.takeException(), isNull);
      expect(find.text('Oct/26'), findsNothing);
      expect(sortedBy(tester), isNull);
      expect(order(tester), ['wc-0', 'wc-1', 'wc-3', 'wc-2']);

      // The month is back, and so is the sort the reader asked for.
      await mount(tester, pane, of: ranked());
      expect(sortedBy(tester), 'Oct/26');
      expect(order(tester), ['wc-2', 'wc-0', 'wc-3', 'wc-1']);
    });

    testWidgets('it follows its month when the columns before it go', (
      tester,
    ) async {
      await mount(tester, pane, of: ranked());
      // Twice, for least first: the direction has to stay with the month too.
      await press(tester, 'Aug/26');
      await press(tester, 'Aug/26');
      expect(order(tester), ['wc-0', 'wc-2', 'wc-3', 'wc-1']);

      await mount(tester, pane, of: ranked(from: DateTime(2026, 8)));
      expect(find.text('Jul/26'), findsNothing);
      expect(sortedBy(tester), 'Aug/26');
      expect(tester.widget<Icon>(arrow).icon, Icons.arrow_upward);
      expect(order(tester), ['wc-0', 'wc-2', 'wc-3', 'wc-1']);
    });

    // July starts on the same day as a quarter and a semester. October starts on
    // the same day as a quarter, and its position is past the end of every wider
    // grid. August starts on the same day as neither.
    for (final month in ['Jul/26', 'Aug/26', 'Oct/26']) {
      testWidgets('sorted by $month, no wider column inherits the arrow', (
        tester,
      ) async {
        await mount(tester, pane, of: ranked());
        await press(tester, month);

        for (final (shown, wider) in [
          ('Month', 'Quarter'),
          ('Quarter', 'Semester'),
          ('Semester', 'Year'),
        ]) {
          await press(tester, shown);
          await press(tester, wider);
          expect(tester.takeException(), isNull, reason: wider);
          expect(sortedBy(tester), isNull, reason: wider);
          expect(order(tester), [
            'wc-2',
            'wc-0',
            'wc-1',
            'wc-3',
          ], reason: wider);
        }
      });
    }

    testWidgets('a quarter sorts by itself, and not by its first month', (
      tester,
    ) async {
      await mount(tester, pane, of: ranked());
      // The hidden sort starts on Q3's own day, so pressing Q3 must begin a new
      // sort rather than turn July's round where nobody can see it.
      await press(tester, 'Jul/26');
      await press(tester, 'Month');
      await press(tester, 'Quarter');
      await press(tester, 'Q3 2026');
      expect(sortedBy(tester), 'Q3 2026');
      expect(tester.widget<Icon>(arrow).icon, Icons.arrow_downward);
      expect(order(tester), ['wc-1', 'wc-0', 'wc-2', 'wc-3']);

      await press(tester, 'Quarter');
      await press(tester, 'Month');
      expect(sortedBy(tester), isNull);
      expect(order(tester), ['wc-0', 'wc-1', 'wc-2', 'wc-3']);
    });
  });
}
