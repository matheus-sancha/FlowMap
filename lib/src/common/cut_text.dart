import 'package:material_ui/material_ui.dart';

/// One line of text that ends in an ellipsis where its room does, and then says
/// all of itself on hover.
///
/// **Measured, so that a line which fits has no tooltip of its own.** The names
/// of the sidebar are pointed at all day, and one that repeated each of them
/// would always be in the way.
class CutText extends StatelessWidget {
  const CutText(this.text, {super.key, this.style, this.tooltip});

  final String text;
  final TextStyle? style;

  /// The tooltip of what the line stands in, said after the line's own words:
  /// of two tooltips, one inside the other, only the inner is shown.
  final String? tooltip;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final line = Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
      final whole = TextPainter.computeMaxIntrinsicWidth(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      );
      if (whole <= constraints.maxWidth) return line;
      return Tooltip(
        message: [text, ?tooltip].join('\n'),
        // A screen reader has the whole of the line already.
        excludeFromSemantics: true,
        child: line,
      );
    },
  );
}
