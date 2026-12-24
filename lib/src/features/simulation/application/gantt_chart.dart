import 'sim_result.dart';

/// Fixed sizes, in logical pixels.
abstract final class GanttMetrics {
  /// One workcenter's band. Fixed: §8.6 zooms in X only, so a taller pane shows
  /// more workcenters rather than fatter ones.
  static const rowHeight = 30.0;

  /// The bar inside it, centred.
  static const barHeight = 18.0;

  /// One waiting order's slot down a lane band (§8.6).
  ///
  /// A lane's band is as deep as the lane is, so a full lane is visibly full
  /// rather than something a reader has to infer from a gap in the row below
  /// it. Shorter than [rowHeight] because a lane of three would otherwise be
  /// three times the height of the workcenter it feeds and dominate a chart whose
  /// subject is the workcenters.
  static const laneSlotHeight = 10.0;

  /// The waiting bar inside that slot.
  static const laneBarHeight = 7.0;

  /// Above and below a lane's stack, so its orders do not touch the workcenter
  /// bands either side.
  static const lanePadding = 3.0;

  /// The deepest a lane band is drawn, however deep the lane is.
  ///
  /// An uncapped lane takes its depth from how full it actually got (§5.5), and
  /// HBM-06's held **8 orders at once** on the 2026-08-09 run — 80 px of band
  /// above a 30 px workcenter, for a lane whose depth is an observation rather
  /// than a rule. Past this the stack is drawn full and the count is in the
  /// label, which is the same bargain [minBarWidth] makes: legible beats
  /// literal, and the number is never hidden.
  static const maxLaneDepth = 4;

  /// The narrowest a bar is ever drawn.
  ///
  /// At whole-run scale a step of a few hours is a fraction of a pixel and
  /// would simply not be there, which is worse than being drawn wider than it
  /// is: a workcenter's row would read as empty during hours it was running. The
  /// bars that hit this floor are counted (`GanttLayout.flooredBars`) so the
  /// view can say so while it is true and stop when it stops being true.
  static const minBarWidth = 2.0;

  /// The narrowest bar that still carries the changeover mark (§7.6).
  ///
  /// The mark is a stroke on the leading edge, and on a bar at or near the
  /// floor it would *be* the bar. Below this it is omitted rather than faked;
  /// the hover card says it at every scale.
  static const changeoverBarWidth = 6.0;

  /// The axis strip along the top, inside the scrolled content so it pans with
  /// the bars.
  static const axisHeight = 26.0;

  /// Empty content below the last row, for the horizontal scrollbar to sit in.
  ///
  /// The bar pins to the bottom of the scroll view, which is exactly as tall as
  /// the content — so without this it lies across the last row's bars, and
  /// reaching for the bar means reaching through them. Found by dragging it.
  static const scrollbarGutter = 18.0;

  /// The closest two ticks may be drawn.
  ///
  /// Any coarser unit clears it too, so the finest one that does is the one
  /// with the most labels a reader can still tell apart.
  static const minTickSpacing = 90.0;

  /// One press of zoom.
  ///
  /// The range is the whole run down to one hour, which for a two-year run is
  /// about four orders of magnitude. ×1.25 a press crosses that in thirty
  /// presses; ×2 takes ten.
  static const zoomStep = 2.0;

  /// The most zoomed-in the chart goes: one hour across the pane.
  ///
  /// Stated in time rather than as a multiplier, so it means the same thing on
  /// a two-week run and a two-year one.
  static const ceilingSpan = Duration(hours: 1);
}

/// One part, and the colour it is drawn in (§8.6).
///
/// [colourIndex] is the part's position in the run's sorted part list, which is
/// also its row in the Parts table — so the swatch there and the bars here are
/// the same lookup rather than two that agree by luck.
class GanttPart {
  const GanttPart({
    required this.partId,
    required this.partNumber,
    required this.studyId,
    required this.colourIndex,
  });

  final String partId;
  final String partNumber;

  /// The study it belongs to. A part number identifies a part only inside its
  /// study (§16.15), so a two-study run can carry two different parts both
  /// called `PN2` and the legend has to be able to say which is which.
  final String studyId;

  /// What `partColour` is keyed on.
  final int colourIndex;
}

/// One order's visit to one workcenter: the span the workcenter was committed to it.
///
/// `processStart → processEnd`, **closed hours included**. The engine ends a
/// step at `calendar.advance(now, occupancy)`, so a two-open-hour job started on
/// a Friday afternoon reaches Monday morning — and that is the same wall-clock
/// span the plan's Order Start and Order End are measured across and the same
/// one §8.3 calls occupation. Drawing the open hours only would give the tab two
/// meanings of a duration.
class GanttBar {
  const GanttBar({
    required this.orderId,
    required this.orderNumber,
    required this.studyId,
    required this.part,
    required this.start,
    required this.end,
    required this.wait,
    required this.changeover,
    this.process,
    this.slot = 0,
  });

  final String orderId;

  /// The sequence position, 1-based — the same number the plan's Order column
  /// and the demand grid's row header show.
  final int orderNumber;

  final String studyId;
  final GanttPart part;

  /// `processStart`.
  final DateTime start;

  /// `processEnd`.
  final DateTime end;

  /// What the order waited here before this bar began. Reported in the hover
  /// card rather than drawn: one workcenter can hold dozens of orders at once, and
  /// drawing those spans would smear the row solid over the bars underneath.
  final Duration wait;

  /// Whether a changeover was paid to start it (§7.6).
  final bool changeover;

  /// What the **work** cost, changeover excluded — the figure [occupied] cannot
  /// be read back into (§7.4, v21).
  ///
  /// [occupied] is this same work laid on the calendar, so it is longer by
  /// whatever closed time the bar crossed: a 76-hour operation spanning a
  /// weekend draws 148 hours wide. That makes the bar useless for checking
  /// §7.4's balance, which moves work *between* two workcenters — so the card
  /// states this beside it. Null on a run stored before v21, where the card
  /// omits the line rather than inventing one.
  final Duration? process;

  /// Which unit of the workcenter ran it, as far as the chart can tell: the
  /// topmost sub-row no overlapping bar is using.
  ///
  /// **A workcenter's bars stopped tiling when §3.2 landed.** §8.6 was written when
  /// every workcenter was one server, so two bars could not overlap and one
  /// sub-row was enough; a workcenter given parallel units genuinely runs two
  /// orders at once, and drawing both at one height puts one on top of the
  /// other. Found by looking at it — HTR-02 is set to two units on cell 2B.
  ///
  /// **Derived, not stored.** `simulation_run_workcenters` keeps no unit count,
  /// and §7.10 forbids joining back to the plant to ask — but the overlap is in
  /// the steps, so the depth a workcenter needs is the depth it was observed to
  /// use. A workcenter that never ran two at once draws exactly as it did before.
  final int slot;

  /// Wall-clock time the workcenter was committed.
  Duration get occupied => end.difference(start);

  GanttBar atSlot(int slot) => GanttBar(
    orderId: orderId,
    orderNumber: orderNumber,
    studyId: studyId,
    part: part,
    start: start,
    end: end,
    wait: wait,
    changeover: changeover,
    process: process,
    slot: slot,
  );
}

/// One order's stay in a lane: from reaching it to being pulled out (§5.5).
///
/// Read off [SimOrderStep] rather than stored twice — `queueStart` is when the
/// order entered the lane in front of that step and `processStart` is when the
/// workcenter took it — with [SimOpenLaneVisit] supplying the orders the guard
/// caught still standing there, which produce no step at all.
class GanttLaneVisit {
  const GanttLaneVisit({
    required this.orderId,
    required this.orderNumber,
    required this.studyId,
    required this.part,
    required this.entered,
    required this.left,
    required this.slot,
    required this.open,
  });

  final String orderId;
  final int orderNumber;
  final String studyId;
  final GanttPart part;

  final DateTime entered;

  /// When the workcenter pulled it out — or the run's end, when [open].
  final DateTime left;

  /// Which slot down the band it is drawn in, 0 at the top.
  ///
  /// Assigned so that no two overlapping stays share one, which is what makes a
  /// full lane read as full. A capped lane never needs more slots than its
  /// capacity, because the engine never let more in than that.
  final int slot;

  /// Still standing in the lane when the run ended. Its [left] is the run's end
  /// rather than a departure that happened.
  final bool open;

  Duration get waited => left.difference(entered);
}

/// A band down the chart: either a workcenter or the lane feeding it.
///
/// A union rather than a flag, because the two carry different things and are
/// drawn differently — a workcenter's bars tile along one line, a lane's stack
/// down its depth — and a reader of this file should not have to know which
/// fields are live for which kind.
sealed class GanttBand {
  const GanttBand();

  /// What the frozen label column shows.
  String get name;

  /// How tall the band is. **Not a constant**, since §8.6 makes a lane as deep
  /// as the lane is, so nothing downstream may assume a uniform row.
  double get height;
}

/// One workcenter's row.
class GanttRow extends GanttBand {
  const GanttRow({
    required this.workcenterId,
    required this.name,
    required this.bars,
    this.depth = 1,
    this.poolId,
    this.poolName,
  });

  final String workcenterId;

  /// The pool the run says this workcenter was dispatched through (§3.1), or null
  /// where it ran on its own name — or was reached through more than one pool,
  /// or the run predates v18. A non-null [poolId] is what keeps it adjacent to
  /// its siblings and puts `Cladding pool · ` in front of every one of their labels.
  ///
  /// [poolName] can outlive [poolId]: a workcenter reached two ways names them
  /// both and groups under neither.
  final String? poolId;
  final String? poolName;

  /// The name the workcenter had when the run was made (§7.10).
  @override
  final String name;

  /// In start order, each carrying the sub-row it is drawn on.
  ///
  /// A pool still reaches the run as several candidates, so three cladding
  /// machines are three rows; what [depth] answers is one machine with more
  /// than one unit (§3.2).
  final List<GanttBar> bars;

  /// How many orders this workcenter was ever running at once, at least one.
  ///
  /// Bounded by the workcenter's parallel capacity, which the run does not store —
  /// so this is what was observed rather than what was allowed, and a two-unit
  /// workcenter that never had two orders in hand at the same moment draws one
  /// deep. That is the honest reading: the chart shows the run, not the plant.
  final int depth;

  @override
  double get height => depth * GanttMetrics.rowHeight;
}

/// One lane's band, drawn immediately above the workcenter it feeds (§3.4, §8.6).
class GanttLaneRow extends GanttBand {
  const GanttLaneRow({
    required this.laneNodeId,
    required this.name,
    this.poolName,
    required this.capacity,
    required this.depth,
    required this.visits,
  });

  final String laneNodeId;

  /// `FIFO · HBM-06` — derived from the lane's rule and the workcenter it feeds
  /// since v27, or, on a run stored before then, the name that was typed.
  @override
  final String name;

  /// The pool this lane feeds, where it feeds one — so the label can read
  /// `Cladding pool · FIFO CLD` and say which machines are behind it (§3.1).
  final String? poolName;

  /// What the lane could hold, or null for unlimited (§5.5).
  final int? capacity;

  /// Slots drawn: the capacity, or for an uncapped lane the most it ever
  /// actually held. At least one, so a lane nothing ever waited in is still a
  /// band the reader can see — the lane existed, and drawing nothing there
  /// would say the flow had no buffer at that point.
  ///
  /// Capped at [GanttMetrics.maxLaneDepth].
  final int depth;

  final List<GanttLaneVisit> visits;

  /// Whether the stack is drawn shallower than the lane really went, so the
  /// view can say the depth is indicative here and stop saying it elsewhere.
  bool get truncated => capacity == null
      ? depth >= GanttMetrics.maxLaneDepth
      : capacity! > depth;

  @override
  double get height =>
      depth * GanttMetrics.laneSlotHeight + 2 * GanttMetrics.lanePadding;
}

/// The whole run, resolved but not yet measured.
class GanttChart {
  const GanttChart({
    required this.rows,
    required this.parts,
    required this.start,
    required this.end,
  });

  /// One per workcenter, **in the order the work flows through them** — the first
  /// workcenter of the routing on the first row, so an order is read diagonally
  /// down the chart the way it is read left to right along the map (§5.1) —
  /// with each lane's band immediately above the workcenter it feeds, so the chart
  /// reads down the page the way the line runs.
  ///
  /// Ties fall back to `RunMetrics.workcenters`, the Queue table's ranking, so
  /// workcenters at one position in the routing — a pool's three machines — still
  /// come out busiest-first and in the same order twice running. A workcenter that
  /// never ran has no row.
  final List<GanttBand> rows;

  /// Just the workcenter bands, in the same order.
  Iterable<GanttRow> get workcenters => rows.whereType<GanttRow>();

  /// Just the lane bands, in the same order.
  Iterable<GanttLaneRow> get lanes => rows.whereType<GanttLaneRow>();

  /// Every part in the run, in the Parts table's order. The legend strip is
  /// this list, so it and the table's swatches cannot come apart.
  final List<GanttPart> parts;

  /// The run's own start and end, widened if a bar somehow falls outside them.
  ///
  /// The axis covers **the run**, not merely the work: a workcenter idle for the
  /// last three months of a run should read as idle for three months rather
  /// than as the run having ended when the last bar did.
  final DateTime start;
  final DateTime end;

  /// At least one second, so a run in which nothing took any time still has a
  /// scale to be drawn at rather than a division by zero.
  Duration get span {
    final measured = end.difference(start);
    return measured.inSeconds < 1 ? const Duration(seconds: 1) : measured;
  }

  bool get isEmpty => rows.isEmpty;
}
