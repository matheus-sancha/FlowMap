import 'package:material_ui/material_ui.dart';

import '../../../common/part_palette.dart';
import '../application/gantt_chart.dart';
import '../application/gantt_layout.dart';

/// The narrowest bar that can carry its own part number.
const _labelledBarWidth = 46.0;

/// What a bar fades to while another order is being followed (§7.5).
///
/// Low enough that the followed order is unmistakable at a glance, and high
/// enough that the rest of the plant is still *there* — a reader following one
/// order is asking what it queued behind, and dimming the answer to nothing
/// would remove the context the selection exists to put it in.
const _dimmedBar = 0.16;

/// And what a stay in a lane fades to. Smaller because a stay is already drawn
/// at 0.30 rather than solid, so the same visual step is a smaller number.
const _dimmedVisit = 0.08;

/// The narrowest that can carry the order number after it.
///
/// A part number alone is what a bar has always shown, so the threshold for it
/// is untouched and the order number is strictly additional: a bar between the
/// two widths reads exactly as it did before. `_text` still ellipsizes at the
/// bar's own width, so an unusually long part number cannot push the number
/// past the edge — this decides whether to *offer* it, not whether it fits.
const _numberedBarWidth = 92.0;

/// Draws what the layout decided, and decides nothing itself.
///
/// **A test reads what it was handed**, which is why its fields are public. The bars are painted
/// rather than built, so a selection has no widget to find and no text to match
/// — the only honest assertion is that the painter was given the order the tap
/// named. The same reasoning made [ganttCanvasKey] and `ganttLabelWidth`
/// public; only the chart constructs one.
class GanttPainter extends CustomPainter {
  const GanttPainter({
    required this.layout,
    required this.ticks,
    required this.visibleFrom,
    required this.visibleTo,
    required this.hovered,
    required this.selected,
    required this.band,
    required this.rule,
    required this.axisStyle,
    required this.outline,
  });

  final GanttLayout layout;
  final List<({double x, String label})> ticks;

  /// The slice of the content on screen. Everything outside it is skipped: at
  /// §14 scale a run carries 20 000 bars and at most a screenful can be seen.
  final double visibleFrom;
  final double visibleTo;

  final GanttHit? hovered;

  /// The order being followed, or null for the ordinary chart.
  final String? selected;

  final Color band;
  final Color rule;
  final TextStyle axisStyle;
  final Color outline;

  /// Whether [orderId] is one the reader is not following, and is therefore
  /// drawn back. False whenever nothing is selected, which is what keeps an
  /// unselected chart pixel-for-pixel what it was.
  bool _isDimmed(String orderId) => selected != null && orderId != selected;

  @override
  void paint(Canvas canvas, Size size) {
    final bandPaint = Paint()..color = band;
    final rulePaint = Paint()
      ..color = rule
      ..strokeWidth = 1;

    // Alternate bands, so a bar hours away from its label still reads as that
    // row's. Counted over **workcenters only**: the lanes between them get a fill
    // of their own below, and striping the merged sequence would put the
    // stripe on a lane half the time and break the alternation a reader is
    // using to follow one workcenter across.
    var workcenters = 0;
    for (final row in layout.rows) {
      switch (row.band) {
        case GanttRow():
          if (workcenters.isOdd) {
            canvas.drawRect(
              Rect.fromLTWH(0, row.top, size.width, row.band.height),
              bandPaint,
            );
          }
          workcenters++;

        case GanttLaneRow():
          // A lane is a channel, and the map draws it as one (§2.5): a fill
          // between two rails, so the band reads as somewhere orders stand
          // rather than as another machine.
          canvas.drawRect(
            Rect.fromLTWH(0, row.top, size.width, row.band.height),
            bandPaint,
          );
          for (final y in [row.top, row.top + row.band.height]) {
            canvas.drawLine(
              Offset(visibleFrom, y),
              Offset(visibleTo, y),
              rulePaint,
            );
          }
      }
    }

    // Down to the last row and no further: below it is the gutter the
    // horizontal scrollbar sits in, and a grid drawn behind a scrollbar reads
    // as part of the chart.
    final floor = size.height - GanttMetrics.scrollbarGutter;
    for (final tick in ticks) {
      canvas.drawLine(
        Offset(tick.x, GanttMetrics.axisHeight),
        Offset(tick.x, floor),
        rulePaint,
      );
      _text(canvas, tick.label, Offset(tick.x + 4, 5), axisStyle);
    }

    canvas.drawLine(
      Offset(visibleFrom, GanttMetrics.axisHeight),
      Offset(visibleTo, GanttMetrics.axisHeight),
      rulePaint,
    );

    // The waiting orders, under the bars so a workcenter's work always wins the
    // pixel where the two meet.
    for (final row in layout.rows) {
      for (final placed in row.visits) {
        if (placed.rect.right < visibleFrom || placed.rect.left > visibleTo) {
          continue;
        }
        final colour = partColour(placed.visit.part.colourIndex);
        final shape = RRect.fromRectAndRadius(
          placed.rect,
          const Radius.circular(1),
        );
        // **Washed out and outlined, never solid.** The same part colour, so an
        // order is followed down the chart by hue, but a waiting order must not
        // read as a running one — which is the whole reason §2.7 refused to
        // draw queue spans on a workcenter's own row.
        //
        // A stay already sits at 0.30, so following an order takes it down
        // rather than up: the dimmed figure is a fraction of a fraction, and
        // the 1 px edge that makes an empty-looking slot readable goes with it,
        // or every dimmed stay would still be outlined on a chart whose point is
        // that one order is.
        final dimmed = _isDimmed(placed.visit.orderId);
        canvas.drawRRect(
          shape,
          Paint()
            ..color = colour.fill.withValues(
              alpha: dimmed ? _dimmedVisit : 0.30,
            ),
        );
        if (!dimmed) {
          canvas.drawRRect(
            shape,
            Paint()
              ..color = colour.fill
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
        }
      }
    }

    for (final row in layout.rows) {
      for (final placed in row.bars) {
        if (placed.rect.right < visibleFrom || placed.rect.left > visibleTo) {
          continue;
        }
        final colour = partColour(placed.bar.part.colourIndex);
        final shape = RRect.fromRectAndRadius(
          placed.rect,
          const Radius.circular(2),
        );
        final dimmed = _isDimmed(placed.bar.orderId);
        canvas.drawRRect(
          shape,
          Paint()
            ..color = dimmed
                ? colour.fill.withValues(alpha: _dimmedBar)
                : colour.fill,
        );

        // **Nothing else is drawn on a bar that is not the one being followed.**
        // The changeover mark and the part number are the detail a reader is
        // reading *this* bar for, and left at full strength over a washed-out
        // fill they would be the loudest thing on a chart whose subject is
        // somewhere else. The fill still carries the part's hue, so the plant is
        // legible as shape and colour while one order is legible as text.
        if (dimmed) continue;

        // A stroke, never a prefix with a width: the run stores only *that* a
        // changeover was paid, so anything measurable against the axis would be
        // an invention (§7.6).
        if (placed.showsChangeover) {
          canvas.drawRect(
            Rect.fromLTWH(
              placed.rect.left,
              placed.rect.top,
              2,
              placed.rect.height,
            ),
            Paint()..color = colour.onFill,
          );
        }

        if (placed.rect.width >= _labelledBarWidth) {
          // The part number first and the order number after it, and only when
          // there is room for both — so every label that reads correctly at a
          // given zoom today reads the same way, and the order number is what
          // the extra width buys rather than what it costs.
          final label = placed.rect.width >= _numberedBarWidth
              ? '${placed.bar.part.partNumber}  #${placed.bar.orderNumber}'
              : placed.bar.part.partNumber;
          _text(
            canvas,
            label,
            Offset(placed.rect.left + 6, placed.rect.top + 2),
            axisStyle.copyWith(color: colour.onFill),
            maxWidth: placed.rect.width - 10,
          );
        }

        // The same stroke answers both, because they mean the same thing to a
        // reader — *this* is the one you are asking about. A bar of the followed
        // order is outlined whether or not the pointer is on it, which is what
        // makes the order findable at a glance rather than by sweeping for it.
        if (identical(placed, hovered) || selected != null) {
          canvas.drawRRect(
            shape,
            Paint()
              ..color = outline
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
    }
  }

  void _text(
    Canvas canvas,
    String value,
    Offset at,
    TextStyle style, {
    double? maxWidth,
  }) {
    TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )
      ..layout(maxWidth: maxWidth ?? double.infinity)
      ..paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant GanttPainter old) =>
      old.layout != layout ||
      old.ticks != ticks ||
      old.visibleFrom != visibleFrom ||
      old.visibleTo != visibleTo ||
      !identical(old.hovered, hovered) ||
      old.selected != selected ||
      old.band != band ||
      old.rule != rule ||
      old.outline != outline;
}
