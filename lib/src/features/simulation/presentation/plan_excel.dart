/// The production plan as a workbook (DESIGN.md §8.5, §13).
///
/// §13 assigns Excel "any grid in the app, plus **per-order simulation results
/// for pivoting**", and the production plan is per-order simulation results. A
/// planner merges it into their own system, which no PDF allows.
///
/// **Dates as dates and durations as durations**, never as the strings the
/// screen shows. A column of `9.1 d` sorts `1.2 d` after `10.4 d` and pivots
/// into nothing; the whole reason this is a spreadsheet rather than a printout
/// is that the numbers can be arithmetic on the other side.
///
/// Built from the same [StoredRun] the table renders, so the file and the
/// screen cannot disagree about what the run did (§7.10).
library;

import '../../../data/database/enums.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/build_info.dart';
import '../../../common/unit_labels.dart';
import '../../../common/date_input.dart';
import '../../../common/date_style_scope.dart';
import '../../../common/while_busy.dart';
import '../../../common/xlsx.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../application/simulation_providers.dart';
import '../application/sim_result.dart' show EmptySlotReason;

/// The strings the workbook needs, captured before the export goes async.
///
/// `AppLocalizations` is read from a `BuildContext` and the file is built off
/// the widget tree, so the labels travel as data rather than the builder
/// holding a context it should not outlive — the shape `FlowPdfStrings`
/// already has.
class PlanExcelStrings {
  const PlanExcelStrings({
    required this.runSheet,
    required this.headers,
    required this.generated,
    required this.runLabel,
    required this.queueTypes,
    required this.unnamedStudy,
    required this.emptySlotReason,
    required this.takt,
  });

  /// The stamp sheet's own name.
  final String runSheet;

  /// §8.5's fourteen columns, in order, with the unit on the four that carry
  /// one.
  final List<String> headers;

  /// `FlowMap 0.1.0-2026-08-08 · generated 8/8/2026 10:12`.
  final String generated;

  /// `8/8/2026 · FIFO`, or the date alone when the run named no queue type.
  final String runLabel;

  /// One line per workcenter, and only when they did not all dispatch alike
  /// (§7.3). Empty on a run whose queues agreed, which [runLabel] already names.
  final List<String> queueTypes;

  /// What a study whose name is nothing a sheet can be called falls back to.
  final String unnamedStudy;

  /// Names the gate that held an empty release slot (§7.2). A function rather
  /// than a list, because the reasons are an enum and the file is built off the
  /// widget tree where `AppLocalizations` cannot be reached.
  final String Function(EmptySlotReason) emptySlotReason;

  /// A takt written the way the screen writes it (§7.9) — the same
  /// `taktLabel`, so the file and the table cannot spell one two ways.
  final String Function(double, TaktUnit) takt;
}

/// Builds the workbook's sheets, for [writeXlsxInBackground] to pack.
///
/// Separated from the file dialog so it can be built — and read back — in a
/// test without a widget tree or a file system, which is the arrangement
/// `buildFlowPdf` already has. Unlike a PDF, a workbook packed from these sheets
/// can be decoded again, so the tests assert the actual cell *types* rather than
/// only that a document was produced.
///
/// **Everything that depends on the language is settled here**, the way round a
/// date goes included, and only cells go to the isolate that packs them: `intl`
/// has no date names there (see `buildFlowPdfInBackground`).
List<XlsxSheet> buildPlanWorkbook({
  required StoredRun run,
  required String projectName,
  required PlanExcelStrings strings,
  required DateStyle dateStyle,
  List<PlanEntry>? plan,
}) {
  // **What is on screen, not what is stored.** The export button sits under the
  // production plan, so it takes whatever slice that table is showing (§12.1);
  // handing back a different table from the one above it is how a planner sends
  // the wrong list. Null means the whole run, which is what an unfiltered view
  // passes anyway.
  final rows = plan ?? run.plan;
  final taken = <String>{};
  final runSheetName = _sheetName(
    strings.runSheet,
    taken,
    strings.unnamedStudy,
  );
  final stamp = <List<XlsxValue?>>[
    [XlsxText(strings.generated)],
    [XlsxText(projectName)],
    [XlsxText(strings.runLabel)],
    for (final queue in strings.queueTypes) [XlsxText(queue)],
  ];
  final sheets = [XlsxSheet(runSheetName, stamp)];

  // The names the studies had when the run was made (§7.10).
  final studyNames = {
    for (final study in run.studies) study.studyId: study.name,
  };

  // Asked for once: working it out takes longer than the rest of a row.
  final datePattern = dateStyle.excelPattern;

  // Grouped in the order the plan presents them, which within a study is
  // sequence order — and §7.2 releases strictly from the head, so that is also
  // release order (§8.5).
  final byStudy = <String, List<PlanEntry>>{};
  for (final row in rows) {
    byStudy.putIfAbsent(row.studyId, () => []).add(row);
  }

  for (final entry in byStudy.entries) {
    final name = studyNames[entry.key] ?? entry.key;
    final sheetName = _sheetName(name, taken, strings.unnamedStudy);
    // Which study went to which sheet. Not decoration: a sheet name is capped
    // at 31 characters and cannot carry `:` `/` `?` `*` `[` `]`, so two long
    // study names can reach the workbook shortened and near-identical, and this
    // is the only place the full name survives.
    stamp.add([XlsxText(name), XlsxText(sheetName)]);

    sheets.add(
      XlsxSheet(sheetName, [
        [for (final header in strings.headers) XlsxText(header)],
        for (final row in entry.value)
          _planRow(row, strings.emptySlotReason, strings.takt, datePattern),
      ]),
    );
  }

  return sheets;
}

/// One order, typed.
///
/// **A missing value is an empty cell, not the dash the table shows.** A dash is
/// a screen convention that says "the run did not record this" (§16.13) to
/// someone reading; in a column about to be averaged it is text, and text in a
/// number column is what turns a pivot into a mess. Blank means blank to a
/// spreadsheet, which is the same statement in that language.
List<XlsxValue?> _planRow(
  PlanEntry entry,
  String Function(EmptySlotReason) reasonOf,
  String Function(double, TaktUnit) taktOf,
  String datePattern,
) {
  // A slot carries a moment and a reason and nothing else, so its row is mostly
  // blank — which is the honest shape: there is no order to describe.
  if (entry is PlanEmptySlot) {
    return [
      null,
      XlsxText(reasonOf(entry.reason)),
      null,
      null,
      null,
      null,
      null,
      null,
      _instant(entry.slotAt, datePattern),
      null,
      null,
      null,
      null,
      null,
      null,
    ];
  }
  final row = entry as ProductionPlanRow;
  return [
  _whole(row.orderNumber),
  XlsxText(row.partNumber),
  _text(row.partDescription),
  _text(row.customerProject),
  _text(row.batchNumber),
  _whole(row.batchSize),
  _date(row.outcome.needDate, datePattern),
  _date(row.materialDate, datePattern),
  // The instant, where the screen shows only the date: a fourteen-column table
  // has no room for a clock and a spreadsheet has no such constraint. They
  // agree about the moment; the file simply says more of it.
  _instant(row.orderStart, datePattern),
  _instant(row.delivery, datePattern),
    // The takt it opened under, written as the words the screen shows rather
    // than as a number and a unit in two cells (§7.9). It is a label here — the
    // figures it explains are the arithmetic ones beside it.
    row.outcome.taktValue == null || row.outcome.taktUnit == null
        ? null
        : XlsxText(
            taktOf(row.outcome.taktValue!, row.outcome.taktUnit!),
          ),
    _days(row.theoreticalLeadTime),
    _days(row.actualLeadTime),
    // A number the reader can average, like every other figure here — the `%`
    // is in the heading, so the cell stays arithmetic.
    row.leadTimeEfficiency == null
        ? null
        : _decimal((row.leadTimeEfficiency! * 1000).roundToDouble() / 10),
    _days(row.float),
  ];
}

XlsxText? _text(String? value) =>
    (value == null || value.isEmpty) ? null : XlsxText(value);

XlsxNumber? _whole(int? value) =>
    value == null ? null : XlsxNumber(value, format: '0');

/// Shown to two decimals; the cell holds all of them.
XlsxNumber _decimal(double value) => XlsxNumber(value, format: '0.00');

/// A date the plant works to — no time of day, because none was ever entered.
///
/// **In the user's own format (§12.4). Without one a date column reads
/// `45 872`.** The cell is a number of days whatever happens, and only its
/// format says that it is a date and which way round. The pattern comes from
/// the same [DateStyle] the screen renders with, so the exported file and the
/// table it was exported from cannot disagree.
XlsxDate? _date(DateTime? value, String datePattern) => value == null
    ? null
    : XlsxDate(
        DateTime(value.year, value.month, value.day),
        format: datePattern,
      );

/// The two Order columns carry the instant, which is why the file says more
/// than the screen does (§13.1). 24-hour, which is §12.4's split: dates follow
/// the user, clock readings do not.
XlsxDate? _instant(DateTime? value, String datePattern) => value == null
    ? null
    : XlsxDate(value, format: '$datePattern hh:mm');

/// A duration, in days.
///
/// **A number, not a clock reading.** Excel's own duration is a fraction of a
/// day shown as a clock reading, and a clock starts again at 24 — so a lead
/// time of 30 hours would read `06:00:00`, silently a day short. Every figure
/// in this column runs to days.
///
/// A day is 24 hours here, which is what §17.4 calls a day for a headline
/// figure and what the metrics card already divides by. The unit is in the
/// column heading, because a column has one unit where
/// `formatAdaptiveDuration` picks one per value.
///
/// Not rounded: the value is the stored seconds ÷ 86 400, so it is exactly the
/// figure the app holds. [_decimal] shows two decimals of it.
XlsxNumber? _days(Duration? value) =>
    value == null ? null : _decimal(value.inSeconds / Duration.secondsPerDay);

/// A name a workbook will accept, unique within [taken].
///
/// Excel caps a sheet name at 31 characters and forbids `: \ / ? * [ ]`.
/// A collision is real rather than theoretical: two studies may share a name,
/// and two long ones can be shortened into the same thirty-one characters.
String _sheetName(String name, Set<String> taken, String fallback) {
  var base = name.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
  if (base.isEmpty) base = fallback;
  if (base.length > 31) base = base.substring(0, 31).trim();

  var candidate = base;
  var next = 2;
  while (taken.contains(candidate.toLowerCase())) {
    final suffix = ' ($next)';
    final head = base.length + suffix.length > 31
        ? base.substring(0, 31 - suffix.length).trim()
        : base;
    candidate = '$head$suffix';
    next++;
  }

  taken.add(candidate.toLowerCase());
  return candidate;
}

/// Builds the workbook and asks where to put it.
Future<void> exportPlanExcel(
  BuildContext context, {
  required StoredRun run,
  required String projectName,
  List<PlanEntry>? plan,
}) async {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toString();
  final dates = DateFormat.yMd(locale);
  final timestamp = DateFormat.yMd(locale).add_Hm();

  final sheets = buildPlanWorkbook(
    run: run,
    plan: plan,
    projectName: projectName,
    dateStyle: DateStyleScope.of(context),
    strings: PlanExcelStrings(
      runSheet: l10n.simExportRunSheet,
      unnamedStudy: l10n.study,
      emptySlotReason: (reason) => emptySlotReasonLabel(l10n, reason),
      takt: (value, unit) => taktLabel(l10n, value, unit),
      generated: l10n.exportGenerated(
        kBuildLabel,
        timestamp.format(DateTime.now()),
      ),
      runLabel: switch (runQueueLabel(l10n, run.queues)) {
        final queues? => l10n.simRunLabel(dates.format(run.createdAt), queues),
        null => dates.format(run.createdAt),
      },
      queueTypes: [
        if (run.queues.isMixed)
          for (final workcenter in run.queues.workcenters)
            l10n.simRunQueueRow(
              workcenter.name,
              dispatchRuleLabel(l10n, workcenter.rule),
            ),
      ],
      // The three duration columns carry their unit, because a column has one
      // where the screen picks one per figure.
      headers: [
        l10n.simPlanOrder,
        l10n.demandPartNumber,
        l10n.demandDescription,
        l10n.demandProject,
        l10n.demandBatchNumber,
        l10n.demandBatchSize,
        l10n.demandNeedDate,
        l10n.demandMaterialDate,
        l10n.simPlanOrderStart,
        l10n.simPlanOrderEnd,
        l10n.simPlanTakt,
        '${l10n.simPlanTheoreticalLeadTime} (${l10n.unitDaysShort})',
        '${l10n.simPlanActualLeadTime} (${l10n.unitDaysShort})',
        // A ratio, so it carries `%` where its neighbours carry a unit of time.
        '${l10n.simPlanLeadTimeEfficiency} (%)',
        '${l10n.simAverageFloat} (${l10n.unitDaysShort})',
      ],
    ),
  );
  final bytes = await whileBusy(
    context,
    () => writeXlsxInBackground(sheets),
  );

  final location = await getSaveLocation(
    suggestedName: '${_safeFileName(projectName)}.xlsx',
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Excel', extensions: ['xlsx']),
    ],
  );
  if (location == null) return;

  await XFile.fromData(
    bytes,
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ).saveTo(location.path);
  // The count that was written, which on a filtered view is not the run's.
  Diag.event('plan.xlsx', 'orders ${(plan ?? run.plan).length}');

  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.exportSaved(location.path))));
  }
}

String _safeFileName(String name) =>
    name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
