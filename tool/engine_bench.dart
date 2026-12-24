/// How long the engine takes on a queue-heavy plant (DESIGN.md §14).
///
///     dart compile exe tool/engine_bench.dart -o /tmp/engine_bench
///     TZ=UTC /tmp/engine_bench [orders] [runs] [years]
///
/// `TZ` matters, so set it, and compare two engines only under the same one.
/// Without it, Linux looks the zone up again for every local date, and most of
/// what is measured is that: #71 made this run 29 times faster with `TZ=UTC`,
/// and 6 to 9 times faster with `TZ` unset.
///
/// Compiled, because that is what ships: the test VM is several times slower.
/// 2000 orders through 10 steps, each a pool of 5 workcenters, released faster
/// than one of the pools can take them. The queue in front of that one is where
/// dispatch costs the most.
///
/// The capacity every run ends with is timed again on its own, over `years` of
/// schedule (20 unless said): it follows the plant and its schedules, not the
/// orders.
library;

import 'dart:io';

import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/calendar/application/working_calendar.dart';
import 'package:flowmap/src/features/schedules/application/workcenter_schedule.dart';
import 'package:flowmap/src/features/simulation/application/engine.dart';
import 'package:flowmap/src/features/simulation/application/sim_model.dart';
import 'package:flowmap/src/features/simulation/application/sim_result.dart';

const _steps = 10;
const _poolSize = 5;

/// The step whose work is twice the others', so the queue builds in front of it
/// and the workcenters behind it stand idle beside it.
const _constraint = _steps ~/ 2;

void main(List<String> args) {
  final orders = args.isEmpty ? 2000 : int.parse(args[0]);
  final runs = args.length < 2 ? 5 : int.parse(args[1]);
  final years = args.length < 3 ? 20 : int.parse(args[2]);

  final whole = <int>[];
  final capacity = <int>[];
  late SimRunResult result;
  for (var i = 0; i < runs; i++) {
    final plant = _plant();
    final study = _study(orders);
    final start = DateTime(2026);

    SimRunResult run({DateTime? guard}) => runSimulation(
      studies: [study],
      workcenters: plant,
      start: start,
      guard: guard,
    );

    final watch = Stopwatch()..start();
    result = run(guard: DateTime(2036));
    whole.add(watch.elapsedMilliseconds);

    // Stopped before its first event, so all it does is write that capacity. On
    // a plant of its own: a calendar remembers its days.
    final idle = _plant(years: years);
    watch.reset();
    runSimulation(
      studies: [study],
      workcenters: idle,
      start: start,
      guard: start.subtract(const Duration(days: 1)),
    );
    capacity.add(watch.elapsedMilliseconds);
  }

  final waited = result.steps.fold(Duration.zero, (sum, s) => sum + s.wait);
  final standing =
      waited.inSeconds / result.end.difference(result.start).inSeconds;
  stdout.writeln(
    '$orders orders, ${result.steps.length} steps, '
    '${result.undelivered.length} undelivered, '
    '${standing.round()} orders waiting on average',
  );
  stdout.writeln('whole run, 3 years scheduled   ${_summary(whole)}');
  stdout.writeln(
    'capacity alone, ${_steps * _poolSize} workcenters × $years years   '
    '${_summary(capacity)}',
  );
}

String _summary(List<int> millis) {
  final sorted = [...millis]..sort();
  return 'median ${sorted[sorted.length ~/ 2]} ms  $millis';
}

Map<String, SimWorkcenter> _plant({int years = 3}) {
  final pattern = ShiftPatternSpec(
    name: 'AB',
    cycleType: ShiftCycleType.fixedWeekly,
    workingWeekdays: ShiftPatternSpec.weekdayMask([1, 2, 3, 4, 5]),
    shifts: const [
      ShiftWindow(
        label: 'A',
        position: 0,
        startMinute: 6 * 60,
        endMinute: 14 * 60,
        breakSeconds: 30 * 60,
      ),
      ShiftWindow(
        label: 'B',
        position: 1,
        startMinute: 14 * 60,
        endMinute: 22 * 60,
        breakSeconds: 30 * 60,
      ),
    ],
  );
  final schedule = WorkcenterScheduleSpec([
    WorkcenterSchedulePeriodSpec(
      startDate: DateTime(2026),
      endDate: DateTime(2026 + years - 1, 12, 31),
      operatorsPerShift: const [1, 1],
      availability: 0.9,
      rework: 0.02,
    ),
  ]);
  return {
    for (var step = 0; step < _steps; step++)
      for (final id in _members(step))
        id: SimWorkcenter(
          id: id,
          name: id,
          calendar: WorkingCalendar.scheduled(
            pattern: pattern,
            staffing: schedule,
          ),
          schedule: schedule,
        ),
  };
}

List<String> _members(int step) => [
  for (var i = 0; i < _poolSize; i++) 'W$step-$i',
];

SimStudy _study(int orders) => SimStudy(
  id: 'study-1',
  name: 'study-1',
  nodes: [
    for (var i = 0; i < _steps; i++)
      SimStep(
        id: 'node-$i',
        position: i,
        title: 'P$i',
        candidates: _members(i),
        demandKey: 'P$i',
        queue: SimQueue(targetId: 'P$i'),
        setupValue: 1200,
        setupUnit: TaktUnit.seconds,
      ),
  ],
  parts: {
    for (var p = 0; p < 5; p++)
      'p$p': SimPart(
        id: 'p$p',
        partNumber: 'PN$p',
        processTimes: {
          for (var i = 0; i < _steps; i++)
            'P$i': Duration(
              minutes: (20 + (p * 7 + i * 3) % 40) * (i == _constraint ? 2 : 1),
            ),
        },
      ),
  },
  orders: [
    for (var i = 0; i < orders; i++)
      SimOrder(
        id: 'o$i',
        sequence: i,
        partId: 'p${i % 5}',
        batchSize: 1 + i % 3,
        needDate: DateTime(2026).add(Duration(hours: 6 * i)),
      ),
  ],
  releaseInterval: const Duration(minutes: 15),
  releaseCalendarId: 'W0-0',
);
