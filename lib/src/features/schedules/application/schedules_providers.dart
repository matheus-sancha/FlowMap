import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../../projects/application/projects_providers.dart';
import '../../resources/application/resources_providers.dart';
import '../data/schedules_repository.dart';
import 'project_calendars.dart';

export '../../../data/database/staffing_codec.dart'
    show formatOperatorsPerShift, parseOperatorsPerShift, staffedShiftCount;

part 'schedules_providers.g.dart';

@riverpod
SchedulesRepository schedulesRepository(Ref ref) => SchedulesRepository(
  ref.watch(documentDatabaseProvider),
  ref.watch(resourcesRepositoryProvider),
);

/// The (project, production line) a takt schedule belongs to.
typedef LineScope = ({String projectId, String productionLineId});

/// The (project, workcenter) a workcenter schedule belongs to.
typedef WorkcenterScope = ({String projectId, String workcenterId});

// Hand-written, not generated: riverpod_generator cannot emit a provider whose
// return type is a Drift class from the same build pass.

final taktPeriodsProvider = StreamProvider.family<List<TaktPeriod>, LineScope>(
  (ref, scope) => ref
      .watch(schedulesRepositoryProvider)
      .watchTaktPeriods(scope.projectId, scope.productionLineId),
);

final workcenterScheduleProvider =
    StreamProvider.family<List<WorkcenterSchedulePeriod>, WorkcenterScope>(
      (ref, scope) => ref
          .watch(schedulesRepositoryProvider)
          .watchWorkcenterSchedule(scope.projectId, scope.workcenterId),
    );

final projectSchedulesProvider =
    StreamProvider.family<List<WorkcenterSchedulePeriod>, String>(
      (ref, projectId) => ref
          .watch(schedulesRepositoryProvider)
          .watchProjectSchedules(projectId),
    );

final calendarExceptionsProvider =
    StreamProvider.family<List<CalendarException>, String>(
      (ref, projectId) =>
          ref.watch(schedulesRepositoryProvider).watchExceptions(projectId),
    );

/// The pattern a project works and every exception to it.
///
/// Keyed by the pattern as well as the project, so that a project moved to
/// another one waits for it rather than showing the old one's hours.
final calendarRulesProvider =
    StreamProvider.family<
      CalendarRules?,
      ({String projectId, String shiftPatternId})
    >(
      (ref, scope) => ref
          .watch(schedulesRepositoryProvider)
          .watchCalendarRules(
            projectId: scope.projectId,
            shiftPatternId: scope.shiftPatternId,
          ),
    );

/// The hours of every workcenter in a project, for the map and the run
/// (DESIGN.md §16.25).
///
/// **It watches what a calendar is made of and nothing else** — the pattern and
/// its shifts, the exceptions, the lines they reach workcenters through, and the
/// schedules — so an edit to a flow or to demand leaves it standing, with every
/// day its calendars have already walked.
///
/// Null once loaded when the project or its pattern has gone missing.
final projectCalendarsProvider =
    Provider.family<AsyncValue<ProjectCalendars?>, String>((ref, projectId) {
      // The project's pattern and not the project: its name opens nothing.
      final (:loaded, :patternId) = ref.watch(
        projectProvider(projectId).select(
          (project) => (
            loaded: !project.isLoading,
            patternId: project.value?.shiftPatternId,
          ),
        ),
      );
      if (!loaded) return const AsyncLoading();
      if (patternId == null) return const AsyncData(null);

      final rules = ref.watch(
        calendarRulesProvider((
          projectId: projectId,
          shiftPatternId: patternId,
        )),
      );
      final schedules = ref.watch(projectSchedulesProvider(projectId));
      if (rules.isLoading || schedules.isLoading) return const AsyncLoading();
      if (rules.hasError) return rules.whenData((_) => null);
      if (schedules.hasError) return schedules.whenData((_) => null);

      return AsyncData(switch (rules.value) {
        null => null,
        final rules => ProjectCalendars(
          rules: rules,
          schedules: SchedulesRepository.schedulesByWorkcenter(
            schedules.requireValue,
          ),
        ),
      });
    });
