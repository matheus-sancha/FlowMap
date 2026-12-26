import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/tokens.dart';
import '../../../common/period_varies_caption.dart';
import '../../../common/unit_labels.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../studies/application/studies_providers.dart';
import '../application/flow_layout.dart';
import '../application/flow_providers.dart';
import '../application/flow_step_view.dart';
import '../application/flow_view.dart';
import '../application/open_step.dart';
import 'flow_endpoint.dart';
import 'flow_toolbar.dart';
import 'step_panel.dart';
import 'step_rows.dart';
import 'vsm_symbols.dart';

// Parts, not libraries: `flow_tab_test.dart` tells which piece was redrawn by
// its private class name, so these keep theirs.
part 'flow_figures.dart';
part 'flow_link.dart';
part 'flow_step_box.dart';
part 'flow_stock.dart';

/// The VSM canvas and the panel under it (DESIGN.md §5, §12.2).
///
/// Nodes are widgets positioned by [layoutFlow]; the arrows and the lead-time
/// ladder are painted behind them. Nothing here computes a number — every
/// figure comes from [FlowView], which the PDF renders from too.
///
/// **Each part watches what it draws and no more** (§16.25): this whether there
/// is a map and a panel, the canvas its shape, a box its own step. So an edit to
/// one step redraws that box, its rung and the figures.
class FlowTab extends ConsumerStatefulWidget {
  const FlowTab({super.key, required this.study});

  final Study study;

  @override
  ConsumerState<FlowTab> createState() => _FlowTabState();
}

class _FlowTabState extends ConsumerState<FlowTab> {
  /// The map and the panel under it.
  final _working = GlobalKey();

  /// The least the two are given while the panel is open, which is about all the
  /// smallest window has (§12.10). The row over them scrolls away for it.
  static const _leastOpen = 344.0;

  /// How much of that the panel takes, and the most it needs.
  static const _panelShare = 0.58;
  static const _panelHeight = 452.0;

  @override
  Widget build(BuildContext context) {
    final study = widget.study;
    final hasMap = ref.watch(
      flowViewProvider(
        study.id,
      ).select((flow) => flow.whenData((view) => view != null)),
    );
    final target = ref.watch(openStepProvider(study.id));
    // **Only where it can be seen.** A project's own page stands under the study
    // opened from it with the same map on it (§12.1), and two panels would be two
    // forms for one step. Nothing is lost by it: what is typed is asked about
    // before the view is left. A step deleted from elsewhere takes its panel too.
    final open =
        target != null &&
        TickerMode.valuesOf(context).enabled &&
        ref.watch(
          flowViewProvider(study.id).select(
            (flow) => switch (flow.value) {
              null => false,
              final view => target.isNew || view.stepAt(target.nodeId!) != null,
            },
          ),
        );
    ref.listen(openStepProvider(study.id), (before, after) {
      if (before != null || after == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !TickerMode.valuesOf(this.context).enabled) return;
        final context = _working.currentContext;
        if (context == null || !context.mounted) return;
        unawaited(
          Scrollable.ensureVisible(
            context,
            duration: Motion.base,
            curve: Motion.curve,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      });
    });

    return CallbackShortcuts(
      bindings: {
        if (open)
          const SingleActivator(LogicalKeyboardKey.escape): ref
              .read(openStepProvider(study.id).notifier)
              .cancel,
      },
      // Slivers whether or not there is anything to scroll, so that opening the
      // panel resizes the map and does not build it again.
      child: CustomScrollView(
        primary: false,
        slivers: [
          SliverToBoxAdapter(child: _FlowBar(study: study)),
          const SliverToBoxAdapter(child: Divider(height: 1)),
          SliverFillRemaining(
            hasScrollBody: false,
            child: SizedBox(
              key: _working,
              height: open ? _leastOpen : 0,
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    Expanded(
                      child: hasMap.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) => Center(child: Text('$error')),
                        data: (hasMap) => hasMap
                            ? _Canvas(study: study)
                            : const SizedBox.shrink(),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.min(
                          constraints.maxHeight * _panelShare,
                          _panelHeight,
                        ),
                      ),
                      child: AnimatedSize(
                        duration: Motion.base,
                        curve: Motion.curve,
                        alignment: Alignment.topCenter,
                        child: open
                            ? SizedBox(
                                height: _panelHeight,
                                child: _OpenStepPanel(
                                  study: study,
                                  target: target,
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The panel, given what it reads.
class _OpenStepPanel extends ConsumerWidget {
  const _OpenStepPanel({required this.study, required this.target});

  final Study study;
  final PanelTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(flowViewProvider(study.id)).value;
    if (view == null) return const SizedBox.shrink();
    final targets = ref.watch(flowTargetsProvider(study.id)).value;
    return StepPanel(
      view: view,
      target: target,
      workcenters: targets?.workcenters ?? const [],
      pools: targets?.pools ?? const [],
      queues:
          ref.watch(projectQueuesProvider(study.projectId)).value ?? const {},
    );
  }
}

/// The row over the map: its figures, and what can be done with it
/// (DESIGN.md §12.2).
///
/// **More than one line when one is too narrow**, which is what the sidebar
/// leaves of a small window at 150 %, and sooner in a longer language or beside a
/// batch (§12.1).
class _FlowBar extends StatelessWidget {
  const _FlowBar({required this.study});

  final Study study;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.xl,
      vertical: Space.md,
    ),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          _FlowFigures(study: study),
          FlowToolbar(study: study),
        ],
      ),
    ),
  );
}

class _Canvas extends ConsumerStatefulWidget {
  const _Canvas({required this.study});

  final Study study;

  @override
  ConsumerState<_Canvas> createState() => _CanvasState();
}

class _CanvasState extends ConsumerState<_Canvas> {
  /// The position of the step currently being dragged, or null (§8.4). Held so
  /// the gaps it cannot move to can say so while it is in the air.
  int? _draggingFrom;

  /// Owned here rather than by the toolbar: the transform belongs to the
  /// viewport, and fit-to-screen needs the viewport's measured size.
  final _controller = TransformationController();

  /// The transform [_fit] last installed, or null before the first fit.
  ///
  /// This is how the canvas knows whether the view on screen is still its own
  /// doing: if the controller still holds exactly what was put there, nobody
  /// has zoomed or panned since, and the map is free to refit itself when the
  /// viewport changes. The moment it differs, the view belongs to the user and
  /// a sidebar toggle must not throw it away — which is the same complaint
  /// [_zoomBy] was written to answer, arriving from the other direction.
  ///
  /// Compared rather than tracked through gesture callbacks because
  /// `onInteractionEnd` fires for a bare tap that moved nothing, and a tap
  /// would then be enough to stop the map ever fitting again.
  Matrix4? _fitted;

  /// How much the boxes say, which is all the zoom changes in them (§5.4).
  FlowDetail _detail = FlowDetail.full;

  /// What the last fit was computed against, so a rebuild at an unchanged size
  /// does not refit — and so the post-frame fit below cannot loop.
  Size? _lastViewport;
  Size? _lastContent;

  /// The step the panel was open on when this was last built, and the viewport it
  /// was built in.
  String? _lastOpen;
  Size? _seen;

  /// How large the map was when this was last built.
  Size _content = Size.zero;

  /// Whether what moves the view is a zoom, and not a pan or a fit. It stays so
  /// after a pinch is let go, while the map runs on.
  bool _zooming = false;

  static const _maxScale = 3.0;

  /// How far past its edges the map can be dragged, at 100 %.
  static const _past = 200.0;

  double get _zoom => _controller.value.getMaxScaleOnAxis();

  double get _whole => wholeScale(viewport: _seen!, content: _content);

  /// The zoom that zooming out stops at. Or where the view is, where the canvas
  /// has grown around one the reader chose: zooming out must not make the map
  /// larger.
  double get _lowest => math.min(_whole, _zoom);

  /// Whether the zoom is the lowest, with a hair for what a zoom in and back out
  /// costs in the last digit.
  bool get _isLowest => _zoom <= _whole + 1e-9;

  /// Whether zooming out would do nothing: the zoom is the lowest, and none of the
  /// map is past the canvas, to a hundredth of a pixel.
  bool get _isWhole => _isLowest && (_kept(0) - _place).distance < 0.01;

  /// Where the start of the map is on the canvas.
  Offset get _place {
    final translation = _controller.value.getTranslation();
    return Offset(translation.x, translation.y);
  }

  /// Where the map would be, kept to within [past] of the canvas.
  Offset _kept(double past) => keptNear(
    _place,
    size: _content * _zoom,
    viewport: _seen!,
    past: past,
  );

  /// The canvas at [scale], moved by [dx] and [dy].
  ///
  /// Scaled in depth as well, which draws nothing: [_zoom] is the largest of the
  /// three axes, and so is what `InteractiveViewer` reads. Left at 1 it made every
  /// zoom below 100 % read as 100 %, and *Zoom in* jump from a fitted map past it.
  static Matrix4 _at(double scale, double dx, double dy) => Matrix4.identity()
    ..translateByDouble(dx, dy, 0, 1)
    ..scaleByDouble(scale, scale, scale, 1);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onMoved);
  }

  /// Keeps the map by the canvas, and its boxes saying what can be read.
  ///
  /// Here and not by the edges `InteractiveViewer` can be given: it will not zoom
  /// out past where they fill the canvas in *both* directions, and a flow is wide
  /// and low. With 200 px around it, the example's cell 2B opened at 57 % and
  /// could be zoomed out no further than 95 % (#140).
  void _onMoved() {
    final scale = _zoom;
    // Zoomed out all the way, all of it is there, wherever the pointer was.
    final kept = _kept(_zooming && _isLowest ? 0 : _past * scale);
    if (kept != _place) {
      // Which is heard here again, and is where it should be then.
      _controller.value = _at(scale, kept.dx, kept.dy);
      return;
    }
    final detail = FlowDetail.at(scale);
    if (detail != _detail) setState(() => _detail = detail);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Shows the whole map in the middle of [viewport], or as much of it from the
  /// start as can be read (DESIGN.md §12.2).
  ///
  /// Or from further along, where [open], the box the panel is open on, would
  /// otherwise be past the end of it.
  void _fit(Size viewport, Size content, Rect? open) {
    final scale = fitScale(viewport: viewport, content: content);
    final fitted = _at(
      scale,
      math.max(0, (viewport.width - content.width * scale) / 2),
      math.max(0, (viewport.height - content.height * scale) / 2),
    );
    final next = open == null ? fitted : _moved(fitted, _toShow(open, fitted, viewport));
    // Known before the controller says so: the first fit is made while building.
    _detail = FlowDetail.at(scale);
    _zooming = false;
    _controller.value = next;
    // Cloned: the controller is free to mutate the matrix it was handed, and a
    // shared reference would compare equal to itself forever after.
    _fitted = next.clone();
  }

  /// How far [view] has to move for [box] to be inside [viewport]: nowhere where
  /// it already is.
  static Offset _toShow(Rect box, Matrix4 view, Size viewport) {
    final scale = view.getMaxScaleOnAxis();
    final at = view.getTranslation();
    double along(double from, double size, double room) {
      final start = from * scale;
      final past = start + size * scale - (room - Space.lg);
      // To its start where that is off the near side, or where the box is longer
      // than the room there is.
      return start < Space.lg || past > start - Space.lg
          ? Space.lg - start
          : math.min(0, -past);
    }

    return Offset(
      along(box.left + at.x / scale, box.width, viewport.width),
      along(box.top + at.y / scale, box.height, viewport.height),
    );
  }

  static Matrix4 _moved(Matrix4 view, Offset by) =>
      Matrix4.translationValues(by.dx, by.dy, 0)..multiply(view);

  /// Writes one end of the flow — its name and the stock standing there.
  ///
  /// This used to read the whole study back and pass every field through, with
  /// a comment explaining that naming only the endpoint that changed would null
  /// the other one. `setFlowEnd` writes the two columns of one end and leaves
  /// everything else absent, so there is nothing left here to get wrong.
  Future<void> _writeEndpoint(
    WidgetRef ref, {
    required bool inbound,
    required String? name,
    required int? stock,
  }) => ref
      .read(studiesRepositoryProvider)
      .setFlowEnd(widget.study.id, inbound: inbound, name: name, stock: stock);

  /// Zooms about the centre of [viewport], keeping what is under it there.
  ///
  /// Rebuilt from the current scale rather than from identity: starting over
  /// threw the pan away, so zooming in on the sixth step of a flow jumped back
  /// to the first. The translation correction is what keeps the centred point
  /// fixed — scaling alone moves everything away from the canvas origin.
  void _zoomBy(double factor, Size viewport) {
    final current = _zoom;
    final next = (current * factor).clamp(_lowest, _maxScale);

    final centre = Offset(viewport.width / 2, viewport.height / 2);
    // Where the viewport's centre falls in canvas coordinates now, and what the
    // translation has to be for it to fall there again at the new scale.
    final focus = (centre - _place) / current;
    final dx = centre.dx - focus.dx * next;
    final dy = centre.dy - focus.dy * next;

    _zooming = true;
    setState(() => _controller.value = _at(next, dx, dy));
    // At the lowest zoom already, that can be the view there was, which nothing is
    // told of, with part of the map out of the canvas.
    _onMoved();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The arrows now come from the layout, which knows what each of them is
    // (§5.2) and can be asserted without a frame.
    final layout = ref.watch(
      flowLayoutProvider(
        widget.study.id,
      ).select((layout) => layout == null ? null : FlowShape(layout)),
    );
    // The study the map was drawn from, for what its two ends are called.
    final study = ref.watch(
      flowViewProvider(widget.study.id).select((flow) => flow.value?.study),
    );
    // Which box the panel is open on: the one to keep in sight.
    final openId = ref.watch(
      openStepProvider(
        widget.study.id,
      ).select((target) => target?.isNew ?? true ? null : target?.nodeId),
    );
    if (layout == null || study == null) return const SizedBox.shrink();
    final open = layout.nodes
        .where((placed) => placed.id == openId)
        .firstOrNull
        ?.rect;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final turned = openId != _lastOpen;
        final seen = _seen;
        _lastOpen = openId;
        _seen = viewport;
        _content = layout.size;

        // The sidebar collapses over 160 ms and is dragged a pixel at a time,
        // so this runs at each width along the way and the map follows the edge
        // rather than snapping after it.
        final own = _fitted == null || _controller.value == _fitted;
        if (turned && own ||
            shouldRefitCanvas(
              viewport: viewport,
              content: layout.size,
              lastViewport: _lastViewport,
              lastContent: _lastContent,
              fitted: _fitted,
              current: _controller.value,
            )) {
          // Recorded before the frame, not inside it: two rebuilds at the same
          // size must schedule one fit, or the post-frame `setState` below
          // rebuilds into another fit and never stops.
          _lastViewport = viewport;
          _lastContent = layout.size;
          if (_fitted == null) {
            // At once, while nothing is listening yet: a map that opened at
            // another size and then took this one would be seen to jump.
            _fit(viewport, layout.size, open);
          } else {
            // After the frame: fitting calls setState, and a layout pass is not
            // a legal moment to do that.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _fit(viewport, layout.size, open));
            });
          }
        } else if (open != null &&
            (turned ||
                viewport != seen &&
                    _toShow(open, _controller.value, seen!) == Offset.zero)) {
          // A view the reader chose keeps its zoom, and moves only as far as the
          // box: to one just opened, and with one that was in sight until the
          // panel took the room it stood in.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              final view = _controller.value;
              _zooming = false;
              _controller.value = _moved(view, _toShow(open, view, viewport));
            }
          });
        }
        return Stack(
          children: [
            Positioned.fill(
              // The wheel is the map's: it zooms, and must not also scroll the
              // page under it when the strip has left that something to scroll
              // (§12.10). `InteractiveViewer` takes a wheel without claiming it.
              child: Listener(
                onPointerSignal: (event) => GestureBinding
                    .instance
                    .pointerSignalResolver
                    .register(event, (_) {}),
                child: _viewer(theme, layout, study),
              ),
            ),
            Positioned(
              right: Space.xl,
              bottom: Space.lg,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => _ZoomControls(
                  onFit: () =>
                      setState(() => _fit(viewport, layout.size, open)),
                  onZoomIn: () => _zoomBy(1.25, viewport),
                  onZoomOut: _isWhole ? null : () => _zoomBy(0.8, viewport),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _viewer(
    ThemeData theme,
    FlowShape layout,
    Study study,
  ) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _controller,
      // Again as the view moves, because [_lowest] moves with it. The map in it is
      // not built again.
      builder: (context, map) => InteractiveViewer(
        constrained: false,
        transformationController: _controller,
        minScale: _lowest,
        maxScale: _maxScale,
        // None, which is [_onMoved]'s to keep.
        boundaryMargin: const EdgeInsets.all(double.infinity),
        onInteractionStart: (_) => _zooming = false,
        onInteractionUpdate: (details) {
          if (details.scale == 1) return;
          // A wheel says so after it has moved the map.
          _zooming = true;
          _onMoved();
        },
        child: map!,
      ),
      child: SizedBox(
        width: layout.size.width,
        height: layout.size.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: FlowConnectionsPainter(
                  connections: [
                    for (final link in layout.connections)
                      FlowConnection(
                        from: link.from,
                        to: link.to,
                        kind: link.kind,
                      ),
                  ],
                  color: theme.colorScheme.onSurfaceVariant,
                  detail: _detail,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: LeadTimeLadderPainter(
                  rungs: layout.ladder,
                  color: theme.colorScheme.onSurfaceVariant,
                  detail: _detail,
                ),
              ),
            ),
            FlowEndpoint(
              rect: layout.supplier,
              detail: _detail,
              label: study.supplierName ?? l10n.flowSupplier,
              title: l10n.flowEndStockInbound,
              stock: study.inboundStock,
              onCommit: ({required name, required stock}) => _writeEndpoint(
                ref,
                inbound: true,
                name: name,
                stock: stock,
              ),
            ),
            FlowEndpoint(
              rect: layout.customer,
              detail: _detail,
              label: study.customerName ?? l10n.flowCustomer,
              title: l10n.flowEndStockOutbound,
              stock: study.outboundStock,
              onCommit: ({required name, required stock}) => _writeEndpoint(
                ref,
                inbound: false,
                name: name,
                stock: stock,
              ),
            ),
            // **Dragging a box reorders it; dragging the canvas still pans**
            // (§8.4). A `Draggable` claims the gesture where it starts, so the
            // `InteractiveViewer` above only sees the drags that begin on empty
            // canvas — which is the split a reader expects and needs no handle
            // to explain.
            for (final placed in layout.nodes)
              Positioned(
                left: placed.rect.left,
                top: placed.rect.top,
                width: placed.rect.width,
                height: placed.rect.height,
                child: Draggable<int>(
                  data: placed.position,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  onDragStarted: () => setState(
                    () => _draggingFrom = placed.position,
                  ),
                  onDraggableCanceled: (_, _) =>
                      setState(() => _draggingFrom = null),
                  onDragEnd: (_) => setState(() => _draggingFrom = null),
                  // Under the cursor, and at the size it is on the map: what is
                  // dragged is drawn over the app and not inside the zoom.
                  feedback: _Dragged(
                    size: placed.rect.size,
                    zoom: _controller,
                    child: _StepBox(
                      nodeId: placed.id,
                      study: study,
                      detail: _detail,
                    ),
                  ),
                  // **Left in place rather than removed.** A spine that closed
                  // up under the cursor would move every gap the reader is
                  // aiming at, including the one they set out for.
                  childWhenDragging: Opacity(
                    opacity: 0.3,
                    child: _StepBox(
                      nodeId: placed.id,
                      study: study,
                      detail: _detail,
                    ),
                  ),
                  child: _StepBox(
                    nodeId: placed.id,
                    study: study,
                    detail: _detail,
                  ),
                ),
              ),
            // Each link over its own stretch of the spine, as tall as the boxes
            // either side: what is standing on it (§7.3), the click that opens
            // the step that owns the queue, and where a step goes in.
            for (final (i, link) in layout.connections.indexed)
              Positioned(
                left: link.from.dx,
                top: FlowMetrics.marginTop,
                width: link.to.dx - link.from.dx,
                height: FlowMetrics.nodeHeight,
                child: _Link(
                  study: study,
                  detail: _detail,
                  into: layout.nodes.elementAtOrNull(i)?.id,
                  hasQueue: link.hasQueue,
                  dragged: _draggingFrom,
                  landing: (from) => dropTarget(
                    from: from,
                    gap: layout.insertionPoints[i].position,
                    previous: i == 0 ? null : layout.nodes[i - 1].position,
                  ),
                ),
              ),
            // The two end piles (§7.3), under their own endpoints rather than
            // on a link — so the inbound one cannot be mistaken for the first
            // step's queue, which is a different pile in a different place.
            for (final (end, rect) in [
              (FlowEnd.inbound, layout.inboundStock),
              (FlowEnd.outbound, layout.outboundStock),
            ])
              if (rect != null)
                Positioned(
                  left: rect.center.dx - _endStockWidth / 2,
                  top: rect.top,
                  width: _endStockWidth,
                  child: _EndStock(end: end, study: study, detail: _detail),
                ),
            // Centred over the rung it belongs to: a left-aligned label sits
            // under the previous step and reads as that step's time.
            // Over the line where it waits and under it where it works, so that
            // neither is written in the other's half.
            for (final (i, rect) in layout.ladder.indexed)
              Positioned(
                left: rect.left,
                top: rect.top == FlowMetrics.ladderTop ? null : rect.top + 4,
                bottom: rect.top == FlowMetrics.ladderTop
                    ? layout.size.height - rect.top + 4
                    : null,
                width: rect.width,
                child: _RungLabel(study: study, rung: i, detail: _detail),
              ),
            // Which half is which, before the first rung. A counted pile at the
            // head of the flow has a rung there of its own, and is what waits.
            if (layout.inboundStock == null && layout.nodes.isNotEmpty)
              for (final (label, level) in [
                (l10n.flowLadderWaiting, FlowMetrics.ladderTop),
                (
                  l10n.flowLadderWorking,
                  FlowMetrics.ladderTop + FlowMetrics.ladderHeight,
                ),
              ])
                Positioned(
                  left: 0,
                  top: level - _detail.textSize * 0.6,
                  width: layout.supplier.right - Space.sm,
                  child: Text(
                    label,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mapTextStyle(context, _detail).copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  /// As far as the map's margin and a little into the link beside it.
  static const _endStockWidth =
      FlowMetrics.endpointWidth + FlowMetrics.marginLeft * 2;
}

/// A step in the air, centred under the pointer (§8.4).
class _Dragged extends StatelessWidget {
  const _Dragged({required this.size, required this.zoom, required this.child});

  /// Its size on the canvas.
  final Size size;

  final TransformationController zoom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shown = size * zoom.value.getMaxScaleOnAxis();
    return Transform.translate(
      offset: Offset(-shown.width / 2, -shown.height / 2),
      child: Opacity(
        opacity: 0.85,
        child: SizedBox.fromSize(
          size: shown,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: size,
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long one rung of the ladder stands for.
class _RungLabel extends ConsumerWidget {
  const _RungLabel({
    required this.study,
    required this.rung,
    required this.detail,
  });

  final Study study;

  /// Which rung, along the ladder.
  final int rung;

  final FlowDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final figure = ref.watch(
      flowLayoutProvider(study.id).select(
        (layout) => switch (layout?.ladder.elementAtOrNull(rung)) {
          null => null,
          final rung => (
            duration: rung.duration,
            workingDay: rung.referenceWorkingDay,
          ),
        },
      ),
    );
    if (figure == null) return const SizedBox.shrink();
    return Text(
      formatAdaptiveDuration(
        AppLocalizations.of(context),
        figure.duration,
        workingDay: figure.workingDay,
      ),
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: mapTextStyle(context, detail),
    );
  }
}

/// Zoom out, zoom in and fit, over the bottom right of the canvas.
///
/// Over the canvas rather than in the row above it: they act on what is under
/// them, and it is where a map is reached for them on every other one.
class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  final VoidCallback onFit;
  final VoidCallback onZoomIn;

  /// Null where the map is zoomed out all the way and all of it is in the canvas.
  final VoidCallback? onZoomOut;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.all(Radius.circular(Radii.sm)),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (label, icon, onPressed) in [
            (l10n.flowZoomOut, Icons.remove, onZoomOut),
            (l10n.flowZoomIn, Icons.add, onZoomIn),
            (l10n.flowFitToScreen, Icons.fit_screen_outlined, onFit),
          ])
            IconButton(
              // 32 px, which the app's density would otherwise add to or take
              // from.
              style: IconButton.styleFrom(
                fixedSize: const Size.square(32),
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              tooltip: label,
              icon: Icon(icon, size: 18, semanticLabel: label),
              onPressed: onPressed,
            ),
        ],
      ),
    );
  }
}
