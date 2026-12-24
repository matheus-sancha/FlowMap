import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/simulation/application/sim_assembly.dart';
import 'package:flowmap/src/features/simulation/application/simulation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../flow/stored_plant.dart';

/// The hours a run is assembled with, which it is handed rather than reads
/// (DESIGN.md §16.25): that an edit to any of them reaches it, and that an edit
/// to a flow does not read them again. And the queues, which it reads.
///
/// `sim_run_input_test.dart` holds the same for the plant.
void main() {
  late StoredPlant plant;
  late ProviderContainer open;
  late List<SimRunInput> assembled;

  setUp(() async {
    plant = await StoredPlant.create();
    await plant.studies.setIncludedInSimulation(plant.studyId, true);
    open = plant.open();
    assembled = [];
    open.listen(simRunInputProvider(plant.projectId), (_, next) {
      if (next.value case final input? when !next.isLoading) {
        assembled.add(input);
      }
    });
  });

  tearDown(() async {
    open.dispose();
    await plant.db.close();
  });

  /// The last run assembled, once nothing has read the database for a while.
  Future<SimRunInput> settled() async {
    var still = 0;
    var reads = -1;
    for (var i = 0; i < 2000 && still < 8; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      still = reads == plant.selects.seen.length ? still + 1 : 0;
      reads = plant.selects.seen.length;
    }
    return assembled.last;
  }

  /// How long CLD-01 is open in August.
  Duration openAt(SimRunInput input) => input.workcenters[plant.cld01]!.calendar
      .openTimeBetween(DateTime(2026, 8), DateTime(2026, 9));

  void reaches(String input, Future<void> Function() edit) =>
      test('$input reaches the run', () async {
        final before = openAt(await settled());
        await edit();
        final after = openAt(await settled());

        expect(after, isNot(before));
        // What the run reads when nobody hands it any hours.
        final alone = await open
            .read(simulationRepositoryProvider)
            .assembleRun(plant.projectId);
        expect(after, openAt(alone));
      });

  reaches(
    'a closed day',
    () => plant.schedules.addExceptionRange(
      projectId: plant.projectId,
      from: DateTime(2026, 8, 3),
      to: DateTime(2026, 8, 3),
      kind: CalendarExceptionKind.nonWorking,
      scope: CalendarExceptionScope.plant,
    ),
  );
  reaches(
    'a shift nobody staffs',
    () => plant.schedules.updateWorkcenterSchedulePeriod(
      plant.cld01Schedule,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      operatorsPerShift: const [1, 1, 0],
      availability: 0.8,
      rework: 0.1,
    ),
  );
  reaches(
    'a shorter shift',
    () => plant.resources.setPatternShifts(plant.abc, const [
      ShiftWindow(
        label: 'A',
        position: 0,
        startMinute: 6 * 60,
        endMinute: 14 * 60,
      ),
    ]),
  );
  reaches(
    'another pattern',
    () => plant.projects.updateProject(
      plant.projectId,
      name: 'FlowMap example',
      shiftPatternId: plant.abcd,
    ),
  );

  test('opening a project reads its hours in two queries', () async {
    await settled();
    open.dispose();
    plant.selects.seen.clear();
    assembled.clear();

    open = plant.open()
      ..listen(flowViewProvider(plant.studyId), (_, _) {})
      ..listen(simRunInputProvider(plant.projectId), (_, next) {
        if (next.value case final input? when !next.isLoading) {
          assembled.add(input);
        }
      });

    expect((await settled()).studies, hasLength(1));
    expect(plant.selects.ofCalendars, hasLength(2));
  });

  test('the run before stays while other hours load', () async {
    await settled();
    final shown = <int?>[];
    open.listen(
      simRunInputProvider(plant.projectId),
      (_, next) => shown.add(next.value?.studies.length),
    );
    assembled.clear();

    await plant.projects.updateProject(
      plant.projectId,
      name: 'FlowMap example',
      shiftPatternId: plant.abcd,
    );
    await settled();

    expect(shown.toSet(), {1});
    // Once, with its own hours, and not before them as well.
    expect(assembled, hasLength(1));
  });

  test('the rule a queue is worked by reaches the run too', () async {
    await settled();
    await plant.queues.saveQueue(
      projectId: plant.projectId,
      targetId: plant.cld01,
      rule: DispatchRule.lifo,
      capacity: 3,
    );
    final queue = (await settled()).studies.single.steps.first.queue;
    expect(queue.rule, DispatchRule.lifo);
    expect(queue.capacity, 3);
  });

  test('a step assembles it once and reads no calendar', () async {
    // Of two studies, because the run watches both and one edit is one edit.
    final other = await plant.addStudy(
      plant.projectId,
      name: 'Cell 2D',
      line: plant.line2,
    );
    await plant.studies.setIncludedInSimulation(other.id, true);
    expect((await settled()).readiness, hasLength(2));
    plant.selects.seen.clear();
    assembled.clear();

    await plant.studies.updateStep(
      plant.steps.first,
      workcenterId: plant.cld01,
      setupValue: 3,
      setupUnit: TaktUnit.hours,
    );
    final input = await settled();

    expect(input.studies.first.steps.first.setupValue, 3);
    expect(assembled, hasLength(1));
    expect(plant.selects.ofCalendars, isEmpty);
  });
}
