import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/presentation/order_squares.dart';
import 'package:flutter_test/flutter_test.dart';

/// How many squares a run gets, and what each stands for (DESIGN.md §8.1.3).
void main() {
  OrderSquares of(int orders, int onTime) => OrderSquares.of(
    RunMetrics(
      orders: orders,
      delivered: orders,
      onTime: onTime,
      emptySlots: 0,
      averageFloat: null,
      averageLeadTime: null,
      theoreticalLeadTime: null,
      parts: const [],
      workcenters: const [],
    ),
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
      final squares = of(orders, onTime);
      expect(squares.ordersEach, each);
      expect(squares.onTime, filled);
      expect(squares.late, outlined);
    });
  }
}
