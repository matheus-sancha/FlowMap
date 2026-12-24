/// The Gantt (DESIGN.md §8.6).
///
/// Y is the workcenter, X is time, the bars are orders — one chart for the whole
/// run, all studies together, because a workcenter is shared and splitting per
/// study would draw it idle during hours it was running another line's order.
///
/// **Everything geometric is in `gantt_layout.dart`** and nothing here decides a
/// position: this reads the layout, paints it, and hands the pointer back to
/// `barAt`. That is what keeps the rects the hover picks against identical to
/// the rects that were drawn, and it is why the zoom bounds, the tick unit and
/// the 2 px floor are all asserted without a frame.
///
/// **The chart is a real scroll view, not drag-to-pan.** §12.6's rule is that a
/// wide thing must scroll *and say so*; a bare drag re-creates the complaint
/// that rule exists to answer, because nothing on screen would say how much run
/// is off either edge. The window start is therefore the scroll offset rather
/// than a second piece of state that could disagree with it.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
// `DateFormat` only: `intl` also exports a `TextDirection`, which would shadow
// the one the painter's `TextPainter` needs.
import 'package:intl/intl.dart' show DateFormat;

import '../../../common/date_style_scope.dart';
import '../../../common/formatters.dart';
import '../../../common/horizontal_scroll.dart';
import '../../../common/unit_labels.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../flow/application/flow_step_view.dart' show flowQueueCaption;
import '../application/gantt_chart.dart';
import '../application/gantt_chart_builder.dart';
import '../application/gantt_layout.dart';
import '../application/run_filter.dart';
import '../application/simulation_providers.dart';
import 'gantt_footer.dart';
import 'gantt_gestures.dart';
import 'gantt_hover_card.dart';
import 'gantt_labels.dart';
import 'gantt_painter.dart';

/// The painted chart itself, so a test can put a pointer on a known bar.
///
/// The bars are painted rather than built, which is the point — 20 000 of them
/// at §14 scale — so there is no widget under the cursor for a finder to reach.
/// The key gives a test the canvas's origin; `layoutGantt` gives it the rect.
@visibleForTesting
const ganttCanvasKey = ValueKey('gantt-canvas');

class GanttView extends StatefulWidget {
  const GanttView({super.key, required this.slice});

  /// The run as this view of it reads (§12.1). A study's own tab passes its
  /// slice; the combined workspace passes whatever its filters resolved to.
  final FilteredRun slice;

  @override
  State<GanttView> createState() => _GanttViewState();
}

class _GanttViewState extends State<GanttView> {
  final _across = ScrollController();
  final _down = ScrollController();

  late GanttChart _chart;

  /// Null until the first layout knows how wide the pane is, and reset by a new
  /// run: **fitted once per run**, and thereafter the reader's.
  ///
  /// Unlike the canvas (§12.2) there is no refit rule, because a time axis has
  /// an intrinsic scale where a map has none: a wider pane keeps its pixels per
  /// second and shows more of the run. What a resize *can* do is move the floor,
  /// since the floor is the whole run across the pane, and the clamp in
  /// [_effectiveScale] is what enforces that.
  double? _scale;

  /// The bar under the pointer, if any. One at a time and no widget per bar: a
  /// `Tooltip` carries a fixed message, so naming the bar under the cursor that
  /// way would mean 231 widgets on the real run and 20 000 at §14 scale.
  GanttHit? _hovered;

  /// The order the reader is following, or null.
  ///
  /// **An order id, not a hit.** An order is on the chart many times over — one
  /// bar per workcenter it visited and one stay per lane it waited in — and
  /// following it is the whole point, so what is remembered is the order rather
  /// than the bar that was clicked. It is also why this cannot be the order
  /// *number*: that is a position in one study's sequence, so on a two-study run
  /// it names two different orders and would light up both (§7.5).
  String? _selected;

  GanttLayout? _cached;

  /// How wide the frozen label column is for *this* chart's labels.
  ///
  /// **Measured here rather than in `build`, because `build` runs on hover.**
  /// Moving the pointer across the chart sets [_hovered], and re-laying out
  /// thirty `TextPainter`s per mouse-move to reach a number that only changes
  /// with the chart would be paid on every frame of a gesture that cannot
  /// change it.
  double _labelWidth = ganttLabelMinWidth;

  /// What the hover card says about an order beyond what the run's steps do:
  /// the customer project the batch is for, and the part's own description.
  ///
  /// **Read from the plan rather than from the chart**, and deliberately not
  /// carried on `GanttBar`. Neither is ever drawn on a bar — the canvas has room
  /// for a part number and an order number and no more — so putting them
  /// through `buildGanttChart` would push two label fields into a file whose
  /// subject is geometry, and would put `ProductionPlanRow` in front of an
  /// `application/` library that is careful to have no data layer in it.
  ///
  /// Keyed by order, because that is how `run.plan` is keyed and it answers
  /// both: the project belongs to the order, and the description reaches this
  /// map on the same row it is stored on (§8.5).
  late Map<String, GanttOrderFacts> _facts;

  @override
  void initState() {
    super.initState();
    _facts = _readFacts();
  }

  /// **The chart is built here rather than in `initState`** (#5, v27).
  ///
  /// Since v27 a lane's caption is derived and therefore localized, and
  /// `AppLocalizations.of` cannot be reached from `initState` — the same reason
  /// `GanttOrderFacts` carries a takt's figure and unit rather than its words.
  /// `didChangeDependencies` runs immediately after `initState` and before the
  /// first build, so nothing is drawn from an unbuilt chart.
  ///
  /// It also runs again when the locale changes, which is exactly right: the
  /// lane bands re-caption into the new language. The chart is a pure function
  /// of the slice, so rebuilding it costs a fit and nothing else — the cached
  /// layout goes with it, because a band's label is measured into the frozen
  /// column's width.


  /// **Nullable all the way down, and never invented.** `customer_project`
  /// arrived in v12 and `part_description` in v13, so a run stored before either
  /// has no answer and the card leaves the line out rather than showing a blank
  /// one. 11 % of the live database's orders genuinely have no project, which is
  /// the same absence and reads the same way.
  Map<String, GanttOrderFacts> _readFacts() {
    final facts = <String, GanttOrderFacts>{};
    // Orders only: a slot that produced nothing has no bar to caption (§8.5).
    for (final entry in widget.slice.plan) {
      if (entry is! ProductionPlanRow) continue;
      final takt =
          entry.outcome.taktValue == null || entry.outcome.taktUnit == null
          ? null
          : (entry.outcome.taktValue!, entry.outcome.taktUnit!);
      if (entry.customerProject == null &&
          entry.partDescription == null &&
          takt == null) {
        continue;
      }
      facts[entry.outcome.orderId] = GanttOrderFacts(
        project: entry.customerProject,
        description: entry.partDescription,
        takt: takt,
      );
    }
    return facts;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // **The chart is built here rather than in `initState`** (#5, v27). A
    // lane's caption is derived and therefore localized, and
    // `AppLocalizations.of` cannot be reached from `initState` — the same
    // reason `GanttOrderFacts` carries a takt's figure and unit rather than its
    // words. This runs immediately after `initState` and before the first
    // build, so nothing is ever drawn from an unbuilt chart.
    //
    // It runs again when the locale changes, which is exactly right: the lane
    // bands re-caption into the new language. The chart is a pure function of
    // the slice, so rebuilding costs a fit and nothing else.
    _chart = _buildChart();
    _cached = null;
    // The theme is what the measurement is made in, so it is remade when the
    // theme changes as well as when the chart does.
    _measureLabels();
  }

  @override
  void didUpdateWidget(GanttView old) {
    super.didUpdateWidget(old);
    if (old.slice.signature == widget.slice.signature) return;
    // A different run is a different chart, a different fit, and nothing under
    // the pointer.
    _chart = _buildChart();
    _facts = _readFacts();
    _measureLabels();
    _cached = null;
    _scale = null;
    _hovered = null;
    // **The selection goes with it, and only here.** A zoom or a lane toggle
    // leaves the order on the chart, so following it survives both; a different
    // run or a narrowed filter may not contain it at all, and an id matching
    // nothing would dim every bar and light none.
    _selected = null;
    if (_across.hasClients) _across.jumpTo(0);
    if (_down.hasClients) _down.jumpTo(0);
  }

  void _measureLabels() =>
      _labelWidth = ganttLabelWidth(_chart, Theme.of(context));

  @override
  void dispose() {
    _across.dispose();
    _down.dispose();
    super.dispose();
  }

  /// Whether the queue bands between workcenters are drawn (§8.6).
  ///
  /// **View state, not a stored preference.** It survives switching to the
  /// results and back, the way the zoom does, and resets on restart — a setting
  /// that silently hid rows would be a chart lying to whoever opened the app
  /// next.
  bool _showLanes = true;

  GanttChart _buildChart() {
    // **The lane caption is composed here, where the locale is** (#5, v27). A
    // run stored since v27 keeps no lane name: `<type> · <target>` is derived
    // from the rule and the workcenter the run already copied in, so one stored run
    // reads `Queue · HBM-06` in English and `Fila · HBM-06` in Portuguese. A run
    // stored before v27 carries the name someone typed, and that is drawn as it
    // always was — it is what the map said when the run happened (§7.10).
    final l10n = AppLocalizations.of(context);
    final targetNames = {
      for (final workcenter in widget.slice.metrics.workcenters) ...{
        workcenter.workcenterId: workcenter.name,
        if (workcenter.poolId != null && workcenter.poolName != null)
          workcenter.poolId!: workcenter.poolName!,
      },
    };
    final rules = {
      for (final lane in widget.slice.result.lanes) lane.nodeId: lane.rule,
    };

    return buildGanttChart(
      result: widget.slice.result,
      metrics: widget.slice.metrics,
      includeLanes: _showLanes,
      laneCaption: (lane) {
        final stored = lane.name;
        if (stored != null && stored.isNotEmpty) return stored;
        return flowQueueCaption(
          queueTypeShortLabel(l10n, rules[lane.nodeId]),
          // The lane is keyed by the queue's *target*, so this names the
          // workcenter or the pool the line stands in front of.
          targetNames[lane.nodeId],
        );
      },
    );
  }

  /// The layout at [scale], remembered so that scrolling does not re-measure
  /// every bar in the run on every frame. A cache of a pure function of state
  /// already held, not a second copy of that state.
  GanttLayout _layoutAt(double scale) {
    final cached = _cached;
    if (cached != null && cached.pixelsPerSecond == scale) return cached;
    return _cached = layoutGantt(chart: _chart, pixelsPerSecond: scale);
  }

  double _effectiveScale(double pane) => clampGanttScale(
    _scale ?? ganttScaleBounds(span: _chart.span, paneWidth: pane).min,
    span: _chart.span,
    paneWidth: pane,
  );

  /// Zooms, holding one point of the pane still.
  ///
  /// [anchor] is where in the pane to hold, measured from its left edge; the
  /// centre when nothing says otherwise. Whatever instant is under that point
  /// is still under it afterwards, which is the only way a zoom into a
  /// sixteen-million-pixel run lands anywhere near what the reader was looking
  /// at. It is also why `HorizontalScroll` takes a controller: the window start
  /// *is* the offset, so moving the window means moving it.
  ///
  /// The buttons hold the centre, because a button press says nothing about
  /// where on the chart the reader's attention is. Ctrl-scroll holds the
  /// **pointer**, because it says exactly that.
  void _zoom(double factor, double pane, {double? anchor}) {
    final current = _effectiveScale(pane);
    final next = clampGanttScale(
      current * factor,
      span: _chart.span,
      paneWidth: pane,
    );
    if (next == current) return;

    final hold = anchor ?? pane / 2;
    final offset = _across.hasClients ? _across.offset : 0.0;
    final seconds = (offset + hold) / current;

    setState(() {
      _scale = next;
      // The rect it points into is about to be replaced.
      _hovered = null;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_across.hasClients) return;
      final target = seconds * next - hold;
      _across.jumpTo(target.clamp(0.0, _across.position.maxScrollExtent));
    });
  }

  /// One notch of ctrl-scroll, anchored on the pointer.
  ///
  /// A gentler step than the buttons' ×2 on purpose: a press is expensive and
  /// has to cross four orders of magnitude in ten of them, while a notch is
  /// cheap and a reader spins several without thinking about it. ×2 a notch
  /// overshoots whatever they were aiming at.
  static const _wheelStep = 1.25;

  void _zoomAtPointer(PointerScrollEvent event, double pane) {
    // `localPosition` is in the canvas's own coordinates, which are the
    // content's, so subtracting the offset gives the point in the pane.
    final offset = _across.hasClients ? _across.offset : 0.0;
    _zoom(
      event.scrollDelta.dy < 0 ? _wheelStep : 1 / _wheelStep,
      pane,
      anchor: (event.localPosition.dx - offset).clamp(0.0, pane),
    );
  }

  /// The names the studies had when the run was made (§7.10), so a study
  /// renamed since still reads as the one that ran — the map `_PartsTable` and
  /// `_ProductionPlan` build for the same reason.
  Map<String, String> get _studyNames => {
    for (final study in widget.slice.run.studies) study.studyId: study.name,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    if (_chart.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            l10n.simGanttEmpty,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final pane = math.max(constraints.maxWidth - _labelWidth, 1.0);
        final scale = _effectiveScale(pane);
        final layout = _layoutAt(scale);
        final bounds = ganttScaleBounds(span: _chart.span, paneWidth: pane);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Chart(
                layout: layout,
                across: _across,
                down: _down,
                pane: pane,
                labelWidth: _labelWidth,
                facts: _facts,
                hovered: _hovered,
                selected: _selected,
                onHover: (bar) => setState(() => _hovered = bar),
                // **Tapping the order again clears it, and so does tapping
                // nothing.** Both are needed: a reader who has found what they
                // came for reaches for the bar they are looking at, and one who
                // has lost the thread reaches for the empty space around it.
                onSelect: (hit) => setState(() {
                  final order = hit == null ? null : _Chart._orderIdOf(hit);
                  _selected = order == _selected ? null : order;
                }),
                onCtrlScroll: (event) => _zoomAtPointer(event, pane),
                studies: _studyNames,
              ),
            ),
            const Divider(height: 1),
            GanttFooter(
              chart: _chart,
              studies: _studyNames,
              flooredBars: layout.flooredBars,
              canZoomOut: scale > bounds.min,
              canZoomIn: scale < bounds.max,
              onZoomOut: () => _zoom(1 / GanttMetrics.zoomStep, pane),
              onZoomIn: () => _zoom(GanttMetrics.zoomStep, pane),
              showLanes: _showLanes,
              onShowLanes: (value) => setState(() {
                _showLanes = value;
                _chart = _buildChart();
                // The rows moved, so nothing is under the pointer any more and
                // the cached layout describes a chart that no longer exists.
                _cached = null;
                _hovered = null;
              }),
            ),
          ],
        );
      },
    );
  }
}

/// The frozen labels, the scrolled canvas, and the card over both.
class _Chart extends StatelessWidget {
  const _Chart({
    required this.layout,
    required this.across,
    required this.down,
    required this.pane,
    required this.labelWidth,
    required this.facts,
    required this.hovered,
    required this.selected,
    required this.onHover,
    required this.onSelect,
    required this.onCtrlScroll,
    required this.studies,
  });

  final GanttLayout layout;
  final ScrollController across;
  final ScrollController down;
  final double pane;
  final double labelWidth;
  final Map<String, GanttOrderFacts> facts;
  final GanttHit? hovered;

  /// The order being followed, or null. See `_GanttViewState._selected`.
  final String? selected;

  /// The hit that was tapped, or null where the tap landed on no bar at all.
  final ValueChanged<GanttHit?> onSelect;
  final ValueChanged<GanttHit?> onHover;
  final ValueChanged<PointerScrollEvent> onCtrlScroll;
  final Map<String, String> studies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        // The axis and the culling both need to know which slice of the run is
        // on screen, and the offset is the only thing that says. Rebuilding on
        // it is what makes "only the visible ticks are built" true at run time
        // rather than merely available.
        animation: Listenable.merge([across, down]),
        builder: (context, _) {
          final offset = across.hasClients ? across.offset : 0.0;
          final scrolledDown = down.hasClients ? down.offset : 0.0;
          final ticks = [
            for (final tick in ganttTicks(
              layout,
              from: offset,
              to: offset + pane,
            ))
              (x: tick.x, label: _tickLabel(layout.unit, tick.at, dateStyle.locale)),
          ];

          return Stack(
            children: [
              SingleChildScrollView(
                controller: down,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GanttLabels(layout: layout, width: labelWidth),
                    Expanded(
                      child: HorizontalScroll(
                        controller: across,
                        child: SizedBox(
                          // Never narrower than the pane: at the floor the two
                          // are the same number bar a rounding error, and a
                          // scrollbar over nothing to scroll is worse than none.
                          width: math.max(layout.size.width, pane),
                          height: layout.size.height,
                          child: MouseRegion(
                            onHover: (event) {
                              final hit = barAt(layout, event.localPosition);
                              if (!identical(hit, hovered)) onHover(hit);
                            },
                            onExit: (_) => onHover(null),
                            child: GanttDragPan(
                              across: across,
                              down: down,
                              child: GanttCtrlScroll(
                              onZoom: onCtrlScroll,
                              // **Inside the scroll views, like the ctrl-scroll
                              // above it**, so the position it reports is in the
                              // same content coordinates `barAt` answers in and
                              // no scroll offset has to be subtracted back out.
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                // **Not while space is held**, which is the one
                                // gesture that reaches this detector and does
                                // not mean "select": a space-drag starts with a
                                // pointer-down like any other, and without this
                                // beginning a pan would select whatever bar the
                                // grab started on. Read at the moment of the
                                // event rather than held as state, so there is
                                // no second copy of "is space down" to disagree
                                // with [GanttDragPan]'s.
                                onTapDown: (details) => ganttPanModifierHeld
                                    ? null
                                    : onSelect(barAt(layout, details.localPosition)),
                                child: CustomPaint(
                                key: ganttCanvasKey,
                                painter: GanttPainter(
                                  layout: layout,
                                  ticks: ticks,
                                  visibleFrom: offset,
                                  visibleTo: offset + pane,
                                  hovered: hovered,
                                  selected: selected,
                                  band: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.04,
                                  ),
                                  rule: theme.colorScheme.outlineVariant,
                                  axisStyle:
                                      theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.outline,
                                      ) ??
                                      const TextStyle(fontSize: 12),
                                  outline: theme.colorScheme.onSurface,
                                ),
                                ),
                              ),
                            ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hovered case final bar?)
                GanttHoverCard(
                  hit: bar,
                  bandTop: layout.rows[bar.bandIndex].top,
                  bandHeight: layout.rows[bar.bandIndex].band.height,
                  across: offset,
                  down: scrolledDown,
                  pane: pane,
                  paneHeight: constraints.maxHeight,
                  labelWidth: labelWidth,
                  facts: facts[_orderIdOf(bar)],
                  studies: studies,
                  workcenter: _workcenterOf(layout, bar),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Which band the hit was placed on.
  ///
  /// This used to divide the index back out of the rect's top, which worked
  /// while every band was `rowHeight` tall. Lane bands are as deep as the lane
  /// is (§8.6), so the index is carried on the hit instead — the layout knows
  /// it for nothing and no arithmetic can drift from it.
  static String _workcenterOf(GanttLayout layout, GanttHit hit) =>
      hit.bandIndex < layout.rows.length
      ? layout.rows[hit.bandIndex].band.name
      : '';

  /// The order behind a hit, whichever kind it is. A stay in a lane belongs to
  /// an order exactly as a bar does, so the card says the same two things about
  /// both — the project and the description are the order's, not the workcenter's.
  static String _orderIdOf(GanttHit hit) => switch (hit) {
    GanttPlacedBar(:final bar) => bar.orderId,
    GanttPlacedVisit(:final visit) => visit.orderId,
  };
}

/// The tick's own label, which has to stand alone: `Jan 14`, not `14`.
///
/// §12.4's split — a date follows the locale, a clock reading is 24-hour
/// everywhere, because a shift boundary is a number the plant has written on a
/// board.
String _tickLabel(GanttTickUnit unit, DateTime at, String locale) =>
    switch (unit) {
      GanttTickUnit.hour => formatMinuteOfDay(at.hour * 60 + at.minute),
      GanttTickUnit.day ||
      GanttTickUnit.week => DateFormat.MMMd(locale).format(at),
      GanttTickUnit.month ||
      GanttTickUnit.quarter => DateFormat.yMMM(locale).format(at),
      GanttTickUnit.year => DateFormat.y(locale).format(at),
    };
