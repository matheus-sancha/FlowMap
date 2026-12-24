import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/occupation_graph.dart';
import 'occupation_chart_scale.dart';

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
String? occupationPercent(double? ratio, {required bool isOver}) =>
    ratio == null ? (isOver ? '>100%' : null) : '${(ratio * 100).round()}%';

/// The two thresholds, named beside the grid they band.
///
/// The float matrix carries a legend for the same reason: the thresholds are the
/// project's own, so a reader cannot know what amber means without being told.
class OccupationBands extends StatelessWidget {
  const OccupationBands({super.key, required this.project});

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
class OccupationLegend extends StatelessWidget {
  const OccupationLegend({super.key, required this.graph});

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
class OccupationChartAxis extends StatelessWidget {
  const OccupationChartAxis({super.key, required this.graph});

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
class OccupationChartPlot extends StatelessWidget {
  const OccupationChartPlot({
    super.key,
    required this.graph,
    required this.columnWidth,
  });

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
      if (occupationPercent(month.occupation, isOver: month.isOverloaded)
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
