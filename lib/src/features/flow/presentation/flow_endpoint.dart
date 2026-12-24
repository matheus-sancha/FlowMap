import 'package:material_ui/material_ui.dart';

import '../../../common/help_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/flow_layout.dart';
import 'vsm_symbols.dart';

/// Supplier and customer: the same factory symbol, told apart by position.
///
/// One writer for both, so the field the caller does not name keeps its value
/// rather than being nulled by an update that was not about it.
///
/// **The tap owns both the name and the end stock** (§7.3). The stock could
/// have hung its own affordance on the canvas, and that was rejected: it would
/// have to be drawn on every map, including the ones that have never counted an
/// end pile, and §5.2's rule is that the map draws decisions rather than
/// defaults. The endpoint is already there and already clickable, so an
/// uncounted end costs nothing on screen and is still one click away.
class FlowEndpoint extends StatelessWidget {
  const FlowEndpoint({
    super.key,
    required this.rect,
    required this.detail,
    required this.label,
    required this.title,
    required this.stock,
    required this.onCommit,
  });

  final Rect rect;
  final FlowDetail detail;
  final String label;

  /// What this end of the flow is called in the dialog's heading — the pile is
  /// raw material at one end and finished goods at the other, and a dialog
  /// headed `Supplier` would not say which figure is being typed.
  final String title;

  /// Pieces standing at this end, or null where nobody has counted (§7.3).
  final int? stock;

  /// Naming the real supplier and customer is the whole point of the name
  /// fields (§16.2): they were stored and drawn from M2, and until the round
  /// that added this nothing could write them.
  ///
  /// Both values go back together because the dialog sets both — sending only
  /// the one that changed is the shape of bug the endpoint writer already
  /// carries a comment about.
  final void Function({required String? name, required int? stock}) onCommit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Positioned(
      // As far as the map's margin on either side, because the longest name in
      // the three languages is wider than the factory.
      left: rect.left - FlowMetrics.marginLeft,
      top: rect.top,
      width: rect.width + FlowMetrics.marginLeft * 2,
      height: rect.height + FlowMetrics.endpointLabelHeight,
      child: Tooltip(
        message: l10n.flowEndpointRename,
        child: InkWell(
          onTap: () async {
            final result = await showDialog<({String? name, int? stock})>(
              context: context,
              builder: (context) =>
                  _EndpointDialog(title: title, name: label, stock: stock),
            );
            // An emptied name puts the default back, rather than leaving a
            // blank factory nobody can click.
            if (result != null) {
              onCommit(
                name: (result.name?.trim().isEmpty ?? true)
                    ? null
                    : result.name!.trim(),
                stock: result.stock,
              );
            }
          },
          child: Column(
            children: [
              SizedBox(
                width: rect.width,
                height: rect.height,
                child: CustomPaint(
                  painter: _FactoryPainter(
                    color: theme.colorScheme.onSurface,
                    detail: detail,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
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

/// What one end of the flow is called, and what is standing there (§7.3).
///
/// Two fields rather than two dialogs, because they are one question — *what is
/// at this end of the line* — and because `updateStudy` writes a study rather
/// than a field, so two dialogs would be two write paths into one row (§12.6).
class _EndpointDialog extends StatefulWidget {
  const _EndpointDialog({
    required this.title,
    required this.name,
    required this.stock,
  });

  final String title;
  final String name;
  final int? stock;

  @override
  State<_EndpointDialog> createState() => _EndpointDialogState();
}

class _EndpointDialogState extends State<_EndpointDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _stock = TextEditingController(
    text: widget.stock == null ? '' : '${widget.stock}',
  );

  /// Set once the field has been typed into badly, so the error appears on the
  /// second keystroke rather than greeting an empty dialog.
  String? _stockError;

  @override
  void dispose() {
    _name.dispose();
    _stock.dispose();
    super.dispose();
  }

  /// Blank is a real answer — *nobody has counted* — and is not the same as
  /// zero, which is *someone looked and there is none*. Only the second draws a
  /// triangle and charges the lead time (§7.3).
  ({bool ok, int? value}) _readStock() {
    final text = _stock.text.trim();
    if (text.isEmpty) return (ok: true, value: null);
    final value = int.tryParse(text);
    if (value == null || value < 0) return (ok: false, value: null);
    return (ok: true, value: value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.fieldName),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _stock,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.flowEndStockQuantity,
              hintText: l10n.flowEndStockNone,
              errorText: _stockError,
              suffixIcon: helpIcon(context, l10n.flowEndStockHelp),
            ),
            onChanged: (_) {
              if (_stockError == null) return;
              setState(
                () => _stockError = _readStock().ok
                    ? null
                    : l10n.validationNumber,
              );
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            final stock = _readStock();
            if (!stock.ok) {
              setState(() => _stockError = l10n.validationNumber);
              return;
            }
            Navigator.of(context).pop((name: _name.text, stock: stock.value));
          },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

class _FactoryPainter extends CustomPainter {
  const _FactoryPainter({required this.color, required this.detail});

  final Color color;
  final FlowDetail detail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      VsmSymbols.factory(Offset.zero & size),
      Paint()
        ..color = color
        ..strokeWidth = 1.2 * detail.symbolScale
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_FactoryPainter old) =>
      old.color != color || old.detail != detail;
}
