import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_metrics.dart';

/// How a run's orders are shared out over squares: one each, or a fixed number
/// each once there are more than [most] (DESIGN.md §8.1.3).
class OrderSquares {
  const OrderSquares({
    required this.onTime,
    required this.late,
    required this.ordersEach,
  });

  /// **Each half is rounded up on its own**, so that one late order in a
  /// thousand still has a square. The last square of a half can therefore stand
  /// for fewer orders than the rest.
  factory OrderSquares.of(RunMetrics metrics) {
    final each = math.max(1, (metrics.orders / most).ceil());
    return OrderSquares(
      onTime: (metrics.onTime / each).ceil(),
      late: ((metrics.orders - metrics.onTime) / each).ceil(),
      ordersEach: each,
    );
  }

  /// The most orders that get a square each.
  static const most = 500;

  /// Squares, not orders.
  final int onTime;
  final int late;

  final int ordersEach;

  int get length => onTime + late;
}

/// The squares themselves and what they mean, as wide as they need or as there
/// is room for.
class OrderSquaresBlock extends StatelessWidget {
  const OrderSquaresBlock({super.key, required this.metrics});

  final RunMetrics metrics;

  /// Fifty squares to a row.
  static const _maxWidth =
      50 * OrderSquaresPainter.step - OrderSquaresPainter.gap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final squares = OrderSquares.of(metrics);
    final late = metrics.orders - metrics.onTime;
    final status = FlowStatus.of(context);

    OrderSquaresPainter painter(OrderSquares squares, int columns) =>
        OrderSquaresPainter(
          squares: squares,
          columns: columns,
          onTime: status.good.ink,
          late: status.critical.ink,
        );

    Widget entry(OrderSquares one, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        CustomPaint(
          size: const Size.square(OrderSquaresPainter.side),
          painter: painter(one, 1),
        ),
        Flexible(child: Text(label)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.md,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = math.min(constraints.maxWidth, _maxWidth);
            final columns = OrderSquaresPainter.columnsIn(width);
            return Semantics(
              image: true,
              label: l10n.simSquares(
                '${metrics.orders}',
                '${metrics.onTime}',
                '$late',
              ),
              child: CustomPaint(
                key: orderSquaresKey,
                size: OrderSquaresPainter.sizeOf(squares.length, columns),
                painter: painter(squares, columns),
              ),
            );
          },
        ),
        DefaultTextStyle.merge(
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          child: Wrap(
            spacing: Space.xl,
            runSpacing: Space.sm,
            children: [
              entry(
                const OrderSquares(onTime: 1, late: 0, ordersEach: 1),
                l10n.simSquaresOnTime(metrics.onTime),
              ),
              entry(
                const OrderSquares(onTime: 0, late: 1, ordersEach: 1),
                l10n.simSquaresLate(late),
              ),
              Text(l10n.simSquaresScale(squares.ordersEach)),
            ],
          ),
        ),
      ],
    );
  }
}

@visibleForTesting
const orderSquaresKey = ValueKey('order-squares');

/// Filled for on time and outlined for late, so that the two are told apart
/// without the colour.
class OrderSquaresPainter extends CustomPainter {
  const OrderSquaresPainter({
    required this.squares,
    required this.columns,
    required this.onTime,
    required this.late,
  });

  static const side = 10.0;
  static const gap = 3.0;
  static const step = side + gap;
  static const _stroke = 2.0;

  final OrderSquares squares;
  final int columns;
  final Color onTime;
  final Color late;

  static int columnsIn(double width) =>
      math.max(1, ((width + gap) / step).floor());

  static Size sizeOf(int count, int columns) {
    if (count == 0) return Size.zero;
    final across = math.min(count, columns);
    final down = (count / columns).ceil();
    return Size(across * step - gap, down * step - gap);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final filled = Paint()..color = onTime;
    final outlined = Paint()
      ..color = late
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    for (var i = 0; i < squares.length; i++) {
      final square =
          Offset((i % columns) * step, (i ~/ columns) * step) &
          const Size.square(side);
      if (i < squares.onTime) {
        canvas.drawRect(square, filled);
      } else {
        // A stroke straddles the line it is drawn on.
        canvas.drawRect(square.deflate(_stroke / 2), outlined);
      }
    }
  }

  @override
  bool shouldRepaint(OrderSquaresPainter old) =>
      old.squares.onTime != squares.onTime ||
      old.squares.late != squares.late ||
      old.columns != columns ||
      old.onTime != onTime ||
      old.late != late;
}
