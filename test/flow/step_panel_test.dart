import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/data/flow_queues_repository.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_step_view.dart';
import 'package:flowmap/src/features/flow/application/takt_balance.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/open_step.dart';
import 'package:flowmap/src/features/flow/presentation/step_fields.dart';
import 'package:flowmap/src/features/flow/presentation/step_panel.dart';
import 'package:flowmap/src/features/summary/application/summary_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// `Override` lives in flutter_riverpod's `misc` library, not its main one.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flowmap/src/common/unit_labels.dart';
import 'package:flowmap/src/common/unsaved_edits.dart';
import 'package:flutter_test/flutter_test.dart';

/// The panel a step is edited in, on its own (DESIGN.md §12.2): what its fields
/// read, accept and store.
///
/// No map and no database here. The panel over the example's own flow, and every
/// way out of it, is in `step_panel_flow_test.dart`.
void main() {
  final now = DateTime(2026, 8, 1);

  final cladding = Workcenter(
    id: 'wc-1',
    plantId: 'plant-1',
    parallelCapacity: 1,
    name: 'CLD-01',
    createdAt: now,
    updatedAt: now,
  );

  /// A stored queue in front of [target].
  ProjectQueue queueRow(
    String target, {
    DispatchRule? rule,
    int? capacity,
    InventoryMode mode = InventoryMode.duration,
    int? quantity,
    int? seconds = 48 * 3600,
    DurationUnit? unit = DurationUnit.hours,
  }) => ProjectQueue(
    projectId: 'project-1',
    targetId: target,
    rule: rule,
    capacity: capacity,
    stockMode: mode,
    stockQuantity: quantity,
    stockSeconds: seconds,
    stockUnit: unit,
    createdAt: now,
    updatedAt: now,
  );

  final study = Study(
    id: 'study-1',
    projectId: 'project-1',
    productionCellId: 'cell-1',
    productionLineId: 'line-1',
    name: 'Current state',
    includeInSimulation: false,
    startBufferDays: 0,
    createdAt: now,
    updatedAt: now,
  );

  /// A map holding [step] alone, or nothing.
  FlowView viewOf(FlowStepView? step) => FlowView(
    study: study,
    nodes: [?step],
    asOf: now,
    periodEnd: DateTime(2026, 8, 31),
    granularity: PeriodGranularity.month,
    dataSource: step?.dataSource ?? FlowDataSource.flowEquivalent,
    takt: null,
    taktMissing: true,
    taktCarriedForward: false,
    scheduleVariesInPeriod: false,
  );

  /// The panel open on [step], or on a new one, in a window with room for it.
  Future<void> openPanel(
    WidgetTester tester, {
    FlowStepView? step,
    List<ProjectQueue> queues = const [],
    List<Override> overrides = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(1200, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          summaryViewProvider('study-1').overrideWithValue(null),
          ...overrides,
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: switch (ref.watch(openStepProvider('study-1'))) {
                null => ElevatedButton(
                  onPressed: () {
                    final open = ref.read(openStepProvider('study-1').notifier);
                    unawaited(step == null ? open.add() : open.edit(step.id));
                  },
                  child: const Text('open'),
                ),
                final target => StepPanel(
                  view: viewOf(step),
                  target: target,
                  workcenters: [cladding],
                  pools: const [],
                  queues: {for (final row in queues) row.targetId: row},
                ),
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// The control under the name [label].
  Finder field(String label) => find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(NamedField)),
    matching: find.byType(TextField),
  );

  group('the queue, in the step panel (§7.3)', () {
    /// A step bound to CLD-01, so it has a target and therefore a queue.
    FlowStepView boundStep() => FlowStepView(
      FlowNode(
        id: 'node-1',
        studyId: 'study-1',
        position: 0,
        kind: FlowNodeKind.step,
        workcenterId: 'wc-1',
        changeoverSeconds: 0,
        inventoryUsesWorkingTime: false,
        createdAt: now,
        updatedAt: now,
      ),
      title: 'CLD-01',
      typeName: null,
      poolMemberCount: null,
      dataSource: FlowDataSource.flowEquivalent,
      processTime: const Duration(hours: 68),
      measuredProcessTime: const Duration(hours: 68),
      equivalentProcessTime: const Duration(hours: 68),
      changeover: Duration.zero,
      openPerWorkingDay: const Duration(hours: 22, minutes: 40),
      productivePerWorkingDay: const Duration(hours: 16, minutes: 46),
      openInPeriod: const Duration(hours: 476),
      capacityInPeriod: const Duration(hours: 352),
      operatorsAllocated: 3,
      operatorsPerShift: const [1, 1, 1],
      availability: 1,
      rework: 0,
      problems: const [],
    );

    /// The caption under the rebalance switch, which is the surface §9.5 drove
    /// and the one place the two balanced standings are told apart.
    FlowStepView balancedStep({
      required BalanceStanding standing,
      required Duration processTime,
      required Duration equivalent,
      double rework = 0.037,
      FlowDataSource dataSource = FlowDataSource.singlePart,
      int crewOnWork = 1,
    }) => FlowStepView(
      FlowNode(
        id: 'node-1',
        studyId: 'study-1',
        position: 0,
        kind: FlowNodeKind.step,
        workcenterId: 'wc-1',
        changeoverSeconds: 0,
        inventoryUsesWorkingTime: false,
        createdAt: now,
        updatedAt: now,
      ),
      title: 'HBM-12',
      typeName: 'Machining - HBM',
      poolMemberCount: null,
      dataSource: dataSource,
      processTime: processTime,
      // Different from the derived share, which is what makes it balanced.
      measuredProcessTime: const Duration(hours: 1),
      equivalentProcessTime: equivalent,
      standing: standing,
      crewOnWork: crewOnWork,
      changeover: Duration.zero,
      openPerWorkingDay: const Duration(hours: 22, minutes: 40),
      productivePerWorkingDay: const Duration(hours: 19, minutes: 2),
      openInPeriod: const Duration(hours: 476),
      capacityInPeriod: const Duration(hours: 352),
      operatorsAllocated: 3,
      operatorsPerShift: const [1, 1, 1],
      availability: 0.84,
      rework: rework,
      problems: const [],
    );

    /// The caption under the rebalance switch — the surface §9.5 drove, and
    /// the one place the two balanced standings are told apart.
    group('the rebalance caption (§9.5)', () {
      testWidgets('the last member of a group is not told it filled to a takt', (
        tester,
      ) async {
        // **The §9.5 finding, on the figures it was found with.** HBM-12 took
        // 165.2 h of remainder against a takt of 90.7 h and the caption written
        // for a fill said that much content *"uses one whole takt"*. It is two
        // takts and a bit, and the group is over capacity — which is the thing
        // worth telling a planner and the opposite of what it said.
        await openPanel(
          tester,
          step: balancedStep(
            standing: BalanceStanding.balancedRemainder,
            processTime: const Duration(hours: 165, minutes: 12),
            equivalent: const Duration(hours: 90, minutes: 42),
          ),
        );

        expect(tester.takeException(), isNull);
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));

        expect(
          find.text(
            l10n.stepRebalanceRemainderOver(
              'Machining - HBM',
              '165.2 h',
              '90.7 h',
            ),
          ),
          findsOneWidget,
        );
        // And emphatically not the sentence that would claim it fits.
        expect(
          find.text(
            l10n.stepRebalanceOnWithRework(
              'Machining - HBM',
              '165.2 h',
              '90.7 h',
              '3.7',
            ),
          ),
          findsNothing,
        );
      });

      testWidgets('a remainder inside one takt says so without alarm', (
        tester,
      ) async {
        // The other half of §7.4's "under or over": a group with slack leaves its
        // last workcenter short of a takt, and that is not a warning about anything.
        //
        // 75 h is what the box shows, its 3.7 % rework in it (#69). Charging the
        // rework again would make it 77.8 h and call it over a takt of 76.2 h.
        await openPanel(
          tester,
          step: balancedStep(
            standing: BalanceStanding.balancedRemainder,
            processTime: const Duration(hours: 75),
            equivalent: const Duration(hours: 76, minutes: 12),
          ),
        );

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.text(
            l10n.stepRebalanceRemainder('Machining - HBM', '75.0 h', '76.2 h'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a workcenter that did fill to its takt still says so', (
        tester,
      ) async {
        // The sentence §9.8 added is unchanged for the workcenters it was written
        // for — this round parts the two, it does not replace one with the other.
        // The box shows the whole takt, 76.2 h; 76.2 ÷ 1.037 of it is the work.
        await openPanel(
          tester,
          step: balancedStep(
            standing: BalanceStanding.balanced,
            processTime: const Duration(hours: 76, minutes: 12),
            equivalent: const Duration(hours: 76, minutes: 12),
          ),
        );

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.text(
            l10n.stepRebalanceOnWithRework(
              'Machining - HBM',
              '73.5 h',
              '76.2 h',
              '3.7',
            ),
          ),
          findsOneWidget,
        );
      });

      testWidgets('one whose crew shares the work is not told it took a takt', (
        tester,
      ) async {
        // Filled with a takt of labour, which three people hold the bench for a
        // third of a takt to do (#132).
        await openPanel(
          tester,
          step: balancedStep(
            standing: BalanceStanding.balanced,
            processTime: const Duration(hours: 25, minutes: 24),
            equivalent: const Duration(hours: 76, minutes: 12),
            crewOnWork: 3,
          ),
        );

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.text(l10n.stepRebalanceOn('Machining - HBM')),
          findsOneWidget,
        );
      });

      testWidgets('under the flow equivalent no rework is taken out', (
        tester,
      ) async {
        // Its dummy part pays none (§6.1), so there is nothing to explain between
        // the takt on the box and the takt it fills to.
        await openPanel(
          tester,
          step: balancedStep(
            dataSource: FlowDataSource.flowEquivalent,
            standing: BalanceStanding.balanced,
            processTime: const Duration(hours: 76, minutes: 12),
            equivalent: const Duration(hours: 76, minutes: 12),
          ),
        );

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.text(l10n.stepRebalanceOn('Machining - HBM')),
          findsOneWidget,
        );
      });
    });

    testWidgets('a bound step carries its target\'s queue, and says it is '
        'shared', (tester) async {
      await openPanel(
        tester,
        step: boundStep(),
        queues: [
          queueRow('wc-1', rule: DispatchRule.lifo, capacity: 3),
        ],
      );

      expect(tester.takeException(), isNull);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      expect(find.text(l10n.stepPanelQueue('CLD-01')), findsOneWidget);
      // Said out loud, because a planner editing this from inside one study has
      // to know the other study's orders stand in the same line.
      expect(find.text(l10n.flowQueueShared('CLD-01')), findsOneWidget);

      // Selected rather than merely offered: a control that opened on the
      // default would silently reset the queue on the next save.
      expect(
        find.text(dispatchRuleLabel(l10n, DispatchRule.lifo)),
        findsOneWidget,
      );
      // **No Name field**: the queue's name went with the label in v27, and
      // all 15 in the live database were `FIFO ` plus a mangled target name.
      expect(find.text(l10n.flowQueueName), findsNothing);
      expect(find.widgetWithText(TextField, '3'), findsOneWidget);
    });

    testWidgets('a step that targets nothing has no queue section', (
      tester,
    ) async {
      // There is no floor space in front of a step that names no workcenter, and
      // nothing to key a row by.
      await openPanel(tester);

      expect(tester.takeException(), isNull);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.flowQueueName), findsNothing);
      expect(find.text(l10n.flowQueueStock), findsNothing);
    });

    testWidgets('picking a workcenter reveals that target\'s queue', (
      tester,
    ) async {
      // The insert path: the section is absent until a target is chosen, then
      // fills from the row that target already has — which may be one another
      // study wrote, and is shown rather than overwritten.
      await openPanel(
        tester,
        queues: [queueRow('wc-1', capacity: 4)],
      );

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.flowQueueName), findsNothing);

      await tester.tap(find.text(l10n.valueNone));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CLD-01').last);
      await tester.pumpAndSettle();

      expect(find.text(l10n.stepPanelQueue('CLD-01')), findsOneWidget);
      expect(find.widgetWithText(TextField, '4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an untouched queue says it is a push, not FIFO', (
      tester,
    ) async {
      await openPanel(tester, step: boundStep());

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      // The distinction §5.2 rests on: "nobody has decided" is not the same
      // state as "someone chose FIFO", and only the second draws a channel.
      // The entry is called *Queue* since v27 (#5) — the dropdown says what the
      // lane is, while `FlowConnectionKind.push` and the striped VSM arrow keep
      // the word for how material moves into it.
      expect(find.text(l10n.queueTypeQueue), findsOneWidget);
      expect(find.text(l10n.laneCapacity), findsOneWidget);
    });

    testWidgets('supermarket is named and cannot be chosen', (tester) async {
      await openPanel(tester, step: boundStep());

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.ensureVisible(find.text(l10n.queueTypeQueue));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.queueTypeQueue));
      await tester.pumpAndSettle();

      // Listed rather than omitted, so a reader looking for it finds out why it
      // is not there: the engine cannot honour it, and a supermarket symbol
      // over FIFO behaviour would be a map that lies about the plant (§7.3).
      expect(find.text(l10n.queueTypeSupermarket), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('changing the unit keeps the wait, not the number', (
      tester,
    ) async {
      await openPanel(
        tester,
        step: boundStep(),
        queues: [queueRow('wc-1')],
      );

      expect(find.widgetWithText(TextField, '48'), findsOneWidget);

      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<DurationUnit>),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<DurationUnit>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('days').last);
      await tester.pumpAndSettle();

      // 48 hours is 2 days — the duration is what the user meant, not the 48.
      expect(find.widgetWithText(TextField, '2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a queue holding pieces shows a count rather than a wait', (
      tester,
    ) async {
      await openPanel(
        tester,
        step: boundStep(),
        queues: [
          queueRow(
            'wc-1',
            mode: InventoryMode.quantity,
            quantity: 5,
            seconds: null,
            unit: null,
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      expect(
        find.byType(DropdownButtonFormField<DurationUnit>),
        findsNothing,
        reason: 'a quantity has no unit of its own — takt supplies it',
      );
      expect(find.widgetWithText(TextField, '5'), findsOneWidget);
    });

    testWidgets('saving a step edit leaves the shared queue alone', (
      tester,
    ) async {
      // **The rule the two studies depend on.** They share five targets on the
      // real database, and a step panel is opened to change its notes or its
      // times far more often than to retune a floor space — so a save that
      // always wrote the queue would let one study revert the other's capacity
      // without either of them seeing it (§7.3, §12.6).
      //
      // Edited through the notes field since v27 (#5): the step's own label is
      // gone, and notes is the other free-text field a reader opens the panel
      // to change.
      final writes = _RecordingQueues();

      await openPanel(
        tester,
        step: boundStep(),
        queues: [queueRow(
              'wc-1',
              rule: DispatchRule.earliestDueDate,
              capacity: 4,
            )],
        overrides: [
          flowQueuesRepositoryProvider.overrideWithValue(writes),
          // Save writes the step before it writes the queue, and the step's
          // repository holds a database this test has no use for.
          studiesRepositoryProvider.overrideWithValue(_SilentSteps()),
        ],
      );

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.enterText(
        field(l10n.flowNodeNotes),
        'A finding from the walk',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stepSave));
      await tester.pumpAndSettle();

      // Not "wrote the same values back" — **did not write at all**. An upsert
      // of what it loaded would still stamp `updated_at` and would still race
      // the other study's panel.
      expect(writes.saved, isEmpty);
    });

    testWidgets('typing a lane capacity writes it', (tester) async {
      // **Reported from the field:** "I'm trying to input the lane capacity to
      // 2, but it's not saving." The queue this opens on is untyped and
      // uncapped, which is what the live plant's CTG-01 lane is.
      final writes = _RecordingQueues();

      await openPanel(
        tester,
        step: boundStep(),
        queues: [queueRow('wc-1', rule: null, capacity: null)],
        overrides: [
          flowQueuesRepositoryProvider.overrideWithValue(writes),
          studiesRepositoryProvider.overrideWithValue(_SilentSteps()),
        ],
      );

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.enterText(
        field(l10n.laneCapacity),
        '2',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stepSave));
      await tester.pumpAndSettle();

      expect(writes.saved, hasLength(1));
      expect(writes.saved.single.capacity, 2);
    });

    testWidgets('the queue is written after the step, from a panel that has gone', (
      tester,
    ) async {
      // **The defect the field hit four times in one evening.** The queue is
      // written *after* the step, which is an await — and the editor used to
      // reach for its repository through the `ref` of a widget that had by then
      // been unmounted. Riverpod throws on that, so the step row moved, the
      // queue row did not, and the only trace was a platform error in the log.
      //
      // Reproduced by making the step write take a turn of the event loop and
      // then tearing the host down, which is what closing the document does.
      final writes = _RecordingQueues();

      await openPanel(
        tester,
        step: boundStep(),
        queues: [queueRow('wc-1', rule: null, capacity: null)],
        overrides: [
          flowQueuesRepositoryProvider.overrideWithValue(writes),
          studiesRepositoryProvider.overrideWithValue(_SlowSteps()),
        ],
      );

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.enterText(
        field(l10n.laneCapacity),
        '2',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stepSave));
      await tester.pump();
      // The host goes while the step write is still in flight, which is the
      // race closing the document creates.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      expect(
        writes.saved.single.capacity,
        2,
        reason: 'the queue write must not depend on a widget that has gone',
      );
    });

    testWidgets('changing the queue type writes it', (tester) async {
      // The other half: the rule above must not be so eager that a deliberate
      // edit is dropped too.
      final writes = _RecordingQueues();

      await openPanel(
        tester,
        step: boundStep(),
        overrides: [
          flowQueuesRepositoryProvider.overrideWithValue(writes),
          // Save writes the step before it writes the queue, and the step's
          // repository holds a database this test has no use for.
          studiesRepositoryProvider.overrideWithValue(_SilentSteps()),
        ],
      );

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.ensureVisible(find.text(l10n.queueTypeQueue));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.queueTypeQueue));
      await tester.pumpAndSettle();
      await tester.tap(find.text(dispatchRuleLabel(l10n, DispatchRule.lifo)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.stepSave));
      await tester.pumpAndSettle();

      // A target nobody had described gets a row, because somebody described
      // it — keyed by the target rather than by the step.
      expect(writes.saved, hasLength(1));
      expect(writes.saved.single.targetId, 'wc-1');
      expect(writes.saved.single.rule, DispatchRule.lifo);
    });

    testWidgets('adding a step opens the panel, with no menu in the way', (
      tester,
    ) async {
      await openPanel(tester);

      expect(tester.takeException(), isNull);
      // One thing goes on the spine now (§7.3), so there is nothing to choose
      // from first. What a new step has not got is a place in the flow yet:
      // no neighbours to go to, and nothing worked out for it.
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.byType(StepPanel), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text(l10n.stepPanelNew), findsOneWidget);
      expect(find.text(l10n.stepPanelBefore('Customer')), findsOneWidget);
      expect(find.byTooltip(l10n.stepPanelNext), findsNothing);
      expect(find.byTooltip(l10n.stepPanelMore), findsNothing);
      expect(find.text(l10n.stepOperators), findsNothing);
    });
  });

  group('the step editor', () {
    FlowStepView stepView({
      double? setupValue,
      double? teardownValue,
      double? samePartPercent,
    }) => FlowStepView(
        FlowNode(
          id: 'node-1',
          studyId: 'study-1',
          position: 0,
          kind: FlowNodeKind.step,
          changeoverSeconds: 0,
          setupValue: setupValue,
          setupUnit: setupValue == null ? null : TaktUnit.minutes,
          teardownValue: teardownValue,
          teardownUnit: teardownValue == null ? null : TaktUnit.minutes,
          samePartPercent: samePartPercent,
          inventoryUsesWorkingTime: false,
          createdAt: now,
          updatedAt: now,
        ),
        title: 'CLD-01',
        typeName: 'Cladding',
        poolMemberCount: null,
        dataSource: FlowDataSource.flowEquivalent,
        processTime: const Duration(hours: 68),
        measuredProcessTime: const Duration(hours: 68),
        equivalentProcessTime: const Duration(hours: 68),
        changeover: const Duration(minutes: 30),
        openPerWorkingDay: const Duration(hours: 22, minutes: 40),
        productivePerWorkingDay: const Duration(hours: 16, minutes: 46),
        openInPeriod: const Duration(hours: 476),
        capacityInPeriod: const Duration(hours: 352),
        operatorsAllocated: 3,
        operatorsPerShift: const [1, 1, 1],
        availability: 0.74,
        rework: 0.037,
        problems: const [],
      );

    Future<void> open(WidgetTester tester, FlowStepView step) =>
        openPanel(tester, step: step);

    testWidgets('mounts without throwing', (tester) async {
      await open(tester, stepView(setupValue: 30));

      expect(tester.takeException(), isNull);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.byType(StepPanel), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.stepPanelMore));
      await tester.pumpAndSettle();
      expect(find.text(l10n.flowMoveLeft), findsOneWidget);
      expect(find.text(l10n.flowMoveRight), findsOneWidget);
      expect(find.text(l10n.actionDelete), findsOneWidget);
    });

    testWidgets('a stored setup and teardown read back into their fields', (
      tester,
    ) async {
      await open(tester, stepView(setupValue: 30, teardownValue: 10));

      expect(find.widgetWithText(TextField, '30'), findsOneWidget);
      expect(find.widgetWithText(TextField, '10'), findsOneWidget);
    });

    testWidgets('the same-part percentage appears only with a changeover', (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      // A step with neither half shows the five fields it always showed. That
      // is what "optional for the user" has to mean in a panel that already
      // scrolls at the app's minimum window height.
      await open(tester, stepView());
      expect(find.text(l10n.stepSamePart), findsNothing);
      // And the field says which hours it is asking for (§4.4).
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == l10n.stepSetupHelp,
        ),
        findsOneWidget,
      );

      // Typing a setup reveals it, because now there is something for it to
      // modify.
      await tester.enterText(
        field(l10n.stepSetup),
        '45',
      );
      await tester.pump();
      expect(find.text(l10n.stepSamePart), findsOneWidget);
    });

    testWidgets('clearing an optional changeover is not an error', (
      tester,
    ) async {
      // Reported from the field: *"setup and changeover are optional, but when
      // I delete the value from them the process step input are saying they are
      // required"*. Emptying the box was already fine; **typing `0` was not**,
      // and clearing a number very often lands on a zero rather than on an
      // empty box. A setup of zero is no setup.
      await open(tester, stepView(setupValue: 30, teardownValue: 10));
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      for (final typed in ['', '0', '0.0']) {
        await tester.enterText(
          field(l10n.stepSetup),
          typed,
        );
        await tester.pumpAndSettle();

        expect(
          find.text(l10n.validationRequired),
          findsNothing,
          reason: '"$typed" is a way of saying there is no setup',
        );
        expect(
          find.text(l10n.validationNumber),
          findsNothing,
          reason: '"$typed" is a number, or the absence of one',
        );
        final save = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, l10n.stepSave),
        );
        expect(save.onPressed, isNotNull, reason: 'blocked on "$typed"');
        await tester.enterText(
          field(l10n.stepSetup),
          '30',
        );
        await tester.pumpAndSettle();
      }
    });

    testWidgets('something that is not a number still says so', (tester) async {
      // The other half: the guard must not be so relaxed that a typo saves.
      await open(tester, stepView(setupValue: 30));
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      await tester.enterText(find.widgetWithText(TextField, '30'), 'soon');
      await tester.pumpAndSettle();

      // And it says what is actually wrong, rather than calling an optional
      // field required.
      expect(find.text(l10n.validationNumber), findsOneWidget);
      expect(find.text(l10n.validationRequired), findsNothing);
    });

    testWidgets('a stored percentage comes back with its changeover', (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await open(tester, stepView(setupValue: 30, samePartPercent: 25));

      expect(find.text(l10n.stepSamePart), findsOneWidget);
      expect(find.widgetWithText(TextField, '25'), findsOneWidget);
    });
  });

  group('what the dialog had (§12.2)', () {
    late AppLocalizations l10n;
    setUpAll(
      () async =>
          l10n = await AppLocalizations.delegate.load(const Locale('en')),
    );

    /// HTR-01 with every field filled in.
    FlowStepView full() =>
        FlowStepView(
          FlowNode(
            id: 'node-1',
            studyId: 'study-1',
            position: 4,
            kind: FlowNodeKind.step,
            workcenterId: 'wc-1',
            changeoverSeconds: 0,
            setupValue: 13,
            setupUnit: TaktUnit.hours,
            teardownValue: 26.5,
            teardownUnit: TaktUnit.minutes,
            samePartPercent: 25,
            equivalentValue: 3.5,
            equivalentUnit: TaktUnit.days,
            notes: 'Kept',
            inventoryUsesWorkingTime: false,
            createdAt: now,
            updatedAt: now,
          ),
          title: 'CLD-01',
          typeName: 'Cladding',
          poolMemberCount: null,
          dataSource: FlowDataSource.flowEquivalent,
          processTime: const Duration(hours: 61, minutes: 5, seconds: 12),
          measuredProcessTime: const Duration(hours: 61, minutes: 5),
          equivalentProcessTime: const Duration(hours: 60),
          standing: BalanceStanding.balanced,
          changeover: const Duration(hours: 39, minutes: 30),
          openPerWorkingDay: const Duration(hours: 22, minutes: 40),
          productivePerWorkingDay: const Duration(hours: 16, minutes: 46),
          openInPeriod: const Duration(hours: 476),
          capacityInPeriod: const Duration(hours: 352),
          operatorsAllocated: 3,
          operatorsPerShift: const [1, 1, 1],
          availability: 0.77,
          rework: 0,
          problems: const [],
        );

    final fifo = queueRow('wc-1', rule: DispatchRule.fifo, capacity: 3);

    /// Whether *Save step* can be pressed.
    bool canSave(WidgetTester tester) =>
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, l10n.stepSave),
            )
            .onPressed !=
        null;

    testWidgets('every field, with its help', (tester) async {
      for (final (mode, stock, help) in [
        (
          InventoryMode.quantity,
          l10n.inventoryPieces,
          l10n.inventoryPiecesHelp,
        ),
        (InventoryMode.duration, l10n.inventoryWait, l10n.inventoryWaitHelp),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await openPanel(
          tester,
          step: full(),
          queues: [queueRow('wc-1', mode: mode, quantity: 5)],
        );
        for (final (label, explained) in [
          (l10n.flowStepTarget, l10n.flowStepTargetHelp),
          (l10n.stepEquivalentTime, l10n.stepEquivalentHelp),
          (l10n.stepRebalance, l10n.stepRebalanceHelp),
          (l10n.flowNodeNotes, null),
          (l10n.stepSetup, l10n.stepSetupHelp),
          (l10n.stepTeardown, l10n.stepTeardownHelp),
          (l10n.stepSamePart, l10n.stepSamePartHelp),
          (l10n.flowQueueType, l10n.flowQueueTypeHelp),
          (l10n.laneCapacity, l10n.laneCapacityHelp),
          (l10n.flowQueueStock, null),
          (stock, help),
        ]) {
          expect(find.text(label), findsOneWidget, reason: label);
          if (explained != null) {
            expect(
              find.descendant(
                of: find
                    .ancestor(of: find.text(label), matching: find.byType(Row))
                    .first,
                matching: find.byTooltip(explained),
              ),
              findsOneWidget,
              reason: label,
            );
          }
        }
      }
      // What a step with no time of its own says instead of one.
      await tester.enterText(field(l10n.stepEquivalentTime), '');
      await tester.pump();
      expect(find.text(l10n.stepEquivalentFollowsTakt), findsOneWidget);
    });

    testWidgets('every field has its name for a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openPanel(tester, step: full(), queues: [fifo]);
      void named(Finder control, String label) => expect(
        tester.getSemantics(control).label,
        contains(label),
      );
      for (final label in [
        l10n.stepEquivalentTime,
        l10n.flowNodeNotes,
        l10n.stepSetup,
        l10n.stepTeardown,
        l10n.stepSamePart,
        l10n.laneCapacity,
        l10n.inventoryWait,
      ]) {
        named(
          find.descendant(
            of: field(label),
            matching: find.byType(EditableText),
          ),
          label,
        );
      }
      named(find.text('FIFO — by arrival'), l10n.flowQueueType);
      named(
        find.descendant(
          of: find.byType(DropdownButtonFormField<String?>),
          matching: find.text('CLD-01'),
        ),
        l10n.flowStepTarget,
      );
      named(find.byType(Checkbox), l10n.stepRebalance);
      semantics.dispose();
    });

    testWidgets('what each field refuses, and what it says then', (
      tester,
    ) async {
      final number = l10n.validationNumber;
      for (final (label, mode, refused, message) in [
        (l10n.stepEquivalentTime, null, ['soon', '-1'], number),
        (l10n.stepSetup, null, ['soon', '-1'], number),
        (l10n.stepTeardown, null, ['soon', '-1'], number),
        (l10n.stepSamePart, null, ['soon', '-1', '101'], number),
        (l10n.laneCapacity, null, ['soon', '0'], l10n.validationAboveZero),
        (l10n.inventoryWait, null, ['soon', '-1'], number),
        (
          l10n.inventoryPieces,
          InventoryMode.quantity,
          ['soon', '-1'],
          number,
        ),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await openPanel(
          tester,
          step: full(),
          queues: [
            queueRow(
              'wc-1',
              mode: mode ?? InventoryMode.duration,
              quantity: 5,
            ),
          ],
        );
        for (final typed in refused) {
          await tester.enterText(field(label), typed);
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.ancestor(
                of: find.text(label),
                matching: find.byType(NamedField),
              ),
              matching: find.text(message),
            ),
            findsOneWidget,
            reason: '$label, $typed',
          );
          expect(canSave(tester), isFalse, reason: '$label, $typed');
        }
        // Every one of them may be left empty.
        await tester.enterText(field(label), '');
        await tester.pumpAndSettle();
        expect(find.text(message), findsNothing, reason: label);
        expect(canSave(tester), isTrue, reason: label);
      }
    });

    testWidgets('Save stores every field as it stands', (tester) async {
      final steps = _RecordingSteps();
      final queues = _RecordingQueues();
      Future<void> open({FlowStepView? step}) async {
        await tester.pumpWidget(const SizedBox());
        steps.calls.clear();
        queues.saved.clear();
        await openPanel(
          tester,
          step: step,
          queues: [fifo],
          overrides: [
            flowQueuesRepositoryProvider.overrideWithValue(queues),
            studiesRepositoryProvider.overrideWithValue(steps),
          ],
        );
      }

      Future<void> save() async {
        await tester.tap(find.text(l10n.stepSave));
        await tester.pumpAndSettle();
        expect(find.byType(StepPanel), findsNothing);
      }

      // Nothing touched, so what is stored is what was there.
      await open(step: full());
      await save();
      expect(steps.calls.single, {
        #call: #updateStep,
        #id: 'node-1',
        #workcenterId: 'wc-1',
        #poolId: null,
        #setupValue: 13.0,
        #setupUnit: TaktUnit.hours,
        #teardownValue: 26.5,
        #teardownUnit: TaktUnit.minutes,
        #samePartPercent: 25.0,
        #balanceDisabled: null,
        #equivalentValue: 3.5,
        #equivalentUnit: TaktUnit.days,
        #notes: 'Kept',
      });
      expect(queues.saved, isEmpty);

      // Every one changed. A comma is a decimal point, and a note loses the
      // space round it.
      await open(step: full());
      for (final (label, typed) in [
        (l10n.stepSetup, '1,5'),
        (l10n.stepTeardown, '2'),
        (l10n.stepSamePart, '0'),
        (l10n.stepEquivalentTime, '4'),
        (l10n.flowNodeNotes, '  Moved  '),
        (l10n.laneCapacity, '9'),
      ]) {
        await tester.enterText(field(label), typed);
      }
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await save();
      expect(steps.calls.single, {
        #call: #updateStep,
        #id: 'node-1',
        #workcenterId: 'wc-1',
        #poolId: null,
        #setupValue: 1.5,
        #setupUnit: TaktUnit.hours,
        #teardownValue: 2.0,
        #teardownUnit: TaktUnit.minutes,
        #samePartPercent: 0.0,
        #balanceDisabled: true,
        #equivalentValue: 4.0,
        #equivalentUnit: TaktUnit.days,
        #notes: 'Moved',
      });
      expect(queues.saved.single, (
        targetId: 'wc-1',
        rule: DispatchRule.fifo,
        capacity: 9,
      ));

      // Every one emptied: no unit without a number, and no percentage without
      // a changeover for it to be of.
      await open(step: full());
      for (final label in [
        l10n.stepSetup,
        l10n.stepEquivalentTime,
        l10n.flowNodeNotes,
      ]) {
        await tester.enterText(field(label), '');
      }
      await tester.enterText(field(l10n.stepTeardown), '0');
      await tester.pumpAndSettle();
      await save();
      expect(steps.calls.single, {
        #call: #updateStep,
        #id: 'node-1',
        #workcenterId: 'wc-1',
        #poolId: null,
        #setupValue: null,
        #setupUnit: null,
        #teardownValue: null,
        #teardownUnit: null,
        #samePartPercent: null,
        #balanceDisabled: null,
        #equivalentValue: null,
        #equivalentUnit: null,
        #notes: null,
      });
      expect(queues.saved, isEmpty);

      // A new one, at the end of an empty flow.
      await open();
      await tester.enterText(field(l10n.stepSetup), '30');
      await tester.pumpAndSettle();
      await save();
      expect(steps.calls.single, {
        #call: #insertStep,
        #studyId: 'study-1',
        #atPosition: 0,
        #workcenterId: null,
        #poolId: null,
        #setupValue: 30.0,
        #setupUnit: TaktUnit.minutes,
        #teardownValue: null,
        #teardownUnit: null,
        #samePartPercent: null,
        #balanceDisabled: null,
        #equivalentValue: null,
        #equivalentUnit: null,
        #notes: null,
      });
    });

    testWidgets('a step that could not be stored is still there to be, and '
        'says so', (tester) async {
      final unsaved = UnsavedEdits();
      final steps = _FailingSteps();
      final said = find.text(l10n.stepSaveFailed);
      await openPanel(
        tester,
        step: full(),
        overrides: [
          unsavedEditsProvider.overrideWithValue(unsaved),
          flowQueuesRepositoryProvider.overrideWithValue(_RecordingQueues()),
          studiesRepositoryProvider.overrideWithValue(steps),
        ],
      );
      await tester.enterText(field(l10n.stepSetup), '7');
      await tester.pump();
      expect(said, findsNothing);
      await tester.tap(find.text(l10n.stepSave));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '7'), findsOneWidget);
      expect(said, findsOneWidget);

      // Saved on the way somewhere else, which is then not gone to.
      final may = Future.value(unsaved.mayLeave());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, l10n.stepSave));
      await tester.pumpAndSettle();
      expect(await may, isFalse);
      expect(find.widgetWithText(TextField, '7'), findsOneWidget);
      expect(said, findsOneWidget);

      // Once there is room, what it said before is not true any more.
      steps.full = false;
      await tester.tap(find.text(l10n.stepSave));
      await tester.pumpAndSettle();
      expect(find.byType(StepPanel), findsNothing);
      expect(said, findsNothing);
    });

    testWidgets('a save under way is waited for, and is made once', (
      tester,
    ) async {
      final unsaved = UnsavedEdits();
      final steps = _HeldSteps();
      await openPanel(
        tester,
        overrides: [
          unsavedEditsProvider.overrideWithValue(unsaved),
          studiesRepositoryProvider.overrideWithValue(steps),
        ],
      );
      await tester.enterText(field(l10n.flowNodeNotes), 'New');
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text(l10n.stepSave));
        await tester.pump();
      }
      expect(steps.calls, 1);

      // Nothing to ask of whoever would leave now: it is being saved.
      bool? may;
      unawaited(Future.value(unsaved.mayLeave()).then((v) => may = v));
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(may, isNull);

      steps.written.complete('node-2');
      await tester.pumpAndSettle();
      expect(may, isTrue);
      expect(steps.calls, 1);
      expect(find.byType(StepPanel), findsNothing);
    });

    testWidgets('a target no longer offered is still named', (tester) async {
      // An archived workcenter is not in the list of what a step may run on.
      final step = full();
      await openPanel(
        tester,
        step: FlowStepView(
          step.node.copyWith(workcenterId: const Value('wc-gone')),
          title: 'CLD-09',
          typeName: null,
          poolMemberCount: null,
          dataSource: step.dataSource,
          processTime: null,
          measuredProcessTime: null,
          equivalentProcessTime: null,
          changeover: Duration.zero,
          openPerWorkingDay: Duration.zero,
          productivePerWorkingDay: Duration.zero,
          openInPeriod: Duration.zero,
          capacityInPeriod: Duration.zero,
          operatorsAllocated: 0,
          operatorsPerShift: const [],
          availability: 1,
          rework: 0,
          problems: const [StepProblem.archivedTarget],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('CLD-09'), findsNWidgets(2));
      expect(find.text(l10n.stepPanelQueue('CLD-09')), findsOneWidget);
    });
  });
}

/// Stands in for the steps where a test has no database, and so nothing to hold
/// two writes together.
abstract class _Steps implements StudiesRepository {
  @override
  Future<void> asOne(Future<void> Function() writes) => writes();
}

/// Keeps what each call was given, by name.
class _RecordingSteps extends _Steps {
  final List<Map<Symbol, Object?>> calls = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add({
      #call: invocation.memberName,
      if (invocation.positionalArguments case [final id, ...]) #id: id,
      ...invocation.namedArguments,
    });
    // `insertStep` answers with the id of the row it made.
    return Future<String>.value('node-2');
  }
}

/// Swallows the step write, so a test about the queue does not need a database.
///
/// `noSuchMethod` rather than the twenty-odd members `implements` would demand:
/// what is under test is what happens *after* the step is stored, and every one
/// of those members would be a stub returning nothing.
class _SilentSteps extends _Steps {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// Like [_SilentSteps], but the step write takes a turn of the event loop —
/// long enough for the panel's host to be torn down before the queue write
/// runs, which is the order the app actually does it in.
class _SlowSteps extends _Steps {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<void>.delayed(Duration.zero);
}

/// A step write that ends when the test says so.
class _HeldSteps extends _Steps {
  final written = Completer<String>();
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    return written.future;
  }
}

/// A database with no room left, until there is.
class _FailingSteps extends _Steps {
  bool full = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => full
      ? Future<void>.error(StateError('no room on the disk'))
      : Future<void>.value();
}

/// A stand-in that records what the step panel asked to be written.
///
/// **No database.** Drift's query streams schedule real timers, which a
/// `testWidgets` fake clock never fires — `pumpAndSettle` then spins until the
/// test times out. What is under test here is whether `saveQueue` is called at
/// all, and that is a question about the panel rather than about SQLite.
class _RecordingQueues implements FlowQueuesRepository {
  final List<({String targetId, DispatchRule? rule, int? capacity})> saved = [];

  @override
  Future<void> saveQueue({
    required String projectId,
    required String targetId,
    String? name,
    DispatchRule? rule,
    int? capacity,
    InventoryMode? stockMode,
    int? stockQuantity,
    int? stockSeconds,
    DurationUnit? stockUnit,
  }) async {
    saved.add((targetId: targetId, rule: rule, capacity: capacity));
  }

  @override
  Stream<Map<String, ProjectQueue>> watchQueues(String projectId) =>
      const Stream.empty();
}
