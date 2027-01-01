/// Where everything sits on the map.
///
/// **Derived from the node sequence, never stored** (DESIGN.md §5.3). That is
/// what makes it impossible for the drawing, the lead-time ladder and the
/// routing to disagree: there is only one ordering, and this reads it.
///
/// Pure geometry in logical pixels — no widgets, so the layout can be asserted
/// in a test without pumping a frame.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import 'flow_step_view.dart';
import 'flow_view.dart';

/// How much the map says at the zoom it is drawn at (DESIGN.md §5.4).
///
/// **The boxes stay where they are and what is written in them changes.** Eight
/// rows and four are both sized to fill one box, so zooming never moves a step
/// from under the reader's pointer. The four are larger, which is what keeps them
/// readable on a map small enough to be seen whole.
enum FlowDetail {
  /// The name and four rows: C/T, C/O, availability and occupation.
  brief(textSize: 22),

  /// The name and every row there is.
  full(textSize: 12.5);

  const FlowDetail({required this.textSize});

  /// The most that can be read at [scale]: every row, once they are large
  /// enough, and the four otherwise.
  factory FlowDetail.at(double scale) =>
      scale >= full.minScale ? full : brief;

  /// The smallest text the map is opened at, in pixels of the screen.
  static const minTextOnScreen = 11.0;

  /// The size of every word and figure at this level, on the canvas.
  final double textSize;

  /// The zoom at which that is [minTextOnScreen] on the screen.
  double get minScale => minTextOnScreen / textSize;

  /// How much the symbols and their strokes grow by, to keep the proportions
  /// they are drawn in beside text of [textSize].
  double get symbolScale => textSize / FlowMetrics.symbolTextSize;
}

/// Fixed sizes, in canvas units: logical pixels at a zoom of 100 %.
///
/// Tuned so that seven steps fit the Flow view of a 1440 px window at a size
/// that can be read.
abstract final class FlowMetrics {
  /// A process box, and the inventory triangle's bounding box.
  static const nodeWidth = 168.0;

  /// The header strip carrying the workcenter code.
  static const nodeHeaderHeight = 34.0;

  /// The most data rows a box can carry. Equivalent appears only under a demand
  /// data source (§6.2), so seven of these are always there and the eighth
  /// comes and goes.
  static const nodeDataRows = 8;

  /// One data row of [FlowDetail.full], its text and the room round it.
  static const nodeDataRowHeight = 18.0;

  /// Above and below the rows.
  static const nodeDataPadding = 4.0;

  /// What the box's border takes of its height, at the heaviest it is drawn.
  static const nodeFrame = 4.0;

  /// Tall enough for every row the box can carry, and **spelled as the sum**
  /// rather than as the number it comes to.
  ///
  /// It was a flat `186.0` under a comment claiming it fitted eight rows. It
  /// fitted seven: switching the map to a demand source added Equivalent and
  /// the box overflowed by two pixels, which a release build hides and a debug
  /// build paints in yellow stripes. Written this way, a ninth row is a
  /// one-character change that resizes the box with it.
  ///
  /// Fixed rather than sized to content, so changing the data source does not
  /// reflow the whole map under the reader.
  static const nodeHeight =
      nodeHeaderHeight +
      nodeDataPadding * 2 +
      nodeDataRows * nodeDataRowHeight +
      nodeFrame;

  /// The box's name in [FlowDetail.brief]: two lines, because a name is what a
  /// reader looks for first and `Cladding pool` does not fit on one.
  static const nodeBriefHeaderHeight = 58.0;

  /// The size a channel's word is set at in the symbols' own units, where a
  /// channel is 18 across.
  static const symbolTextSize = 14.0;

  /// The inventory triangle a queue's stock is drawn as, hanging under the
  /// connector it belongs to (§7.3).
  ///
  /// **Under the link rather than in a slot of its own.** A buffer used to take
  /// a whole `nodeWidth` on the spine and draw a small symbol in the middle of
  /// it; the queue is a property of the link now, so the triangle sits below
  /// the arrow and the spine holds nothing but process boxes.
  static const stockSymbol = 32.0;

  /// How far below the spine the stock triangle's top edge sits, clear of the
  /// channel's lower rail.
  static const stockOffset = 24.0;

  /// The supplier and customer factory symbols.
  static const endpointWidth = 96.0;
  static const endpointHeight = 48.0;

  /// The name printed under an endpoint's factory symbol.
  ///
  /// Here rather than as a literal in the canvas because the end stock's
  /// triangle hangs below it (§7.3), and two files guessing at the same offset
  /// is how a symbol comes to overlap the label it sits under.
  static const endpointLabelHeight = 30.0;

  /// Between that name and the triangle of a counted pile (§5.5.1).
  static const endStockGap = 8.0;

  /// A link that carries a queue — every link on the spine except the last.
  ///
  /// **Six tenths of a box, which is all it has to hold** (DESIGN.md §5.2): the
  /// channel with its word, and under it the amount standing there. It was as
  /// wide as a box while it also held the queue's caption, and over seven steps
  /// that width came out of the boxes, which are what is read.
  ///
  /// The ladder follows the map, so a rung over a link is as wide as the link:
  /// it still sits exactly under what it measures.
  static const queueSlot = 100.0;

  /// The one link that carries no queue: into the customer, which is not a
  /// workcenter. Narrow, because there is nothing to put there — the flow's
  /// outbound stock hangs under the customer instead.
  static const gap = 48.0;

  static const marginLeft = 16.0;
  static const marginTop = 24.0;

  /// From the bottom of the boxes to the top of the sawtooth ladder: the label
  /// of a waiting rung, under whatever hangs below an endpoint.
  static const ladderOffset = 62.0;

  /// The ladder's two levels: process time on the lower step, waiting on the
  /// upper one, as a VSM draws it.
  static const ladderHeight = 44.0;

  /// The upper level, where waiting is.
  static const ladderTop = marginTop + nodeHeight + ladderOffset;

  /// Under the lower level: the label of a process rung.
  static const bottomPadding = 56.0;
}

/// One laid-out element.
class PlacedNode {
  const PlacedNode({required this.view, required this.rect});

  final FlowStepView view;
  final Rect rect;
}

/// Stock at one end of the flow, and where its triangle sits (§7.3).
///
/// **Under its endpoint, not on a link.** A queue's triangle hangs below the
/// arrow it belongs to; these belong to the supplier and customer symbols
/// instead, which keeps the inbound pile clear of the first step's own queue —
/// two different piles that would otherwise land on the same link and read as
/// one.
class PlacedEndStock {
  const PlacedEndStock({required this.view, required this.rect});

  final FlowEndStockView view;

  /// The triangle's box, centred under the endpoint it belongs to.
  final Rect rect;
}

/// An insertion point between two nodes: a link, as the place of a new step.
class InsertionPoint {
  const InsertionPoint({required this.position});

  /// The position a new node would take (DESIGN.md §5.3).
  ///
  /// **A stored position, not the number of boxes to the left.** The two part
  /// where a flow keeps the inventory rows §7.3 retired: they are drawn nowhere
  /// and still counted, so a step put in at the third link by its number lands
  /// before whatever row happens to be third.
  final int position;
}

/// Where a step dragged from [from] lands when it is dropped in the gap
/// [gap], in the terms `StudiesRepository.moveNode` takes — or **null when the
/// drop changes nothing** (§8.4).
///
/// [previous] is the step drawn before that gap, or null at the head of the flow.
///
/// **The two indices count different things**, which is the whole reason this
/// is a function rather than a subtraction at the call site. An
/// [InsertionPoint.position] is a gap in the list *as stored*: five steps have
/// six gaps, and gap 5 is past the end. `moveNode`'s `to` is an index in the
/// list *after the dragged step has been taken out of it*, because that is what
/// `insert(to, removeAt(from))` means. So every gap to the right of the step
/// being dragged is one place further left than it looks.
///
/// **Two gaps are no-ops and both have to be caught here.** The gap immediately
/// before a step and the one immediately after it are where that step already
/// is; dropping into either should leave the map alone rather than write a
/// reorder that renumbers every node and touches the study for nothing. The gap
/// after a step is not always the next number, because a retired inventory row
/// can stand between the two (§7.3), so [previous] is asked as well.
int? dropTarget({required int from, required int gap, int? previous}) {
  if (gap == from || gap == from + 1 || from == previous) return null;
  return gap > from ? gap - 1 : gap;
}

/// One straight run of the spine, and what it is drawn as.
class FlowConnection {
  const FlowConnection({
    required this.from,
    required this.to,
    required this.kind,
    this.queue,
  });

  final Offset from;
  final Offset to;
  final FlowConnectionKind kind;

  /// The queue this link runs into (§7.3), or null on the link into the
  /// customer — which is not a workcenter and stands in front of no floor space.
  ///
  /// Carried here rather than looked up again by the canvas, because this is
  /// where [kind] was decided from it: the symbol and the row it is drawn for
  /// have to be the same queue, and the click that edits it lands on this
  /// segment.
  final FlowQueueView? queue;
}

/// One rung of the lead-time ladder.
class LadderSegment {
  const LadderSegment({
    required this.rect,
    required this.duration,
    required this.isWaiting,
    this.referenceWorkingDay,
  });

  final Rect rect;
  final Duration duration;

  /// The working day this rung's `d` is measured in, so a 3-day takt reads
  /// `3.0 d` rather than being divided by a 24-hour day the plant never works.
  final Duration? referenceWorkingDay;

  /// Waiting rides high, process time low — the shape that makes a
  /// value-stream map readable at a glance.
  final bool isWaiting;
}

/// The whole laid-out map.
class FlowLayout {
  const FlowLayout({
    required this.supplier,
    required this.nodes,
    required this.customer,
    required this.insertionPoints,
    required this.connections,
    required this.ladder,
    required this.size,
    this.inboundStock,
    this.outboundStock,
  });

  final Rect supplier;
  final List<PlacedNode> nodes;
  final Rect customer;

  /// The two end piles, or null where the study records none (§7.3).
  final PlacedEndStock? inboundStock;
  final PlacedEndStock? outboundStock;
  final List<InsertionPoint> insertionPoints;

  /// The arrows, in flow order. Computed here rather than in the canvas so the
  /// geometry **and** the kind of every link can be asserted without pumping a
  /// frame, which is the whole argument for this file.
  final List<FlowConnection> connections;

  final List<LadderSegment> ladder;
  final Size size;
}

/// Where everything on the map goes, and none of the figures standing there.
///
/// **What the canvas watches** (DESIGN.md §16.25). A figure moves no box, so two
/// maps that differ only in their figures have equal shapes and the canvas is left
/// as it is; each box, queue and rung watches its own. The figures are not here at
/// all, rather than only left out of the comparison: a canvas that keeps an equal
/// shape is keeping an old one, and would be drawing old figures from it.
class FlowShape {
  FlowShape(FlowLayout layout)
    : supplier = layout.supplier,
      customer = layout.customer,
      inboundStock = layout.inboundStock?.rect,
      outboundStock = layout.outboundStock?.rect,
      nodes = [
        for (final placed in layout.nodes)
          (
            id: placed.view.id,
            position: placed.view.position,
            rect: placed.rect,
          ),
      ],
      connections = [
        for (final link in layout.connections)
          (
            from: link.from,
            to: link.to,
            kind: link.kind,
            hasQueue: link.queue != null,
          ),
      ],
      insertionPoints = layout.insertionPoints,
      ladder = [for (final rung in layout.ladder) rung.rect],
      size = layout.size;

  final Rect supplier;
  final Rect customer;
  final Rect? inboundStock;
  final Rect? outboundStock;
  final List<({String id, int position, Rect rect})> nodes;
  final List<({Offset from, Offset to, FlowConnectionKind kind, bool hasQueue})>
  connections;
  final List<InsertionPoint> insertionPoints;
  final List<Rect> ladder;
  final Size size;

  /// Everything else follows from these: the boxes and links run from one end to
  /// the other, and the ladder has a rung for each and for the two end piles.
  List<Object?> get _decides => [
    inboundStock,
    outboundStock,
    ...nodes,
    ...connections,
  ];

  @override
  bool operator ==(Object other) =>
      other is FlowShape && listEquals(other._decides, _decides);

  @override
  int get hashCode => Object.hashAll(_decides);
}

/// Lays [view] out left to right.
FlowLayout layoutFlow(FlowView view) {
  final nodes = <PlacedNode>[];
  final insertions = <InsertionPoint>[];
  final ladder = <LadderSegment>[];

  const top = FlowMetrics.marginTop;
  var x = FlowMetrics.marginLeft;

  final supplier = Rect.fromLTWH(
    x,
    top + (FlowMetrics.nodeHeight - FlowMetrics.endpointHeight) / 2,
    FlowMetrics.endpointWidth,
    FlowMetrics.endpointHeight,
  );
  // Every link runs into a step and carries that step's queue — except the last
  // one, which runs into the customer. An empty flow is only that last link.
  x +=
      FlowMetrics.endpointWidth +
      (view.nodes.isEmpty ? FlowMetrics.gap : FlowMetrics.queueSlot);

  for (var i = 0; i < view.nodes.length; i++) {
    nodes.add(
      PlacedNode(
        view: view.nodes[i],
        rect: Rect.fromLTWH(
          x,
          top,
          FlowMetrics.nodeWidth,
          FlowMetrics.nodeHeight,
        ),
      ),
    );
    x +=
        FlowMetrics.nodeWidth +
        (i == view.nodes.length - 1
            ? FlowMetrics.gap
            : FlowMetrics.queueSlot);
  }

  final customer = Rect.fromLTWH(
    x,
    top + (FlowMetrics.nodeHeight - FlowMetrics.endpointHeight) / 2,
    FlowMetrics.endpointWidth,
    FlowMetrics.endpointHeight,
  );
  final width = x + FlowMetrics.endpointWidth + FlowMetrics.marginLeft;

  // The arrows, each one drawn as the queue it runs into (§7.3). Built before
  // the ladder because the ladder's waiting rungs sit over them.
  final connections = <FlowConnection>[];
  final spine = FlowMetrics.marginTop + FlowMetrics.nodeHeight / 2;
  final hasWipCap = view.study.wipCap != null;
  // A target already given a connection, so a workcenter two steps of one flow
  // both visit draws — and charges the ladder for — one queue rather than two.
  final drawn = <String>{};
  var previousRight = Offset(supplier.right, spine);
  for (final placed in nodes) {
    final step = placed.view;
    final queue = step.queue;
    connections.add(
      FlowConnection(
        from: previousRight,
        to: Offset(placed.rect.left, spine),
        kind: connectionKindInto(step, hasWipCap: hasWipCap),
        queue: queue == null || !drawn.add(queue.targetId) ? null : queue,
      ),
    );
    previousRight = Offset(placed.rect.right, spine);
  }
  // Into the customer, which is not a workcenter and so has no queue of its own.
  connections.add(
    FlowConnection(
      from: previousRight,
      to: Offset(customer.left, spine),
      kind: connectionKindInto(null, hasWipCap: hasWipCap),
    ),
  );

  // The ladder: **one rung per link and one per box, strictly alternating**, each
  // as wide as the link or the box it stands under.
  //
  // Each rung is exactly the thing it measures — a queue rung spans its link, a
  // process rung spans its box — so no label can sit under something it does
  // not describe, and they tile edge to edge with nothing overlapping. The first
  // build of this overlapped them by half a gap, and `LeadTimeLadderPainter`
  // draws its riser at each rung's `left`: the path therefore doubled back 32 px
  // at every queue, which is what made the teeth stubby and misplaced.
  //
  // **A waiting rung is drawn even when it is zero.** Alternation is what makes
  // the comb regular, and a queue that holds nothing has a real answer — no time
  // is spent there — rather than no answer.
  //
  // A link whose queue is null contributes zero: an unbound step has no floor
  // space in front of it, and the *second* link into a workcenter a flow visits
  // twice has already been counted at the first (`FlowConnection.queue` is null
  // there). That is what keeps the rungs summing to the map's lead time,
  // which is §17.4's rule and the reason the totals are read off the rungs.
  const ladderTop = FlowMetrics.ladderTop;

  // **The ends get a rung each, over their own endpoint** (§7.3), so the comb
  // still tiles edge to edge and every rung still sits under the thing it
  // measures. They are the two rungs that are *not* drawn when there is nothing
  // to draw: a queue rung is always present because alternation is what makes
  // the comb regular, but an endpoint has no box after it to alternate with,
  // and a study that has never been asked about its ends should look exactly as
  // it did before this existed (§5.2 — the map draws decisions).
  if (view.inbound case final stock?) {
    ladder.add(
      LadderSegment(
        rect: Rect.fromLTWH(
          supplier.left,
          ladderTop,
          FlowMetrics.endpointWidth,
          FlowMetrics.ladderHeight,
        ),
        duration: stock.wait,
        isWaiting: true,
        referenceWorkingDay: stock.rungWorkingDay,
      ),
    );
  }
  for (var i = 0; i < nodes.length; i++) {
    final placed = nodes[i];
    final queue = connections[i].queue;
    ladder.add(
      LadderSegment(
        rect: Rect.fromLTWH(
          connections[i].from.dx,
          ladderTop,
          connections[i].to.dx - connections[i].from.dx,
          FlowMetrics.ladderHeight,
        ),
        duration: queue?.wait ?? Duration.zero,
        isWaiting: true,
        referenceWorkingDay: queue?.rungWorkingDay,
      ),
    );
    ladder.add(
      LadderSegment(
        rect: Rect.fromLTWH(
          placed.rect.left,
          ladderTop + FlowMetrics.ladderHeight,
          FlowMetrics.nodeWidth,
          FlowMetrics.ladderHeight,
        ),
        duration: placed.view.ladderTime,
        isWaiting: false,
        referenceWorkingDay: placed.view.referenceWorkingDay,
      ),
    );
  }
  if (view.outbound case final stock?) {
    ladder.add(
      LadderSegment(
        rect: Rect.fromLTWH(
          customer.left,
          ladderTop,
          FlowMetrics.endpointWidth,
          FlowMetrics.ladderHeight,
        ),
        duration: stock.wait,
        isWaiting: true,
        referenceWorkingDay: stock.rungWorkingDay,
      ),
    );
  }

  // Where a step can be added, one per link. The control is placed by the link
  // itself, so this says only where the step is stored.
  for (var i = 0; i < connections.length; i++) {
    insertions.add(
      InsertionPoint(
        // Where the step this link runs into is stored, or past the last one.
        position: i < nodes.length
            ? nodes[i].view.position
            : nodes.isEmpty
            ? 0
            : nodes.last.view.position + 1,
      ),
    );
  }

  return FlowLayout(
    supplier: supplier,
    nodes: nodes,
    customer: customer,
    inboundStock: _placeEndStock(view.inbound, supplier),
    outboundStock: _placeEndStock(view.outbound, customer),
    insertionPoints: insertions,
    connections: connections,
    ladder: ladder,
    size: Size(
      width,
      ladderTop + FlowMetrics.ladderHeight * 2 + FlowMetrics.bottomPadding,
    ),
  );
}

/// Centres an end pile's triangle under the endpoint it belongs to.
///
/// Below the symbol rather than beside it, so a long supplier name and a wide
/// pile do not compete for the same horizontal room.
PlacedEndStock? _placeEndStock(FlowEndStockView? view, Rect endpoint) =>
    view == null
    ? null
    : PlacedEndStock(
        view: view,
        rect: Rect.fromLTWH(
          endpoint.center.dx - FlowMetrics.stockSymbol / 2,
          endpoint.bottom +
              FlowMetrics.endpointLabelHeight +
              FlowMetrics.endStockGap,
          FlowMetrics.stockSymbol,
          FlowMetrics.stockSymbol,
        ),
      );

/// The zoom the map is fitted to [viewport] at (DESIGN.md §12.2).
///
/// **As large as shows all of it, and never too small to read.** A flow too long
/// for that opens at the smallest readable size and is panned: a map nobody can
/// read shows the whole flow and says nothing about it.
///
/// No more than 100 %, because a six-step flow blown up to fill a wide screen
/// shows nothing more than it did.
double fitScale({required Size viewport, required Size content}) => math.max(
  wholeScale(viewport: viewport, content: content),
  FlowDetail.brief.minScale,
);

/// The zoom all of the map is in [viewport] at, and no more than 100 %: the
/// lowest there is (DESIGN.md §12.2).
///
/// [fitScale] is never under it, so what a map opens at can always be zoomed
/// back out to.
double wholeScale({required Size viewport, required Size content}) => math
    .min(viewport.width / content.width, viewport.height / content.height)
    // Never nothing, which a canvas with no height yet would make it.
    .clamp(0.01, 1.0);

/// The place nearest [at] that a map of [size] may be moved to, all of it in
/// screen pixels (DESIGN.md §12.2).
///
/// A map smaller than [viewport] stays inside it and a larger one goes on filling
/// it, each to within [past]. So some of it is in sight while [past] is less than
/// both [viewport] and [size], and all of a map that fits is at a [past] of 0.
Offset keptNear(
  Offset at, {
  required Size size,
  required Size viewport,
  required double past,
}) {
  double along(double at, double spare) =>
      at.clamp(math.min(0, spare) - past, math.max(0, spare) + past);

  return Offset(
    along(at.dx, viewport.width - size.width),
    along(at.dy, viewport.height - size.height),
  );
}

/// Whether the canvas should refit itself to [viewport] (DESIGN.md §12.2).
///
/// Two questions, both of which have to be yes.
///
/// **Has anything changed size?** The sidebar collapsing, the window being
/// resized or maximised, a step being added to the flow. [lastViewport] and
/// [lastContent] are what the previous fit was computed against, and comparing
/// against them is also what stops a fit from feeding itself: fitting calls
/// `setState`, which rebuilds, which asks this again — and at an unchanged size
/// the answer has to be no, or the canvas never stops fitting.
///
/// **Is the view still the one the last fit installed?** [fitted] is the matrix
/// the canvas put there and [current] is what the controller holds now. If they
/// differ the user has zoomed or panned since, and the view is theirs: a
/// sidebar toggle must not discard a deliberate zoom onto the sixth step, which
/// is the same complaint the canvas's own `_zoomBy` exists to answer. Pressing
/// Fit installs a new matrix and hands ownership back.
///
/// A null [fitted] is the first frame, when there is nothing to preserve.
bool shouldRefitCanvas({
  required Size viewport,
  required Size content,
  required Size? lastViewport,
  required Size? lastContent,
  required Matrix4? fitted,
  required Matrix4 current,
}) {
  if (!viewport.width.isFinite || viewport.width <= 0) return false;
  if (viewport == lastViewport && content == lastContent) return false;
  return fitted == null || current == fitted;
}
