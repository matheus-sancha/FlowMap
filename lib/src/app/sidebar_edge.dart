import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import 'sidebar_collapsed.dart';
import 'sidebar_entry.dart';
import 'sidebar_width.dart';
import 'tokens.dart';

/// The sidebar's right edge, which is dragged to make it wider or narrower
/// (DESIGN.md §12.1). Nothing while the sidebar is collapsed.
///
/// A double-click goes back to the width it came with, and with the keyboard on
/// it the left and right arrows move it.
class SidebarEdge extends ConsumerWidget {
  const SidebarEdge({super.key, required this.focusNode});

  /// How much of the edge takes the pointer: the hairline and what is left of
  /// it, which is less than the sidebar's own margin, so no row loses any.
  static const grip = Space.sm;

  /// How far one press of an arrow moves it.
  static const step = 16.0;

  /// How far a press may wander and still be one click of a double-click.
  static const wobble = 6.0;

  /// What can drag it: all there is to press with. A touchpad's two-finger scroll
  /// comes as a drag too, and one down the screen always goes a little sideways.
  static final _devices = PointerDeviceKind.values.toSet()
    ..remove(PointerDeviceKind.trackpad);

  /// The shell's, which has [SidebarTraversal] go past it.
  final FocusNode focusNode;

  /// **The edge goes when the sidebar collapses, and all it knew with it.** The
  /// pointer and the keyboard say nothing when what they were on is taken away,
  /// so one that outlived the collapse would come back still lit.
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(sidebarCollapsedProvider)
      ? const SizedBox.shrink()
      : _Edge(focusNode: focusNode);
}

/// The order of the focus inside the sidebar, whose arrows go past its edge to
/// the screen, as they did before it had one.
///
/// The edge is as tall as the window and the nearest thing to the right of every
/// row. An arrow would stop on it, and the next would move it: resizing the
/// sidebar for a reader on the way to the screen. Tab still comes to it.
class SidebarTraversal extends ReadingOrderTraversalPolicy {
  SidebarTraversal(this.edge);

  final FocusNode edge;

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    edge.skipTraversal = true;
    try {
      return super.inDirection(currentNode, direction);
    } finally {
      edge.skipTraversal = false;
    }
  }
}

class _Edge extends ConsumerStatefulWidget {
  const _Edge({required this.focusNode});

  final FocusNode focusNode;

  @override
  ConsumerState<_Edge> createState() => _EdgeState();
}

class _EdgeState extends ConsumerState<_Edge> {
  bool _hovered = false;
  bool _dragging = false;
  bool _focused = false;

  /// Where the pointer has taken the edge, past the limits as well: one that
  /// comes back from beyond them picks the edge up where it left it.
  double _pulled = 0;

  /// Whether the press under way has moved the edge.
  bool _moved = false;

  /// Where the press under way began, while it may still be a click.
  Offset? _clickedAt;

  /// Runs from the end of a click for as long as another makes it a double one.
  Timer? _again;

  /// Whether the press under way came in that time.
  bool _second = false;

  /// Read once, for [dispose], which can read no provider.
  late final SidebarWidth _width;

  @override
  void initState() {
    super.initState();
    _width = ref.read(sidebarWidthProvider.notifier);
  }

  @override
  void dispose() {
    _again?.cancel();
    // Collapsed with the button still down: where it was dragged to is where it
    // is, and nothing else will say that the drag is over.
    if (_dragging && _moved) _width.keep();
    super.dispose();
  }

  double get _window => MediaQuery.sizeOf(context).width;

  double get _shown =>
      SidebarWidth.shownIn(_window, ref.read(sidebarWidthProvider));

  double _allowed(double width) =>
      width.clamp(SidebarWidth.minimum, SidebarWidth.maximumIn(_window));

  /// Whether the edge moves on the way to [width].
  ///
  /// **One that is held by a small window does not**, and then the wider choice
  /// it stands for is left alone.
  bool _follow(double width) {
    final to = _allowed(width);
    if (to == _shown) return false;
    _width.follow(to);
    return true;
  }

  void _step(double by) {
    if (_follow(_shown + by)) _width.keep();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -SidebarEdge.step,
      LogicalKeyboardKey.arrowRight => SidebarEdge.step,
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    if (event is! KeyUpEvent) _step(by);
    return KeyEventResult.handled;
  }

  // **A drag begins with the press, not after some movement**, so a double-click
  // is counted here: a recognizer of its own would lose to the drag as soon as
  // the hand was not quite still.
  void _press(DragStartDetails details) {
    _second = _again?.isActive ?? false;
    _again?.cancel();
    _clickedAt = details.localPosition;
    _pulled = _shown;
    _moved = false;
    setState(() => _dragging = true);
  }

  void _pull(DragUpdateDetails details) {
    if (_clickedAt case final from?
        when (details.localPosition - from).distance > SidebarEdge.wobble) {
      _clickedAt = null;
    }
    if (_follow(_pulled += details.delta.dx)) _moved = true;
  }

  void _release(DragEndDetails details) {
    setState(() => _dragging = false);
    final click = _clickedAt != null;
    if (click && _second) {
      _width.choose(SidebarWidth.standard);
      return;
    }
    if (_moved) _width.keep();
    if (click) _again = Timer(kDoubleTapTimeout, () {});
  }

  static String _said(double width) => '${width.round()} px';

  @override
  Widget build(BuildContext context) {
    ref.watch(sidebarWidthProvider);
    // The sidebar's own, along one edge.
    final line = SidebarEntry.focusRing(context);

    return Semantics(
      container: true,
      slider: true,
      label: AppLocalizations.of(context).sidebarWidth,
      value: _said(_shown),
      increasedValue: _said(_allowed(_shown + SidebarEdge.step)),
      decreasedValue: _said(_allowed(_shown - SidebarEdge.step)),
      onIncrease: () => _step(SidebarEdge.step),
      onDecrease: () => _step(-SidebarEdge.step),
      child: Focus(
        focusNode: widget.focusNode,
        onKeyEvent: _onKey,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            supportedDevices: SidebarEdge._devices,
            // From where it was pressed, so the edge stays under the pointer.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: _press,
            onHorizontalDragUpdate: _pull,
            onHorizontalDragEnd: _release,
            child: SizedBox(
              width: SidebarEdge.grip,
              child: _hovered || _dragging || _focused
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: VerticalDivider(
                        width: line.width,
                        thickness: line.width,
                        color: line.color,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
