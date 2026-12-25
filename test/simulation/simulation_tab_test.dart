import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/common/part_palette.dart';
import 'package:flowmap/src/common/result_table.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/projects/presentation/readiness_strip.dart';
import 'package:flowmap/src/features/resources/application/resources_providers.dart';
import 'package:flowmap/src/features/simulation/presentation/gantt_painter.dart';
import 'package:flowmap/src/features/simulation/presentation/gantt_view.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_tabs.dart';
import 'package:flowmap/src/features/simulation/presentation/occupation_view.dart';
import 'package:flowmap/src/features/simulation/presentation/production_plan_tab.dart';
import 'package:flowmap/src/features/simulation/presentation/run_filter_control.dart';
import 'package:flowmap/src/features/simulation/presentation/simulation_workspace.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mounting tests for where a run is read (DESIGN.md §12.1, §11, §8).
///
/// **This mounted the study's Simulation tab until that tab was deleted.** A run
/// spans studies and is read in one place now, so the assertions moved to the
/// workspace that replaced it — the figures are unchanged, because both were
/// always one `StoredRun` through one `RunFilter`.
///
/// The readiness assertions moved further, to [Readiness] itself: it is under
/// the Simulate button in the header now, and mounting the whole workspace
/// screen to read a list needs a database.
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

  SimRunInput input({
    required List<StudyReadiness> readiness,
    bool ready = true,
  }) => SimRunInput(
    studies: ready
        ? [
            for (final study in readiness)
              SimStudy(
                id: study.studyId,
                name: study.name,
                nodes: const [],
                parts: const {},
                orders: const [],
                releaseInterval: const Duration(hours: 6),
              ),
          ]
        : const [],
    workcenters: const {},
    readiness: readiness,
  );

  StoredRun storedRun({
    SimAbortReason? abort,
    int orders = 4,
    int onTime = 3,
    int undelivered = 0,
    RunQueues queues = const RunQueues([
      (name: 'CLD-01', rule: DispatchRule.earliestDueDate),
    ]),
  }) {
    final result = SimRunResult(
      start: DateTime(2026, 8, 3),
      end: DateTime(2026, 8, 28),
      guard: DateTime(2027),
      steps: const [],
      orders: [
        for (var i = 0; i < orders; i++)
          SimOrderOutcome(
            studyId: 'study-1',
            orderId: 'o$i',
            sequence: i,
            partId: 'part-1',
            needDate: DateTime(2026, 8, 20),
            released: DateTime(2026, 8, 3),
            // The last few miss their need date, so on-time is not trivially 1.
            delivered: i >= orders - undelivered
                ? null
                : i < onTime
                ? DateTime(2026, 8, 19)
                : DateTime(2026, 8, 25),
          ),
      ],
      emptySlots: const [],
      busyByWorkcenter: const {'wc-1': Duration(hours: 60)},
      openByWorkcenter: const {'wc-1': Duration(hours: 100)},
      abort: abort,
    );

    return StoredRun(
      id: 'run-1',
      projectId: project.id,
      createdAt: now,
      queues: queues,
      studies: const [],
      result: result,
      plan: [
        for (final outcome in result.orders)
          ProductionPlanRow(
            outcome: outcome,
            partNumber: 'PN1',
            partDescription: 'Body D S',
            customerProject: 'Project C',
            batchNumber: 'B-00${outcome.sequence}',
            batchSize: 4,
            materialDate: DateTime(2026, 8, 1),
            theoreticalLeadTime: const Duration(hours: 6),
          ),
      ],
      metrics: summariseRun(
        result: result,
        partNumbers: const {'part-1': 'PN1'},
        workcenterNames: const {'wc-1': 'CLD-01'},
        theoreticalByOrder: const {},
      ),
    );
  }

  SimulationRunStudy study(String id, String name) => SimulationRunStudy(
    runId: 'run-1',
    studyId: id,
    name: name,
    releaseSeconds: const Duration(hours: 6).inSeconds,
    startBufferDays: 0,
  );

  /// A run across two lines whose parts are both called `PN2` (§8.1.2).
  ///
  /// Legal, because `DemandParts` is unique on `{studyId, partNumber}` (§16.15)
  /// — and the case the Study column exists for: without it the table shows two
  /// rows reading identically.
  StoredRun twoStudyRun() {
    final result = SimRunResult(
      start: DateTime(2026, 8, 3),
      end: DateTime(2026, 8, 28),
      guard: DateTime(2027),
      steps: const [],
      orders: [
        SimOrderOutcome(
          studyId: 'study-1',
          orderId: 'o-1',
          sequence: 0,
          partId: 'part-1',
          needDate: DateTime(2026, 8, 20),
          released: DateTime(2026, 8, 3),
          delivered: DateTime(2026, 8, 10),
        ),
        SimOrderOutcome(
          studyId: 'study-2',
          orderId: 'o-2',
          sequence: 0,
          partId: 'part-2',
          needDate: DateTime(2026, 8, 20),
          released: DateTime(2026, 8, 3),
          delivered: DateTime(2026, 8, 12),
        ),
      ],
      emptySlots: const [],
      busyByWorkcenter: const {'wc-1': Duration(hours: 60)},
      openByWorkcenter: const {'wc-1': Duration(hours: 100)},
    );

    return StoredRun(
      id: 'run-1',
      projectId: project.id,
      createdAt: now,
      queues: const RunQueues([(name: 'CLD-01', rule: DispatchRule.fifo)]),
      studies: [study('study-1', 'Cell 2B'), study('study-2', 'Cell 3A')],
      result: result,
      plan: const [],
      metrics: summariseRun(
        result: result,
        partNumbers: const {'part-1': 'PN2', 'part-2': 'PN2'},
        workcenterNames: const {'wc-1': 'CLD-01'},
        theoreticalByOrder: const {},
      ),
    );
  }

  /// Two studies, and a plan row for each — `twoStudyRun`'s plan is empty, and
  /// an empty plan cannot show a plan table ignoring a filter.
  StoredRun twoStudyPlanRun() {
    final base = twoStudyRun();
    return StoredRun(
      id: base.id,
      projectId: base.projectId,
      createdAt: base.createdAt,
      queues: base.queues,
      studies: base.studies,
      result: base.result,
      metrics: base.metrics,
      plan: [
        for (final outcome in base.result.orders)
          ProductionPlanRow(
            outcome: outcome,
            partNumber: outcome.studyId == 'study-1' ? 'KEPT-1' : 'DROPPED-2',
            partDescription: null,
            customerProject: null,
            batchNumber: null,
            batchSize: null,
            materialDate: null,
            theoreticalLeadTime: const Duration(hours: 6),
          ),
      ],
    );
  }

  /// Opens every filter there is, behind the one button (#119).
  Future<void> openFilters(WidgetTester tester) async {
    if (find.byKey(runFilterPanelKey).evaluate().isNotEmpty) return;
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
  }

  /// Opens the filters' picker labelled [label], or closes it.
  ///
  /// In the panel, because the page names what is filtered too.
  Future<void> openPicker(WidgetTester tester, String label) async {
    await openFilters(tester);
    final button = find.descendant(
      of: find.byKey(runFilterPanelKey),
      matching: find.textContaining(label),
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// [tab] is which of the five results tabs to mount (#7).
  ///
  /// **It is a parameter because the view is a location.** These tests used to
  /// tap a `SegmentedButton` to move between the run's views; there is no
  /// button to tap — moving between tabs is `context.go`, and what a tab shows
  /// is decided before the widget is built. So a test that wants the plan
  /// mounts the plan, which is also what the router does.
  Future<void> pump(
    WidgetTester tester, {
    required SimRunInput assembled,
    StoredRun? run,
    SimulationTab tab = SimulationTab.overview,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          simRunInputProvider(
            project.id,
          ).overrideWith((ref) async => assembled),
          simulationRunnerProvider(
            project.id,
          ).overrideWith(() => _StubRunner(run)),
          projectRunsProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          // The filter panel offers studies, cells and lines from the plant
          // rather than from the run (§12.1), so it asks for both even on a
          // project that has never run.
          studiesProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          plantLinesProvider(
            project.plantId,
          ).overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SimulationWorkspace(project: project, tab: tab),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Simulate itself is no longer on this tab — it is in the project's header
  // (§12.1), so it can be pressed from any of the six. What it is gated on,
  // `SimRunInput.canRun`, is a pure predicate covered eight ways in
  // `simulation_repository_test.dart`; what is left here is what the tab shows
  // about a run it cannot make.

  testWidgets('nothing flagged says so rather than showing an empty run', (
    tester,
  ) async {
    await pump(tester, assembled: const SimRunInput.empty());

    expect(find.text('No study is selected for a run'), findsOne);
  });

  testWidgets('an unready study names itself and says what is wrong', (
    tester,
  ) async {
    // **Mounted directly**, because this is a strip under the header (#7)
    // rather than a tab — and the whole screen needs a database to reach. What
    // is asserted is unchanged across three homes now: a study that cannot run
    // is named, and the reason is a sentence rather than a state.
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReadinessStrip(
            input: input(
              ready: false,
              readiness: const [
                StudyReadiness(
                  studyId: 'study-1',
                  name: 'Current state',
                  problems: [SimAssemblyProblem.unboundStep],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // **The count, then the study and its first problem on one line.** The
    // panel this replaced bulleted every problem under a heading; a strip is
    // chrome, so it says the first one and the study's own tab is where a
    // reader fixes it.
    expect(find.text('1 study is not ready to run'), findsOne);
    expect(
      find.text(
        'Current state: A step targets no workcenter, or its pool is empty.',
      ),
      findsOne,
    );
  });

  group('a study that runs with a warning (§11)', () {
    const sentence =
        'The chosen pacemaker is no longer in this flow, so the study is paced '
        'automatically.';

    Future<void> strip(
      WidgetTester tester, {
      required bool ready,
      required List<StudyReadiness> readiness,
    }) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReadinessStrip(input: input(ready: ready, readiness: readiness)),
        ),
      ),
    );

    const warned = StudyReadiness(
      studyId: 'study-1',
      name: 'Current state',
      problems: [],
      warnings: [SimAssemblyWarning.paceSetterLost],
    );

    testWidgets('says what it is, and is not called unready', (tester) async {
      await strip(tester, ready: true, readiness: const [warned]);

      expect(warned.isReady, isTrue);
      expect(find.text('Current state: $sentence'), findsOne);
      expect(find.textContaining('not ready'), findsNothing);
      final context = tester.element(find.byType(ReadinessStrip));
      expect(
        tester
            .widget<Material>(
              find.descendant(
                of: find.byType(ReadinessStrip),
                matching: find.byType(Material),
              ),
            )
            .color,
        FlowStatus.of(context).warning.fill,
        reason: 'red is for what stops the run',
      );
    });

    testWidgets('is told beside one that cannot run', (tester) async {
      // The blocked study also lost its pacemaker, and gets one line: why it
      // cannot run.
      await strip(
        tester,
        ready: false,
        readiness: const [
          warned,
          StudyReadiness(
            studyId: 'study-2',
            name: 'Future state',
            problems: [SimAssemblyProblem.unboundStep],
            warnings: [SimAssemblyWarning.paceSetterLost],
          ),
        ],
      );

      expect(find.text('1 study is not ready to run'), findsOne);
      expect(
        find.text(
          'Future state: A step targets no workcenter, or its pool is empty.',
        ),
        findsOne,
      );
      expect(find.text('Current state: $sentence'), findsOne);
      expect(find.textContaining(sentence), findsOne);
    });

    testWidgets('and a study with neither says nothing', (tester) async {
      await strip(
        tester,
        ready: true,
        readiness: const [
          StudyReadiness(studyId: 'study-1', name: 'Fine one', problems: []),
        ],
      );
      expect(
        find.descendant(
          of: find.byType(ReadinessStrip),
          matching: find.byType(Text),
        ),
        findsNothing,
      );
      expect(tester.getSize(find.byType(ReadinessStrip)).height, 0);
    });
  });

  testWidgets('a ready study is not listed as a problem', (tester) async {
    // The other half, and the one that would fail silently: a panel that lists
    // every study rather than every unready one turns "one line is broken" into
    // a wall the reader has to scan.
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReadinessStrip(
            input: input(
              ready: false,
              readiness: const [
                StudyReadiness(
                  studyId: 'study-1',
                  name: 'Broken one',
                  problems: [SimAssemblyProblem.noTakt],
                ),
                StudyReadiness(
                  studyId: 'study-2',
                  name: 'Fine one',
                  problems: [],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Broken one'),
      findsOne,
      reason: 'the strip names the study that cannot run',
    );
    expect(find.text('Fine one'), findsNothing);
  });

  testWidgets('a ready project with no run yet says so', (tester) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
    );

    expect(find.text('No run yet'), findsOne);
  });

  testWidgets('a finished run reports §8 and names the bottleneck', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
    );

    // 3 of 4 on time.
    expect(find.text('75%'), findsOne);
    expect(find.text('1 of 4 orders was late'), findsOne);
    // Both rankings, and the workcenter named from the stored snapshot rather
    // than from a workcenter row that may no longer exist.
    expect(find.text('Ranked by queue time'), findsOne);
    expect(find.text('Ranked by share of the flow'), findsOne);
    expect(find.text('Per part number'), findsOne);
    // Once in the per-part table and once per plan row below it.
    expect(find.text('PN1'), findsWidgets);
  });

  testWidgets('the run header names the queue every workcenter shared', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(
        queues: const RunQueues([
          (name: 'CLD-01', rule: DispatchRule.fifo),
          (name: 'MIL-02', rule: DispatchRule.fifo),
        ]),
      ),
    );

    expect(find.textContaining('FIFO'), findsOne);
    // And nothing beneath it. Repeating one shared rule per workcenter is the
    // same word twice, and the header used to carry a count of overrides of a
    // rule the run no longer has (§7.3).
    expect(find.textContaining('CLD-01:'), findsNothing);
  });

  testWidgets('a run whose workcenters differ says mixed, and says which', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(
        queues: const RunQueues([
          (name: 'CLD-01', rule: DispatchRule.earliestDueDate),
          (name: 'MIL-02', rule: DispatchRule.fifo),
        ]),
      ),
    );

    // `mixed` alone would say the run is not one thing without saying what it
    // is, which is the complaint the old override count answered badly.
    expect(find.textContaining('. Dispatch rules are mixed. '), findsOne);
    expect(find.textContaining('mixed'), findsOne);
    expect(find.textContaining('CLD-01: Earliest need date'), findsOne);
    expect(find.textContaining('MIL-02: FIFO'), findsOne);
  });

  testWidgets('one study means no Study column on the per-part table', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
    );

    // §8.5's rule: every row would hold the same answer, so the column says
    // nothing the tab has not said.
    expect(find.text('Per part number'), findsOne);
    expect(find.text('Study'), findsNothing);
  });

  testWidgets('the Parts table carries the legend swatch (§8.6)', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
    );

    // One part, so the first colour — and the swatch is beside the number
    // rather than in a strip of its own.
    final swatch = tester.widget<Container>(
      find
          .descendant(
            of: find.ancestor(
              of: find.text('PN1').first,
              matching: find.byType(Row),
            ),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = swatch.decoration! as BoxDecoration;
    expect(decoration.color, partPalette.first.fill);
  });

  testWidgets('two studies sharing a part number are told apart (§8.1.2)', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: twoStudyRun(),
    );

    expect(find.text('Study'), findsOne);
    // Two rows, both `PN2`, and the only thing separating them is the column.
    expect(find.text('PN2'), findsExactly(2));
    // The names the studies had when the run was made (§7.10).
    //
    // **Two of each now, not one** (#7): the overview gained a chip per study
    // saying which the run covers, so each name appears once on that row and
    // once in the table's Study column. Asserted as a count rather than
    // narrowed to the table, because the chip carrying the same name is the
    // point of the row — a study in the run and a study in the table must be
    // the same study.
    expect(find.text('Cell 2B'), findsExactly(2));
    expect(find.text('Cell 3A'), findsExactly(2));
  });

  group('the parts table sorts by a column, not by a position (#98)', () {
    /// Two studies, and in Cell 2B four parts that **no two columns put in the
    /// same order, either way up, and none in the default one**. A sort that
    /// moved to another column, or fell back to the default, shows.
    StoredRun rankedRun() {
      const parts = [
        // Days in the flow and days early, a pair per delivered order. A null is
        // an order the run never delivered.
        (study: 'study-1', number: 'PN-1001-1', orders: [(10, 1), (10, 1)]),
        (study: 'study-2', number: 'PN-1008-1', orders: [(6, 4)]),
        (
          study: 'study-1',
          number: 'PN-1015',
          orders: [(4, 5), null, null, null, null],
        ),
        (
          study: 'study-1',
          number: 'PN-1029',
          orders: [(7, -1), (7, -1), (7, -1)],
        ),
        (
          study: 'study-1',
          number: 'PN-1064',
          orders: [(12, 3), (12, 3), (12, 3), (12, -1)],
        ),
      ];
      final released = DateTime(2026, 8, 3);
      final result = SimRunResult(
        start: released,
        end: DateTime(2026, 8, 28),
        guard: DateTime(2027),
        steps: const [],
        orders: [
          for (final part in parts)
            for (final (i, order) in part.orders.indexed)
              SimOrderOutcome(
                studyId: part.study,
                orderId: '${part.number}-$i',
                sequence: i,
                partId: part.number,
                needDate: order == null
                    ? DateTime(2026, 8, 20)
                    : released.add(Duration(days: order.$1 + order.$2)),
                released: released,
                delivered: order == null
                    ? null
                    : released.add(Duration(days: order.$1)),
              ),
        ],
        emptySlots: const [],
        busyByWorkcenter: const {},
        openByWorkcenter: const {},
      );
      return StoredRun(
        id: 'run-1',
        projectId: project.id,
        createdAt: now,
        queues: const RunQueues([]),
        studies: [study('study-1', 'Cell 2B'), study('study-2', 'Cell 2C')],
        result: result,
        plan: const [],
        metrics: summariseRun(
          result: result,
          partNumbers: {for (final part in parts) part.number: part.number},
          workcenterNames: const {},
          theoreticalByOrder: const {},
        ),
      );
    }

    final table = find.byWidgetPredicate(
      (w) => w is SortableResultTable<(int, PartMetrics)>,
    );
    Finder inTable(Finder finder) =>
        find.descendant(of: table, matching: finder);

    Future<void> mount(WidgetTester tester) async {
      // Tall enough that the parts table, last on the page, is on screen.
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, assembled: input(readiness: const []), run: rankedRun());
      expect(inTable(find.text('Study')), findsOne);
    }

    Future<void> press(WidgetTester tester, String heading) async {
      await tester.tap(inTable(find.text(heading)));
      await tester.pumpAndSettle();
    }

    /// Checks Cell 2B in the Studies picker, or unchecks it.
    Future<void> toggleStudy(WidgetTester tester) async {
      final study = find.widgetWithText(CheckboxMenuButton, 'Cell 2B');
      if (study.evaluate().isEmpty) await openPicker(tester, 'Studies · ');
      await tester.tap(study);
      await tester.pumpAndSettle();
    }

    /// The part numbers, top to bottom.
    List<String> order(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(
        inTable(find.textContaining('PN-')),
      ))
        text.data!,
    ];

    /// The heading the arrow is on and which way it points, or null where no
    /// column claims the sort.
    (String, IconData)? sortedBy(WidgetTester tester) {
      final arrow = inTable(find.byType(Icon));
      if (arrow.evaluate().isEmpty) return null;
      final heading = find.ancestor(of: arrow, matching: find.byType(InkWell));
      final label = find.descendant(
        of: heading.first,
        matching: find.byType(Text),
      );
      return (
        tester.widget<Text>(label).data!,
        tester.widget<Icon>(arrow).icon!,
      );
    }

    // Every column after Study, greatest first: the direction has to stay with
    // the column too, and ascending is what a table falls back to.
    for (final (heading, sorted) in const [
      ('Orders', ['PN-1015', 'PN-1064', 'PN-1029', 'PN-1001-1']),
      ('Delivered', ['PN-1064', 'PN-1029', 'PN-1001-1', 'PN-1015']),
      ('On time', ['PN-1064', 'PN-1001-1', 'PN-1015', 'PN-1029']),
      ('Average lead time', ['PN-1064', 'PN-1001-1', 'PN-1029', 'PN-1015']),
      ('Average float', ['PN-1015', 'PN-1064', 'PN-1001-1', 'PN-1029']),
    ]) {
      testWidgets('sorted by $heading, it stays there when Study goes', (
        tester,
      ) async {
        await mount(tester);
        await press(tester, heading);
        await press(tester, heading);
        expect(sortedBy(tester), (heading, Icons.arrow_downward));

        await toggleStudy(tester);
        expect(inTable(find.text('Study')), findsNothing);
        expect(sortedBy(tester), (heading, Icons.arrow_downward));
        expect(order(tester), sorted);
      });
    }

    testWidgets('sorted by Study, it is in its default order while Study is '
        'gone', (tester) async {
      const byStudy = [
        'PN-1008-1',
        'PN-1001-1',
        'PN-1015',
        'PN-1029',
        'PN-1064',
      ];
      await mount(tester);
      await press(tester, 'Study');
      await press(tester, 'Study');
      expect(sortedBy(tester), ('Study', Icons.arrow_downward));
      expect(order(tester), byStudy);

      await toggleStudy(tester);
      expect(inTable(find.text('Study')), findsNothing);
      expect(sortedBy(tester), isNull);
      expect(order(tester), ['PN-1001-1', 'PN-1015', 'PN-1029', 'PN-1064']);

      // The column is back, and so is the sort the reader asked for.
      await toggleStudy(tester);
      expect(sortedBy(tester), ('Study', Icons.arrow_downward));
      expect(order(tester), byStudy);
    });
  });

  testWidgets('the production plan lists every order the run placed', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
      tab: SimulationTab.plan,
    );

    // The plan has no heading of its own: its tab is that, and it is in the
    // workspace's header (#116).
    expect(find.byType(ProductionPlanTab), findsOne);

    // The Order column is the sequence position, 1-based — the same number the
    // demand grid's row header shows, not a works order number (§9.1).
    expect(find.text('1'), findsWidgets);
    expect(find.text('4'), findsWidgets);

    // The demand half comes from the run's own snapshot, so a plan stays
    // readable after the sequence beneath it is edited (§7.10).
    expect(find.text('B-000'), findsOne);
    expect(find.text('B-003'), findsOne);
    expect(find.text('Project C'), findsWidgets);

    // The description rides in on the same snapshot, and is read from the run
    // rather than from the part it names (§16.14).
    expect(find.text('Description'), findsOne);
    expect(find.text('Body D S'), findsWidgets);

    // Both lead times, theoretical first. Actual is order end minus order
    // start, so it is not the stored figure beside it — the two disagreeing is
    // the queueing, which is the reason both columns are here.
    expect(find.text('Theoretical LT'), findsOne);
    expect(find.text('Actual LT'), findsOne);
    expect(find.text('Order end'), findsOne);
    expect(find.text('Delivery'), findsNothing);
  });

  /// A run whose orders are all due 20 August, one for each of [ends].
  StoredRun runEnding(List<DateTime?> ends) {
    final result = SimRunResult(
      start: DateTime(2026, 8, 3),
      end: DateTime(2026, 8, 28),
      guard: DateTime(2027),
      steps: const [],
      orders: [
        for (final (i, end) in ends.indexed)
          SimOrderOutcome(
            studyId: 'study-1',
            orderId: 'o$i',
            sequence: i,
            partId: 'part-1',
            needDate: DateTime(2026, 8, 20),
            released: DateTime(2026, 8, 3),
            delivered: end,
          ),
      ],
      emptySlots: const [],
      busyByWorkcenter: const {},
      openByWorkcenter: const {},
    );
    return StoredRun(
      id: 'run-1',
      projectId: project.id,
      createdAt: now,
      queues: const RunQueues([]),
      studies: const [],
      result: result,
      plan: [
        for (final outcome in result.orders)
          ProductionPlanRow(
            outcome: outcome,
            partNumber: 'PN-1001',
            partDescription: null,
            customerProject: null,
            batchNumber: null,
            batchSize: null,
            materialDate: null,
            theoreticalLeadTime: null,
          ),
      ],
      metrics: summariseRun(
        result: result,
        partNumbers: const {'part-1': 'PN-1001'},
        workcenterNames: const {},
        theoreticalByOrder: const {},
      ),
    );
  }

  testWidgets('both plans colour what is late, not what is due today', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(
      tester,
      assembled: input(readiness: const []),
      run: runEnding([
        // Ten in the morning of the need date, the midnight that ends it, a
        // day after that, and never.
        DateTime(2026, 8, 20, 10),
        DateTime(2026, 8, 21),
        DateTime(2026, 8, 22),
        null,
      ]),
      tab: SimulationTab.plan,
    );

    List<String?> coloured() {
      final error = Theme.of(
        tester.element(find.byType(ProductionPlanTab)),
      ).colorScheme.error;
      return [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          if (text.style?.color == error) text.data,
      ];
    }

    expect(find.text('14.0 h'), findsOne);
    expect(coloured(), ['0 s', '-1.0 d']);

    await tester.tap(find.text('Combined'));
    await tester.pumpAndSettle();
    expect(find.text('14.0 h'), findsOne);
    expect(coloured(), unorderedEquals(['0 s', '-1.0 d']));
  });

  for (final (ends, average) in [
    // An hour late and half an hour late: 45 minutes, which is not 0 days.
    ([DateTime(2026, 8, 21, 0, 30), DateTime(2026, 8, 21, 1)], -1),
    // The midnight that ends the need date, which is late, and the one that
    // starts it, which is not a day early.
    ([DateTime(2026, 8, 21)], -1),
    ([DateTime(2026, 8, 20)], 0),
    ([DateTime(2026, 8, 20, 9), DateTime(2026, 8, 20, 15)], 0),
    ([DateTime(2026, 8, 17, 9)], 3),
  ]) {
    testWidgets('the average reads as its cells do, for orders ended $ends', (
      tester,
    ) async {
      final run = runEnding(ends);
      expect(run.result.orders.map((o) => o.daysEarly), everyElement(average));

      await pump(
        tester,
        assembled: input(readiness: const []),
        run: run,
        tab: SimulationTab.float,
      );

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Tooltip && w.message == '$average days of float on average.',
        ),
        // The month's and the corner's.
        findsNWidgets(2),
      );
    });
  }

  testWidgets('a run stored before v12 shows dashes, not invented data', (
    tester,
  ) async {
    // The Cell 2B run: its order rows predate the four columns the plan
    // reads, and §16.13 chose a blank over a backfill from today's demand.
    final run = storedRun();
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: StoredRun(
        id: run.id,
        projectId: run.projectId,
        createdAt: run.createdAt,
        queues: run.queues,
        studies: run.studies,
        result: run.result,
        metrics: run.metrics,
        plan: [
          for (final outcome in run.result.orders)
            ProductionPlanRow(
              outcome: outcome,
              partNumber: 'PN1',
              partDescription: null,
              customerProject: null,
              batchNumber: null,
              batchSize: null,
              materialDate: null,
              theoreticalLeadTime: null,
            ),
        ],
      ),
      tab: SimulationTab.plan,
    );

    // Still a plan — the six columns the run did record are all there.
    // The plan has no heading of its own: its tab is that, and it is in the
    // workspace's header (#116).
    expect(find.byType(ProductionPlanTab), findsOne);
    expect(find.text('—'), findsWidgets);
    expect(find.text('Project C'), findsNothing);
  });

  testWidgets('each of the five tabs is mounted by its own location (#7)', (
    tester,
  ) async {
    // **The view is no longer a button this test can press.** It was a
    // `SegmentedButton` over three `IndexedStack` children and `setState`; it
    // is five tabs over five URLs, so moving between them is `context.go` and
    // what shows is decided before the widget builds. Tapping a tab here would
    // be testing `go_router`.
    //
    // So this mounts each location and asserts two things: the body that
    // location names, and that the row saying which run it is survives every
    // one of them. The on-time figure is the overview's alone (#119).
    Future<void> mount(SimulationTab tab) => pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
      tab: tab,
    );

    final line = find.textContaining('Run of ');
    await mount(SimulationTab.overview);
    expect(line, findsOne);
    expect(find.text('75%'), findsOne);
    expect(find.text('Ranked by queue time'), findsOne);
    // The five labels and the definitions beside them are in the workspace's
    // header, and `shell_test.dart` holds those.
    expect(
      find.textContaining('A gap is a workcenter not running'),
      findsNothing,
      reason: 'behind the affordance, not painted beside it',
    );

    await mount(SimulationTab.gantt);
    expect(line, findsOne);
    expect(find.text('75%'), findsNothing);
    // This fixture stores no steps, which is exactly what a Gantt has nothing
    // to draw from.
    expect(
      find.text('This run recorded no steps, so there is nothing to draw.'),
      findsOne,
    );

    await mount(SimulationTab.occupation);
    expect(line, findsOne);
    // This fixture's run carries no monthly capacity — which is every run made
    // before v25 — so the view says why rather than drawing an empty chart.
    expect(
      find.byType(OccupationView),
      findsOne,
      reason: 'the occupation location mounts the occupation view',
    );
  });

  testWidgets('an aborted run says why rather than just reading badly', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(abort: SimAbortReason.horizonExceeded, onTime: 0),
    );

    expect(find.textContaining('Demand exceeds capacity'), findsOne);
  });

  testWidgets('a run that ended with orders outstanding says so', (
    tester,
  ) async {
    // Nothing aborted it: the events ran out with work still to do, which used
    // to leave this page with nothing on it but a low on-time figure.
    final assembled = input(
      readiness: const [
        StudyReadiness(
          studyId: 'study-1',
          name: 'Current state',
          problems: [],
        ),
      ],
    );
    // On every view of the run, since it qualifies what each of them shows.
    for (final tab in SimulationTab.values) {
      await pump(
        tester,
        assembled: assembled,
        run: storedRun(undelivered: 2),
        tab: tab,
      );
      expect(
        find.textContaining('2 orders were never delivered'),
        findsOne,
        reason: tab.name,
      );
    }
  });

  testWidgets('a takt that changes or runs out inside the run is told on every '
      'view', (tester) async {
    final base = twoStudyPlanRun();
    final run = StoredRun(
      id: base.id,
      projectId: base.projectId,
      createdAt: base.createdAt,
      queues: base.queues,
      studies: [
        study(
          'study-1',
          'Cell 2B',
        ).copyWith(nextTaktChange: Value(DateTime(2026, 8, 17))),
        study(
          'study-2',
          'Cell 3A',
        ).copyWith(cadenceEndedAt: Value(DateTime(2026, 8, 21))),
      ],
      result: base.result,
      metrics: base.metrics,
      plan: base.plan,
    );
    for (final tab in SimulationTab.values) {
      await pump(
        tester,
        assembled: input(readiness: const []),
        run: run,
        tab: tab,
      );
      expect(
        find.text('The takt changed on 8/17/2026, inside this run.'),
        findsOne,
        reason: tab.name,
      );
      expect(
        find.textContaining('Cell 3A stopped opening orders on 8/21/2026'),
        findsOne,
        reason: tab.name,
      );
    }
  });

  testWidgets('a run that delivered everything carries no such banner', (
    tester,
  ) async {
    await pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(
            studyId: 'study-1',
            name: 'Current state',
            problems: [],
          ),
        ],
      ),
      run: storedRun(),
    );
    expect(find.textContaining('never delivered'), findsNothing);
  });

  testWidgets('a study filter narrows every table on the page', (tester) async {
    // **The workspace's first end-to-end test** (§3.7). The field reported the
    // filter doing nothing; `run_filter.dart` is covered and correct, so what
    // this pins is the wiring between the filter and what is on screen.
    final run = twoStudyRun();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          simRunInputProvider(project.id).overrideWith(
            (ref) async => input(
              readiness: const [
                StudyReadiness(
                  studyId: 'study-1',
                  name: 'Cell-2B',
                  problems: [],
                ),
              ],
            ),
          ),
          simulationRunnerProvider(
            project.id,
          ).overrideWith(() => _StubRunner(run)),
          projectRunsProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          studiesProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          plantLinesProvider(
            project.plantId,
          ).overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SimulationWorkspace(
              project: project,
              // The plan is where the part numbers are (#7).
              tab: SimulationTab.plan,
              // Arriving from a study drives the same filter the picker sets,
              // and states the expectation without a menu interaction.
              initialStudyId: 'study-1',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Two orders in the run, one in the study. Every figure on the page is
    // supposed to be about the slice, so the other study's section heading must
    // not be on it — and the overview, a tab away, must count one order, not
    // two.
    expect(find.text('Cell 3A'), findsNothing);
    expect(find.text('1 of 1', skipOffstage: false), findsOne);
  });

  testWidgets('the production plan lists the slice, not the whole run', (
    tester,
  ) async {
    // **The bug the field reported.** `FilteredRun` has carried a correctly
    // filtered plan since the combined view was built, and the table read
    // `run.plan` instead — so the largest table on the page ignored the filter
    // while the headline above it obeyed, and the page disagreed with itself.
    final run = twoStudyPlanRun();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          simRunInputProvider(project.id).overrideWith(
            (ref) async => input(
              readiness: const [
                StudyReadiness(
                  studyId: 'study-1',
                  name: 'Cell-2B',
                  problems: [],
                ),
              ],
            ),
          ),
          simulationRunnerProvider(
            project.id,
          ).overrideWith(() => _StubRunner(run)),
          projectRunsProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          studiesProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          plantLinesProvider(
            project.plantId,
          ).overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SimulationWorkspace(
              project: project,
              tab: SimulationTab.plan,
              initialStudyId: 'study-1',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // One study's part number is on the plan and the other's is not. Both rows
    // exist in `run.plan`; only one belongs to the slice.
    expect(find.text('KEPT-1'), findsWidgets);
    expect(find.text('DROPPED-2'), findsNothing);
  });

  testWidgets('checking a study in the picker narrows the page', (
    tester,
  ) async {
    // **Through the control, not around it.** The test above sets the filter
    // from the route and proves the plumbing; the field says the picker still
    // does nothing, so this drives the picker.
    //
    // **The names come off the run, not off `studiesProvider`** (§7.6). The
    // overrides below are what the screen around the bar needs; the picker
    // itself reads `run.studies`, which is why this taps the `Cell 2B` the run
    // recorded rather than the `Cell-2B` the project has today.
    // That is §7.10 working as intended: a run says what it was made of.
    final run = twoStudyPlanRun();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          simRunInputProvider(project.id).overrideWith(
            (ref) async => input(
              readiness: const [
                StudyReadiness(
                  studyId: 'study-1',
                  name: 'Cell-2B',
                  problems: [],
                ),
              ],
            ),
          ),
          simulationRunnerProvider(
            project.id,
          ).overrideWith(() => _StubRunner(run)),
          projectRunsProvider(
            project.id,
          ).overrideWith((ref) => Stream.value(const [])),
          // The picker offers the project's live studies, so this is what
          // decides whether the menu has anything in it at all.
          studiesProvider(project.id).overrideWith(
            (ref) => Stream.value([
              Study(
                id: 'study-1',
                projectId: project.id,
                productionCellId: 'cell-1',
                productionLineId: 'line-1',
                name: 'Cell-2B',
                includeInSimulation: true,
                startBufferDays: 0,
                createdAt: now,
                updatedAt: now,
              ),
              Study(
                id: 'study-2',
                projectId: project.id,
                productionCellId: 'cell-1',
                productionLineId: 'line-2',
                name: 'Cell-3A',
                includeInSimulation: true,
                startBufferDays: 0,
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
          plantLinesProvider(
            project.plantId,
          ).overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SimulationWorkspace(
              project: project,
              tab: SimulationTab.plan,

              // The part numbers this asserts on are the plan's (#7).
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Unfiltered: both studies' parts are on the plan.
    expect(find.text('KEPT-1'), findsWidgets);
    expect(find.text('DROPPED-2'), findsWidgets);

    // Open the Studies picker and check the first study.
    await openPicker(tester, 'Studies');
    await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Cell 2B'));
    await tester.pumpAndSettle();

    expect(find.text('KEPT-1'), findsWidgets);
    expect(find.text('DROPPED-2'), findsNothing);
  });

  /// §7.5's three, driven through their controls.
  ///
  /// `run_filter_test` asserts what they *mean*; these assert that the bar is
  /// wired to them — which is the half the field reported missing the last time
  /// a picker was added and did nothing.
  group('the project, part and order filters (§7.5)', () {
    /// The two-study plan run with the two orders booked to different customer
    /// projects, and one left unbooked would be a third study — so this keeps
    /// to two and the unbooked case stays in `run_filter_test`.
    /// **Its metrics and its plan agree about the part numbers**, which
    /// `twoStudyPlanRun` deliberately does not: that one calls both parts `PN2`
    /// in the metrics to exercise §8.1.2's Study column while naming them
    /// differently on the plan. A part filter reads the metrics and the plan
    /// table shows the plan, so a fixture where the two disagree can only assert
    /// its own inconsistency. `loadRun` builds both from one set of rows.
    StoredRun bookedPlanRun() {
      final base = twoStudyPlanRun();
      const numbers = {'part-1': 'KEPT-1', 'part-2': 'DROPPED-2'};
      return StoredRun(
        id: base.id,
        projectId: base.projectId,
        createdAt: base.createdAt,
        queues: base.queues,
        studies: base.studies,
        result: base.result,
        metrics: summariseRun(
          result: base.result,
          partNumbers: numbers,
          workcenterNames: const {'wc-1': 'CLD-01'},
          theoreticalByOrder: const {},
        ),
        plan: [
          for (final row in base.plan.orders)
            ProductionPlanRow(
              outcome: row.outcome,
              partNumber: numbers[row.outcome.partId]!,
              partDescription: row.partDescription,
              customerProject: row.outcome.studyId == 'study-1'
                  ? 'Project A'
                  : 'Project B',
              batchNumber: row.batchNumber,
              batchSize: row.batchSize,
              materialDate: row.materialDate,
              theoreticalLeadTime: row.theoreticalLeadTime,
            ),
        ],
      );
    }

    /// The booked run with a step per order, so the Gantt has something to
    /// draw. `twoStudyRun` carries no steps — right for the tables, and it makes
    /// the chart empty, which is the one thing a test about the chart cannot
    /// use.
    StoredRun bookedSteppedRun() {
      final base = bookedPlanRun();
      final result = SimRunResult(
        start: base.result.start,
        end: base.result.end,
        guard: base.result.guard,
        orders: base.result.orders,
        steps: [
          for (final outcome in base.result.orders)
            SimOrderStep(
              studyId: outcome.studyId,
              orderId: outcome.orderId,
              nodeId: 'node-1',
              workcenterId: 'wc-1',
              queueStart: DateTime(2026, 8, 3),
              processStart: DateTime(2026, 8, 4),
              processEnd: DateTime(2026, 8, 5),
              changeoverIncurred: false,
            ),
        ],
        emptySlots: const [],
        busyByWorkcenter: base.result.busyByWorkcenter,
        openByWorkcenter: base.result.openByWorkcenter,
      );

      return StoredRun(
        id: base.id,
        projectId: base.projectId,
        createdAt: base.createdAt,
        queues: base.queues,
        studies: base.studies,
        result: result,
        plan: base.plan,
        metrics: summariseRun(
          result: result,
          partNumbers: const {'part-1': 'KEPT-1', 'part-2': 'DROPPED-2'},
          workcenterNames: const {'wc-1': 'CLD-01'},
          theoreticalByOrder: const {},
        ),
      );
    }

    Future<void> pumpBooked(
      WidgetTester tester, {
      SimulationTab tab = SimulationTab.plan,
    }) => pump(
      tester,
      assembled: input(
        readiness: const [
          StudyReadiness(studyId: 'study-1', name: 'Cell-2B', problems: []),
        ],
      ),
      run: bookedPlanRun(),
      // **The plan by default**, because the part numbers these tests filter on
      // are the plan's rows (#7). The filter panel governs all five tabs, so
      // which one is mounted does not change what the filter does — only which
      // of its effects a finder can see.
      tab: tab,
    );

    testWidgets('checking a project narrows the page', (tester) async {
      await pumpBooked(tester);

      expect(find.text('KEPT-1'), findsWidgets);
      expect(find.text('DROPPED-2'), findsWidgets);

      await openPicker(tester, 'Projects');
      // **Through the menu item, not through the text.** The plan table has a
      // Project column, so `Project A` is on screen twice and the plain finder
      // was tapping a table cell — a filter that never applied, failing as
      // though the wiring were wrong.
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Project A'));
      await tester.pumpAndSettle();

      expect(find.text('KEPT-1'), findsWidgets);
      expect(find.text('DROPPED-2'), findsNothing);
    });

    testWidgets('the projects offered are the run s, not the plant s', (
      tester,
    ) async {
      await pumpBooked(tester);

      await openPicker(tester, 'Projects');

      // Both, and nothing else — in particular no `(no project)`, because every
      // order in this run is booked to one.
      expect(find.widgetWithText(CheckboxMenuButton, 'Project A'), findsOne);
      expect(find.widgetWithText(CheckboxMenuButton, 'Project B'), findsOne);
      expect(
        find.widgetWithText(CheckboxMenuButton, '(no project)'),
        findsNothing,
      );
    });

    testWidgets('checking a part number narrows the page', (tester) async {
      await pumpBooked(tester);

      await openPicker(tester, 'Part numbers');
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'KEPT-1'));
      await tester.pumpAndSettle();

      // **Close it before looking.** The menu deliberately stays open so several
      // can be ticked in one visit, and `DROPPED-2` is one of its own entries —
      // so asserting over the whole tree with it open is asserting about the
      // menu rather than about the page under it.
      await openPicker(tester, 'Part numbers');

      expect(find.text('DROPPED-2'), findsNothing);
      expect(find.text('KEPT-1'), findsWidgets);
    });

    testWidgets('typing an order number narrows the page, and one number is '
        'two orders', (tester) async {
      // Both orders in this run are `sequence: 0`, so both are order 1 — the
      // collision §7.5 found in the database, reproduced in a fixture.
      await pumpBooked(tester);

      await openFilters(tester);
      await tester.enterText(find.byKey(orderFilterFieldKey), '1');
      await tester.pumpAndSettle();

      // One number, both studies' orders — and the field says why.
      expect(find.text('KEPT-1'), findsWidgets);
      expect(find.text('DROPPED-2'), findsWidgets);
      expect(find.textContaining('repeat in every study'), findsOne);

      // Order 2 is nobody, and an empty slice is empty rather than whole.
      await tester.enterText(find.byKey(orderFilterFieldKey), '2');
      await tester.pumpAndSettle();

      expect(find.text('KEPT-1'), findsNothing);
      expect(find.text('DROPPED-2'), findsNothing);
    });

    testWidgets('filtering while reading the Gantt leaves the reader on it', (
      tester,
    ) async {
      // **The field: "when I'm in the gantt view and filter something it goes
      // back to the results".** `RunResults` was keyed on the slice signature,
      // so every filter change threw its state away — including which of the
      // three views the reader had chosen.
      //
      // **That fault is now structurally impossible** (#7): the view is the
      // location, and filtering does not navigate. This test says so — it
      // mounts the Gantt's own URL and checks the filter leaves it there —
      // rather than tapping a segmented button that no longer exists.
      await pumpBooked(tester, tab: SimulationTab.gantt);

      // `IndexedStack.index` is the tab: 0 overview, 1 plan, 2 Gantt. All five
      // children are built either way, so nothing found by type could tell
      // them apart.
      int? shownTab() =>
          tester.widget<IndexedStack>(find.byType(IndexedStack).first).index;

      expect(shownTab(), SimulationTab.gantt.index);

      await openPicker(tester, 'Projects');
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Project A'));
      await tester.pumpAndSettle();

      expect(shownTab(), SimulationTab.gantt.index);
    });

    testWidgets('a project filter alone rebuilds the Gantt', (tester) async {
      // **The field: the three "only work when a single study is filtered".**
      // Every table moved and the chart did not, because `FilteredRun.signature`
      // read back through a filter holding the picker's live set — so the slice
      // being replaced reported the identity of the slice replacing it, and
      // `GanttView.didUpdateWidget` returned early. The study segment was the
      // only one built fresh, which is why touching Studies appeared to fix it.
      //
      // Asserted on the painter because the bars are painted: there is no widget
      // per bar for a finder to reach.
      await pump(
        tester,
        assembled: input(
          readiness: const [
            StudyReadiness(
              studyId: 'study-1',
              name: 'Cell-2B',
              problems: [],
            ),
          ],
        ),
        run: bookedSteppedRun(),
        tab: SimulationTab.gantt,
      );

      Set<String> partsDrawn() =>
          (tester.widget<CustomPaint>(find.byKey(ganttCanvasKey)).painter!
                  as GanttPainter)
              .layout
              .chart
              .parts
              .map((p) => p.partNumber)
              .toSet();

      expect(partsDrawn(), {'KEPT-1', 'DROPPED-2'});

      // No study touched — only a project.
      await openPicker(tester, 'Projects');
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Project A'));
      await tester.pumpAndSettle();

      expect(partsDrawn(), {'KEPT-1'});
    });

    testWidgets('clearing the filters empties the order field too', (
      tester,
    ) async {
      await pumpBooked(tester);

      await openFilters(tester);
      await tester.enterText(find.byKey(orderFilterFieldKey), '2');
      await tester.pumpAndSettle();
      expect(find.text('KEPT-1'), findsNothing);

      await tester.ensureVisible(find.text('Clear Filters'));
      await tester.tap(find.text('Clear Filters'));
      await tester.pumpAndSettle();

      // The text went with the filter. A field still reading `2` over an
      // unfiltered page is the two-write-paths disagreement §12.6 warns about,
      // one level down.
      expect(find.text('KEPT-1'), findsWidgets);
      expect(find.text('DROPPED-2'), findsWidgets);
    });
  });
}

/// A runner that reports one stored run and never touches a database.
class _StubRunner extends SimulationRunner {
  _StubRunner(this._run);

  final StoredRun? _run;

  @override
  Future<StoredRun?> build(String projectId) async => _run;
}

/// The plan's order rows, for tests that are about orders (§8.5).
///
/// The plan carries empty release slots too since they became rows; a test
/// asserting on part numbers wants the orders, and saying so is better than
/// indexing past a slot.
extension PlanOrders on List<PlanEntry> {
  List<ProductionPlanRow> get orders => whereType<ProductionPlanRow>().toList();
}
