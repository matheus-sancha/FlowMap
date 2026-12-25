import 'package:material_ui/material_ui.dart';

import '../../../common/date_style_scope.dart';
import '../../../common/result_table.dart';
import '../../../common/unit_labels.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_filter.dart';
import '../application/simulation_providers.dart';
import 'plan_excel.dart';
import 'run_figures.dart';

/// The production plan, on a tab of its own, read one of two ways (#7).
///
/// **The plan is a table, not a page.** It was the fourth section of the
/// scrolling Results view, where it inherited `resultTableMaxHeight`'s 360 px
/// cap and used a third of a tall window. Here the heading and the export pin,
/// and the rows take everything below.
class ProductionPlanTab extends StatefulWidget {
  const ProductionPlanTab({
    super.key,
    required this.slice,
    required this.projectName,
    required this.run,
  });

  final FilteredRun slice;
  final String projectName;
  final StoredRun run;

  @override
  State<ProductionPlanTab> createState() => _ProductionPlanTabState();
}

class _ProductionPlanTabState extends State<ProductionPlanTab> {
  /// **View state, deliberately not a route.** §12.1 argued the results filters
  /// should not ride in the URL and #7 left that argument standing; this is the
  /// same kind of thing — a way of reading one tab, not a place. `?study=` is
  /// still the one exception, because it is the filter you navigate *from*.
  bool _combined = false;

  /// Start Date ascending by default, which is the order the plan happens in.
  int _sortColumn = 3;
  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final slice = widget.slice;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // **A row of controls, and only controls** (§12.7b). It used to open
          // with a two-line paragraph, so a caption, a segmented button and an
          // icon button read as one line of chrome — the *random text* half of
          // the 2026-08-31 complaint. The paragraph is the Plan tab's own `ⓘ`
          // now, and the cap that stopped it pushing the table out of the
          // column (`RenderFlex overflowed by 5.0 pixels`) goes with it.
          Row(
            children: [
              const Spacer(),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l10n.simPlanByStudy)),
                  ButtonSegment(value: true, label: Text(l10n.simPlanCombined)),
                ],
                selected: {_combined},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _combined = s.first),
              ),
              // Beside the thing it exports rather than on the tab's chrome:
              // a project-level export button would not say which table it
              // takes (§13).
              if (slice.plan.isNotEmpty) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.table_view_outlined, size: 18),
                  label: Text(l10n.exportExcel),
                  // The slice, not the run: the button is over this table and
                  // exports this table (§12.1).
                  onPressed: () => exportPlanExcel(
                    context,
                    run: widget.run,
                    plan: slice.plan,
                    projectName: widget.projectName,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _combined
                ? _CombinedPlan(
                    slice: slice,
                    sortColumn: _sortColumn,
                    ascending: _ascending,
                    onSort: (column) => setState(() {
                      if (_sortColumn == column) {
                        _ascending = !_ascending;
                      } else {
                        _sortColumn = column;
                        _ascending = true;
                      }
                    }),
                  )
                : SingleChildScrollView(child: _ProductionPlan(slice: slice)),
          ),
        ],
      ),
    );
  }
}

/// Every study's orders in one table, sortable on any column (#7).
///
/// **It carries Study, Cell and Line**, the three things §8.5's sectioning used
/// to say and a flat table would otherwise lose. By study stays the default
/// shape of the tab — a study is one production line and a planner takes the
/// section for their line — and this is for the question sectioning cannot
/// answer: *what is happening across the plant this week?*
///
/// **Why this sorts when #10 says the production plan does not.** The rule is
/// *a surface sorts unless its row order is itself data*, and the two halves of
/// this tab fall on opposite sides of it. **By study**, a section's rows are one
/// study's release sequence — that order *is* the record, and sorting it would
/// produce a plan that looks fine and says something false, which is exactly
/// what #10 rejected. **Combined** has no such order to destroy: three studies
/// release on three independent sequences, so there is no single sequence
/// across them and whatever order the rows arrive in is already a presentation
/// choice. Start Date ascending is the honest default for it.
///
/// So the two are one surface only in the sense that they share a tab. The rule
/// holds unchanged; #7 and #10 do not actually disagree.
class _CombinedPlan extends StatelessWidget {
  const _CombinedPlan({
    required this.slice,
    required this.sortColumn,
    required this.ascending,
    required this.onSort,
  });

  final FilteredRun slice;
  final int sortColumn;
  final bool ascending;
  final ValueChanged<int> onSort;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => _table(
        context,
        // **As tall as the pane it is given, which is not the same as no cap
        // at all.** `maxHeight: null` means *the page I sit in scrolls*, and
        // that is true of the by-study plan — it is inside a
        // `SingleChildScrollView`. The combined plan is inside an `Expanded`
        // with nothing scrolling above it, so an uncapped table simply grew
        // past the pane and **clipped**: 130 orders and no way to reach row 30.
        //
        // Taking the constraint instead gives the intent the old comment
        // wanted — as tall as the window — and gives it through the mechanism
        // §12.6 already built: a bounded pane whose heading holds still and
        // whose two bars pin to its edges.
        constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : resultTableMaxHeight,
      ),
    );
  }

  Widget _table(BuildContext context, double maxHeight) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    String date(DateTime? value) =>
        value == null ? '—' : dateStyle.format(value);

    // What each study was called, and where it sat, when the run was made
    // (§7.10) — so a study renamed or moved since still reads as the one that
    // ran.
    final studies = {
      for (final study in slice.run.studies) study.studyId: study,
    };

    String cell(PlanEntry row) =>
        studies[row.studyId]?.productionCellName ?? '—';
    String line(PlanEntry row) =>
        studies[row.studyId]?.productionLineName ?? '—';
    String name(PlanEntry row) => studies[row.studyId]?.name ?? row.studyId;

    /// What each sortable column compares.
    Comparable<Object>? keyOf(PlanEntry row, int column) => switch (column) {
      0 => name(row),
      1 => cell(row),
      2 => line(row),
      3 => row.at ?? DateTime(9999),
      4 => row is ProductionPlanRow ? row.orderNumber : null,
      5 => row is ProductionPlanRow ? row.partNumber : null,
      6 => row is ProductionPlanRow ? (row.customerProject ?? '') : null,
      7 => row is ProductionPlanRow ? row.outcome.needDate : null,
      8 => row is ProductionPlanRow ? (row.delivery ?? DateTime(9999)) : null,
      _ => null,
    };

    final rows = [...slice.plan];
    rows.sort((a, b) {
      // **An empty release slot is not an order** (§7.2), so it cannot sort
      // like one. It sorts **last whichever way the arrow points** — it is the
      // absence of an order, not an extreme value of one, and letting it drift
      // to the top under a descending sort would put "nothing happened" above
      // everything that did.
      final aEmpty = a is PlanEmptySlot;
      final bEmpty = b is PlanEmptySlot;
      if (aEmpty != bEmpty) return aEmpty ? 1 : -1;

      final ka = keyOf(a, sortColumn);
      final kb = keyOf(b, sortColumn);
      if (ka == null || kb == null) return 0;
      final order = ka.compareTo(kb);
      return ascending ? order : -order;
    });

    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.outline,
    );

    return resultTable(
      maxHeight: maxHeight,
      fill: true,
      sortColumn: sortColumn,
      sortAscending: ascending,
      onSort: onSort,
      columns: [
        ResultColumn(label: l10n.simPlanStudy, width: 140),
        ResultColumn(label: l10n.simPlanCell, width: 130),
        ResultColumn(label: l10n.simPlanLine, width: 130),
        ResultColumn(label: l10n.simPlanOrderStart, width: 120),
        ResultColumn(label: l10n.simPlanOrder, width: 72),
        ResultColumn(label: l10n.demandPartNumber, width: 130),
        ResultColumn(label: l10n.demandProject, width: 140),
        ResultColumn(label: l10n.demandNeedDate, width: 120),
        ResultColumn(label: l10n.simPlanOrderEnd, width: 120),
        ResultColumn(label: l10n.simAverageFloat, width: 130),
      ],
      rowCount: rows.length,
      cellAt: (index, column) {
        final row = rows[index];

        // A slot that produced nothing keeps its study, cell, line and date and
        // shows em-dashes elsewhere, drawn in the outline colour so it reads as
        // an absence rather than a row with missing data.
        if (row is PlanEmptySlot) {
          return switch (column) {
            0 => Text(name(row), style: muted),
            1 => Text(cell(row), style: muted),
            2 => Text(line(row), style: muted),
            3 => Text(date(row.slotAt), style: muted),
            5 => Text(
              emptySlotReasonLabel(l10n, row.reason),
              style: muted?.copyWith(fontStyle: FontStyle.italic),
            ),
            _ => Text('—', style: muted),
          };
        }
        row as ProductionPlanRow;

        return switch (column) {
          0 => Text(name(row)),
          1 => Text(cell(row)),
          2 => Text(line(row)),
          3 => Text(date(row.orderStart)),
          4 => Text('${row.orderNumber}'),
          5 => Text(row.partNumber),
          6 => Text(
            (row.customerProject?.isEmpty ?? true) ? '—' : row.customerProject!,
          ),
          7 => Text(date(row.outcome.needDate)),
          8 => Text(date(row.delivery)),
          // The one figure here that is a verdict rather than a fact, so late
          // is coloured. Positive is early (§8).
          _ => Text(
            runDuration(l10n, row.float),
            style: row.delivery != null && !row.outcome.isOnTime
                ? theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  )
                : null,
          ),
        };
      },
    );
  }
}

/// The production plan: what the run says each order actually does
/// (DESIGN.md §8.5).
///
/// **One section per study**, because a study is one production line and a
/// production plan is a line's plan — a planner takes the section for their
/// line. Rows are in sequence order, which for §7.2's strict release *is*
/// release order, so "orders over time" needs no sort that could disagree with
/// the Order column.
class _ProductionPlan extends StatelessWidget {
  const _ProductionPlan({required this.slice});

  /// **The slice, not the run.** `FilteredRun` has computed the filtered plan
  /// since the combined view was built and nothing ever read it — this table
  /// took `run.plan` and listed every order in the project under whatever
  /// filter was set (§12.1).
  final FilteredRun slice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (slice.plan.isEmpty) return const SizedBox.shrink();

    // Study id → the name it had when the run was made (§7.10), so a study
    // renamed since still reads as the one that ran. A lookup over the whole
    // run; which of them get a section is decided by the rows below.
    final names = {
      for (final study in slice.run.studies) study.studyId: study.name,
    };

    final byStudy = <String, List<PlanEntry>>{};
    for (final row in slice.plan) {
      byStudy.putIfAbsent(row.studyId, () => []).add(row);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in byStudy.entries) ...[
          // Only when there is more than one: a heading over the single
          // section of a single-study run says nothing the tab has not said.
          if (byStudy.length > 1) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(
                names[entry.key] ?? entry.key,
                style: theme.textTheme.labelLarge,
              ),
            ),
          ],
          _PlanTable(rows: entry.value),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _PlanTable extends StatelessWidget {
  const _PlanTable({required this.rows});

  final List<PlanEntry> rows;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    String date(DateTime? value) =>
        value == null ? '—' : dateStyle.format(value);

    return Card(
      child: resultTable(
        columns: [
          ResultColumn(label: l10n.simPlanOrder, width: 72),
          ResultColumn(label: l10n.demandPartNumber, width: 130),
          ResultColumn(label: l10n.demandDescription, width: 210),
          ResultColumn(label: l10n.demandProject, width: 140),
          ResultColumn(label: l10n.demandBatchNumber, width: 120),
          ResultColumn(label: l10n.demandBatchSize, width: 110),
          ResultColumn(label: l10n.demandNeedDate, width: 120),
          ResultColumn(label: l10n.demandMaterialDate, width: 130),
          ResultColumn(label: l10n.simPlanOrderStart, width: 120),
          ResultColumn(label: l10n.simPlanOrderEnd, width: 120),
          // **What the order opened under** (§7.9), introducing the three
          // figures it explains rather than sitting among the dates: an order's
          // work at each workcenter is the balance's split against this, so two
          // rows of one part with different Theoretical LTs differ here first.
          //
          // Blank on a run stored before v22, which held one takt throughout
          // and said so on its header instead.
          ResultColumn(label: l10n.simPlanTakt, width: 110),
          // Theoretical first: it is the baseline, and the actual beside it
          // is read against it. The gap between the two is the queueing.
          ResultColumn(label: l10n.simPlanTheoreticalLeadTime, width: 130),
          ResultColumn(label: l10n.simPlanActualLeadTime, width: 120),
          // The ratio of the two beside them (§8.7). The Overview's figure drops
          // the warm-up orders so it can be compared between runs; this column
          // keeps every row, which is where the ramp those orders form becomes
          // visible instead of being averaged away.
          ResultColumn(label: l10n.simPlanLeadTimeEfficiency, width: 120),
          ResultColumn(label: l10n.simAverageFloat, width: 130),
        ],
        rowCount: rows.length,
        cellAt: (index, column) {
          final row = rows[index];
          // A slot that produced nothing has no part, no numbers and no
          // outcome — only when it came round and which gate held it. It takes
          // the Order Start column, because that is the moment it happened.
          if (row is PlanEmptySlot) {
            return switch (column) {
              1 => Text(
                emptySlotReasonLabel(l10n, row.reason),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                  fontStyle: FontStyle.italic,
                ),
              ),
              8 => Text(
                date(row.slotAt),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              _ => const Text(''),
            };
          }
          row as ProductionPlanRow;

          return switch (column) {
            0 => Text('${row.orderNumber}'),
            1 => Text(row.partNumber),
            2 => _Description(text: row.partDescription),
            // Blank throughout means a run made before schema v12, which did
            // not record any of this (§16.13). A dash, never a guess.
            3 => Text(
              (row.customerProject?.isEmpty ?? true)
                  ? '—'
                  : row.customerProject!,
            ),
            4 => Text(
              (row.batchNumber?.isEmpty ?? true) ? '—' : row.batchNumber!,
            ),
            5 => Text(row.batchSize == null ? '—' : '${row.batchSize}'),
            6 => Text(date(row.outcome.needDate)),
            7 => Text(date(row.materialDate)),
            8 => Text(date(row.orderStart)),
            9 => Text(date(row.delivery)),
            10 => Text(
              row.outcome.taktValue == null || row.outcome.taktUnit == null
                  ? '—'
                  : taktLabel(
                      l10n,
                      row.outcome.taktValue!,
                      row.outcome.taktUnit!,
                    ),
            ),
            11 => Text(runDuration(l10n, row.theoreticalLeadTime)),
            12 => Text(runDuration(l10n, row.actualLeadTime)),
            13 => Text(
              row.leadTimeEfficiency == null
                  ? '—'
                  : '${(row.leadTimeEfficiency! * 100).toStringAsFixed(0)}%',
            ),
            // The one figure here that is a verdict rather than a fact, so
            // late is coloured. Positive is early (§8).
            _ => Text(
              runDuration(l10n, row.float),
              style: row.delivery != null && !row.outcome.isOnTime
                  ? theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
          };
        },
      ),
    );
  }
}

/// The plan's Description cell: ellipsised, whole text on hover.
///
/// The cap used to live here, because a `DataTable` sized every column to its
/// widest cell and one long description would push Float off the right edge for
/// all 33 rows. §12.6 declares the column's width instead, so the cell no longer
/// has to defend itself — what is left is the part §5.4 decided for a node's
/// notes: show that there is more, and put the words where asking for them
/// costs nothing.
///
/// A blank is a dash, and means two things that read the same: nobody typed a
/// description, or the run predates v13 and did not record one (§16.14).
class _Description extends StatelessWidget {
  const _Description({required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    final value = text;
    if (value == null || value.isEmpty) return const Text('—');

    // Unconditional, including on a description short enough to be fully
    // visible. Showing it only when truncated would mean measuring the text
    // against the column on every build to save the reader a tooltip that
    // repeats what they can already read, which is not worth a TextPainter.
    return Tooltip(
      message: value,
      child: Text(value, overflow: TextOverflow.ellipsis, maxLines: 1),
    );
  }
}
