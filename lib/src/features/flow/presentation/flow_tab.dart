import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/tokens.dart';
import '../../../common/formatters.dart';
import '../../../common/unit_labels.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../demand/application/demand_table.dart' show demandTargetOf;
import '../../schedules/application/schedules_providers.dart'
    show formatOperatorsPerShift;
import '../../studies/application/studies_providers.dart';
import '../../summary/application/summary_providers.dart';
import '../application/flow_layout.dart';
import '../application/flow_providers.dart';
import '../application/flow_step_view.dart';
import '../application/flow_view.dart';
import 'flow_endpoint.dart';
import 'flow_node_editor.dart';
import 'flow_toolbar.dart';
import 'vsm_symbols.dart';

// Parts, not libraries: `flow_tab_test.dart` tells which piece was redrawn by
// its private class name, so these keep theirs.
part 'flow_footer.dart';
part 'flow_step_box.dart';
part 'flow_stock.dart';

/// The VSM canvas (DESIGN.md §5, §12.2).
///
/// Nodes are widgets positioned by [layoutFlow]; the arrows and the lead-time
/// ladder are painted behind them. Nothing here computes a number — every
/// figure comes from [FlowView], which the PDF renders from too.
///
/// **Each part watches what it draws and no more** (§16.25): this whether there
/// is a map, the canvas its shape, a box its own step. So an edit to one step
/// redraws that box, its rung and the footer.
class FlowTab extends ConsumerWidget {
  const FlowTab({super.key, required this.study});

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasMap = ref.watch(
      flowViewProvider(
        study.id,
      ).select((flow) => flow.whenData((view) => view != null)),
    );

    return Column(
      children: [
        FlowToolbar(study: study),
        const Divider(height: 1),
        Expanded(
          child: hasMap.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('$error')),
            data: (hasMap) =>
                hasMap ? _Canvas(study: study) : const SizedBox.shrink(),
          ),
        ),
        const Divider(height: 1),
        _FooterMetrics(study: study),
      ],
    );
  }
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

  /// What the last fit was computed against, so a rebuild at an unchanged size
  /// does not refit — and so the post-frame fit below cannot loop.
  Size? _lastViewport;
  Size? _lastContent;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Scales the whole map to [viewport], centred, capped at 100 %.
  ///
  /// Capped because scaling a six-step flow up to fill a wide screen makes the
  /// boxes cartoonish without showing anything more.
  void _fit(Size viewport, Size content) {
    if (content.width <= 0 || content.height <= 0) return;
    final scale = (viewport.width / content.width).clamp(0.1, 1.0).toDouble();
    final dx = (viewport.width - content.width * scale) / 2;
    final next = Matrix4.identity()
      ..translateByDouble(dx.clamp(0.0, double.infinity), 0, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
    setState(() {
      _controller.value = next;
      // Cloned: the controller is free to mutate the matrix it was handed, and
      // a shared reference would compare equal to itself forever after.
      _fitted = next.clone();
    });
  }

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
    final current = _controller.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(0.2, 3.0);
    if (next == current) return;

    final translation = _controller.value.getTranslation();
    final centre = Offset(viewport.width / 2, viewport.height / 2);
    // Where the viewport's centre falls in canvas coordinates now, and what the
    // translation has to be for it to fall there again at the new scale.
    final focus = (centre - Offset(translation.x, translation.y)) / current;
    final dx = centre.dx - focus.dx * next;
    final dy = centre.dy - focus.dy * next;

    setState(() {
      _controller.value = Matrix4.identity()
        ..translateByDouble(dx, dy, 0, 1)
        ..scaleByDouble(next, next, 1, 1);
    });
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
    if (layout == null || study == null) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);

        // The sidebar is an `AnimatedSize` over 160 ms, so this runs at each
        // width along the way and the map follows the pane rather than
        // snapping after it.
        if (shouldRefitCanvas(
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
          // After the frame: fitting calls setState, and a layout pass is not
          // a legal moment to do that.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _fit(viewport, layout.size);
          });
        }
        return Stack(
          children: [
            Positioned.fill(
              // The wheel is the map's: it zooms, and must not also scroll the
              // page under it when a banner has left that something to scroll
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
              right: 12,
              bottom: 12,
              child: _ZoomControls(
                onFit: () => _fit(viewport, layout.size),
                onZoomIn: () => _zoomBy(1.25, viewport),
                onZoomOut: () => _zoomBy(0.8, viewport),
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
    return InteractiveViewer(
      constrained: false,
      transformationController: _controller,
      minScale: 0.2,
      maxScale: 3,
      boundaryMargin: const EdgeInsets.all(200),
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
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: LeadTimeLadderPainter(
                  rungs: layout.ladder,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            FlowEndpoint(
              rect: layout.supplier,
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
                  // Under the cursor and a little smaller, so the gap it is
                  // heading for stays visible past it.
                  feedback: Transform.translate(
                    offset: Offset(
                      -placed.rect.width / 2,
                      -placed.rect.height / 2,
                    ),
                    child: Opacity(
                      opacity: 0.85,
                      child: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: placed.rect.width,
                          height: placed.rect.height,
                          child: _StepBox(
                            nodeId: placed.id,
                            study: study,
                          ),
                        ),
                      ),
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
                    ),
                  ),
                  child: _StepBox(
                    nodeId: placed.id,
                    study: study,
                  ),
                ),
              ),
            // The queue each link runs into (§7.3) — the stock standing there,
            // and the click that opens the step that owns it. **After the
            // connections painter and before the insert buttons**: it draws
            // under the shaft the painter put down, and the `+` keeps its own
            // 36 px of the same segment.
            //
            // Indexed against the nodes rather than walked over the connections,
            // because the link into a box and that box are the same entry: the
            // queue is drawn on the link and set in the dialog of the step it
            // feeds.
            for (var i = 0; i < layout.nodes.length; i++)
              if (layout.connections[i].hasQueue)
                Positioned(
                  left: layout.connections[i].from.dx,
                  // From just above the shaft, so the **channel itself** is the
                  // click target §7.3 settled on — not only the triangle under
                  // it, which a queue with nothing standing in it does not draw.
                  top: layout.spineY - FlowMetrics.stockOffset,
                  width:
                      layout.connections[i].to.dx -
                      layout.connections[i].from.dx,
                  height:
                      FlowMetrics.stockSymbol +
                      34 +
                      FlowMetrics.stockOffset * 2,
                  child: _QueueNode(
                    nodeId: layout.nodes[i].id,
                    study: study,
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
                  left: rect.left - 40,
                  top: rect.top,
                  width: rect.width + 80,
                  child: _EndStock(end: end, study: study),
                ),
            // **The `+` is the drop target too**, and deliberately not a
            // wider band: the gap already carries §7.3's queue, whose whole
            // channel is a click target, and a drop zone spread across the
            // link would have taken those clicks. The affordance that already
            // means "something goes here" is the one that accepts a step.
            for (final insertion in layout.insertionPoints)
              Positioned(
                left: insertion.center.x - 18,
                top: insertion.center.y - 18,
                width: 36,
                height: 36,
                child: DragTarget<int>(
                  onWillAcceptWithDetails: (details) =>
                      dropTarget(
                        from: details.data,
                        gap: insertion.position,
                      ) !=
                      null,
                  onAcceptWithDetails: (details) {
                    final to = dropTarget(
                      from: details.data,
                      gap: insertion.position,
                    );
                    if (to == null) return;
                    unawaited(
                      ref
                          .read(studiesRepositoryProvider)
                          .moveNode(study.id, details.data, to),
                    );
                  },
                  builder: (context, candidate, _) => _InsertButton(
                    study: study,
                    position: insertion.position,
                    // Grown and filled while a step is over it, so the gap the
                    // drop will use says so before the mouse comes up.
                    highlighted: candidate.isNotEmpty,
                    // Dimmed on the two gaps this step already sits between:
                    // they accept nothing, and a target that looks live and
                    // does nothing is worse than one that looks spent.
                    inert:
                        _draggingFrom != null &&
                        dropTarget(
                              from: _draggingFrom!,
                              gap: insertion.position,
                            ) ==
                            null,
                  ),
                ),
              ),
            // Centred over the rung it belongs to: a left-aligned label sits
            // under the previous step and reads as that step's time.
            for (final (i, rect) in layout.ladder.indexed)
              Positioned(
                left: rect.left,
                top: rect.top - 20,
                width: rect.width,
                child: _RungLabel(study: study, rung: i),
              ),
          ],
        ),
      ),
    );
  }
}

/// How long one rung of the ladder stands for.
class _RungLabel extends ConsumerWidget {
  const _RungLabel({required this.study, required this.rung});

  final Study study;

  /// Which rung, along the ladder.
  final int rung;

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
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

/// Every target's queue as it stands when a dialog opens, so that its queue
/// section can follow the target picker.
///
/// Read at the click rather than watched: nothing on screen is drawn from it, and
/// the map holds it loaded because it cannot draw a channel without it.
Map<String, ProjectQueue> _queuesNow(WidgetRef ref, Study study) =>
    ref.read(projectQueuesProvider(study.projectId)).value ?? const {};

/// Fit-to-screen and zoom, floating over the bottom-right of the canvas.
///
/// Over the canvas rather than in the toolbar: they act on what is under them,
/// and a map wide enough to need them is a map whose toolbar has scrolled out
/// of reach.
class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  final VoidCallback onFit;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.flowZoomOut,
              icon: const Icon(Icons.zoom_out),
              onPressed: onZoomOut,
            ),
            IconButton(
              tooltip: l10n.flowZoomIn,
              icon: const Icon(Icons.zoom_in),
              onPressed: onZoomIn,
            ),
            TextButton.icon(
              onPressed: onFit,
              icon: const Icon(Icons.fit_screen_outlined),
              label: Text(l10n.flowFitToScreen),
            ),
          ],
        ),
      ),
    );
  }
}

/// The `+ Insert here` affordance between two nodes (DESIGN.md §5.3).
class _InsertButton extends ConsumerWidget {
  const _InsertButton({
    required this.study,
    required this.position,
    this.highlighted = false,
    this.inert = false,
  });

  final Study study;
  final int position;

  /// A dragged step is over this gap and would land here (§8.4).
  final bool highlighted;

  /// A step is in the air and this gap is one of the two it already sits
  /// between, so it would accept nothing (§8.4).
  final bool inert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: inert ? 0.25 : 1,
      child: Tooltip(
      message: l10n.flowInsertHere,
      child: Material(
        // Outlined, since the view's one filled button is Simulate; filled only
        // while a step over it would land here.
        color: highlighted ? scheme.primary : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(Radii.sm)),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          customBorder: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(Radii.sm)),
          ),
          onTap: () => showInsertNodeMenu(
            context,
            ref,
            study: study,
            position: position,
            queues: _queuesNow(ref, study),
          ),
          child: Icon(
            highlighted ? Icons.arrow_downward : Icons.add,
            size: highlighted ? 22 : 18,
            color: highlighted ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
      ),
    );
  }
}
