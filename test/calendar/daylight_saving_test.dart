import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flowmap/src/common/xlsx.dart';
import 'package:flowmap/src/common/xlsx_reader.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/occupation_graph.dart';
import 'package:flowmap/src/features/simulation/application/occupation_grid.dart';
import 'package:flowmap/src/features/simulation/application/run_filter.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/data/simulation_runs_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'offered_time.dart';

/// What only shows in a zone that is not UTC and changes its clocks twice a year.
///
/// **The zone is set here, not taken from the machine.** CI runs in UTC, where
/// every day is 24 hours and an instant's UTC day is its local one, so each test
/// below would pass there whatever the code did. `flutter test` gives every file
/// a process of its own, so changing this one's zone reaches no other test.
///
/// Skipped on Windows, where Dart asks the system for the zone and `TZ` does
/// nothing.
void main() {
  setUpAll(() {
    if (Platform.isWindows) return;
    _setZone(_centralEurope);
    expect(
      DateTime(2026, 10, 26).difference(DateTime(2026, 10, 25)),
      const Duration(hours: 25),
      reason: 'the zone did not take, so nothing below would test anything',
    );
  });

  test('a UTC instant is on one day, whether or not that day was asked for '
      'before', () {
    // 23:30 UTC on the 10th is 01:30 on the 11th here.
    final instant = DateTime.utc(2026, 6, 10, 23, 30);
    final eleventh = DateTime(2026, 6, 11);

    expect(dateOnly(instant), eleventh, reason: 'cold');
    dateOnly(DateTime(2026, 6, 11, 12));
    expect(dateOnly(instant), eleventh, reason: 'warm');
  }, skip: Platform.isWindows);

  test("a 2.2.0 lock's time is read as this machine's local time", () {
    // It says no zone. 14:00 here is 12:00 UTC in June.
    final holder = LockHolder.decode(
      '{"user":"bob","machine":"PC-2","touched":"2026-06-10T14:00:00.000"}',
    );
    expect(holder.touched.toUtc(), DateTime.utc(2026, 6, 10, 12));
  }, skip: Platform.isWindows);

  test("a schedule's last month holds its last day whole, however long that "
      'day is', () {
    // Open round the clock, so a month's capacity is its hours. The schedule is
    // idle: capacity is written for every scheduled workcenter, used or not.
    Duration capacity(DateTime from, DateTime to) {
      final schedule = WorkcenterScheduleSpec([
        WorkcenterSchedulePeriodSpec(
          startDate: from,
          endDate: to,
          operatorsPerShift: const [1],
          availability: 1,
          rework: 0,
        ),
      ]);
      final result = runSimulation(
        studies: const [],
        workcenters: const {},
        scheduledWorkcenters: {
          'CLD-10': SimWorkcenter(
            id: 'CLD-10',
            name: 'CLD-10',
            calendar: WorkingCalendar.scheduled(
              pattern: _roundTheClock,
              staffing: schedule,
            ),
            schedule: schedule,
          ),
        },
        start: from,
      );
      return result.openByWorkcenterMonth['CLD-10']!.values.single;
    }

    expect(
      capacity(DateTime(2026, 10), DateTime(2026, 10, 25)),
      const Duration(hours: 25 * 24 + 1),
      reason: 'ends on the 25-hour day',
    );
    expect(
      capacity(DateTime(2026, 3), DateTime(2026, 3, 29)),
      const Duration(hours: 29 * 24 - 1),
      reason: 'ends on the 23-hour day',
    );
    expect(
      capacity(DateTime(2026, 6), DateTime(2026, 6, 10)),
      const Duration(hours: 10 * 24),
      reason: 'ends on an ordinary day',
    );
  }, skip: Platform.isWindows);

  group('a day the clocks change on counts every instant', () {
    for (final (:where, :zone, :days) in [
      (
        where: 'at two in the morning',
        zone: _centralEurope,
        days: [(3, 29), (10, 25)],
      ),
      (
        where: 'at midnight, so one day starts at one and another ends at 23:00 '
            'twice',
        zone: _brazil,
        days: [(10, 18), (2, 15)],
      ),
      (
        where: 'at one, so one day has two midnights',
        zone: _cuba,
        days: [(3, 8), (11, 1)],
      ),
    ]) {
      test(where, () {
        addTearDown(() => _setZone(_centralEurope));
        _setZone(zone);
        for (final (month, date) in days) {
          final day = DateTime(2026, month, date);
          expect(
            DateTime(2026, month, date + 1).difference(
              DateTime(2026, month, date - 1),
            ),
            isNot(const Duration(hours: 48)),
            reason: 'the zone did not take, so this would test nothing',
          );
          expectSumsCountEveryInstant(around: day, calendars: 300);
        }
      });
    }
  }, skip: Platform.isWindows);

  test("a period's last day is its own to the end, however long that day is", () {
    WorkcenterSchedulePeriodSpec period(DateTime from, DateTime to, int crew) =>
        WorkcenterSchedulePeriodSpec(
          startDate: from,
          endDate: to,
          operatorsPerShift: [crew],
        );
    final schedule = WorkcenterScheduleSpec([
      period(DateTime(2026, 10), DateTime(2026, 10, 25), 1),
      period(DateTime(2026, 10, 26), DateTime(2026, 10, 31), 2),
    ]);

    // The 25th is 25 hours long.
    expect(schedule.operatorsOn(DateTime(2026, 10, 25, 23, 30)), [1]);
    expect(schedule.operatorsOn(DateTime(2026, 10, 26)), [2]);
  }, skip: Platform.isWindows);

  test('a run opened an hour east of where it was made keeps its capacity',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final runs = SimulationRunsRepository(db);
    final runId = await _saveTwoMonthRun(db, runs);

    // The stored months are instants, so each now reads as 01:00 on the 1st.
    addTearDown(() => _setZone(_centralEurope));
    _setZone(_easternEurope);
    final run = (await runs.loadRun(runId))!;
    expect(
      run.result.openByWorkcenterMonth['CLD-10']!.keys,
      [DateTime(2026, 6, 1, 1), DateTime(2026, 7, 1, 1)],
      reason: 'the zone did not take, so nothing below would test anything',
    );

    // Open round the clock, and asked for ten hours in July.
    const open = [Duration(hours: 30 * 24), Duration(hours: 31 * 24)];
    const asked = [Duration.zero, Duration(hours: 10)];

    final graph = occupationGraph(run: run, filter: const RunFilter())!;
    expect(graph.months.map((m) => m.capacity), open);
    expect(graph.months.map((m) => m.total), asked);
    expect(graph.months.any((m) => m.isOverloaded), isFalse);

    final cells = occupationGrid(run: run)!.total.cells.values;
    expect(cells.map((c) => c.open), open);
    expect(cells.map((c) => c.asked), asked);
    expect(cells.any((c) => c.isOver), isFalse);
  }, skip: Platform.isWindows);

  test('a workbook shows the clock reading here, not the UTC one', () {
    final sheet = readXlsx(
      writeXlsx([
        XlsxSheet('One', [
          [XlsxDate(DateTime(2026, 8, 3, 6), format: 'dd/mm/yyyy hh:mm')],
        ]),
      ]),
    ).single;
    expect(
      (sheet.rows.single.single! as XlsxDate).value,
      DateTime.utc(2026, 8, 3, 6),
    );
  }, skip: Platform.isWindows);
}

/// One order of ten hours, needed on 15 July at a workcenter open round the
/// clock through June and July.
Future<String> _saveTwoMonthRun(
  AppDatabase db,
  SimulationRunsRepository runs,
) async {
  final now = DateTime(2026, 6);
  await db
      .into(db.plants)
      .insert(
        PlantsCompanion.insert(
          id: 'plant-1',
          name: 'Werk Nord',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.projects)
      .insert(
        ProjectsCompanion.insert(
          id: 'proj-1',
          name: 'H2 2026',
          plantId: 'plant-1',
          shiftPatternId: (await db.select(db.shiftPatterns).get()).first.id,
          createdAt: now,
          updatedAt: now,
        ),
      );

  final schedule = WorkcenterScheduleSpec([
    WorkcenterSchedulePeriodSpec(
      startDate: DateTime(2026, 6),
      endDate: DateTime(2026, 7, 31),
      operatorsPerShift: const [1],
      availability: 1,
      rework: 0,
    ),
  ]);
  final workcenters = {
    'CLD-10': SimWorkcenter(
      id: 'CLD-10',
      name: 'CLD-10',
      calendar: WorkingCalendar.scheduled(
        pattern: _roundTheClock,
        staffing: schedule,
      ),
      schedule: schedule,
    ),
  };
  final studies = [
    SimStudy(
      id: 'study-1',
      name: 'Line A',
      productionCellId: 'cell-1',
      productionCellName: 'Cell 11',
      productionLineId: 'line-1',
      productionLineName: 'Line A',
      nodes: [
        SimStep(
          id: 'node-1',
          position: 0,
          title: 'Cladding',
          candidates: const ['CLD-10'],
          demandKey: 'CLD-10',
          queue: SimQueue(targetId: 'CLD-10'),
        ),
      ],
      parts: {
        'part-1': SimPart(
          id: 'part-1',
          partNumber: 'PN-1001-1',
          processTimes: const {'CLD-10': Duration(hours: 10)},
        ),
      },
      orders: [
        SimOrder(
          id: 'order-1',
          sequence: 0,
          partId: 'part-1',
          needDate: DateTime(2026, 7, 15),
        ),
      ],
      releaseInterval: const Duration(hours: 12),
      releaseCalendarId: 'CLD-10',
    ),
  ];
  return runs.saveRun(
    projectId: 'proj-1',
    result: runSimulation(studies: studies, workcenters: workcenters),
    studies: studies,
    workcenters: workcenters,
  );
}

/// One shift from midnight to midnight, so a day's hours are its length.
final _roundTheClock = ShiftPatternSpec(
  name: 'Always',
  cycleType: ShiftCycleType.rotating,
  workingWeekdays: 127,
  shifts: const [
    ShiftWindow(label: 'A', position: 0, startMinute: 0, endMinute: 0),
  ],
);

/// Berlin's rule, written out so that no zone database has to be installed: an
/// hour forward on the last Sunday of March, and back on the last of October.
const _centralEurope = 'CET-1CEST,M3.5.0,M10.5.0/3';

/// Brazil's until 2019: both changes at midnight, forward on the third Sunday of
/// October and back on the third of February.
const _brazil = 'BRT3BRST,M10.3.0/0,M2.3.0/0';

/// Cuba's: forward at midnight on the second Sunday of March, and back from one
/// o'clock to midnight on the first of November.
const _cuba = 'CST5CDT,M3.2.0/0,M11.1.0/1';

/// Helsinki's: the same two instants, an hour further on.
const _easternEurope = 'EET-2EEST,M3.5.0/3,M10.5.0/4';

void _setZone(String zone) {
  final libc = DynamicLibrary.process();
  final malloc = libc
      .lookupFunction<
        Pointer<Uint8> Function(Size),
        Pointer<Uint8> Function(int)
      >('malloc');
  final setenv = libc
      .lookupFunction<
        Int Function(Pointer<Uint8>, Pointer<Uint8>, Int),
        int Function(Pointer<Uint8>, Pointer<Uint8>, int)
      >('setenv');
  final tzset = libc.lookupFunction<Void Function(), void Function()>('tzset');

  Pointer<Uint8> cString(String text) {
    final bytes = [...text.codeUnits, 0];
    return malloc(bytes.length)..asTypedList(bytes.length).setAll(0, bytes);
  }

  setenv(cString('TZ'), cString(zone), 1);
  tzset();
}
