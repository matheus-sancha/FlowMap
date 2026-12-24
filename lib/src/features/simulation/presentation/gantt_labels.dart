import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../application/gantt_chart.dart';
import '../application/gantt_layout.dart';

/// The frozen left column carrying the workcenter names.
///
/// Outside the horizontal scroll view, so the row a bar belongs to is readable
/// however far into the run the reader has scrolled — the answer `DataGrid`
/// already gives its row header (§12.6).
///
/// **It is measured, not fixed.** A row's label is `pool · name` since the
/// heading band went away, and a pool name is free text: the real plant's is
/// `Cladding pool - Cell 2B/C`, which at 168 px filled the column by itself and
/// ellipsised away the machine name on every row of the pool. Five rows then
/// read identically and the one word distinguishing them was the one that had
/// been cut. So the column takes the width its widest label actually needs,
/// between these two bounds.
const ganttLabelMinWidth = 168.0;

/// The widest the column may grow.
///
/// A pool name has no length limit, and a column that honoured one would be a
/// chart with no room left for the run. Past this the label ellipsises — and
/// [_LabelText] is careful about *what* it drops.
const _labelMaxWidth = 260.0;

/// The horizontal padding inside the column, which the measurement has to add
/// back. Kept beside the two bounds so the three cannot drift apart.
const _labelPaddingLeft = 12.0;

const _labelPaddingRight = 10.0;

const _labelPadding = _labelPaddingLeft + _labelPaddingRight;

/// The frozen label column, so a test can measure the width it settled on.
const ganttLabelsKey = ValueKey('gantt-labels');

/// The pool a band is qualified by, or null where it stands on its own name.
String? _poolOf(GanttBand band) => switch (band) {
  GanttRow(:final poolName) => poolName,
  GanttLaneRow(:final poolName) => poolName,
};

/// How a band's own name is set.
///
/// **A lane is italic and dimmed; a workcenter is upright and plain.** That is the
/// one distinction the label column carries, so it is stated once here and read
/// by both the measurement and the widget — two copies of it would be two rules
/// that agree until one is edited.
TextStyle _bandNameStyle(GanttBand band, ThemeData theme) {
  final base = theme.textTheme.bodySmall ?? const TextStyle(fontSize: 12);
  return switch (band) {
    GanttLaneRow() => base.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    ),
    GanttRow() => base.copyWith(fontStyle: FontStyle.normal),
  };
}

/// How the `Cladding pool · ` prefix in front of that name is set.
///
/// Dimmer and a size smaller than the name it qualifies, because it repeats
/// down every member of the pool and the machine is what the reader is looking
/// for. **It keeps the row's own slant** — italic over a lane, upright over a
/// workcenter — so the row still reads as one label rather than as two fragments
/// that happen to be adjacent.
TextStyle _poolStyle(GanttBand band, ThemeData theme) =>
    _bandNameStyle(band, theme).copyWith(
      color: theme.colorScheme.outline,
      fontSize: 10,
    );

/// The width the frozen label column needs for [chart]'s labels, bounded.
///
/// Measured rather than assumed, for the reason [ganttLabelMinWidth] gives: the
/// pool prefix is free text and a long one used to consume the column on its
/// own. Exported for a test, which is the only way to assert a width that
/// depends on a font.
double ganttLabelWidth(GanttChart chart, ThemeData theme) {
  final painter = TextPainter(textDirection: TextDirection.ltr);
  var widest = 0.0;

  for (final band in chart.rows) {
    painter.text = TextSpan(
      children: [
        if (_poolOf(band) case final pool?)
          TextSpan(text: '$pool · ', style: _poolStyle(band, theme)),
        TextSpan(text: band.name, style: _bandNameStyle(band, theme)),
      ],
    );
    painter.layout();
    if (painter.width > widest) widest = painter.width;
  }
  painter.dispose();

  // Half a pixel of slack, so a label measured at exactly the width it was
  // given does not ellipsise on a rounding difference between this pass and
  // the one the framework makes.
  return (widest + _labelPadding + 0.5).clamp(ganttLabelMinWidth, _labelMaxWidth);
}

/// The workcenter and lane names, one per band, aligned to the bands beside them.
class GanttLabels extends StatelessWidget {
  const GanttLabels({super.key, required this.layout, required this.width});

  final GanttLayout layout;

  /// From [ganttLabelWidth], measured once per chart.
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ganttLabelsKey,
      width: width,
      height: layout.size.height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stands in for the axis strip, so row 0's label lines up with row
          // 0's band rather than with the dates above it.
          const SizedBox(height: GanttMetrics.axisHeight),
          for (final row in layout.rows)
            SizedBox(
              height: row.band.height,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: _labelPaddingLeft,
                  right: _labelPaddingRight,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Tooltip(
                    message: switch (row.band) {
                      // The capacity is on the label rather than only implied
                      // by the band's depth, so a lane drawn shallower than it
                      // is (§8.6's cap) still says how deep it really was.
                      final GanttLaneRow lane when lane.capacity != null =>
                        '${_qualified(lane)} (${lane.capacity})',
                      final band => _qualified(band),
                    },
                    child: _LabelText(
                      band: row.band,
                      available: width - _labelPadding,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What the tooltip says: the whole label, pool included, since the tooltip
  /// exists for exactly the case where the drawn one was cut.
  static String _qualified(GanttBand band) {
    final pool = _poolOf(band);
    return pool == null ? band.name : '$pool · ${band.name}';
  }
}

/// One band's label: `Cladding pool · CLD-05`, or just `CLD-05`.
///
/// **The pool travels on the row**, rather than on a heading band above the
/// rows it named. That band read as a lane — an empty strip between the axis
/// and the first thing with bars — so it is gone, and every member and every
/// lane feeding the pool now says which pool it is. What belongs together says
/// so without a band that belongs to nothing.
///
/// **When it still does not fit, the pool is what gets cut, never the name.**
/// This was one `Text.rich` with a trailing ellipsis, which drops from the end
/// — so `Cladding pool - Cell 2B/C · CLD-05` lost `CLD-05`, the only word on the
/// row that was not on the four rows around it. The name is laid out first at
/// the size it needs and the prefix flexes into what is left, which is the
/// ordering `Row` already gives an inflexible child.
class _LabelText extends StatelessWidget {
  const _LabelText({required this.band, required this.available});

  final GanttBand band;

  /// The content width, padding already taken off.
  final double available;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = ConstrainedBox(
      // Bounded, so a name longer than the whole column ellipsises rather than
      // overflowing the row it is in. It cannot be laid out unbounded here:
      // an inflexible child of a `Row` is offered infinite width.
      constraints: BoxConstraints(maxWidth: math.max(available, 0)),
      child: Text(
        band.name,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: _bandNameStyle(band, theme),
      ),
    );

    if (_poolOf(band) case final pool?) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '$pool · ',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: _poolStyle(band, theme),
            ),
          ),
          name,
        ],
      );
    }
    return name;
  }
}
