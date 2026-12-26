import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import 'sidebar_collapsed.dart';
import 'sidebar_width.dart';
import 'tokens.dart';

/// The sidebar's right edge, which is dragged to make it wider or narrower
/// (DESIGN.md §12.1). Nothing while the sidebar is collapsed.
///
/// A double-click goes back to the width it came with, and with the keyboard on
/// it the left and right arrows move it.
class SidebarEdge extends ConsumerStatefulWidget {
  const SidebarEdge({super.key});

  /// How much of the edge takes the pointer: the hairline and what is left of
  /// it, which is less than the sidebar's own margin, so no row loses any.
  static const grip = Space.sm;

  /// How far one press of an arrow moves it.
  static const step = 16.0;

  @override
  ConsumerState<SidebarEdge> createState() => _SidebarEdgeState();
}

class _SidebarEdgeState extends ConsumerState<SidebarEdge> {
  bool _hovered = false;
  bool _dragging = false;
  bool _focused = false;

  /// Where the pointer has taken the edge, past the limits as well: one that
  /// comes back from beyond them picks the edge up where it left it.
  double _pulled = 0;

  SidebarWidth get _width => ref.read(sidebarWidthProvider.notifier);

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

  static String _said(double width) => '${width.round()} px';

  @override
  Widget build(BuildContext context) {
    if (ref.watch(sidebarCollapsedProvider)) return const SizedBox.shrink();
    ref.watch(sidebarWidthProvider);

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
        onKeyEvent: _onKey,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            // From where it was pressed, so the edge stays under the pointer.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (_) => setState(() {
              _dragging = true;
              _pulled = _shown;
            }),
            onHorizontalDragUpdate: (details) =>
                _follow(_pulled += details.delta.dx),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              _width.keep();
            },
            onDoubleTap: () => _width.choose(SidebarWidth.standard),
            child: SizedBox(
              width: SidebarEdge.grip,
              child: _hovered || _dragging || _focused
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: VerticalDivider(
                        width: 2,
                        thickness: 2,
                        color: Palette.of(Theme.of(context).brightness).focus,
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
