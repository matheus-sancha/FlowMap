import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/demand/application/demand_providers.dart';
import 'package:flowmap/src/features/demand/application/demand_table.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which lot the map costs a box for, when nobody has typed one (§7.6).
void main() {
  test('the most common batch wins, not the first and not the mean', () {
    // A part ordered in tens with one sample of one should read ten: the map is
    // stating what a workcenter is usually occupied for, and a mean would state a
    // lot nobody orders.
    expect(modalBatchSize([10, 10, 1, 10]), 10);
    expect(modalBatchSize([1, 10, 10]), 10);
  });

  test('a tie breaks to the larger lot', () {
    // The more conservative statement of what a workcenter is occupied for.
    expect(modalBatchSize([4, 9]), 9);
  });

  test('no orders is one piece, and so is a nonsense lot', () {
    // One piece is the only honest answer with nothing to read, and it is what
    // the flow equivalent uses anyway.
    expect(modalBatchSize(const []), 1);
    expect(modalBatchSize([0, -3]), 1);
  });

  test('stock is counted in the study\'s own lots, whatever is on screen', () async {
    // PN-1015 is made in threes and most of the line in tens: 24 pieces in four
    // orders, six to an order. The pile in front of a machine holds them all, so
    // how long it lasts is not the selected part's question (§5.5), nor one about
    // a lot somebody is trying out.
    final now = DateTime(2026, 8);
    final container = ProviderContainer(
      overrides: [
        demandTableProvider('s').overrideWithValue(
          DemandTable(
            parts: [
              DemandPart(
                id: 'p1',
                studyId: 's',
                partNumber: 'PN-1015',
                createdAt: now,
                updatedAt: now,
              ),
            ],
            columns: const [],
            times: const {},
          ),
        ),
        demandOrdersProvider('s').overrideWith(
          (ref) => Stream.value([
            for (final (i, (part, batch)) in const [
              ('p1', 3),
              ('p2', 10),
              ('p2', 10),
              ('p2', 1),
            ].indexed)
              DemandOrder(
                id: 'o$i',
                studyId: 's',
                partId: part,
                sequence: i,
                batchSize: batch,
                needDate: now,
                createdAt: now,
                updatedAt: now,
              ),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(flowDataSourceSelectionProvider('s'), (_, _) {})
      ..listen(flowBatchOverrideProvider('s'), (_, _) {})
      ..listen(flowDemandProvider('s'), (_, _) {});
    await container.read(demandOrdersProvider('s').future);
    (int box, double stock) batches(FlowDataSource source) {
      container
          .read(flowDataSourceSelectionProvider('s').notifier)
          .select(source);
      final demand = container.read(flowDemandProvider('s'));
      return (demand.batchSize, demand.stockBatchSize);
    }

    expect(batches(FlowDataSource.flowEquivalent), (1, 6));
    expect(batches(FlowDataSource.singlePart), (3, 6));
    expect(batches(FlowDataSource.weightedVariants), (10, 6));

    container.read(flowBatchOverrideProvider('s').notifier).set(5);
    expect(batches(FlowDataSource.singlePart), (5, 6));
    expect(batches(FlowDataSource.weightedVariants), (5, 6));
  });

  test('a demand table still loading does not change the days of stock', () {
    final container = ProviderContainer(
      overrides: [
        demandTableProvider('s').overrideWithValue(null),
        averageBatchSizeProvider('s').overrideWithValue(10),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(flowDataSourceSelectionProvider('s'), (_, _) {})
      ..read(
        flowDataSourceSelectionProvider('s').notifier,
      ).select(FlowDataSource.singlePart);

    expect(container.read(flowDemandProvider('s')).stockBatchSize, 10);
  });
}
