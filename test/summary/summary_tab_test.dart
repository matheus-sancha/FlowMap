import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/schedules/application/takt_schedule.dart';
import 'package:flowmap/src/features/summary/application/summary_providers.dart';
import 'package:flowmap/src/features/summary/application/summary_view.dart';
import 'package:flowmap/src/features/summary/presentation/summary_tab.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mounting tests for the Summary tab (DESIGN.md §16.3, §16.4).
void main() {
  final now = DateTime(2026, 8, 1);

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

  TargetOccupation target(
    String id, {
    required Duration work,
    required Duration available,
    int operators = 3,
    int visits = 1,
    int missing = 0,
    double? labourPacedCrew,
  }) => TargetOccupation(
    targetId: id,
    title: id,
    visits: visits,
    work: work,
    changeovers: 2,
    changeoverTime: const Duration(hours: 1) * (labourPacedCrew ?? 1),
    availableProductive: available,
    operatorsAllocated: operators,
    partsWithoutTimes: missing,
    labourPaced: labourPacedCrew != null,
  );

  Future<void> pump(WidgetTester tester, SummaryView summary) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [summaryViewProvider(study.id).overrideWithValue(summary)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SummaryTab(study: study)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('names the bottleneck and lists every workcenter', (tester) async {
    await pump(
      tester,
      SummaryView(
        start: DateTime(2026, 8, 1),
        end: DateTime(2026, 8, 31),
        ordersInPeriod: 20,
        targets: [
          target(
            'CLD-01',
            work: const Duration(hours: 349),
            available: const Duration(hours: 310),
          ),
          target(
            'HTR-02',
            work: const Duration(hours: 99),
            available: const Duration(hours: 310),
          ),
        ],
        demandTakt: DemandTaktView(
          paceSetterTitle: 'CLD-01',
          paceSetterWorkingDay: const Duration(hours: 10),
          paceSetterLabourPaced: false,
          paceSetterIsOneOfSeveral: false,
          available: const Duration(hours: 310),
          orders: 20,
          equivalents: 24,
          configured: const Duration(hours: 10),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    // 350 required over 310 available = 113 %.
    expect(find.text('Bottleneck: CLD-01 at 113%'), findsOneWidget);
    expect(find.textContaining('Above 100 %'), findsOneWidget);
    expect(find.text('HTR-02'), findsOneWidget);
    expect(find.text('20 orders due'), findsOneWidget);
    expect(find.text('Raw demand takt'), findsOneWidget);
    // Its row and the takt are both on the clock, so there is nothing to tell
    // apart.
    expect(find.textContaining('on the clock'), findsNothing);
    expect(find.textContaining("one machine's"), findsNothing);
  });

  testWidgets(
    'a pace setter of several machines says its takt is one of them',
    (tester) async {
      await pump(
        tester,
        SummaryView(
          start: DateTime(2026, 8, 1),
          end: DateTime(2026, 8, 31),
          ordersInPeriod: 20,
          targets: [
            target(
              'Lathes',
              work: const Duration(hours: 349),
              available: const Duration(hours: 930),
            ),
          ],
          demandTakt: DemandTaktView(
            paceSetterTitle: 'Lathes',
            paceSetterWorkingDay: const Duration(hours: 10),
            paceSetterLabourPaced: false,
            paceSetterIsOneOfSeveral: true,
            available: const Duration(hours: 310),
            orders: 20,
            equivalents: 24,
            configured: const Duration(hours: 10),
          ),
        ),
      );

      expect(
        find.textContaining(
          "31.0 d available this period. This is one machine's time",
        ),
        findsOneWidget,
      );
      expect(find.textContaining('on the clock'), findsNothing);
    },
  );

  testWidgets('only an operator-paced row says its hours are operator-hours', (
    tester,
  ) async {
    await pump(
      tester,
      SummaryView(
        start: DateTime(2026, 8, 1),
        end: DateTime(2026, 8, 31),
        ordersInPeriod: 20,
        targets: [
          target(
            'INS-01',
            work: const Duration(hours: 349),
            available: const Duration(hours: 930),
            labourPacedCrew: 3,
          ),
          target(
            'HBM-04',
            work: const Duration(hours: 99),
            available: const Duration(hours: 310),
          ),
        ],
        demandTakt: DemandTaktView(
          paceSetterTitle: 'INS-01',
          paceSetterWorkingDay: const Duration(hours: 10),
          paceSetterLabourPaced: true,
          paceSetterIsOneOfSeveral: false,
          available: const Duration(hours: 310),
          orders: 20,
          equivalents: 24,
          configured: const Duration(hours: 10),
        ),
      ),
    );

    // On each of the three figures of the one row that are in it, §7.5.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message ?? '').contains('operator-hours'),
      ),
      findsNWidgets(3),
    );
    // The takt above gives the same bench 31 days of ten hours where its row
    // says 930 h, so it says which of the two it is.
    expect(
      find.textContaining('31.0 d available this period. That is time on the'),
      findsOneWidget,
    );
  });

  testWidgets('a takt change in the span is named, not left to an icon', (
    tester,
  ) async {
    // §7.7.3: the Summary shares the viewed period with the map, so it carries
    // the same caption — visible text, not the bare ⓘ that went unread.
    await pump(
      tester,
      SummaryView(
        start: DateTime(2026),
        end: DateTime(2026, 12, 31),
        ordersInPeriod: 20,
        targets: const [],
        demandTakt: null,
        taktChange: (
          at: DateTime(2026, 4, 1),
          from: TaktPeriodSpec(
            startDate: DateTime(2026),
            endDate: DateTime(2026, 3, 31),
            value: 4,
            unit: TaktUnit.days,
          ),
          to: TaktPeriodSpec(
            startDate: DateTime(2026, 4, 1),
            endDate: DateTime(2026, 12, 31),
            value: 5,
            unit: TaktUnit.days,
          ),
        ),
      ),
    );

    expect(
      find.textContaining('Takt 4 days → 5 days'),
      findsOneWidget,
    );
    expect(find.textContaining('showing 4 days'), findsOneWidget);
  });

  testWidgets('an empty study says what it is missing', (tester) async {
    await pump(
      tester,
      SummaryView(
        start: DateTime(2026, 8, 1),
        end: DateTime(2026, 8, 31),
        ordersInPeriod: 0,
        targets: const [],
        demandTakt: null,
      ),
    );

    expect(find.textContaining('Nothing to rank yet'), findsOneWidget);
    expect(find.textContaining('No demand takt yet'), findsOneWidget);
  });

  testWidgets('a workcenter short of process times is flagged', (tester) async {
    await pump(
      tester,
      SummaryView(
        start: DateTime(2026, 8, 1),
        end: DateTime(2026, 8, 31),
        ordersInPeriod: 5,
        targets: [
          target(
            'CLD-01',
            work: const Duration(hours: 10),
            available: const Duration(hours: 310),
            missing: 3,
            visits: 2,
          ),
        ],
        demandTakt: null,
      ),
    );

    // The required hours are an understatement while a part due here has no
    // time, and the table has to say so rather than look merely quiet.
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
  });
}
