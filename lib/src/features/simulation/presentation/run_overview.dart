import 'package:material_ui/material_ui.dart';

import '../../../common/part_palette.dart';
import '../../../common/result_table.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_filter.dart';
import '../application/run_filter_options.dart';
import '../application/run_metrics.dart';
import 'run_figures.dart';

/// The metrics card, the studies the run covers, and the three workcenter tables.
///
/// **The paired layout** (#7): Queue and Share side by side, because §8.1 makes
/// them one ranking read two ways, with Parts full width beneath. Collapses back
/// to stacked under 1100 px, where two half-width tables are two cramped ones.
/// *Rejected: stacked, and a card-per-table grid.*
class RunOverview extends StatelessWidget {
  const RunOverview({super.key, required this.slice});

  final FilteredRun slice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final metrics = slice.metrics;

    final queue = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(l10n.simByQueue, style: theme.textTheme.titleSmall),
            // **Said, not left to be inferred.** Order-level figures follow the
            // filter and these do not, because utilisation's denominator is a
            // run total and the run does not carry what a windowed one would
            // need (§12.1). A reader comparing a filtered count against an
            // unfiltered utilisation would be comparing two different plants.
            //
            // *Rejected: repeating it on the filter bar* — a note on a bar that
            // is usually irrelevant is a note people stop reading. It belongs
            // beside the numbers that would be misread.
            if (slice.workcentersAreWholeRun) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.info_outline,
                size: 16,
                color: theme.colorScheme.tertiary,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  l10n.simWorkcentersWholeRun,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.tertiary,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        _QueueTable(metrics: metrics),
      ],
    );

    final share = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.simByShare, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _ShareTable(metrics: metrics),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricsCard(metrics: metrics),
        const SizedBox(height: 24),
        _RunCoverage(slice: slice),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 1100
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [queue, const SizedBox(height: 24), share],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: queue),
                    const SizedBox(width: 24),
                    Expanded(child: share),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        Text(l10n.simPerPart, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _PartsTable(slice: slice),
      ],
    );
  }
}

/// Which studies this run covers, and which of them the filter is showing (#7).
///
/// **`StoredRun.studies` already held this and nothing showed it.** A reader
/// looking at a filtered page had no way to tell a study that was never in the
/// run from one their own filter had excluded — two very different statements
/// that drew identically.
class _RunCoverage extends StatelessWidget {
  const _RunCoverage({required this.slice});

  final FilteredRun slice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final studies = slice.run.studies;
    if (studies.isEmpty) return const SizedBox.shrink();

    // Which studies still have a figure after the filter — read off the
    // per-part rows, which is where a study's presence in the slice actually
    // shows.
    final shown = {for (final part in slice.metrics.parts) part.studyId};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.simRunCovers, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final study in studies)
              if (shown.contains(study.studyId))
                Chip(
                  avatar: const Icon(Icons.check, size: 16),
                  label: Text(
                    qualifiedStudyLabel(
                      study.name,
                      study.productionCellName,
                      study.productionLineName,
                    ),
                  ),
                )
              else
                // Greyed and explained, rather than absent: a study missing
                // from a list is indistinguishable from one that was never in
                // the run, which is the thing this row exists to say.
                Chip(
                  label: Text(
                    '${qualifiedStudyLabel(study.name, study.productionCellName, study.productionLineName)}'
                    ' — ${l10n.simRunCoversFiltered}',
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                  backgroundColor: Colors.transparent,
                ),
          ],
        ),
      ],
    );
  }
}

class _MetricsCard extends StatelessWidget {
  const _MetricsCard({required this.metrics});

  final RunMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _MetricRow(
              label: l10n.simDelivered,
              value: l10n.simDeliveredOf(
                '${metrics.delivered}',
                '${metrics.orders}',
              ),
              help: l10n.simOnTimeHelp,
            ),
            _MetricRow(
              label: l10n.simAverageFloat,
              value: runDuration(l10n, metrics.averageFloat),
              help: l10n.simAverageFloatHelp,
            ),
            _MetricRow(
              label: l10n.simAverageLeadTime,
              value: runDuration(l10n, metrics.averageLeadTime),
              help: l10n.simAverageLeadTimeHelp,
            ),
            _MetricRow(
              label: l10n.simTheoreticalLeadTime,
              value: runDuration(l10n, metrics.theoreticalLeadTime),
              help: l10n.simTheoreticalLeadTimeHelp,
            ),
            _MetricRow(
              label: l10n.simLeadTimeEfficiency,
              // A percentage, not a `×` multiple: the figure reads "how much of
              // the standard did the flow beat", and above 100 % is good
              // (§8.7). Printed as `0.73×` it read as a low number for a flow
              // that was running well, which is how a metric shipped upside
              // down and stayed that way.
              value: metrics.leadTimeEfficiency == null
                  ? '—'
                  : '${(metrics.leadTimeEfficiency! * 100).toStringAsFixed(0)}%',
              help: l10n.simLeadTimeEfficiencyHelp,
            ),
            _MetricRow(
              label: l10n.simEmptySlots,
              value: '${metrics.emptySlots}',
              help: l10n.simEmptySlotsHelp,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    required this.help,
  });

  final String label;
  final String value;
  final String help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: help,
        child: Row(
          children: [
            SizedBox(width: 260, child: Text(label)),
            Text(value, style: theme.textTheme.titleSmall),
          ],
        ),
      ),
    );
  }
}

/// A workcenter, and the pool it ran in where the run recorded one (DESIGN.md
/// §3.1).
///
/// **Beside the name rather than as a grouping**, which is where this differs
/// from the Gantt. §8.1's two tables *are* rankings — the first row is the
/// workcenter that queued most — and clustering a pool's members together would
/// mean the top row was no longer the answer to the question the table asks.
/// The Gantt has no such ordering to lose: it goes down the page in flow order,
/// where a pool's machines already sit together.
///
/// A workcenter reached through more than one pool carries both names and belongs
/// to neither, which is exactly what the run stored (§7.10).
class _WorkcenterName extends StatelessWidget {
  const _WorkcenterName({required this.workcenter});

  final WorkcenterRunMetrics workcenter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pool = workcenter.poolName;
    if (pool == null) return Text(workcenter.name);

    // One line, because a `DataTable` row is a fixed height and a second line
    // would be clipped rather than shown.
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: workcenter.name),
          TextSpan(
            text: '  $pool',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// §8.1's first post-run ranking: where orders wait.
class _QueueTable extends StatelessWidget {
  const _QueueTable({required this.metrics});

  final RunMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (metrics.workcenters.isEmpty) {
      return Text(l10n.simNothingRanked);
    }

    return Card(
      // **Sortable** (#10): re-ranking is exactly what a reader comes to §8.1's
      // two rankings to do. It arrives on queue time descending, which is the
      // order `metrics.workcenters` already computed — so the table looks on
      // arrival precisely as it did before it could sort at all.
      child: SortableResultTable<WorkcenterRunMetrics>(
        // The overview pairs Queue and Share side by side (#7), so these
        // take the width they are given rather than leaving half a pane
        // blank. `fill` never narrows a column below its declared width.
        fill: true,
        initialColumn: 2,
        initialAscending: false,
        columns: [
          // Wider than it was, for the pool a workcenter ran in (§3.1).
          ResultColumn(label: l10n.workcenter, width: 210),
          ResultColumn(label: l10n.utilization, width: 120),
          ResultColumn(label: l10n.simQueue, width: 130),
          ResultColumn(label: l10n.simQueueAverage, width: 130),
          // Beside utilization rather than folded into it: a workcenter at 40 %
          // and blocked half the run is a different plant from one at 40 % and
          // idle, and only the first is fixed downstream (§8.3).
          ResultColumn(label: l10n.simBlocked, width: 130),
          ResultColumn(label: l10n.simVisits, width: 100),
          ResultColumn(label: l10n.simChangeovers, width: 130),
        ],
        rows: metrics.workcenters,
        sortKeyOf: (workcenter, column) => switch (column) {
          0 => workcenter.name,
          1 => workcenter.utilization,
          2 => workcenter.queueTime,
          3 => workcenter.averageQueue,
          4 => workcenter.blocked,
          5 => workcenter.visits,
          _ => workcenter.changeovers,
        },
        cellAt: (workcenter, column) => switch (column) {
          0 => _WorkcenterName(workcenter: workcenter),
          1 => Tooltip(
            message: l10n.simUtilizationHelp,
            child: Text(runPercent(workcenter.utilization)),
          ),
          2 => Text(runDuration(l10n, workcenter.queueTime)),
          3 => Text(runDuration(l10n, workcenter.averageQueue)),
          4 => Tooltip(
            message: l10n.simBlockedHelp,
            child: Text(runDuration(l10n, workcenter.blocked)),
          ),
          5 => Text('${workcenter.visits}'),
          _ => Text('${workcenter.changeovers}'),
        },
      ),
    );
  }
}

/// §8.1's second ranking, kept apart from the first because their disagreement
/// is the diagnostic.
class _ShareTable extends StatelessWidget {
  const _ShareTable({required this.metrics});

  final RunMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (metrics.workcenters.isEmpty) return const SizedBox.shrink();

    return Card(
      // Sortable for the same reason as the queue ranking, and arriving on the
      // contribution `byContribution` already ordered it by (#10).
      child: SortableResultTable<WorkcenterRunMetrics>(
        // The overview pairs Queue and Share side by side (#7), so these
        // take the width they are given rather than leaving half a pane
        // blank. `fill` never narrows a column below its declared width.
        fill: true,
        initialColumn: 1,
        initialAscending: false,
        columns: [
          ResultColumn(label: l10n.workcenter, width: 210),
          ResultColumn(label: l10n.simContributed, width: 160),
          ResultColumn(label: l10n.simShareOfFlow, width: 140),
        ],
        rows: metrics.byContribution,
        // Share of flow is contributed time over the same total, so the two
        // columns are one ordering — sorting either gives the same rows in the
        // same places, which is honest rather than redundant.
        sortKeyOf: (workcenter, column) => switch (column) {
          0 => workcenter.name,
          _ => workcenter.contributedTime,
        },
        cellAt: (workcenter, column) => switch (column) {
          0 => _WorkcenterName(workcenter: workcenter),
          1 => Text(runDuration(l10n, workcenter.contributedTime)),
          _ => Text(runPercent(metrics.shareOfFlow(workcenter))),
        },
      ),
    );
  }
}

/// How each part fared (§8.1.2).
///
/// **The Study column appears only when the run carries more than one**, which
/// is §8.5's rule for the plan's headings: a single-study run has one answer in
/// every row, and a column of it says nothing the tab has not said. It is not
/// decoration when there are two — a part number identifies a part only inside
/// its study (§16.15), so two lines' `PN2` are two parts, and this is the only
/// thing on the row that tells them apart.
class _PartsTable extends StatelessWidget {
  const _PartsTable({required this.slice});

  /// **The slice, not the run.** This table read `run.metrics` and so reported
  /// every part in the project while the headline above it reported the
  /// filtered ones — a page disagreeing with itself, which is worse than a
  /// filter that does nothing at all (§12.1).
  final FilteredRun slice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = slice.metrics;
    if (metrics.parts.isEmpty) return const SizedBox.shrink();

    // The names the studies had when the run was made (§7.10), so a study
    // renamed since still reads as the one that ran — as `_ProductionPlan`
    // does with the same map. Read from the whole run because it is a lookup:
    // what narrows is which of them appear, which is the line below.
    final names = {
      for (final study in slice.run.studies) study.studyId: study.name,
    };
    // The slice's studies, so filtering to one line drops the column that would
    // then hold the same answer on every row (§8.1.2).
    final showStudy = slice.studyIds.length > 1;

    // **The palette index travels with the row** (#10). The swatch is keyed on
    // a part's position in `metrics.parts` — that is what `partColour` reads
    // and what the Gantt draws — so a sorted table handing `_PartSwatch` its
    // *displayed* row would recolour every part the moment a heading was
    // pressed, and the legend would then disagree with the chart it is the
    // legend for. Pairing each part with the index it had is what makes this
    // table safe to sort at all.
    final rows = metrics.parts.indexed.toList();

    return Card(
      child: SortableResultTable<(int, PartMetrics)>(
        // The overview pairs Queue and Share side by side (#7), so these
        // take the width they are given rather than leaving half a pane
        // blank. `fill` never narrows a column below its declared width.
        fill: true,
        columns: [
          // Wider than the other tables' part number column by the width of
          // the swatch and its gap, so the number itself has the room it had
          // before the legend moved in.
          //
          // **Each has an id**, because the Study column comes and goes with
          // the filter and the sort has to stay on its own column (#98).
          ResultColumn(id: 'part', label: l10n.demandPartNumber, width: 172),
          if (showStudy)
            ResultColumn(id: 'study', label: l10n.study, width: 150),
          ResultColumn(id: 'orders', label: l10n.simOrders, width: 100),
          ResultColumn(id: 'delivered', label: l10n.simDelivered, width: 110),
          ResultColumn(id: 'onTime', label: l10n.simOnTime, width: 100),
          ResultColumn(
            id: 'leadTime',
            label: l10n.simAverageLeadTime,
            width: 150,
          ),
          ResultColumn(id: 'float', label: l10n.simAverageFloat, width: 130),
        ],
        rows: rows,
        sortKeyOf: (row, column) {
          final part = row.$2;
          if (showStudy && column == 1) return names[part.studyId] ?? '';
          return switch (showStudy && column > 0 ? column - 1 : column) {
            0 => part.partNumber,
            1 => part.orders,
            2 => part.delivered,
            3 => part.onTime,
            // A part the run could not cost sorts as though it took no time,
            // which puts it at one end rather than scattering it — the same
            // choice the empty release slot makes on the combined plan.
            4 => part.averageLeadTime ?? Duration.zero,
            _ => part.averageFloat ?? Duration.zero,
          };
        },
        cellAt: (row, column) {
          final (index, part) = row;
          // Everything after Part Number shifts right by one when the Study
          // column is there, so the switch is written against the position the
          // column would have without it.
          final slot = showStudy && column > 0 ? column - 1 : column;
          if (showStudy && column == 1) {
            return Text(names[part.studyId] ?? part.studyId);
          }
          return switch (slot) {
            // The swatch is the legend (§8.6). It is defined here, beside that
            // part's orders, on-time and lead-time figures, so the reader
            // learns the mapping while reading the numbers rather than from a
            // strip that says nothing else.
            0 => _PartSwatch(index: index, partNumber: part.partNumber),
            1 => Text('${part.orders}'),
            2 => Text('${part.delivered}'),
            3 => Text('${part.onTime}'),
            4 => Text(runDuration(l10n, part.averageLeadTime)),
            _ => Text(runDuration(l10n, part.averageFloat)),
          };
        },
      ),
    );
  }
}

/// A part number with the colour it is drawn in (§8.6).
///
/// [index] is the row's position in `metrics.parts`, which **is** the part's
/// position in the run's sorted part list — the thing `partColour` is keyed on.
/// Taking it from the row rather than searching for the part is what keeps the
/// swatch here and the bar on the chart the same colour by construction.
///
/// Outlined, because eight fills at one luminance sit close to the dark theme's
/// card and a bare square of colour reads as a smudge against it. The outline
/// is the surface's own, so it disappears into whatever it is drawn on.
class _PartSwatch extends StatelessWidget {
  const _PartSwatch({required this.index, required this.partNumber});

  final int index;
  final String partNumber;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: partColour(index).fill,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 8),
        Text(partNumber),
      ],
    );
  }
}
