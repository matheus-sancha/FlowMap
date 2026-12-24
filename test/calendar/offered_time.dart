import 'dart:math';

import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/local_dates.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

/// Holds the two sums a calendar gives, open time and operator time, against the
/// slowest honest way to get them: asking about every fifth minute in the span
/// whether the workcenter is open and who is on shift.
///
/// Every reading on these calendars is a multiple of five minutes, so the count
/// is exact. They are random but for [around], which each span crosses: shifts
/// that overlap, touch and run past midnight, breaks, crews that change between
/// periods, a gap with no period, days closed and days opened.
void expectSumsCountEveryInstant({
  required DateTime around,
  required int calendars,
  int seed = 72,
}) {
  final random = Random(seed);
  DateTime day(int offset, [int minute = 0]) =>
      DateTime(around.year, around.month, around.day + offset, 0, minute);
  const step = Duration(minutes: 5);
  // Handed from one calendar to the next, as a run does.
  final shared = LocalDates();

  for (var i = 0; i < calendars; i++) {
    final calendar = _randomCalendar(random, day);
    final from = day(-1 - random.nextInt(4), 5 * random.nextInt(288));
    final to = day(1 + random.nextInt(4), 5 * random.nextInt(288));
    // Whole dates as well as cut ones.
    final (start, end) = i.isEven ? (from, to) : (dateOnly(from), dateOnly(to));

    var open = Duration.zero;
    var operators = Duration.zero;
    for (var t = start; t.isBefore(end); t = t.add(step)) {
      if (!calendar.isOpenAt(t)) continue;
      open += step;
      operators += step * calendar.operatorsAt(t);
    }

    final reason = 'calendar $i, $start to $end';
    expect(calendar.openTimeBetween(start, end), open, reason: reason);
    expect(calendar.operatorTimeBetween(start, end), operators, reason: reason);
    expect(
      calendar.openTimeBetween(start, end, dates: shared),
      open,
      reason: '$reason, on shared dates',
    );
    expect(
      calendar.operatorTimeBetween(start, end, dates: shared),
      operators,
      reason: '$reason, on shared dates',
    );
  }
}

WorkingCalendar _randomCalendar(
  Random random,
  DateTime Function(int offset) day,
) {
  int reading() => 5 * random.nextInt(288);
  final shifts = [
    for (var position = 0; position < 1 + random.nextInt(3); position++)
      ShiftWindow(
        label: '$position',
        position: position,
        startMinute: reading(),
        endMinute: reading(),
        // Up to an hour, and now and then most of the shift.
        breakSeconds: 300 * random.nextInt(random.nextInt(4) == 0 ? 96 : 13),
      ),
  ];
  // Shorter than the pattern now and then, which leaves the rest closed.
  List<int> crew() => [
    for (var i = 0; i < 1 + random.nextInt(3); i++) random.nextInt(4),
  ];
  WorkcenterSchedulePeriodSpec period(int from, int to) =>
      WorkcenterSchedulePeriodSpec(
        startDate: day(from),
        endDate: day(to),
        operatorsPerShift: crew(),
      );
  final change = random.nextInt(5) - 2;
  return WorkingCalendar.scheduled(
    pattern: ShiftPatternSpec(
      name: 'random',
      cycleType: random.nextBool()
          ? ShiftCycleType.rotating
          : ShiftCycleType.fixedWeekly,
      workingWeekdays: 1 + random.nextInt(127),
      shifts: shifts,
    ),
    staffing: WorkcenterScheduleSpec([
      period(-30, change),
      period(change + 1 + random.nextInt(2), 30),
    ]),
    exceptions: {
      if (random.nextBool())
        dateOnly(day(random.nextInt(7) - 3)): const ResolvedCalendarException(
          kind: CalendarExceptionKind.nonWorking,
        ),
      if (random.nextBool())
        dateOnly(day(random.nextInt(7) - 3)): ResolvedCalendarException(
          kind: CalendarExceptionKind.extraWorking,
          operatorsPerShift: random.nextBool() ? crew() : null,
        ),
    },
  );
}
