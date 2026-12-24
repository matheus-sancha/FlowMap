import 'dart:io';

import 'package:drift/native.dart';
import 'package:flowmap/src/common/xlsx.dart';
import 'package:flowmap/src/common/xlsx_reader.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/demand/application/demand_import.dart';
import 'package:flowmap/src/features/demand/application/demand_table.dart';
import 'package:flowmap/src/features/demand/presentation/import_dialog.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/presentation/flow_pdf.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/run_filter.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flowmap/src/features/simulation/presentation/plan_excel.dart';
import 'package:flowmap/src/features/simulation/presentation/run_report_pdf.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// The buttons themselves, from the click to the file, with the shipped
/// example behind them. What is drawn is each builder's own test; this holds
/// that what a button sends can cross to another isolate, and goes there.
void main() {
  const files = MethodChannel('plugins.flutter.io/file_selector');
  late Directory dir;
  late AppDatabase db;
  late ProviderContainer container;
  late FlowView view;
  late FilteredRun slice;

  setUpAll(() async {
    await initializeDateFormatting();
    dir = Directory.systemTemp.createTempSync('flowmap_export');
    db = AppDatabase(NativeDatabase.memory());
    final example = FlowmapDocument.read(
      File('tool/drop/example.flowmap').readAsBytesSync(),
    );
    await DocumentStore(db).load(example);
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final projectId = example.project['projects']!.single['id']! as String;
    final input = await container
        .read(simulationRepositoryProvider)
        .assembleRun(projectId);
    final workcenters = {...input.workcenters, ...input.scheduledWorkcenters};
    final runs = container.read(simulationRunsRepositoryProvider);
    final id = await runs.saveRun(
      projectId: projectId,
      result: runSimulation(
        studies: input.studies,
        workcenters: input.workcenters,
        scheduledWorkcenters: input.scheduledWorkcenters,
        scheduleHorizon: input.scheduleHorizon,
      ),
      studies: input.studies,
      workcenters: workcenters,
    );
    slice = filterRun((await runs.loadRun(id))!, const RunFilter());

    final studyId = example.project['studies']!.first['id']! as String;
    final watching = container.listen(flowViewProvider(studyId), (_, _) {});
    FlowView? drawn;
    while (drawn == null) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      drawn = container.read(flowViewProvider(studyId)).value;
    }
    view = drawn;
    watching.close();
  });

  tearDownAll(() async {
    container.dispose();
    await db.close();
    dir.deleteSync(recursive: true);
  });

  /// A screen with one button, in Portuguese: its dates and its words are not
  /// what an isolate that knows no language would fall back to.
  Future<void> pump(
    WidgetTester tester,
    void Function(BuildContext context, WidgetRef ref) onPressed,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('pt'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => onPressed(context, ref),
                child: const Text('press'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Lets other isolates and the disk answer until [done].
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 2000 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'it never got there');
  }

  /// Presses the button and returns the file it wrote.
  Future<Uint8List> export(
    WidgetTester tester,
    String name,
    Future<void> Function(BuildContext context, WidgetRef ref) go,
  ) async {
    final file = File(p.join(dir.path, name));
    var asked = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(files, (
      call,
    ) async {
      asked++;
      return file.path;
    });
    await pump(tester, go);

    await tester.tap(find.text('press'));
    // Time stands still here for everything but this isolate, so a file built
    // on it would be ready and its name asked for.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(asked, 0, reason: 'it was built on this isolate');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await until(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);
    expect(asked, 1);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    return file.readAsBytesSync();
  }

  testWidgets('the flow map', (tester) async {
    final bytes = await export(
      tester,
      'map.pdf',
      (context, ref) => exportFlowPdf(context, ref, view: view),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  testWidgets('the simulation report', (tester) async {
    final bytes = await export(
      tester,
      'report.pdf',
      (context, _) =>
          exportRunReport(context, slice: slice, projectName: 'Sample'),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  testWidgets('the production plan', (tester) async {
    final bytes = await export(
      tester,
      'plan.xlsx',
      (context, _) => exportPlanExcel(
        context,
        run: slice.run,
        plan: slice.plan,
        projectName: 'Sample',
      ),
    );
    final sheet = readXlsx(bytes)[1];
    expect(sheet.rows, hasLength(greaterThan(1)));
    final l10n = lookupAppLocalizations(const Locale('pt'));
    expect((sheet.rows.first[6]! as XlsxText).text, l10n.demandNeedDate);
    expect(sheet.rows[1][6]!.format, 'dd/mm/yyyy');
  });

  Future<void> import(WidgetTester tester, String path) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      files,
      (call) async => [path],
    );
    await pump(
      tester,
      (context, ref) => showDemandImport(
        context,
        ref,
        study: view.study,
        table: const DemandTable(parts: [], columns: [], times: {}),
        target: ImportTarget.sequence,
      ),
    );
    await tester.tap(find.text('press'));
    for (var i = 0; i < 3; i++) {
      await tester.pump();
    }
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  }

  testWidgets('an import, through to the mapping', (tester) async {
    await import(tester, 'test/demand/fixtures/libreoffice.xlsx');
    await until(
      tester,
      () => find.byType(DemandImportDialog).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('EX-100-1'), findsWidgets);
  });

  testWidgets('an import that cannot be read says which way', (tester) async {
    final file = File(p.join(dir.path, 'broken.xlsx'))
      ..writeAsStringSync('Part;Qty');
    await import(tester, file.path);
    await until(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);
    final l10n = lookupAppLocalizations(const Locale('pt'));
    expect(
      find.text(l10n.importUnreadable(l10n.importUnreadableNotWorkbook)),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
