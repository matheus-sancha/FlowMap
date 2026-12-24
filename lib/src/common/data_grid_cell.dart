import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/tokens.dart';
import 'data_grid_column.dart';

/// One field of a `DataGrid`: it holds what is being typed and hands the grid the
/// rest, which is the focus, the commit and the move to the next cell.
class DataGridCell extends StatefulWidget {
  const DataGridCell({
    super.key,
    required this.value,
    required this.spec,
    required this.error,
    required this.onRegister,
    required this.onUnregister,
    required this.onFocused,
    required this.onCommit,
    required this.onMove,
  });

  final String value;
  final DataGridColumn spec;
  final String? Function(String raw) error;
  final void Function(FocusNode node) onRegister;
  final void Function(FocusNode node) onUnregister;
  final VoidCallback onFocused;
  final ValueChanged<String> onCommit;
  final void Function(int deltaRow, int deltaColumn) onMove;

  @override
  State<DataGridCell> createState() => _DataGridCellState();
}

class _DataGridCellState extends State<DataGridCell> {
  late final _controller = TextEditingController(text: widget.value);
  late final _focus = FocusNode()..addListener(_onFocusChanged);
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.onRegister(_focus);
  }

  @override
  void didUpdateWidget(DataGridCell old) {
    super.didUpdateWidget(old);
    // A value that changed underneath — a paste, an undo, a recomputed total —
    // is adopted, but never while the user is typing into this cell.
    if (!_focus.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
      _error = null;
    }
  }

  @override
  void dispose() {
    widget.onUnregister(_focus);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) {
      widget.onFocused();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    } else {
      _commit();
    }
  }

  /// Writes the cell through, unless it cannot be read.
  ///
  /// Whether Left has no caret left to move, and so should leave the cell.
  ///
  /// **A range selection is never at an edge**, in either direction: Left with
  /// `1250` selected collapses the selection the way every text field does, and
  /// a cell that jumped away instead would make selecting a value the one thing
  /// you cannot then arrow out of.
  ///
  /// An offset of -1 is a field that has focus but has never placed a caret —
  /// which is exactly the freshly-arrived-at cell — and that counts as both
  /// edges, so arrowing across an untouched row does not stall on every cell.
  bool get _caretAtStart {
    final selection = _controller.selection;
    if (!selection.isCollapsed) return false;
    return selection.baseOffset <= 0;
  }

  bool get _caretAtEnd {
    final selection = _controller.selection;
    if (!selection.isCollapsed) return false;
    final offset = selection.baseOffset;
    return offset < 0 || offset >= _controller.text.length;
  }

  /// An unreadable cell keeps its text and its error rather than snapping back
  /// to the stored value: the user typed something, and hiding it leaves them
  /// with no idea what was rejected.
  void _commit() {
    final raw = _controller.text;
    if (raw == widget.value) return;
    if (widget.error(raw) != null) return;
    widget.onCommit(raw);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Focus(
        // Handled here rather than through the traversal policy: inside a text
        // field the arrow keys belong to the caret, so Enter moves down and Tab
        // moves across — the two a spreadsheet user already presses.
        //
        // **The arrows now move too, but only once the caret cannot** (#10).
        // The rule above is still true and is what shapes this: Left in the
        // middle of `1250` moves the caret and Left again at offset 0 moves to
        // the previous cell, so nothing is taken away from editing and there is
        // no mode to be in. Up and Down have no caret to move in a single-line
        // field, so they always change row.
        //
        // *Rejected: the true spreadsheet model* — arrows always move, typing
        // or F2 enters an edit mode. It is what Excel does and this data arrives
        // by pasting out of Excel, but it means cells stop being always-live
        // fields and the grid grows a selected-versus-editing state to show.
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final shift = HardwareKeyboard.instance.isShiftPressed;
          switch (event.logicalKey) {
            case LogicalKeyboardKey.enter:
            case LogicalKeyboardKey.numpadEnter:
              _commit();
              widget.onMove(shift ? -1 : 1, 0);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.tab:
              _commit();
              widget.onMove(0, shift ? -1 : 1);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowUp:
              _commit();
              widget.onMove(-1, 0);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowDown:
              _commit();
              widget.onMove(1, 0);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowLeft:
              if (!_caretAtStart) return KeyEventResult.ignored;
              _commit();
              widget.onMove(0, -1);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowRight:
              if (!_caretAtEnd) return KeyEventResult.ignored;
              _commit();
              widget.onMove(0, 1);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.escape:
              _controller.text = widget.value;
              setState(() => _error = null);
              return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          enabled: !widget.spec.readOnly,
          // **Centred, like the heading over it** (§8.3, revised on the
          // 2026-08-29 drive). The first pass centred only the headings and
          // kept `end` for numeric cells, on the argument that a right edge is
          // what lets a column of percentages be scanned. Driven, the split
          // read as a misalignment rather than as a convention — a centred
          // heading over a right-aligned value looks like a mistake in a grid
          // whose columns are narrow and whose values are short. The field
          // asked for both, and driving beats reasoning (§2.0).
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 10,
            ),
            errorText: null,
            errorStyle: const TextStyle(height: 0),
            enabledBorder: error == null
                ? null
                : OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    borderSide: BorderSide(color: theme.colorScheme.error),
                  ),
            focusedBorder: error == null
                ? null
                : OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    borderSide: BorderSide(
                      color: theme.colorScheme.error,
                      width: 2,
                    ),
                  ),
          ),
          onChanged: (raw) {
            final next = widget.error(raw);
            if (next != _error) setState(() => _error = next);
          },
        ),
      ),
    );
  }
}
