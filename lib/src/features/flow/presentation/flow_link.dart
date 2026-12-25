part of 'flow_tab.dart';

/// One link of the spine: the queue on it, and where a step goes in
/// (DESIGN.md §5.3).
///
/// **At rest there is nothing on a link but the link.** A round `+` sat on every
/// one, over the channel's own word. It is shown while the pointer is over the
/// link, while the keyboard is on it, and on every link while a step is in the
/// air and might land there. Even then it stands clear above the channel.
///
/// The way in is always there for the keyboard and for a screen reader, which
/// have no pointer to bring over it: what comes and goes is only its drawing.
class _Link extends ConsumerStatefulWidget {
  const _Link({
    required this.study,
    required this.detail,
    required this.into,
    required this.hasQueue,
    required this.insertAt,
    required this.dragged,
    required this.landing,
  });

  final Study study;
  final FlowDetail detail;

  /// The step the link runs into, or null for the one into the customer.
  final String? into;

  final bool hasQueue;

  /// The position a step added here would take.
  final int insertAt;

  /// The position of the step being dragged, from anywhere on the map (§8.4).
  final int? dragged;

  /// Where the step at a position would land if it were dropped here, or null
  /// when that is where it already is.
  final int? Function(int from) landing;

  @override
  ConsumerState<_Link> createState() => _LinkState();
}

class _LinkState extends ConsumerState<_Link> {
  bool _hovered = false;
  bool _focused = false;

  void _insert() => unawaited(
    showInsertNodeMenu(
      context,
      ref,
      study: widget.study,
      position: widget.insertAt,
      queues: _queuesNow(ref, widget.study),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final _Link(:study, :detail, :into, :hasQueue, :dragged, :landing) = widget;
    final l10n = AppLocalizations.of(context);
    // Named by what it runs into, or a screen reader hears one button eight
    // times over.
    final before = ref.watch(
      flowViewProvider(study.id).select(
        (flow) => into == null
            ? flow.value?.study.customerName
            : flow.value?.stepAt(into)?.title,
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) => setState(() => _focused = focused),
        // **The whole link takes the drop**, and not only the control on it: a
        // `DragTarget` is asked while something is being dragged and at no other
        // time, so it takes no click from the queue under it.
        child: DragTarget<int>(
          onWillAcceptWithDetails: (details) => landing(details.data) != null,
          onAcceptWithDetails: (details) {
            final to = landing(details.data);
            if (to == null) return;
            unawaited(
              ref
                  .read(studiesRepositoryProvider)
                  .moveNode(study.id, details.data, to),
            );
          },
          builder: (context, candidates, _) => Stack(
            children: [
              if (hasQueue)
                Positioned.fill(
                  top: _QueueNode.top,
                  child: _QueueNode(
                    nodeId: into!,
                    study: study,
                    detail: detail,
                  ),
                ),
              Positioned(
                top: _InsertControl.top,
                left: 0,
                right: 0,
                child: Center(
                  child: _InsertControl(
                    label: l10n.flowInsertBefore(before ?? l10n.flowCustomer),
                    detail: detail,
                    shown: _hovered || _focused || dragged != null,
                    receiving: candidates.isNotEmpty,
                    // The two links this step already stands between take
                    // nothing, and a target that looks live and does nothing is
                    // worse than one that looks spent.
                    spent: dragged != null && landing(dragged) == null,
                    onPressed: _insert,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The `+` on a link, drawn only while [shown].
class _InsertControl extends StatefulWidget {
  const _InsertControl({
    required this.label,
    required this.detail,
    required this.shown,
    required this.receiving,
    required this.spent,
    required this.onPressed,
  });

  final String label;
  final FlowDetail detail;
  final bool shown;

  /// A dragged step is over this link and would land here (§8.4).
  final bool receiving;

  /// A step is in the air and this link is one of the two it stands between.
  final bool spent;

  final VoidCallback onPressed;

  /// The most it ever takes of a link's width, which the narrowest of them has.
  static const _size = 44.0;

  /// Down from the top of the boxes, which puts it clear of the channel.
  static const top = 24.0;

  @override
  State<_InsertControl> createState() => _InsertControlState();
}

class _InsertControlState extends State<_InsertControl> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final _InsertControl(:detail, :receiving, :spent) = widget;
    final scheme = Theme.of(context).colorScheme;
    // Drawn on the canvas, so it is given the size it should have on the screen.
    final unit = detail.symbolScale;
    final size = math.min(_InsertControl._size, 32 * unit);
    const corners = BorderRadius.all(Radius.circular(Radii.sm));

    return Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: widget.label,
        child: SizedBox.square(
          dimension: size,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: corners,
              onTap: widget.onPressed,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: AnimatedSwitcher(
                duration: Motion.fast,
                switchInCurve: Motion.curve,
                child: !widget.shown
                    ? null
                    : Opacity(
                        opacity: spent ? 0.25 : 1,
                        child: DecoratedBox(
                          // Outlined, since the view's one filled button is
                          // Simulate; filled only while a step over it would
                          // land here.
                          decoration: BoxDecoration(
                            color: receiving
                                ? scheme.primary
                                : scheme.surfaceContainerLow,
                            borderRadius: corners,
                            border: Border.all(
                              color: _focused
                                  ? Palette.of(scheme.brightness).focus
                                  : scheme.outlineVariant,
                              width: (_focused ? 2 : 1) * unit,
                              strokeAlign: _focused ? 3 : -1,
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              receiving ? Icons.arrow_downward : Icons.add,
                              size: 18 * unit,
                              color: receiving
                                  ? scheme.onPrimary
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
