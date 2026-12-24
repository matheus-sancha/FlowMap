import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/simulation/application/run_metrics.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';
import 'package:flowmap/src/features/simulation/presentation/plan_excel.dart';
import 'package:flowmap/src/common/date_input.dart';
import 'package:flowmap/src/common/xlsx.dart';
import 'package:flowmap/src/common/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// The plan as a workbook (DESIGN.md §8.5, §13).
///
/// The export is built and then **decoded again**, so these assert the cell
/// types the file actually carries rather than that a file was produced. That
/// is the whole claim §13 makes for Excel over PDF: the numbers have to be
/// arithmetic on the other side, and a date rendered as `8/3/2026` or a lead
/// time rendered as `9.1 d` is a string that sorts wrong and pivots into
/// nothing.
void main() {
  final aug1 = DateTime(2026, 8);

  const strings = PlanExcelStrings(
    runSheet: 'Run',
    unnamedStudy: 'Study',
    emptySlotReason: _reasonOf,
    takt: _taktOf,
    generated: 'FlowMap 0.1.0-test · generated 8/8/2026 10:12',
    runLabel: '8/8/2026 · mixed',
    queueTypes: ['CLAD04: Earliest need date', 'MILL02: FIFO'],
    headers: [
      'Order',
      'Part number',
      'Description',
      'Project',
      'Batch no.',
      'Batch size',
      'Need date',
      'Material date',
      'Order start',
      'Order end',
      'Takt',
      'Theoretical LT (d)',
      'Actual LT (d)',
      'Efficiency (%)',
      'Float (d)',
    ],
  );

  SimulationRunStudy study(String id, String name) => SimulationRunStudy(
    runId: 'run-1',
    studyId: id,
    name: name,
    releaseSeconds: 3600,
    startBufferDays: 0,
  );

  ProductionPlanRow planRow({
    required int sequence,
    String studyId = 'study-1',
    String partNumber = 'PN1',
    String? description = 'Body D S',
    String? project = 'Wing 7',
    String? batchNumber = 'B-001',
    int? batchSize = 4,
    DateTime? materialDate,
    DateTime? released,
    DateTime? delivered,
    Duration? theoretical = const Duration(hours: 6),
  }) => ProductionPlanRow(
    outcome: SimOrderOutcome(
      studyId: studyId,
      orderId: 'o$sequence',
      sequence: sequence,
      partId: 'part-1',
      needDate: DateTime(2026, 8, 20),
      released: released ?? DateTime(2026, 8, 3, 6, 30),
      // Thirty hours later, which is the figure that catches a duration
      // written as a clock reading.
      delivered: delivered ?? DateTime(2026, 8, 4, 12, 30),
    ),
    partNumber: partNumber,
    partDescription: description,
    customerProject: project,
    batchNumber: batchNumber,
    batchSize: batchSize,
    materialDate: materialDate ?? DateTime(2026, 8),
    theoreticalLeadTime: theoretical,
  );

  StoredRun runOf({
    required List<ProductionPlanRow> plan,
    List<SimulationRunStudy> studies = const [],
  }) {
    final result = SimRunResult(
      start: DateTime(2026, 8, 3),
      end: DateTime(2026, 8, 28),
      guard: DateTime(2027),
      steps: const [],
      orders: [for (final row in plan) row.outcome],
      emptySlots: const [],
      busyByWorkcenter: const {},
      openByWorkcenter: const {},
    );

    return StoredRun(
      id: 'run-1',
      projectId: 'project-1',
      createdAt: aug1,
      queues: const RunQueues([(name: 'CLAD04', rule: DispatchRule.fifo)]),
      studies: studies,
      result: result,
      plan: plan,
      metrics: summariseRun(
        result: result,
        partNumbers: const {'part-1': 'PN1'},
        workcenterNames: const {},
        theoreticalByOrder: const {},
      ),
    );
  }

  // Pinned rather than left to the locale, so the number-format assertions
  // below are about the export rather than about whatever machine runs them.
  const dateStyle = DateStyle(
    locale: 'en_US',
    setting: DateFormatSetting.dayMonthYear,
  );

  List<XlsxSheet> decoded(StoredRun run, {String projectName = 'H2 2026'}) =>
      readXlsx(
        writeXlsx(
          buildPlanWorkbook(
            run: run,
            projectName: projectName,
            strings: strings,
            dateStyle: dateStyle,
          ),
        ),
      );

  List<String> names(List<XlsxSheet> book) => [
    for (final sheet in book) sheet.name,
  ];

  List<XlsxValue?> row(List<XlsxSheet> book, String sheet, int index) =>
      book.singleWhere((s) => s.name == sheet).rows[index];

  String text(XlsxValue? cell) => (cell! as XlsxText).text;
  num number(XlsxValue? cell) => (cell! as XlsxNumber).value;
  DateTime date(XlsxValue? cell) => (cell! as XlsxDate).value;

  group('the sheets', () {
    test('one per study, plus the run it came from', () {
      final book = decoded(
        runOf(
          studies: [
            study('study-1', 'Célula 11B'),
            study('study-2', 'Célula 12A'),
          ],
          plan: [
            planRow(sequence: 0),
            planRow(sequence: 1, studyId: 'study-2'),
          ],
        ),
      );

      expect(names(book), ['Run', 'Célula 11B', 'Célula 12A']);
    });

    test('there is no sheet nobody asked for', () {
      // A workbook whose first tab is an empty `Sheet1` reads as a broken
      // export.
      final book = decoded(
        runOf(studies: [study('study-1', 'A')], plan: [planRow(sequence: 0)]),
      );

      expect(names(book), isNot(contains('Sheet1')));
    });

    test('a name a workbook will not take is made into one', () {
      // Excel forbids `: \ / ? * [ ]` in a sheet name and caps it at 31
      // characters. Neither is hypothetical: a study is named by the user.
      final book = decoded(
        runOf(
          studies: [
            study('study-1', 'Line 3 / Cell 11B: current state, as measured'),
          ],
          plan: [planRow(sequence: 0)],
        ),
      );

      final sheet = names(book).last;
      expect(sheet.length, lessThanOrEqualTo(31));
      expect(sheet, isNot(contains('/')));
      expect(sheet, isNot(contains(':')));
    });

    test('two studies of the same name land on two sheets', () {
      // Nothing stops a project having two studies called the same thing, and
      // a workbook cannot hold two sheets that are.
      final book = decoded(
        runOf(
          studies: [
            study('study-1', 'Current state'),
            study('study-2', 'Current state'),
          ],
          plan: [
            planRow(sequence: 0),
            planRow(sequence: 1, studyId: 'study-2'),
          ],
        ),
      );

      expect(names(book), ['Run', 'Current state', 'Current state (2)']);
    });
  });

  group('the stamp', () {
    test('names the build, the project and the run (§13)', () {
      final book = decoded(
        runOf(
          studies: [study('study-1', 'Célula 11B')],
          plan: [planRow(sequence: 0)],
        ),
      );

      expect(text(row(book, 'Run', 0).first), contains('0.1.0-test'));
      expect(text(row(book, 'Run', 1).first), 'H2 2026');
      expect(text(row(book, 'Run', 2).first), '8/8/2026 · mixed');
      // What each workcenter dispatched by, and only when they differed (§7.3):
      // without it the file says the run was not one thing without saying what
      // it was.
      expect(
        text(row(book, 'Run', 3).first),
        'CLAD04: Earliest need date',
      );
      expect(text(row(book, 'Run', 4).first), 'MILL02: FIFO');
    });

    test('maps each study to the sheet it went to', () {
      // The only place a truncated name survives in full, which is what makes
      // two long studies tellable apart in the file.
      final book = decoded(
        runOf(
          studies: [
            study('study-1', 'Line 3 / Cell 11B: current state, as measured'),
          ],
          plan: [planRow(sequence: 0)],
        ),
      );

      final mapping = row(book, 'Run', 5).map(text).toList();
      expect(mapping.first, 'Line 3 / Cell 11B: current state, as measured');
      expect(mapping[1], names(book).last);
    });
  });

  group('the rows', () {
    List<XlsxSheet> single({
      String? description = 'Body D S',
      String? project = 'Wing 7',
      String? batchNumber = 'B-001',
      int? batchSize = 4,
      Duration? theoretical = const Duration(hours: 6),
    }) => decoded(
      runOf(
        studies: [study('study-1', 'Line')],
        plan: [
          planRow(
            sequence: 0,
            description: description,
            project: project,
            batchNumber: batchNumber,
            batchSize: batchSize,
            theoretical: theoretical,
          ),
        ],
      ),
    );

    test('the header is §8.5\'s fifteen columns', () {
      final headers = row(single(), 'Line', 0);

      expect(headers, hasLength(15));
      expect(text(headers.first), 'Order');
      expect(text(headers.last), 'Float (d)');
      // The ratio carries `%` where its neighbours carry a unit of time (§8.7).
      // The takt introduces the three figures it explains (§7.9).
      expect(text(headers[10]), 'Takt');
      expect(text(headers[13]), 'Efficiency (%)');
    });

    test('the order number is a number', () {
      expect(number(row(single(), 'Line', 1)[0]), 1);
      expect(number(row(single(), 'Line', 1)[5]), 4);
    });

    test('a date is a date, not the string the screen shows', () {
      // Need date and material date carry no time of day, because none was
      // ever entered for them.
      expect(
        date(row(single(), 'Line', 1)[6]),
        DateTime.utc(2026, 8, 20),
      );
      expect(
        date(row(single(), 'Line', 1)[7]),
        DateTime.utc(2026, 8),
      );
      final afternoon = decoded(
        runOf(
          studies: [study('study-1', 'Line')],
          plan: [planRow(sequence: 0, materialDate: DateTime(2026, 8, 1, 15))],
        ),
      );
      expect(date(row(afternoon, 'Line', 1)[7]), DateTime.utc(2026, 8));
    });

    test('order start and end carry the instant, not just the day', () {
      // The table shows a date because thirteen columns leave no room for a
      // clock; the file has no such constraint, and the two agree about the
      // moment.
      expect(
        date(row(single(), 'Line', 1)[8]),
        DateTime.utc(2026, 8, 3, 6, 30),
      );
      expect(
        date(row(single(), 'Line', 1)[9]),
        DateTime.utc(2026, 8, 4, 12, 30),
      );
    });

    test('a duration is a number of days, and survives past 24 hours', () {
      // The trap this column exists to avoid: a duration shown as a clock
      // reading starts again at 24, so this thirty-hour lead time would read
      // `06:00:00` — silently a day short, in a column meant to be averaged.
      final cells = row(single(), 'Line', 1);

      expect(number(cells[11]), 0.25); // 6 h theoretical
      expect(number(cells[12]), 1.25); // 30 h actual
      expect(cells[14], isA<XlsxNumber>());
    });

    test('efficiency is theoretical ÷ actual, as a number (§8.7)', () {
      // 6 h against 30 h — the order took five times the standard, so it
      // queued a great deal more than the standard allows for. **A number, not
      // a string**: the `%` is in the heading so the cell stays arithmetic.
      final cell = row(single(), 'Line', 1)[13]!;

      expect(number(cell), closeTo(20, 0.05));
    });

    test('float keeps its sign, because negative is late (§8)', () {
      // Need date 20 Aug, which lasts until its midnight; order end 4 Aug
      // 12:30: sixteen days and eleven and a half hours in hand.
      final float = row(single(), 'Line', 1)[14];

      expect(number(float), closeTo(16.479166, 0.000001));
    });

    test('a value the run did not record is blank, not a dash', () {
      // A dash is a screen convention that says "this run predates the column"
      // (§16.13). In a column about to be pivoted it is text, and text in a
      // number column is what turns the pivot into a mess.
      final cells = row(
        single(
          description: null,
          project: null,
          batchNumber: null,
          batchSize: null,
          theoretical: null,
        ),
        'Line',
        1,
      );

      expect(cells[2], isNull);
      expect(cells[3], isNull);
      expect(cells[4], isNull);
      expect(cells[5], isNull);
      expect(cells[11], isNull);
      // And the columns the run *did* record are untouched by it.
      expect(number(cells[0]), 1);
      expect(text(cells[1]), 'PN1');
    });

    test('an empty string is blank too', () {
      // A batch number nobody typed reaches storage as `''` rather than null
      // (§9.1), and two ways of saying "nothing" in one column is one too many.
      expect(row(single(batchNumber: ''), 'Line', 1)[4], isNull);
    });

    test('rows follow the sequence, which is also release order', () {
      final book = decoded(
        runOf(
          studies: [study('study-1', 'Line')],
          plan: [
            planRow(sequence: 0),
            planRow(sequence: 1),
            planRow(sequence: 2),
          ],
        ),
      );

      expect(number(row(book, 'Line', 1)[0]), 1);
      expect(number(row(book, 'Line', 2)[0]), 2);
      expect(number(row(book, 'Line', 3)[0]), 3);
    });
  });

  test('an empty slot is its reason and its moment, and nothing else', () {
    final run = runOf(
      studies: [study('study-1', 'Line')],
      plan: [planRow(sequence: 0)],
    );
    final book = readXlsx(
      writeXlsx(
        buildPlanWorkbook(
          run: run,
          plan: [
            PlanEmptySlot(
              studyId: 'study-1',
              slotAt: DateTime(2026, 8, 3, 14, 15),
              reason: EmptySlotReason.wipCap,
            ),
          ],
          projectName: 'H2 2026',
          strings: strings,
          dateStyle: dateStyle,
        ),
      ),
    );

    final cells = row(book, 'Line', 1);
    expect(text(cells[1]), 'WIP cap reached');
    expect(date(cells[8]), DateTime.utc(2026, 8, 3, 14, 15));
    expect(cells[8]!.format, 'dd/mm/yyyy hh:mm');
    expect(cells.nonNulls, hasLength(2));
  });

  group('the columns carry a number format (§12.4)', () {
    String formatAt(List<XlsxSheet> book, int column) =>
        row(book, 'Line', 1)[column]!.format;

    test("a date says which way round it means, in the user's format", () {
      // Typed cells were never the problem — §13.1 already proved they are
      // dates. What was missing is the format, without which Excel renders
      // them by the *viewer's* default and a date column reads `45 872`.
      final book = decoded(
        runOf(
          studies: [study('study-1', 'Line')],
          plan: [planRow(sequence: 0)],
        ),
      );

      expect(formatAt(book, 6), 'dd/mm/yyyy');
      expect(formatAt(book, 7), 'dd/mm/yyyy');
    });

    test('the two Order columns keep their clock reading', () {
      // The file says more than the screen does, deliberately — and the time
      // is 24-hour whatever the date format, which is §12.4's split.
      final book = decoded(
        runOf(
          studies: [study('study-1', 'Line')],
          plan: [planRow(sequence: 0)],
        ),
      );

      expect(formatAt(book, 8), 'dd/mm/yyyy hh:mm');
      expect(formatAt(book, 9), 'dd/mm/yyyy hh:mm');
    });

    test('a count is whole and a figure has two decimals', () {
      // What the file has always carried (§13.1). Without one, a lead time
      // reads `1.52083333333333`.
      final book = decoded(
        runOf(
          studies: [study('study-1', 'Line')],
          plan: [planRow(sequence: 0)],
        ),
      );

      for (final column in [0, 5]) {
        expect(formatAt(book, column), '0');
      }
      for (final column in [11, 12, 13, 14]) {
        expect(formatAt(book, column), '0.00');
      }
      expect(formatAt(book, 1), 'General');
    });

    test('it is the format the screen would have written', () {
      // The claim worth asserting: the file and the app cannot disagree,
      // because both come from one `DateStyle`.
      expect(dateStyle.excelPattern, 'dd/mm/yyyy');
      expect(dateStyle.format(DateTime(2026, 8, 3)), '03/08/2026');
    });
  });
}


/// The three gates §7.2 checks, as the workbook names them.
String _taktOf(double value, TaktUnit unit) => '$value ${unit.name}';

String _reasonOf(EmptySlotReason reason) => switch (reason) {
  EmptySlotReason.awaitingMaterial => 'Awaiting material',
  EmptySlotReason.wipCap => 'WIP cap reached',
  EmptySlotReason.laneFull => 'Lane full',
};
