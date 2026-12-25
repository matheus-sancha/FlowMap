import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/presentation/order_squares.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// How many squares a run gets, and what each stands for (DESIGN.md §8.1.3).
void main() {
  RunMetrics metrics(int orders, int onTime) => RunMetrics(
    orders: orders,
    delivered: orders,
    onTime: onTime,
    emptySlots: 0,
    averageFloat: null,
    averageLeadTime: null,
    theoreticalLeadTime: null,
    parts: const [],
    workcenters: const [],
  );

  for (final (orders, onTime, each, filled, outlined) in [
    (4, 3, 1, 3, 1),
    (500, 311, 1, 311, 189),
    (501, 300, 2, 150, 101),
    (2000, 1200, 4, 300, 200),
    // One order is never rounded away, on either side.
    (2000, 1999, 4, 500, 1),
    (2000, 1, 4, 1, 500),
    (2000, 2000, 4, 500, 0),
  ]) {
    test('$onTime of $orders on time', () {
      final squares = OrderSquares.of(metrics(orders, onTime));
      expect(squares.ordersEach, each);
      expect(squares.onTime, filled);
      expect(squares.late, outlined);
    });
  }

  for (final (orders, scale) in [
    (500, 'One square is one order.'),
    (2000, 'One square is 4 orders.'),
  ]) {
    testWidgets('the legend of $orders orders says "$scale"', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Material(
            child: OrderSquaresBlock(metrics: metrics(orders, 300)),
          ),
        ),
      );
      expect(find.text(scale), findsOneWidget);
      // The two counts beside it stay orders, whatever a square stands for.
      expect(find.text('On time, 300 orders'), findsOneWidget);
      expect(find.text('Late, ${orders - 300} orders'), findsOneWidget);
    });
  }
}
