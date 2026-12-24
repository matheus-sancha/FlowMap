import 'package:flowmap/src/common/result_table.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sorting rule, as the parts of it that are arithmetic (#10).
///
/// **More is testable than it looks.** Phase 4 is an interaction round, but
/// which rows come out in which order is a fact, not a feel — and the two
/// mistakes worth catching are both assertable: a second column inheriting the
/// previous column's direction, and a column with no key silently sorting by
/// something.
void main() {
  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: SizedBox(width: 600, height: 400, child: child)),
  );

  /// Three workcenters, deliberately not in any column's order, so no assertion
  /// below can pass by accident on the order they were handed in.
  const rows = [
    (name: 'HBM-06', queue: 30, visits: 1),
    (name: 'DBR-02', queue: 10, visits: 3),
    (name: 'HTR-02', queue: 20, visits: 2),
  ];

  List<String> namesOn(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((t) => rows.any((r) => r.name == t))
      .toList();

  Widget table({int initialColumn = 0, bool initialAscending = true}) =>
      SortableResultTable<({String name, int queue, int visits})>(
        initialColumn: initialColumn,
        initialAscending: initialAscending,
        columns: const [
          ResultColumn(label: 'Workcenter', width: 140),
          ResultColumn(label: 'Queue', width: 100),
          // The column with no key: a heading that must never sort.
          ResultColumn(label: 'Notes', width: 100),
        ],
        rows: rows,
        sortKeyOf: (row, column) => switch (column) {
          0 => row.name,
          1 => row.queue,
          _ => null,
        },
        cellAt: (row, column) => switch (column) {
          0 => Text(row.name),
          1 => Text('${row.queue}'),
          _ => const Text('—'),
        },
      );

  testWidgets('it arrives on the column and direction it was given', (
    tester,
  ) async {
    // The point of `initialColumn`: a table looks on arrival exactly as it did
    // before it could sort at all, which for the queue ranking is the order
    // `metrics.workcenters` already computed.
    await tester.pumpWidget(
      host(table(initialColumn: 1, initialAscending: false)),
    );
    expect(namesOn(tester), ['HBM-06', 'HTR-02', 'DBR-02']);
  });

  testWidgets('rows that tie keep the order they arrived in', (tester) async {
    // Forty, because `List.sort` happens to be stable on a short list and stops
    // being so past thirty-two: with three rows this passes whatever is written.
    // Most of them tie, as the idle workcenters of a big plant do.
    final many = [
      for (var i = 0; i < 40; i++) (name: 'W${100 + i}', queue: i < 3 ? 9 : 0),
    ];
    await tester.pumpWidget(
      host(
        SingleChildScrollView(
          child: SortableResultTable<({String name, int queue})>(
            initialColumn: 1,
            initialAscending: false,
            maxHeight: null,
            columns: const [
              ResultColumn(label: 'Workcenter', width: 140),
              ResultColumn(label: 'Queue', width: 100),
            ],
            rows: many,
            sortKeyOf: (row, column) => column == 0 ? row.name : row.queue,
            cellAt: (row, column) =>
                Text(column == 0 ? row.name : '${row.queue}'),
          ),
        ),
      ),
    );

    expect(
      tester
          .widgetList<Text>(find.textContaining('W1', skipOffstage: false))
          .map((t) => t.data),
      many.map((row) => row.name),
    );
  });

  testWidgets('pressing the same heading twice reverses it', (tester) async {
    await tester.pumpWidget(host(table()));
    expect(namesOn(tester), ['DBR-02', 'HBM-06', 'HTR-02']);

    await tester.tap(find.text('Workcenter'));
    await tester.pumpAndSettle();
    expect(namesOn(tester), ['HTR-02', 'HBM-06', 'DBR-02']);
  });

  testWidgets('a new column starts ascending rather than inheriting', (
    tester,
  ) async {
    // **The one that fails silently.** A new column inheriting the previous
    // one's direction sorts it the way the reader did not ask for, and the
    // *second* press is the one that looks like it worked — so the arrow and
    // the rows agree throughout and the table is simply wrong on first press.
    await tester.pumpWidget(host(table()));
    await tester.tap(find.text('Workcenter'));
    await tester.pumpAndSettle();
    expect(namesOn(tester), ['HTR-02', 'HBM-06', 'DBR-02'], reason: 'descending');

    await tester.tap(find.text('Queue'));
    await tester.pumpAndSettle();
    expect(
      namesOn(tester),
      ['DBR-02', 'HTR-02', 'HBM-06'],
      reason: 'Queue ascending, not descending inherited from Workcenter',
    );
  });

  testWidgets('a column with no sort key does not sort, and shows no arrow', (
    tester,
  ) async {
    await tester.pumpWidget(host(table(initialColumn: 1)));
    final before = namesOn(tester);

    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();

    expect(
      namesOn(tester),
      before,
      reason: 'a heading that sorts nothing must not reorder the rows',
    );
    // And the arrow stayed on the column that is actually sorted.
    expect(find.byIcon(Icons.arrow_upward), findsOne);
  });

  group('a sort is by a column, not by a position (#98)', () {
    /// The same three rows with the columns [shown], each labelled by [label].
    /// Queue and visits rank them oppositely, and neither is the order they
    /// arrive in.
    Widget changing(
      List<String> shown, {
      bool withIds = true,
      String Function(String id)? label,
    }) => SortableResultTable<Map<String, int>>(
      columns: [
        for (final id in shown)
          ResultColumn(
            id: withIds ? id : null,
            label: label?.call(id) ?? id,
            width: 100,
          ),
      ],
      rows: const [
        {'row': 1, 'queue': 30, 'visits': 1},
        {'row': 2, 'queue': 10, 'visits': 3},
        {'row': 3, 'queue': 20, 'visits': 2},
      ],
      sortKeyOf: (row, column) => row[shown[column]],
      cellAt: (row, column) =>
          Text(shown[column] == 'row' ? 'R${row['row']}' : '-'),
    );

    List<String> order(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.textContaining('R')))
        text.data!,
    ];

    final arrow = find.byType(Icon);

    testWidgets('it follows its column when one before it goes', (
      tester,
    ) async {
      await tester.pumpWidget(host(changing(['row', 'queue', 'visits'])));
      await tester.tap(find.text('visits'));
      await tester.pumpAndSettle();
      expect(order(tester), ['R1', 'R3', 'R2']);

      await tester.pumpWidget(host(changing(['row', 'visits'])));
      expect(order(tester), ['R1', 'R3', 'R2']);

      // And the heading still turns it round, where it now stands.
      await tester.tap(find.text('visits'));
      await tester.pumpAndSettle();
      expect(order(tester), ['R2', 'R3', 'R1']);
      expect(tester.widget<Icon>(arrow).icon, Icons.arrow_downward);
    });

    testWidgets('while its column is gone, the rows are as they arrived', (
      tester,
    ) async {
      await tester.pumpWidget(host(changing(['row', 'queue', 'visits'])));
      await tester.tap(find.text('queue'));
      await tester.pumpAndSettle();
      expect(order(tester), ['R2', 'R3', 'R1']);

      await tester.pumpWidget(host(changing(['row', 'visits'])));
      expect(order(tester), ['R1', 'R2', 'R3']);
      expect(arrow, findsNothing);

      await tester.pumpWidget(host(changing(['row', 'queue', 'visits'])));
      expect(order(tester), ['R2', 'R3', 'R1']);
      expect(arrow, findsOne);
    });

    for (final withIds in [true, false]) {
      testWidgets('new labels leave the sort alone, '
          '${withIds ? 'with' : 'without'} ids', (tester) async {
        // What changing the language does to a table that is on screen.
        const shown = ['row', 'queue', 'visits'];
        await tester.pumpWidget(host(changing(shown, withIds: withIds)));
        await tester.tap(find.text('visits'));
        await tester.pumpAndSettle();
        expect(order(tester), ['R1', 'R3', 'R2']);

        await tester.pumpWidget(
          host(changing(shown, withIds: withIds, label: (id) => '$id-es')),
        );
        expect(find.text('visits-es'), findsOne);
        expect(order(tester), ['R1', 'R3', 'R2']);
        expect(arrow, findsOne);
      });
    }
  });

  testWidgets('an empty table does not sort and does not throw', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SortableResultTable<int>(
          columns: const [ResultColumn(label: 'Only', width: 100)],
          rows: const [],
          sortKeyOf: (row, column) => row,
          cellAt: (row, column) => Text('$row'),
        ),
      ),
    );

    // `sortKeyOf` is probed against the first row to decide whether a column
    // sorts, and there is no first row — so this is the path that would throw.
    await tester.tap(find.text('Only'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(Icon), findsNothing);
  });
}
