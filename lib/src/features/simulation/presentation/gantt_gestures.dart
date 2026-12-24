import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


/// Turns ctrl-scroll over the chart into a zoom, and leaves every other scroll
/// alone.
///
/// **A plain wheel is not touched**, which is §12.6's standing rule: hijacking
/// it would strand the vertical scroll this chart sits in, and park the pointer
/// over a tall chart and the page below could never be reached. Ctrl-scroll is
/// not that gesture — nothing else in the app claims it, and it is what every
/// other timeline a planner uses is zoomed with.
///
/// It has to be **inside** the two scroll views rather than wrapping them.
/// `PointerSignalResolver` gives the event to whoever registers first, and
/// registration runs from the innermost hit target outwards — an ancestor would
/// lose to the `Scrollable` beneath it and the chart would pan while it zoomed.
/// Registering is also what stops the scroll views from acting on the same
/// notch: exactly one handler wins.
class GanttCtrlScroll extends StatelessWidget {
  const GanttCtrlScroll({super.key, required this.onZoom, required this.child});

  final ValueChanged<PointerScrollEvent> onZoom;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      if (event is! PointerScrollEvent) return;
      if (!HardwareKeyboard.instance.isControlPressed) return;
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (resolved) => onZoom(resolved as PointerScrollEvent),
      );
    },
    child: child,
  );
}

/// Whether the modifier that turns a drag into a pan is down right now.
///
/// Space rather than a plain left-drag, decided by #10. §12.6's rule — *a wide
/// thing must scroll and say so* — is why the scrollbars stay and why the drag
/// drives their offsets rather than a transform of its own; reserving plain
/// left-drag is what leaves room for a marquee or a time brush later without
/// having to take panning back off it first.
bool get ganttPanModifierHeld =>
    HardwareKeyboard.instance.logicalKeysPressed.contains(
      LogicalKeyboardKey.space,
    );

/// Drag the chart to move it, without the window position becoming a second
/// piece of state (#10).
///
/// **It drives the two `ScrollController`s rather than a transform**, so the
/// scroll offset stays the single source of truth for where the window is —
/// which is what `gantt_layout.dart`'s ticks, zoom bounds and hit testing are
/// all derived from. The bars keep saying how much run is off each edge, so
/// §12.6's objection to drag-to-pan does not apply: this is a second way to
/// move the same offset, not a replacement for the first.
///
/// Middle-button always pans; left-button pans only while space is held. Both
/// go through `Listener` rather than a `GestureDetector`, because a pan must
/// not enter the arena against the tap that selects an order.
class GanttDragPan extends StatefulWidget {
  const GanttDragPan({
    super.key,
    required this.across,
    required this.down,
    required this.child,
  });

  final ScrollController across;
  final ScrollController down;
  final Widget child;

  @override
  State<GanttDragPan> createState() => _GanttDragPanState();
}

class _GanttDragPanState extends State<GanttDragPan> {
  /// The pointer currently panning, so a second button pressed mid-drag cannot
  /// start a second pan against the same controllers.
  int? _pointer;
  Offset _last = Offset.zero;

  /// Mirrored into state only to choose the cursor — every decision that acts
  /// on the modifier reads [ganttPanModifierHeld] live.
  bool _modifier = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Never handles the event — it only watches for space going up or down, and
  /// swallowing it would take the key away from anything else that wants it.
  bool _onKey(KeyEvent event) {
    final held = ganttPanModifierHeld;
    if (held != _modifier && mounted) setState(() => _modifier = held);
    return false;
  }

  void _scrollBy(ScrollController controller, double delta) {
    if (!controller.hasClients || delta == 0) return;
    final position = controller.position;
    controller.jumpTo(
      (position.pixels - delta).clamp(0.0, position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: _pointer != null
        ? SystemMouseCursors.grabbing
        : _modifier
        ? SystemMouseCursors.grab
        : MouseCursor.defer,
    child: Listener(
      onPointerDown: (event) {
        if (_pointer != null) return;
        final middle = event.buttons & kMiddleMouseButton != 0;
        final spaceLeft =
            event.buttons & kPrimaryMouseButton != 0 && ganttPanModifierHeld;
        if (!middle && !spaceLeft) return;
        setState(() {
          _pointer = event.pointer;
          _last = event.position;
        });
      },
      onPointerMove: (event) {
        if (event.pointer != _pointer) return;
        final delta = event.position - _last;
        _last = event.position;
        // Dragging the content left moves the window right, which is what
        // grabbing a chart and pulling it means everywhere else.
        _scrollBy(widget.across, delta.dx);
        _scrollBy(widget.down, delta.dy);
      },
      onPointerUp: (event) => _release(event.pointer),
      onPointerCancel: (event) => _release(event.pointer),
      child: widget.child,
    ),
  );

  void _release(int pointer) {
    if (pointer != _pointer) return;
    setState(() => _pointer = null);
  }
}
