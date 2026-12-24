/// The Occupation view: a chart **and** a grid, switched (DESIGN.md §10.3, #9).
///
/// **The grid was added; the chart was not removed.** #9 concluded the stacked
/// bar should be deleted outright, and it was — the live database is a strong
/// argument for the grid: across the runs that can draw this view the aggregate
/// bar has **never once broken its capacity line**, peak 87 %, while single
/// workcenters reached 149 % and seven of seventeen were over in one month. A small
/// red `7` above an 87 % bar was carrying the whole signal.
///
/// **The field then said the chart was wanted adjusted, not deleted**, which
/// settles it: that is what a drive is for, and it outranks the ticket.
///
/// **And there is no switch between them any more** (#16). `795ac6e` put one
/// in, #13 chose which side it opened on, and the third answer in three rounds
/// was to stop asking: the chart is drawn as the grid's own header, through
/// [PeriodMatrix.banner], so the two share one column width, one frozen gutter
/// and one horizontal scrollbar. A bar sits directly above its own row of
/// cells, which is what makes them one surface rather than two stacked ones.
///
/// **#13 is why the argument above does not stop the chart leading.** The chart
/// is *demand against capacity of whatever is selected* — so the
/// aggregate is not hiding a workcenter, it is answering the question that was
/// asked. Narrow with the structural filters and the same label reads 147 %;
/// leave them wide and 87 % is a true statement about the plant. The reader
/// drills, and the chart does not have to second-guess them.
///
/// **What that costs, recorded rather than lost.** #13 also dropped the small
/// red count of workcenters over their own line, so on an unnarrowed chart nothing
/// says that April's comfortable 87 % holds seven overloaded machines. That was
/// chosen with the cost stated: one figure per column, and the grid one press
/// away.
///
/// What the grid adds that the chart could not: a per-workcenter figure, so an
/// overloaded machine is visible under an aggregate that is not; two groupings;
/// three units; and the project's own bands. What the chart keeps that the grid
/// does not: the process / rework / changeover split, which exists nowhere else
/// on screen — though since #16 its **hours** live in the bar's tooltip, which
/// is where the deleted badge's signal was asked to go and did not — the shape
/// of a month read against the one before it, and, since #13, an hours axis, so
/// a bar has a size and not only a ratio.
///
/// **The two switches govern the grid half only.** The chart is always the
/// aggregate of the workcenters in view, so grouping and unit do nothing to it;
/// they sit directly over the rows they reorder, and adjacency is what says so.
///
/// **One filter, both surfaces.** They read the same `workcentersInView`, so they
/// cannot disagree about which workcenters are being looked at.
library;

import 'package:material_ui/material_ui.dart';
import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../../app/tokens.dart';
import '../../../common/period_matrix.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/occupation_graph.dart';
import 'occupation_chart_scale.dart';
import '../application/occupation_grid.dart';
import '../application/run_filter.dart';
import '../../../common/period_granularity.dart';
import '../../flow/presentation/period_label.dart';

class OccupationView extends StatefulWidget {
  const OccupationView({super.key, required this.slice, required this.project});

  final FilteredRun slice;

  /// Whose thresholds band the cells — the project's own (§10.1, v29), the same
  /// shape and the same settings card as the float matrix's.
  final Project project;

  @override
  State<OccupationView> createState() => _OccupationViewState();
}

class _OccupationViewState extends State<OccupationView> {
  /// **View state, not a location.** §12.1 keeps the results filters out of the
  /// URL bar `?study=`, and how a reader is reading one tab is the same kind of
  /// thing as which of the plan's two shapes they chose.
  OccupationGrouping _grouping = OccupationGrouping.workcenter;
  OccupationUnit _unit = OccupationUnit.percent;

  /// **A view setting, not a filter** (#17). It sits beside grouping and unit
  /// because it does what they do — rewrite these columns and nothing else —
  /// and like them it stays out of the URL, which §12.1 reserves for `?study=`.
  /// The period *slicer* in the shared bar is the filter; this is the
  /// resolution the filtered span is read at.
  PeriodGranularity _granularity = PeriodGranularity.month;

  /// Which month the rows are ordered by, or **null for the arrival order** —
  /// worst month first, which is the question the view exists to answer and so
  /// the order it should already be in (#10).
  ///
  /// **The column itself, never its position** (#94). The period slicer and the
  /// granularity both move the columns, and a position kept across that named
  /// another month or none at all. The width is part of which column it is: July
  /// and the third quarter start on the same day.
  ({DateTime start, PeriodGranularity granularity})? _sortedBy;
  bool _sortAscending = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final graph = occupationGraph(
      run: widget.slice.run,
      filter: widget.slice.filter,
      granularity: _granularity,
    );
    final grid = occupationGrid(
      run: widget.slice.run,
      filter: widget.slice.filter,
      grouping: _grouping,
      granularity: _granularity,
      untypedLabel: l10n.occupationUntyped,
    );

    // **A run before v25 offers no grid rather than an empty one** (§10.2). 144
    // of 147 stored runs are in this state, so this is the common case rather
    // than the edge — and inventing capacity from today's schedules would draw
    // a 2025 plant out of a 2026 one.
    if (grid == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.occupationUngraphable,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    final status = FlowStatus.of(context);
    final hoursFormat = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    )..maximumFractionDigits = 0;
    final amber = widget.project.occupationAmberPct / 100;
    final red = widget.project.occupationRedPct / 100;

    /// One banded cell from one [OccupationCell].
    ///
    /// **Shared by the month cells and the TOTAL column** (#14), so the frozen
    /// summary cannot band, format or explain itself differently from the
    /// months it summarises.
    PeriodMatrixCell cellFrom(OccupationCell cell, String name, String period) {
      final ratio = cell.ratio;
      // **Three bands, from the project's own two thresholds** (v29) — the
      // float matrix's shape next door. `FlowStatus` is picked rather than
      // derived, so re-seeding the chrome cannot move a band (#8).
      //
      // **Load in a month with no hours is over, whatever the red threshold
      // says**: there is no ratio for it to reach.
      final (Color background, Color foreground) = switch (ratio) {
        null when cell.isOver => (status.critical.fill, status.critical.ink),
        null => (
          theme.colorScheme.surfaceContainerHighest,
          theme.colorScheme.outline,
        ),
        final value when value > red => (
          status.critical.fill,
          status.critical.ink,
        ),
        final value when value > amber => (
          status.warning.fill,
          status.warning.ink,
        ),
        _ => (status.good.fill, status.good.ink),
      };

      // Asked of, over open — §15's rule that a derived figure expands to show
      // its inputs, and what a percentage drops: 3,296 h of capacity in one
      // month and 9,384 in another read alike as a ratio.
      //
      // **Stacked rather than divided by a slash** (#14). `733/499` puts two
      // measurements behind the punctuation of a single number, and a reader
      // has to be told which way round it is. Demand above, capacity below.
      final (String text, String? subtext) = switch (_unit) {
        OccupationUnit.percent => (
          _percent(ratio, isOver: cell.isOver) ?? '—',
          null,
        ),
        OccupationUnit.hours => (
          '${cell.asked.inHours}',
          '${cell.open.inHours}',
        ),
        OccupationUnit.gap => ('${cell.gap.inHours}', null),
      };

      return PeriodMatrixCell(
        text: text,
        subtext: subtext,
        background: background,
        foreground: foreground,
        // **The chart's hover, on a cell** (#14). Same builder, so a workcenter's
        // month and the plant's month are explained in the same words and the
        // same order.
        richTooltip: occupationTooltip(
          heading: '$name · $period',
          demand: cell.asked,
          capacity: cell.open,
          process: cell.process,
          rework: cell.rework,
          changeover: cell.changeover,
          outside: cell.outside,
          l10n: l10n,
          hours: hoursFormat,
        ),
        // The fill along the base is the filtered orders' share. It is what
        // tells "HBM-06 is at 100 % and 80 of it is yours" from "HBM-12 is at
        // 147 % and none of it is" — same colour, opposite action.
        share: cell.share,
      );
    }

    String nameOf(OccupationRow row) =>
        row.name.isEmpty ? l10n.occupationTotal : row.name;

    /// **One width for the grid, the bars and the hover**, chosen by the grain
    /// the headings are written at. Two copies of this number is how the chart
    /// and the cells beneath it would drift apart (#16), so it is read once.
    final columnWidth = PeriodMatrix.widthFor(_granularity);

    PeriodMatrixCell? cellOf(OccupationRow row, int index) {
      final month = grid.months[index];
      final cell = row.cells[month];
      // Blank rather than zero: a month this row has nothing to say in is not
      // a month it said zero.
      if (cell == null) return null;
      // The hover names the column the way the heading does — a quarter cell
      // saying "Jan 2026" would be the banner-versus-grid disagreement (#16) in
      // words instead of bars. **The same period at the same grain, not the
      // same glyphs**: the heading is `08/26` where this is `Aug 2026`, which
      // is a difference of room rather than of meaning.
      return cellFrom(
        cell,
        nameOf(row),
        periodLabel(context, month, _granularity),
      );
    }

    /// The frozen right edge: this row across every month shown.
    ///
    /// **A ratio of sums, not a mean of ratios** — `OccupationRow.total` does
    /// that arithmetic and says why. Under Hours and Gap the same sums are
    /// simply read differently, so one total serves all three units.
    PeriodMatrixCell totalOf(OccupationRow row) =>
        cellFrom(row.total, nameOf(row), l10n.occupationAllMonths);

    // **Sorted here rather than in the model** (#10): which month a reader is
    // ranking by is a way of reading the grid, not a fact about the run.
    // Descending first, because the row you came for is the overloaded one.
    //
    // **A column no longer shown sorts nothing**, and the rows keep the order
    // they arrived in. It is remembered rather than forgotten, so widening the
    // period again brings the reader's own order back.
    final sortedAt = _sortedBy?.granularity == _granularity
        ? grid.months.indexOf(_sortedBy!.start)
        : -1;
    final sortedMonth = sortedAt < 0 ? null : sortedAt;
    final rows = [...grid.rows];
    if (sortedMonth != null) {
      final month = grid.months[sortedMonth];
      rows.sort((a, b) {
        // A row with nothing in that month sorts last either way — it is an
        // absence, not a value of zero, the same call the combined plan makes
        // about an empty release slot. Load with no capacity is not an absence
        // and ranks above every ratio.
        final ka = a.cells[month]?.severity;
        final kb = b.cells[month]?.severity;
        if (ka == null || kb == null) {
          return ka == null ? (kb == null ? 0 : 1) : -1;
        }
        return _sortAscending ? ka.compareTo(kb) : kb.compareTo(ka);
      });
    }

    final controls = Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // **No `Chart | Grid` switch** (#16). It was added by `795ac6e`
        // when the field wanted the chart back, and #13 chose which side
        // it opened on — three answers to one question in three rounds.
        // The fourth is to stop asking: both are on the page, the chart
        // drawn as the grid's own header so they share a column width, a
        // left gutter and one horizontal scrollbar.
        //
        // These two switches govern the grid half only; the chart is
        // always the aggregate of the workcenters in view. Adjacency is what
        // says so — they sit directly over the rows they reorder.
        SegmentedButton<OccupationGrouping>(
          segments: [
            ButtonSegment(
              value: OccupationGrouping.workcenter,
              label: Text(l10n.occupationByWorkcenter),
            ),
            ButtonSegment(
              value: OccupationGrouping.line,
              label: Text(l10n.occupationByLine),
            ),
            // **The third grouping, and the only one whose rows
            // partition** — a workcenter carries exactly one type, so unlike
            // the line rows these sum to TOTAL.
            ButtonSegment(
              value: OccupationGrouping.type,
              label: Text(l10n.occupationByType),
            ),
          ],
          selected: {_grouping},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _grouping = s.first),
        ),
        SegmentedButton<OccupationUnit>(
          segments: [
            ButtonSegment(
              value: OccupationUnit.percent,
              label: Text(l10n.occupationUnitPercent),
            ),
            ButtonSegment(
              value: OccupationUnit.hours,
              label: Text(l10n.occupationUnitHours),
            ),
            ButtonSegment(
              value: OccupationUnit.gap,
              label: Text(l10n.occupationUnitGap),
            ),
          ],
          selected: {_unit},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _unit = s.first),
        ),
        // **The third switch, and the only one that moves the columns.**
        // A dropdown rather than a fourth segmented button: four values
        // beside five other segments is a toolbar nobody can scan, and
        // this is set once and read often — `PeriodControl` made the same
        // call on the study side for the same reason.
        MenuAnchor(
          menuChildren: [
            for (final granularity in PeriodGranularity.values)
              MenuItemButton(
                onPressed: () => setState(() => _granularity = granularity),
                leadingIcon: Icon(
                  granularity == _granularity
                      ? Icons.check
                      : Icons.check_box_outline_blank,
                  size: 18,
                  color: granularity == _granularity
                      ? null
                      : Colors.transparent,
                ),
                child: Text(granularityLabel(l10n, granularity)),
              ),
          ],
          builder: (context, controller, _) => OutlinedButton.icon(
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            icon: const Icon(Icons.calendar_view_month, size: 18),
            label: Text(granularityLabel(l10n, _granularity)),
          ),
        ),
        _Bands(project: widget.project),
      ],
    );

    final matrix = PeriodMatrix(
      // **The chart, as the grid's header** (#16) — split into the
      // half that stays put and the half that scrolls. The axis
      // sits over the frozen labels, which is what keeps #13's rule
      // that a bar is never measured against nothing; the plot sits
      // over the month columns and is laid out to exactly their
      // width, so a bar cannot drift off the cells it describes.
      banner: graph == null
          ? null
          : (
              height: 240,
              gutter: _ChartAxis(graph: graph),
              body: _ChartPlot(graph: graph, columnWidth: columnWidth),
            ),
      monthWidth: columnWidth,
      months: grid.months,
      headerLabel: switch (_grouping) {
        OccupationGrouping.workcenter => l10n.occupationWorkcenter,
        OccupationGrouping.line => l10n.occupationLine,
        OccupationGrouping.type => l10n.occupationWorkcenterType,
      },
      // **The heading is numeric, the hover is not.** A column is
      // 72 pt with eleven like it either side, where `08/26` reads
      // faster than `Aug 2026` and the year is the part that tells
      // them apart. The hover has a whole card and spells it out.
      columnLabel: (month) => periodColumnLabel(context, month, _granularity),
      rows: [
        for (final row in rows)
          PeriodMatrixRow(label: row.name, qualifier: row.qualifier),
      ],
      cellAt: (row, month) => cellOf(rows[row], month),
      sortedMonth: sortedMonth,
      sortAscending: _sortAscending,
      onSortMonth: (index) => setState(() {
        if (sortedMonth == index) {
          _sortAscending = !_sortAscending;
        } else {
          _sortedBy = (start: grid.months[index], granularity: _granularity);
          _sortAscending = false;
        }
      }),
      // **Along the bottom, and always** (#14). #9 hid this row
      // the moment a filter narrowed the workcenters, because a
      // partial total wearing the *plant's* name is a lie. Calling
      // it TOTAL makes it true again — it claims only the rows
      // above it — and a narrowed view is exactly when someone
      // wants a total of what they narrowed to.
      aggregate: PeriodMatrixRow(label: l10n.occupationTotal, emphasis: true),
      aggregateCellAt: (month) => cellOf(grid.total, month),
      // The other frozen edge, so the months scroll between a row's
      // name and that row's summary.
      trailingLabel: l10n.occupationTotal,
      trailingCellAt: (row) => totalOf(rows[row]),
      aggregateTrailingCell: totalOf(grid.total),
    );

    // **The legend scrolls with the chart it keys** (#54). It names the bars'
    // three colours and counts the workcenters they aggregate, and the chart is
    // the grid's scrolling header (#16) — so a legend pinned beside the
    // controls was keying a chart that had already scrolled away, and spending
    // height the pane did not have to do it.
    final scrolled = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (graph != null) ...[
          _Legend(graph: graph),
          const SizedBox(height: 8),
        ],
        matrix,
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // **Too short to pin anything, the pane scrolls as one** (#54). At
        // 150 % in a 1280x720 window this pane is handed ~150 px and the
        // controls alone wrap to two runs, which is what overflowed in #52's
        // sweep. The controls then scroll away with the grid — but they are
        // still directly over the rows they reorder, which is the adjacency
        // the comment on them is about. Anywhere that fits today is untouched.
        if (constraints.maxHeight < _pinnedMinHeight) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [controls, const SizedBox(height: 12), scrolled],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              controls,
              const SizedBox(height: 12),
              Expanded(child: SingleChildScrollView(child: scrolled)),
            ],
          ),
        );
      },
    );
  }
}

/// Below this pane height the controls stop being pinned (#54).
///
/// **Chosen so a pinned header always leaves the grid more than the chart.**
/// The controls take ~60 px on one run and ~110 on two; under 360 that leaves
/// the scroll beneath them less than the chart's own 240, so a reader scrolling
/// for rows would be scrolling a window smaller than the header of what it
/// shows. The sweep's 1280x720 window hands this pane ~390 at 100 %, so the
/// fallback is reached only by zooming in.
const _pinnedMinHeight = 360.0;

/// The hover both Occupation surfaces carry (#14).
///
/// **One function, two callers, on purpose.** The field asked for the grid's
/// cells to say what the chart's bars say; building that twice is how they
/// would come to describe the same month differently — which is the fault this
/// file has already had twice, once in a comment about a frozen column that did
/// not exist and once in a filter the chart and grid applied differently.
///
/// The three segments sum to the *kept* demand, and `outside` is what an
/// order-level filter excluded — so the four together are the whole bar, and
/// the line for `outside` is drawn only when there is any.
InlineSpan occupationTooltip({
  required String heading,
  required Duration demand,
  required Duration capacity,
  required Duration process,
  required Duration rework,
  required Duration changeover,
  required Duration outside,
  required AppLocalizations l10n,
  required NumberFormat hours,
}) {
  String h(Duration value) => l10n.occupationHours(hours.format(value.inHours));

  return TextSpan(
    children: [
      TextSpan(
        text: heading,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      TextSpan(
        text:
            '\n${l10n.occupationTipDemand}  ${h(demand)}'
            '\n${l10n.occupationTipCapacity}  ${h(capacity)}'
            '\n'
            '\n${l10n.occupationProcess}  ${h(process)}'
            '\n${l10n.occupationRework}  ${h(rework)}'
            '\n${l10n.occupationChangeover}  ${h(changeover)}'
            '${outside > Duration.zero ? '\n${l10n.occupationOutsideFilter}  ${h(outside)}' : ''}',
      ),
    ],
  );
}

/// `147%`, or `>100%` for load with no capacity to divide it by. Null where
/// there is neither. **One wording for a cell and for the bar above it.**
String? _percent(double? ratio, {required bool isOver}) => ratio == null
    ? (isOver ? '>100%' : null)
    : '${(ratio * 100).round()}%';

/// The two thresholds, named beside the grid they band.
///
/// The float matrix carries a legend for the same reason: the thresholds are the
/// project's own, so a reader cannot know what amber means without being told.
class _Bands extends StatelessWidget {
  const _Bands({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = FlowStatus.of(context);

    Widget swatch(Color fill, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );

    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        swatch(status.good.fill, '≤ ${project.occupationAmberPct}%'),
        swatch(status.warning.fill, '> ${project.occupationAmberPct}%'),
        swatch(status.critical.fill, '> ${project.occupationRedPct}%'),
      ],
    );
  }
}

/// What the four segments are, and how many workcenters the bars aggregate.
class _Legend extends StatelessWidget {
  const _Legend({required this.graph});

  final OccupationGraph graph;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colours = _SegmentColours.of(context);

    Widget swatch(Color colour, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: colour),
        const SizedBox(width: 6),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        swatch(colours.process, l10n.occupationProcess),
        swatch(colours.rework, l10n.occupationRework),
        swatch(colours.changeover, l10n.occupationChangeover),
        // Named for what it is rather than "other": it is the demand of orders
        // the filter excluded, and a reader has to know the bar still holds it.
        //
        // **Only when the bar actually holds some.** A key for a colour that is
        // nowhere on the chart is a reader looking for a segment that does not
        // exist — and since only an order-level filter can produce one, this is
        // absent on every unfiltered chart and under every structural filter,
        // which is most of the time.
        if (graph.months.any((m) => m.other > Duration.zero))
          swatch(colours.other, l10n.occupationOutsideFilter),
        Text(
          l10n.occupationWorkcentersAggregated(graph.workcentersInView.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }
}

class _SegmentColours {
  const _SegmentColours({
    required this.process,
    required this.rework,
    required this.changeover,
    required this.other,
    required this.line,
    required this.over,
  });

  /// **From [OccupationRamp], not from the colour scheme** (#8). These read
  /// `primary`, `tertiary` and `secondary` in v1.0 — three *generated* hues
  /// carrying meaning nobody picked, and the exact coupling `tokens.dart` was
  /// written to remove. The stack is an ordered quantity, so it is one hue
  /// light-to-dark; `over` is [FlowStatus.critical]'s ink, because exceeding
  /// capacity is a state rather than more of the same quantity.
  factory _SegmentColours.of(BuildContext context) {
    final ramp = OccupationRamp.of(context);
    final theme = Theme.of(context);
    return _SegmentColours(
      process: ramp.process,
      rework: ramp.rework,
      changeover: ramp.changeover,
      other: ramp.other,
      line: theme.colorScheme.onSurface,
      over: FlowStatus.of(context).critical.ink,
    );
  }

  final Color process;
  final Color rework;
  final Color changeover;
  final Color other;
  final Color line;
  final Color over;
}

/// The hours axis, in the matrix's frozen gutter (#16).
///
/// **It sits over the row labels rather than beside the bars**, which is what
/// keeps #13's rule — an axis inside the scroll slides off the left edge and
/// leaves the bars measured against nothing — while letting the plot align to
/// the month columns.
class _ChartAxis extends StatelessWidget {
  const _ChartAxis({required this.graph});

  final OccupationGraph graph;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return CustomPaint(
      painter: _AxisPainter(
        scale: chartScaleFor(graph, Localizations.localeOf(context).toString()),
        caption: l10n.occupationUnitHours,
        label: theme.textTheme.bodySmall?.color ?? theme.colorScheme.onSurface,
        grid: theme.colorScheme.outlineVariant,
        direction: Directionality.of(context),
      ),
    );
  }
}

/// The bars, in the matrix's scrolling body — one column per month, each
/// exactly as wide as the grid column beneath it.
class _ChartPlot extends StatelessWidget {
  const _ChartPlot({required this.graph, required this.columnWidth});

  final OccupationGraph graph;

  /// The grid's own column width, handed down rather than read from
  /// [PeriodMatrix.defaultMonthWidth]: the hover strip below divides the plot
  /// exactly as the grid divides its cells, and reading the constant made it
  /// right at month grain and wrong at every other.
  final double columnWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final scale = chartScaleFor(graph, locale);
    final hours = NumberFormat.decimalPattern(locale)
      ..maximumFractionDigits = 0;

    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _OccupationPainter(
              graph: graph,
              scale: scale,
              colours: _SegmentColours.of(context),
              grid: theme.colorScheme.outlineVariant,
              label:
                  theme.textTheme.bodySmall?.color ??
                  theme.colorScheme.onSurface,
              direction: Directionality.of(context),
            ),
          ),
        ),
        // **A transparent column per month rather than a hit test on the
        // painter** (#16). The columns are already a fixed width, so the month
        // under the pointer is a division rather than a search — and letting
        // `Tooltip` own the hover gives the same delay, the same styling and
        // the same dismissal as every other tooltip in the app, which a painter
        // reimplementing hover would not.
        Positioned.fill(
          child: Row(
            children: [
              for (final month in graph.months)
                SizedBox(
                  width: columnWidth,
                  child: Tooltip(
                    richMessage: occupationTooltip(
                      heading: DateFormat.yMMM().format(month.month),
                      demand: month.total,
                      capacity: month.capacity,
                      process: month.process,
                      rework: month.rework,
                      changeover: month.changeover,
                      outside: month.other,
                      l10n: l10n,
                      hours: hours,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Paints the ticks and their labels.
class _AxisPainter extends CustomPainter {
  _AxisPainter({
    required this.scale,
    required this.caption,
    required this.label,
    required this.grid,
    required this.direction,
  });

  final ChartScale scale;
  final String caption;
  final Color label;
  final Color grid;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final floor = scale.floorOf(size.height);

    // The unit once, at the top — rather than an `h` on every tick, which is
    // four repetitions of a fact that does not change.
    _paintText(
      canvas,
      caption,
      Offset(size.width - 6, 0),
      label,
      direction,
      rightAligned: true,
    );

    for (final tick in scale.ticks) {
      final y = scale.y(size.height, tick.seconds);
      _paintText(
        canvas,
        tick.label,
        Offset(size.width - 8, y - 6),
        label,
        direction,
        rightAligned: true,
      );
      canvas.drawLine(
        Offset(size.width - 4, y),
        Offset(size.width, y),
        Paint()
          ..color = grid
          ..strokeWidth = 1,
      );
    }

    canvas.drawLine(
      Offset(size.width, ChartScale.headroom),
      Offset(size.width, floor),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_AxisPainter old) =>
      old.scale.peakSeconds != scale.peakSeconds ||
      old.label != label ||
      old.caption != caption;
}

/// Stacked bars, a capacity line, a month label under each column, and the
/// month's occupation above it.
class _OccupationPainter extends CustomPainter {
  _OccupationPainter({
    required this.graph,
    required this.scale,
    required this.colours,
    required this.grid,
    required this.label,
    required this.direction,
  });

  final OccupationGraph graph;
  final ChartScale scale;
  final _SegmentColours colours;
  final Color grid;
  final Color label;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final months = graph.months;
    if (months.isEmpty || scale.peakSeconds <= 0) return;

    final plot = scale.floorOf(size.height);
    double y(int seconds) => scale.y(size.height, seconds);
    final columnWidth = size.width / months.length;

    // **Dotted, and behind everything else.** The capacity line is solid, thick
    // and coloured, and it is the one line the chart exists to show a bar
    // breaking — so the gridlines have to be unmistakably not it.
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final tick in scale.ticks) {
      if (tick.seconds == 0) continue;
      _dotted(canvas, y(tick.seconds), size.width, gridPaint);
    }

    for (var i = 0; i < months.length; i++) {
      final month = months[i];
      final left = i * columnWidth + columnWidth * 0.18;
      final right = (i + 1) * columnWidth - columnWidth * 0.18;

      // Stacked from the floor up in the order they are charged: the work, then
      // rework on top of it, then the changeover, then whatever the filter is
      // not showing.
      var floor = 0;
      void segment(Duration part, Color colour) {
        if (part <= Duration.zero) return;
        final top = floor + part.inSeconds;
        canvas.drawRect(
          Rect.fromLTRB(left, y(top), right, y(floor)),
          Paint()..color = colour,
        );
        floor = top;
      }

      segment(month.process, colours.process);
      segment(month.rework, colours.rework);
      segment(month.changeover, colours.changeover);
      segment(month.other, colours.other);

      // The capacity line, drawn per column rather than as one polyline: it is
      // a step function — a month with a shutdown genuinely has less capacity
      // than the one before — and a sloping line between two months would claim
      // a capacity neither had.
      final capacity = y(month.capacity.inSeconds);
      canvas.drawLine(
        Offset(i * columnWidth, capacity),
        Offset((i + 1) * columnWidth, capacity),
        Paint()
          ..color = colours.line
          ..strokeWidth = 2,
      );

      _paintText(
        canvas,
        DateFormat('MMM/yy').format(month.month),
        Offset((i + 0.5) * columnWidth, plot + 6),
        label,
        direction,
        centred: true,
      );

      // **The month's occupation, above its bar** (#13) — demand over capacity
      // for the workcenters in view, counting the neutral segment, so the figure
      // is the workcenters' true load rather than the filter's share of it.
      //
      // Absent where there is neither load nor capacity: a month every
      // workcenter was closed for is a real state, and `0 %` would be a claim
      // about a plant that was not open.
      if (_percent(month.occupation, isOver: month.isOverloaded)
          case final occupation?) {
        _paintText(
          canvas,
          occupation,
          Offset((i + 0.5) * columnWidth, y(month.total.inSeconds) - 14),
          label,
          direction,
          centred: true,
        );
      }
    }

    canvas.drawLine(
      Offset(0, plot),
      Offset(size.width, plot),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
  }

  void _dotted(Canvas canvas, double y, double width, Paint paint) {
    const on = 2.0;
    const off = 5.0;
    for (var x = 0.0; x < width; x += on + off) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + on, width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_OccupationPainter old) =>
      old.graph != graph ||
      old.scale.peakSeconds != scale.peakSeconds ||
      old.colours.process != colours.process;
}

void _paintText(
  Canvas canvas,
  String text,
  Offset at,
  Color colour,
  TextDirection direction, {
  bool centred = false,
  bool rightAligned = false,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: colour, fontSize: 10),
    ),
    textDirection: direction,
  )..layout();
  final dx = centred
      ? -painter.width / 2
      : rightAligned
      ? -painter.width
      : 0.0;
  painter.paint(canvas, at.translate(dx, 0));
}
