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

import 'package:intl/intl.dart' show NumberFormat;

import '../../../app/tokens.dart';
import '../../../common/period_matrix.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/occupation_graph.dart';
import 'occupation_chart.dart';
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
  /// The period *slicer* in the *Filter* panel is the filter; this is the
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
          occupationPercent(ratio, isOver: cell.isOver) ?? '—',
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
        OccupationBands(project: widget.project),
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
              gutter: OccupationChartAxis(graph: graph),
              body: OccupationChartPlot(graph: graph, columnWidth: columnWidth),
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
          OccupationLegend(graph: graph),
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
