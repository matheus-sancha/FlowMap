/// Where everything sits on the Gantt (DESIGN.md §8.6).
///
/// **Two functions, not one.** `buildGanttChart` resolves rows and bars in
/// `DateTime` terms — the join, done once per run — and [layoutGantt] turns that
/// into rects and a content size, done once per zoom. Geometry is then testable
/// without constructing a whole run, and the join without a pixel.
///
/// Pure arithmetic in logical pixels — no widgets, so both halves can be
/// asserted without pumping a frame. This is §5.2's precedent, which moved arrow
/// geometry into `layoutFlow` so that what a link *is* could be asserted the
/// same way; the Gantt has strictly more geometry than the arrows did, and one
/// piece of it — the 2 px floor — is the reason the file exists at all. The
/// floor is applied here rather than in the painter, so the rects [barAt] picks
/// against are the rects that were drawn.
///
/// **It needs no new data.** `simulation_run_steps` already stores a workcenter,
/// a queue start, a process start, a process end and a changeover flag per
/// order-step, which §7.10 says in as many words exists to make an order Gantt a
/// query rather than a re-run. This is the first thing to collect on it.
///
/// The join takes a result and its metrics rather than a `StoredRun`: the
/// metrics are where the row order and the colour assignment come from, the
/// result is where the steps are, and nothing else on a stored run is geometry.
/// It keeps this file out of the data layer and its tests out of a database.
library;

import 'dart:ui' show Offset, Rect, Size;

import 'gantt_chart.dart';

/// Something the pointer can be over: a workcenter's bar or an order waiting in a
/// lane. Both answer [barAt], and the hover card asks which it got.
sealed class GanttHit {
  const GanttHit();

  Rect get rect;

  /// Which band it belongs to. **Carried rather than derived**: bands are no
  /// longer a uniform height, so `(top − axisHeight) ÷ rowHeight` stopped being
  /// able to answer it the moment lanes arrived.
  int get bandIndex;
}

/// A bar, placed.
class GanttPlacedBar extends GanttHit {
  const GanttPlacedBar({
    required this.bar,
    required this.rect,
    required this.floored,
    required this.bandIndex,
  });

  final GanttBar bar;

  @override
  final Rect rect;

  @override
  final int bandIndex;

  /// Whether [rect] is wider than the bar really is, because the bar would
  /// otherwise have been thinner than [GanttMetrics.minBarWidth].
  final bool floored;

  /// Whether there is room to mark the changeover on the leading edge (§7.6).
  bool get showsChangeover =>
      bar.changeover && rect.width >= GanttMetrics.changeoverBarWidth;
}

/// An order waiting in a lane, placed.
class GanttPlacedVisit extends GanttHit {
  const GanttPlacedVisit({
    required this.visit,
    required this.lane,
    required this.rect,
    required this.bandIndex,
  });

  final GanttLaneVisit visit;

  /// The lane it is standing in, so the hover card can name it and say how deep
  /// it was without a second lookup.
  final GanttLaneRow lane;

  @override
  final Rect rect;

  @override
  final int bandIndex;
}

/// A band, placed.
class GanttRowLayout {
  const GanttRowLayout({
    required this.band,
    required this.top,
    this.bars = const [],
    this.visits = const [],
  });

  final GanttBand band;

  /// The top of the band, which is [GanttBand.height] tall.
  final double top;

  /// Populated for a workcenter band.
  final List<GanttPlacedBar> bars;

  /// Populated for a lane band.
  final List<GanttPlacedVisit> visits;
}

/// The chart, measured at one zoom.
class GanttLayout {
  const GanttLayout({
    required this.chart,
    required this.pixelsPerSecond,
    required this.rows,
    required this.unit,
    required this.flooredBars,
    required this.size,
  });

  final GanttChart chart;

  /// The zoom this was measured at.
  final double pixelsPerSecond;

  final List<GanttRowLayout> rows;

  /// What the axis is ticked in at this zoom.
  final GanttTickUnit unit;

  /// How many bars were drawn wider than they are.
  ///
  /// The view says so while this is above zero and stops when it reaches zero,
  /// so the warning is a fact about the current zoom rather than a permanent
  /// disclaimer — which would be a lie at the ceiling, where every bar is drawn
  /// true.
  final int flooredBars;

  /// The scrolled content: the whole run wide, the axis plus every row tall.
  final Size size;
}

/// Measures [chart] at [pixelsPerSecond].
///
/// Positions are in seconds because that is the resolution the run was stored
/// at — the schema keeps dates to the second — so nothing is lost by the
/// arithmetic and a bar cannot land on a fractional instant the storage could
/// not have held.
GanttLayout layoutGantt({
  required GanttChart chart,
  required double pixelsPerSecond,
}) {
  final origin = chart.start;
  var floored = 0;

  double xOf(DateTime at) =>
      at.difference(origin).inSeconds * pixelsPerSecond;

  // Bands are stacked by accumulating their own heights rather than by
  // multiplying an index, because a lane is as deep as the lane is (§8.6).
  final rows = <GanttRowLayout>[];
  var top = GanttMetrics.axisHeight;

  for (var i = 0; i < chart.rows.length; i++) {
    final band = chart.rows[i];

    switch (band) {
      case GanttRow():
        double barTopFor(int slot) =>
            top +
            slot * GanttMetrics.rowHeight +
            (GanttMetrics.rowHeight - GanttMetrics.barHeight) / 2;
        final placed = <GanttPlacedBar>[];
        for (final bar in band.bars) {
          final barTop = barTopFor(bar.slot);
          final width = bar.occupied.inSeconds * pixelsPerSecond;
          final isFloored = width < GanttMetrics.minBarWidth;
          if (isFloored) floored++;
          placed.add(
            GanttPlacedBar(
              bar: bar,
              rect: Rect.fromLTWH(
                xOf(bar.start),
                barTop,
                isFloored ? GanttMetrics.minBarWidth : width,
                GanttMetrics.barHeight,
              ),
              floored: isFloored,
              bandIndex: i,
            ),
          );
        }
        rows.add(GanttRowLayout(band: band, top: top, bars: placed));

      case GanttLaneRow():
        final placed = <GanttPlacedVisit>[];
        for (final visit in band.visits) {
          // A stay deeper than the band is drawn in the last slot rather than
          // outside it. Only an uncapped lane past `maxLaneDepth` gets here.
          final slot = visit.slot >= band.depth ? band.depth - 1 : visit.slot;
          final left = xOf(visit.entered);
          final width = visit.waited.inSeconds * pixelsPerSecond;
          placed.add(
            GanttPlacedVisit(
              visit: visit,
              lane: band,
              rect: Rect.fromLTWH(
                left,
                top +
                    GanttMetrics.lanePadding +
                    slot * GanttMetrics.laneSlotHeight,
                // The same floor the bars get, and for the same reason: a wait
                // of a few hours at whole-run scale is otherwise not there at
                // all, and an empty lane is precisely the wrong thing to say
                // about a queue.
                width < GanttMetrics.minBarWidth
                    ? GanttMetrics.minBarWidth
                    : width,
                GanttMetrics.laneBarHeight,
              ),
              bandIndex: i,
            ),
          );
        }
        rows.add(GanttRowLayout(band: band, top: top, visits: placed));

    }

    top += band.height;
  }

  return GanttLayout(
    chart: chart,
    pixelsPerSecond: pixelsPerSecond,
    rows: rows,
    unit: ganttTickUnit(pixelsPerSecond),
    flooredBars: floored,
    size: Size(
      chart.span.inSeconds * pixelsPerSecond,
      top + GanttMetrics.scrollbarGutter,
    ),
  );
}

/// The bar under [position], in content coordinates, or null.
///
/// **The whole row band is the target, not the 18 px bar.** A bar at the floor
/// is two pixels wide and a reader aiming at it is aiming at its row; asking
/// them to hit the bar's own height as well would make the thin bars — the ones
/// most in need of a hover card — the hardest to ask about.
///
/// Horizontally it is exact, because bars tile: a tolerance either side would
/// make two adjacent bars both answer for the boundary between them. Floored
/// bars are the one case where two can overlap, and there the earlier one wins.
///
/// **A lane band is picked by slot, not as one strip.** Its stays do not tile —
/// that is the whole point of stacking them — so two orders waiting at once are
/// only distinguishable by which slot the pointer is in. The band is scanned
/// for the row under the pointer and then along it, which is the workcenter rule
/// applied one level down.
GanttHit? barAt(GanttLayout layout, Offset position) {
  if (position.dy < GanttMetrics.axisHeight) return null;

  for (final row in layout.rows) {
    if (position.dy < row.top) continue;
    if (position.dy >= row.top + row.band.height) continue;

    switch (row.band) {
      case GanttRow():
        // By sub-row first, for the same reason a lane is picked by slot: two
        // units running at once are only told apart by which one the pointer
        // is over. A one-unit workcenter has a single sub-row and this is the
        // whole band, exactly as it was.
        final slot = ((position.dy - row.top) / GanttMetrics.rowHeight).floor();
        for (final placed in row.bars) {
          if (placed.bar.slot != slot) continue;
          if (position.dx >= placed.rect.left &&
              position.dx <= placed.rect.right) {
            return placed;
          }
        }
      case GanttLaneRow():
        final slot =
            ((position.dy - row.top - GanttMetrics.lanePadding) /
                    GanttMetrics.laneSlotHeight)
                .floor();
        for (final placed in row.visits) {
          final drawn =
              ((placed.rect.top - row.top - GanttMetrics.lanePadding) /
                      GanttMetrics.laneSlotHeight)
                  .round();
          if (drawn != slot) continue;
          if (position.dx >= placed.rect.left &&
              position.dx <= placed.rect.right) {
            return placed;
          }
        }

    }
    return null;
  }
  return null;
}

/// How far the chart may be zoomed, in pixels per second.
///
/// **Absolute, not relative.** The floor is the whole run across [paneWidth] —
/// there is nothing past it, so zoom-out disables there — and the ceiling is
/// [GanttMetrics.ceilingSpan] across the same pane.
///
/// A relative `clamp(0.2, 3.0)` was tried against the real run and fails on the
/// arithmetic: 6.3e7 seconds in a 900 px pane is 1.4e-5 px/s, so even at 3× a
/// one-hour step is 0.15 px and the chart can never be zoomed into a state
/// where a bar is real.
///
/// [max] is never below [min]: a run shorter than an hour already fits, and a
/// ceiling under the floor would mean a chart that cannot be drawn at any zoom.
({double min, double max}) ganttScaleBounds({
  required Duration span,
  required double paneWidth,
}) {
  final pane = (paneWidth.isFinite && paneWidth > 1.0) ? paneWidth : 1.0;
  final seconds = span.inSeconds < 1 ? 1 : span.inSeconds;
  final min = pane / seconds;
  final max = pane / GanttMetrics.ceilingSpan.inSeconds;
  return (min: min, max: max < min ? min : max);
}

/// [scale] brought inside [ganttScaleBounds].
double clampGanttScale(
  double scale, {
  required Duration span,
  required double paneWidth,
}) {
  final bounds = ganttScaleBounds(span: span, paneWidth: paneWidth);
  return scale.clamp(bounds.min, bounds.max);
}

/// What the axis is ticked in, finest first.
///
/// Aligned to the calendar rather than counted off the run start, so a date
/// sits under the same label at every zoom: month starts, Mondays, the top of
/// the hour — never "every 30 days from wherever this run began".
enum GanttTickUnit {
  hour(Duration(hours: 1)),
  day(Duration(days: 1)),
  week(Duration(days: 7)),

  /// The mean Gregorian month, and likewise for the two below. They are used
  /// only to ask whether ticks would be too close together, and a February that
  /// is 8 % short of the mean is not a different answer to that question.
  month(Duration(seconds: 2629746)),
  quarter(Duration(seconds: 7889238)),
  year(Duration(seconds: 31556952));

  const GanttTickUnit(this.nominal);

  /// Roughly how long one of these is.
  final Duration nominal;
}

/// The finest unit whose ticks land at least [GanttMetrics.minTickSpacing]
/// apart at [pixelsPerSecond].
///
/// Falls back to the coarsest when none of them does. That takes a run of some
/// centuries, which §7.8's guard would have abandoned long before.
GanttTickUnit ganttTickUnit(double pixelsPerSecond) {
  for (final unit in GanttTickUnit.values) {
    if (unit.nominal.inSeconds * pixelsPerSecond >=
        GanttMetrics.minTickSpacing) {
      return unit;
    }
  }
  return GanttTickUnit.values.last;
}

/// One tick on the axis.
class GanttTick {
  const GanttTick({required this.at, required this.x});

  /// The instant it marks. The **label is the widget's**: this never sees a
  /// `BuildContext`, and dates follow the locale while clock readings are
  /// 24-hour (§12.4).
  final DateTime at;

  /// Where it falls in content coordinates.
  final double x;
}

/// The ticks between content x [from] and [to].
///
/// **Only the visible ones**, which is why this is not part of [layoutGantt].
/// At the ceiling a two-year run is sixteen million pixels wide and carries
/// seventeen thousand hourly ticks; §16.9 measured local `DateTime`
/// construction on Windows at ~13 µs, so building them all would cost a fifth
/// of a second on a zoom press and throw away all but the ten on screen. A
/// scroll listener asks for the range it can see instead.
///
/// The unit comes from the layout, so the ticks and the content they are drawn
/// over were decided at one zoom.
List<GanttTick> ganttTicks(
  GanttLayout layout, {
  required double from,
  required double to,
}) {
  final scale = layout.pixelsPerSecond;
  if (scale <= 0 || !scale.isFinite || to < from) return const [];

  final origin = layout.chart.start;
  final first = origin.add(Duration(seconds: (from / scale).floor()));
  final last = origin.add(Duration(seconds: (to / scale).ceil()));

  final ticks = <GanttTick>[];
  var at = _alignTick(first, layout.unit);
  if (at.isBefore(first)) at = _nextTick(at, layout.unit);
  while (!at.isAfter(last)) {
    ticks.add(GanttTick(at: at, x: at.difference(origin).inSeconds * scale));
    at = _nextTick(at, layout.unit);
  }
  return ticks;
}

/// [at] rounded **down** to the start of its own [unit].
///
/// Written as a `DateTime` construction per unit rather than as subtraction:
/// months are not a fixed length and a local day is not always 24 hours, so
/// arithmetic on the field is the only thing that lands on midnight either side
/// of a clock change.
DateTime _alignTick(DateTime at, GanttTickUnit unit) => switch (unit) {
  GanttTickUnit.hour => DateTime(at.year, at.month, at.day, at.hour),
  GanttTickUnit.day => DateTime(at.year, at.month, at.day),
  // Monday, which is `weekday` 1.
  GanttTickUnit.week => DateTime(at.year, at.month, at.day - (at.weekday - 1)),
  GanttTickUnit.month => DateTime(at.year, at.month),
  GanttTickUnit.quarter => DateTime(at.year, at.month - (at.month - 1) % 3),
  GanttTickUnit.year => DateTime(at.year),
};

DateTime _nextTick(DateTime at, GanttTickUnit unit) => switch (unit) {
  GanttTickUnit.hour => DateTime(at.year, at.month, at.day, at.hour + 1),
  GanttTickUnit.day => DateTime(at.year, at.month, at.day + 1),
  GanttTickUnit.week => DateTime(at.year, at.month, at.day + 7),
  GanttTickUnit.month => DateTime(at.year, at.month + 1),
  GanttTickUnit.quarter => DateTime(at.year, at.month + 3),
  GanttTickUnit.year => DateTime(at.year + 1),
};
