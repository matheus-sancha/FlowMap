import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../app/build_info.dart';
import '../../../common/pdf_document.dart';
import '../../../common/vector_pen.dart';
import '../../../common/unit_labels.dart';
import '../../../common/while_busy.dart';
import '../../../data/database/staffing_codec.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../application/flow_step_view.dart';
import '../application/flow_view.dart';
import 'period_label.dart';
import 'vsm_symbols.dart';

/// How the document renders a duration.
///
/// Carries the working day rather than just the duration, because a "day" on a
/// value-stream map is a workcenter's own productive day, not 24 hours — and a
/// renderer that could not be told which one would silently print the map in
/// different units from the screen (DESIGN.md §6.1, §17.4).
typedef FlowDurationFormat =
    String Function(Duration duration, {Duration? workingDay});

/// What the queue in front of a step is called — `FIFO · CLD-05` (#5, v27).
///
/// **A callback, like [FlowDurationFormat] beside it**, for the same reason:
/// the caption is derived from a localized type name, and `FlowQueueView` lives
/// in `application/` where there is no `AppLocalizations` to reach. The screen
/// and the page therefore caption a queue identically by construction.
typedef FlowQueueCaption = String Function(FlowQueueView queue);

/// The strings the PDF needs, captured before the export goes async.
///
/// `AppLocalizations` is read from a `BuildContext`, and the document is built
/// off the widget tree — so the labels come along as data rather than the
/// renderer holding a context it should not outlive.
class FlowPdfStrings {
  const FlowPdfStrings({
    required this.title,
    required this.period,
    required this.supplier,
    required this.customer,
    required this.processTime,
    required this.changeover,
    required this.availability,
    required this.operators,
    required this.shifts,
    required this.takt,
    required this.leadTime,
    required this.pce,
    required this.generated,
    required this.dataSource,
    required this.taktValue,
    required this.localEquivalentMark,
    this.balancedMark = '',
    required this.notes,
  });

  /// What marks a step whose process time §7.4 rebalanced across a run of like
  /// machines — the same mark the canvas puts on the box.
  ///
  /// Defaulted to nothing so a caller that predates the rule prints what it
  /// always did; the app passes it.
  final String balancedMark;

  /// Heading for the findings list under the map (§5.4).
  final String notes;

  /// What marks a step whose process time is its own Process Specific Takt
  /// rather than one takt of the line's (DESIGN.md §6.1.1) — the same `*` the
  /// canvas puts on the box. A reader comparing two boxes on a printed map has
  /// the same need to know one of them is not measured in takts.
  final String localEquivalentMark;

  /// The takt already rendered — `3 days` — because the unit's localized name
  /// needs a `BuildContext` the document builder does not have.
  final String taktValue;

  final String title;
  final String period;
  final String supplier;
  final String customer;
  final String processTime;
  final String changeover;
  final String availability;
  final String operators;
  final String shifts;
  final String takt;
  final String leadTime;
  final String pce;
  final String generated;
  final String dataSource;
}

/// Renders the map to a PDF and asks where to put it.
///
/// Not a screenshot of the canvas: the same [FlowView] is drawn again with the
/// `pdf` package's own layout, so text stays selectable, lines stay vector, and
/// the file is legible at any zoom (DESIGN.md §12.2, §13).
Future<void> exportFlowPdf(
  BuildContext context,
  WidgetRef ref, {
  required FlowView view,
}) async {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toString();
  final months = DateFormat.yMMMM(locale);
  final timestamp = DateFormat.yMd(locale).add_Hm();

  final strings = FlowPdfStrings(
    title: view.study.name,
    period: months.format(view.asOf),
    supplier: view.study.supplierName ?? l10n.flowSupplier,
    customer: view.study.customerName ?? l10n.flowCustomer,
    processTime: l10n.stepProcessTime,
    changeover: l10n.stepChangeover,
    availability: l10n.availability,
    operators: l10n.stepOperators,
    shifts: l10n.scheduleShifts,
    takt: l10n.takt,
    notes: l10n.flowNodeNotes,
    leadTime: l10n.footerLeadTime,
    pce: l10n.footerPce,
    generated: l10n.exportGenerated(
      kBuildLabel,
      timestamp.format(DateTime.now()),
    ),
    // Named, and named *which* part when it is one: a printed map read a
    // month later has no dropdown to check (DESIGN.md §17.4).
    dataSource: view.selectedPartNumber == null
        ? flowDataSourceLabel(l10n, view.dataSource)
        : '${flowDataSourceLabel(l10n, view.dataSource)} · '
              '${view.selectedPartNumber}',
    taktValue: view.takt == null
        ? '—'
        : '${_number(view.takt!.value)} '
              '${taktUnitLabel(l10n, view.takt!.unit)}',
    localEquivalentMark: ' *',
    balancedMark: ' ${l10n.stepBalancedMark}',
  );

  final bytes = await whileBusy(
    context,
    () async => buildFlowPdfInBackground(
      fonts: await loadPdfFonts(),
      view: view,
      strings: strings,
      l10n: l10n,
    ),
  );

  final location = await getSaveLocation(
    suggestedName: '${_safeFileName(view.study.name)}.pdf',
    acceptedTypeGroups: const [
      XTypeGroup(label: 'PDF', extensions: ['pdf']),
    ],
  );
  if (location == null) return;

  await XFile.fromData(
    bytes,
    mimeType: 'application/pdf',
  ).saveTo(location.path);
  Diag.event('flow.pdf', 'nodes ${view.nodes.length}');

  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.exportSaved(location.path))));
  }
}

/// Builds the document on a background isolate (DESIGN.md §13).
///
/// [l10n] goes along because a duration is worded where it is drawn. It holds
/// no more than a language's name. **A date is never worded there**: `intl`
/// keeps its date names in a global that `main` fills, and each isolate has
/// globals of its own. That is why every date is already in [strings].
Future<Uint8List> buildFlowPdfInBackground({
  required PdfFonts fonts,
  required FlowView view,
  required FlowPdfStrings strings,
  required AppLocalizations l10n,
}) => compute(_buildFlowPdf, (
  fonts: fonts,
  view: view,
  strings: strings,
  l10n: l10n,
));

Future<Uint8List> _buildFlowPdf(
  ({
    PdfFonts fonts,
    FlowView view,
    FlowPdfStrings strings,
    AppLocalizations l10n,
  })
  job,
) => buildFlowPdf(
  theme: pdfThemeFrom(job.fonts.regular, job.fonts.bold, job.fonts.fallback),
  view: job.view,
  strings: job.strings,
  // The same rendering the screen uses, working day and all, so an exported map
  // and the app never state the same duration two different ways.
  formatDuration: (duration, {workingDay}) =>
      formatAdaptiveDuration(job.l10n, duration, workingDay: workingDay),
  queueCaption: (queue) => flowQueueCaption(
    queueTypeShortLabel(job.l10n, queue.rule),
    queue.targetName,
  ),
);

/// Builds the document on the isolate that calls it. The app never does.
@visibleForTesting
Future<Uint8List> buildFlowPdf({
  required pw.ThemeData theme,
  required FlowView view,
  required FlowPdfStrings strings,
  required FlowDurationFormat formatDuration,
  required FlowQueueCaption queueCaption,
}) async {
  final document = pw.Document(title: strings.title, theme: theme);

  document.addPage(
    pw.Page(
      // Landscape: a value stream is wide, and a portrait page would either
      // shrink the boxes past legibility or split the flow across pages.
      pageFormat: PdfPageFormat.a3.landscape,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pdfHeader(
            title: strings.title,
            subtitle: '${strings.period} · ${strings.dataSource}',
          ),
          pw.SizedBox(height: 16),
          // Wraps rather than scrolls: a PDF has no scrollbar, so a flow wider
          // than the page continues on the next line instead of being cut off.
          pw.Wrap(
            spacing: 0,
            runSpacing: 12,
            crossAxisAlignment: pw.WrapCrossAlignment.start,
            children: [
              _endpoint(
                strings.supplier,
                stock: view.inbound,
                formatDuration: formatDuration,
              ),
              for (final node in view.nodes) ...[
                _arrow(
                  connectionKindInto(
                    node,
                    hasWipCap: view.study.wipCap != null,
                  ),
                  queue: node.queue,
                  formatDuration: formatDuration,
                  queueCaption: queueCaption,
                ),
                _stepBox(node, strings, formatDuration),
              ],
              // Into the customer, which is not a workcenter and has no queue.
              _arrow(
                connectionKindInto(null, hasWipCap: view.study.wipCap != null),
                formatDuration: formatDuration,
                queueCaption: queueCaption,
              ),
              _endpoint(
                strings.customer,
                stock: view.outbound,
                formatDuration: formatDuration,
              ),
            ],
          ),
          _notesList(view, strings),
          pw.Spacer(),
          pw.SizedBox(height: 12),
          _ladder(view, formatDuration),
          pw.SizedBox(height: 12),
          pw.Divider(),
          _footer(view, strings, formatDuration),
          pw.SizedBox(height: 6),
          pdfStamp(strings.generated),
        ],
      ),
    ),
  );

  return document.save();
}

/// One end of the flow: the factory, its name, and the stock counted there.
///
/// [stock] is null where nobody has counted (§7.3), and prints nothing at all —
/// so a map that has never used the feature comes off the printer exactly as it
/// did before. A counted zero prints, because it is a finding.
pw.Widget _endpoint(
  String label, {
  FlowEndStockView? stock,
  FlowDurationFormat? formatDuration,
}) => pw.Container(
  width: 90,
  child: pw.Column(
    children: [
      // The canvas's factory, sawtooth roof and all — no longer a plain box.
      _symbol(90, 40, (pen, size) {
        VsmSymbols.traceFactory(pen, Offset.zero & size);
        pen.stroke(_ink, 0.8);
      }),
      pw.SizedBox(height: 4),
      pw.Text(label, style: const pw.TextStyle(fontSize: 8)),
      if (stock != null) ...[
        pw.SizedBox(height: 4),
        _triangle(),
        pw.Text('${stock.quantity}', style: const pw.TextStyle(fontSize: 8)),
        if (formatDuration != null)
          pw.Text(
            formatDuration(stock.wait, workingDay: stock.rungWorkingDay),
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
          ),
      ],
    ],
  ),
);

/// A link, the queue it runs into, and what kind of link that makes it
/// (DESIGN.md §5.2, §7.3).
///
/// **Drawn, as on the canvas** (#27). This used to be the character `>` with
/// the kind written underneath, because the document could only lay out boxes
/// and glyphs; the hatched push, the bare pull and the four labelled channels
/// are now `VsmSymbols.traceConnection` replayed into the page, so the printed
/// map and the screen draw one notation. The word inside a channel is the
/// document's own type, centred where the canvas centres it.
///
/// The stock standing in the queue prints as the triangle and its figure, in the
/// same column — which is where it is on the canvas.
pw.Widget _arrow(
  FlowConnectionKind kind, {
  FlowQueueView? queue,
  required FlowDurationFormat formatDuration,
  required FlowQueueCaption queueCaption,
}) {
  // A channel needs the canvas's 64-point gap to hold its word between the two
  // marks; a bare arrow reads at 28.
  final wide = (queue?.hasStock ?? false) || kind.channelLabel != null;
  final width = wide ? 64.0 : 28.0;
  return pw.SizedBox(
    width: width,
    child: pw.Column(
      children: [
        pw.SizedBox(
          width: width,
          height: 40,
          child: pw.Stack(
            alignment: pw.Alignment.center,
            children: [
              _symbol(width, 40, (pen, size) {
                VsmSymbols.traceConnection(
                  pen,
                  Offset(0, size.height / 2),
                  Offset(size.width, size.height / 2),
                  kind: kind,
                  color: _ink,
                  label: (_, _) {},
                );
              }),
              if (kind.channelLabel case final word?)
                pw.Text(word, style: const pw.TextStyle(fontSize: 5.5)),
            ],
          ),
        ),
        if (queue?.hasStock ?? false) ...[
          _triangle(),
          pw.Text(
            queue!.quantity != null
                ? '${queue.quantity}'
                : formatDuration(queue.wait, workingDay: queue.rungWorkingDay),
            style: const pw.TextStyle(fontSize: 7),
          ),
        ],
        // **Derived, and drawn on every queue** (#5, v27). It used to print only
        // where someone had typed a name, so 7 of the live map's 15 queues showed
        // nothing at all. The type is always known — an unset rule is `Queue` —
        // so the caption is always there to print.
        if (queue != null)
          pw.Text(
            queueCaption(queue),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700),
          ),
      ],
    ),
  );
}

/// The ink every symbol is drawn in. Black, because §13's map goes on a
/// shop-floor wall, often through a greyscale printer.
const _ink = Color(0xFF000000);

/// A shape from `vsm_symbols.dart`, replayed as vectors into a box this size.
pw.Widget _symbol(
  double width,
  double height,
  void Function(VectorPen pen, Size size) draw,
) => pw.SizedBox(
  width: width,
  height: height,
  child: pw.CustomPaint(
    size: PdfPoint(width, height),
    painter: (canvas, size) =>
        draw(PdfPen(canvas, size.y), Size(size.x, size.y)),
  ),
);

/// The inventory triangle, point up and stroked — the canvas's own geometry.
pw.Widget _triangle() => _symbol(12, 10, (pen, size) {
  VsmSymbols.traceInventoryTriangle(pen, Offset.zero & size);
  pen.stroke(_ink, 0.8);
});

pw.Widget _stepBox(
  FlowStepView step,
  FlowPdfStrings strings,
  FlowDurationFormat formatDuration,
) => pw.Container(
  width: 140,
  decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Container(
        padding: const pw.EdgeInsets.all(4),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(width: 0.8)),
        ),
        alignment: pw.Alignment.center,
        child: pw.Text(
          step.title,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.all(4),
        child: pw.Column(
          children: [
            _pdfRow(
              // A rebalanced step is marked on paper too (§7.4) — the printed
              // map is read on a wall where nobody can hover for the reason,
              // so the mark is what says the figure is derived rather than
              // measured. The screen's tooltip carries the sentence.
              switch (step) {
                _ when step.isBalanced =>
                  '${strings.processTime}${strings.balancedMark}',
                _ when step.usesLocalEquivalent =>
                  '${strings.processTime}${strings.localEquivalentMark}',
                _ => strings.processTime,
              },
              step.processTime == null
                  ? '—'
                  : formatDuration(step.processTime!),
            ),
            _pdfRow(strings.changeover, formatDuration(step.changeover)),
            _pdfRow(
              strings.availability,
              step.availability == null
                  ? '—'
                  : '${(step.availability! * 100).round()}%',
            ),
            _pdfRow(
              strings.operators,
              step.operatorsPerShift.isEmpty
                  ? '—'
                  : formatOperatorsPerShift(step.operatorsPerShift),
            ),
            _pdfRow(
              strings.shifts,
              step.operatorsPerShift.isEmpty
                  ? '—'
                  : '${step.staffedShiftCount}',
            ),
          ],
        ),
      ),
    ],
  ),
);

/// What the walk found, node by node (DESIGN.md §5.4).
///
/// A list under the map rather than text inside the boxes: a process box here
/// is 140pt wide and a finding is a sentence. Named by the box it belongs to,
/// so the printed map and the list can be read together — which is the whole
/// point of taking a current state to a meeting on paper.
///
/// Absent entirely when nothing has been written, so a map of a flow nobody
/// has walked yet does not carry an empty heading.
pw.Widget _notesList(FlowView view, FlowPdfStrings strings) {
  final noted = [
    for (final node in view.nodes)
      if (node.node.notes?.trim().isNotEmpty ?? false)
        (title: node.title, text: node.node.notes!.trim()),
  ];
  if (noted.isEmpty) return pw.SizedBox.shrink();

  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          strings.notes,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        for (final entry in noted)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.RichText(
              text: pw.TextSpan(
                children: [
                  pw.TextSpan(
                    text: '${entry.title}  ',
                    style: pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.TextSpan(
                    text: entry.text,
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

pw.Widget _ladder(FlowView view, FlowDurationFormat formatDuration) {
  // A queue rung ahead of the box it feeds, and only where something is
  // standing — the same rule the canvas draws by, and what keeps the sawtooth
  // meaningful on a flow that holds no stock at all. Deduplicated by target for
  // the reason `FlowView.queues` is: one floor space, counted once.
  final drawn = <String>{};
  final rungs = <({Duration time, Duration? day, bool waiting})>[];
  // The two ends bracket the comb (§7.3), on the same rule as the canvas: a
  // rung where somebody has counted, and nothing at all where nobody has. They
  // are part of the footer's lead time, so leaving them off paper would print a
  // sawtooth that does not add up to the total printed under it.
  if (view.inbound case final stock?) {
    rungs.add((time: stock.wait, day: stock.rungWorkingDay, waiting: true));
  }
  for (final node in view.nodes) {
    if (node.queue case final queue?
        when queue.hasStock && drawn.add(queue.targetId)) {
      rungs.add((time: queue.wait, day: queue.rungWorkingDay, waiting: true));
    }
    rungs.add((
      time: node.ladderTime,
      day: node.referenceWorkingDay,
      waiting: false,
    ));
  }
  if (view.outbound case final stock?) {
    rungs.add((time: stock.wait, day: stock.rungWorkingDay, waiting: true));
  }

  return pw.Row(
    children: [
      for (final rung in rungs)
        pw.Container(
          width: rung.waiting ? 64 : 168,
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              // Waiting rides high, processing low — the sawtooth shape a
              // value-stream map is read by.
              top: rung.waiting
                  ? const pw.BorderSide(width: 0.8)
                  : pw.BorderSide.none,
              bottom: rung.waiting
                  ? pw.BorderSide.none
                  : const pw.BorderSide(width: 0.8),
            ),
          ),
          child: pw.Text(
            // Against the node's own working day, as on the canvas: one takt
            // has to read `3.0 d` on paper too.
            formatDuration(rung.time, workingDay: rung.day),
            // Centred over its rung, as on the canvas.
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
    ],
  );
}

pw.Widget _footer(
  FlowView view,
  FlowPdfStrings strings,
  FlowDurationFormat formatDuration,
) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  children: [
    _metric(strings.takt, strings.taktValue),
    _metric(
      strings.processTime,
      formatDuration(view.processTime, workingDay: view.processTimeWorkingDay),
    ),
    _metric(
      strings.leadTime,
      formatDuration(view.leadTime, workingDay: view.leadTimeWorkingDay),
    ),
    _metric(
      strings.pce,
      '${(view.processCycleEfficiency * 100).toStringAsFixed(1)}%',
    ),
  ],
);

pw.Widget _metric(String label, String value) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Text(
      label,
      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
    ),
    pw.Text(
      value,
      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
    ),
  ],
);

pw.Widget _pdfRow(String label, String value) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  children: [
    pw.Text(label, style: const pw.TextStyle(fontSize: 7)),
    pw.Text(value, style: const pw.TextStyle(fontSize: 7)),
  ],
);

/// `3` rather than `3.0` — a takt is written the way it is spoken, on paper as
/// on screen.
String _number(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';

String _safeFileName(String name) =>
    name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
