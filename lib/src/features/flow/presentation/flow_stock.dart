part of 'flow_tab.dart';

/// The triangle for a counted end pile, under its endpoint (§7.3).
///
/// **Drawn whenever it exists, including at zero** — which is where it parts
/// company with [_QueueNode], and deliberately. A queue is in front of every
/// step whether or not anyone has thought about it, so a triangle there has to
/// mean *stock stands here*. An end pile only exists once somebody has counted
/// it, so the triangle means *this was counted* and the figure under it says
/// what the count was. A counted zero is a finding.
class _EndStock extends ConsumerWidget {
  const _EndStock({
    required this.end,
    required this.study,
    required this.detail,
  });

  final FlowEnd end;
  final Study study;
  final FlowDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final quantity = ref.watch(
      flowViewProvider(study.id).select((flow) {
        final view = flow.value;
        final stock = end == FlowEnd.inbound ? view?.inbound : view?.outbound;
        return stock?.quantity;
      }),
    );
    if (quantity == null) return const SizedBox.shrink();
    final style = mapTextStyle(context, detail);
    final name = end == FlowEnd.inbound
        ? l10n.flowEndStockInbound
        : l10n.flowEndStockOutbound;
    return Tooltip(
      message: name,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: FlowMetrics.stockSymbol,
            height: FlowMetrics.stockSymbol,
            child: CustomPaint(
              painter: _TrianglePainter(
                color: theme.colorScheme.onSurface,
                detail: detail,
              ),
            ),
          ),
          Text('$quantity', style: style),
          // Which pile it is follows from the end it stands under, so the words
          // are there only where there is room for them.
          if (detail == FlowDetail.full)
            Text(
              name,
              style: style.copyWith(color: theme.colorScheme.outline),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }
}

/// The queue standing in front of one step, under the link that runs into it
/// (DESIGN.md §7.3, §5.5).
///
/// **Under the connector, not in a slot of its own.** An inventory used to be a
/// node on the spine with a whole process box's width to itself; the queue
/// belongs to what a step targets, so it is drawn where the material actually
/// waits — between the box before it and the box it feeds.
///
/// The whole segment is the click target, and it **opens the step dialog of the
/// step this link feeds** (§7.3, revised). The queue was editable on the channel
/// itself for one round; the field's answer was that choosing the type is part
/// of putting a workcenter on the map, so it moved into the dialog that puts the
/// workcenter there — and one row keeps one write path (§12.6). Clicking here
/// still works, because the map is where a planner is looking when they think of
/// a queue.
class _QueueNode extends ConsumerWidget {
  const _QueueNode({
    required this.nodeId,
    required this.study,
    required this.detail,
  });

  /// The step this link runs into — the one whose dialog owns the queue.
  final String nodeId;
  final Study study;
  final FlowDetail detail;

  /// From the channel's upper rail down, so that **the channel itself** is the
  /// click target §7.3 settled on and not only the triangle under it, which a
  /// queue with nothing standing in it does not draw.
  static const _aboveSpine = 16.0;

  /// The top of it, down from the top of the boxes.
  static const top = FlowMetrics.nodeHeight / 2 - _aboveSpine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final queue = ref.watch(
      flowViewProvider(
        study.id,
      ).select((flow) => flow.value?.stepAt(nodeId)?.queue),
    );
    if (queue == null) return const SizedBox.shrink();

    // `FIFO · HBM-06` — derived from the type and the workcenter, never typed
    // (#5, v27). On hover rather than under the link: the channel already says the
    // rule, or the arrow that there is none, and the box it runs into is the
    // workcenter. What is left to say there is how much is standing.
    final caption = flowQueueCaption(
      queueTypeShortLabel(l10n, queue.rule),
      queue.targetName,
    );
    return Tooltip(
      message: '$caption\n${l10n.flowQueueEdit}',
      child: InkWell(
        onTap: () {
          final step = ref
              .read(flowViewProvider(study.id))
              .value
              ?.stepAt(nodeId);
          if (step == null) return;
          unawaited(
            showStepEditor(
              context,
              ref,
              study: study,
              step: step,
              queues: _queuesNow(ref, study),
            ),
          );
        },
        // Only where something is standing. A triangle on every link would claim
        // stock the plant does not have, which is the same lie §5.5 corrected
        // when fixed-wait buffers reported a delay no run charged.
        child: !queue.hasStock
            ? null
            : Padding(
                padding: const EdgeInsets.only(
                  top: _aboveSpine + FlowMetrics.stockOffset,
                ),
                child: Column(
                  children: [
                    SizedBox(
                      width: FlowMetrics.stockSymbol,
                      height: FlowMetrics.stockSymbol,
                      child: CustomPaint(
                        painter: _TrianglePainter(
                          color: theme.colorScheme.onSurface,
                          detail: detail,
                        ),
                      ),
                    ),
                    Text(
                      queue.quantity != null
                          ? '${queue.quantity}'
                          // The same rendering as this queue's own rung on the
                          // ladder below it. Showing the value as typed instead
                          // put two different numbers for one wait on the screen
                          // at once.
                          : formatAdaptiveDuration(
                              l10n,
                              queue.wait,
                              workingDay: queue.rungWorkingDay,
                            ),
                      style: mapTextStyle(context, detail),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  const _TrianglePainter({required this.color, required this.detail});

  final Color color;
  final FlowDetail detail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      VsmSymbols.inventoryTriangle(Offset.zero & size),
      Paint()
        ..color = color
        ..strokeWidth = 1.2 * detail.symbolScale
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_TrianglePainter old) =>
      old.color != color || old.detail != detail;
}
