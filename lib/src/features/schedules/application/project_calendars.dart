import '../../calendar/application/shift_pattern_spec.dart';
import '../../calendar/application/working_calendar.dart';
import 'workcenter_schedule.dart';

/// What opens and closes a project's workcenters, apart from who is on shift:
/// the plant's shift pattern and the project's exceptions (DESIGN.md §4.1,
/// §4.3).
class CalendarRules {
  const CalendarRules({
    required this.pattern,
    this.exceptions = const [],
    this.linesByWorkcenter = const {},
  });

  final ShiftPatternSpec pattern;
  final List<ScopedCalendarException> exceptions;

  /// The lines each workcenter is drawn under, which is how a line's exception
  /// reaches it. Only the lines that [exceptions] name.
  final Map<String, Set<String>> linesByWorkcenter;
}

/// One workcenter's hours in one project: when it is open, and the staffing and
/// losses in force on a date.
typedef WorkcenterHours = ({
  WorkingCalendar calendar,
  WorkcenterScheduleSpec schedule,
});

/// The hours of every workcenter in one project (DESIGN.md §4).
///
/// **One of these is shared by everything that asks** until an hour changes. A
/// calendar remembers the days it has walked, so a map redrawn from the same one
/// does not walk them again.
class ProjectCalendars {
  ProjectCalendars({required this._rules, required this._schedules});

  final CalendarRules _rules;
  final Map<String, WorkcenterScheduleSpec> _schedules;
  final Map<String, WorkcenterHours> _hours = {};

  /// The hours of [workcenterId].
  ///
  /// Built when first asked for, because a plant may have fifty workcenters and
  /// a study ten. One that nobody has scheduled gets a schedule with no periods.
  WorkcenterHours of(String workcenterId) =>
      _hours[workcenterId] ??= _build(workcenterId);

  WorkcenterHours _build(String workcenterId) {
    final schedule =
        _schedules[workcenterId] ?? WorkcenterScheduleSpec(const []);
    return (
      calendar: WorkingCalendar.scheduled(
        pattern: _rules.pattern,
        staffing: schedule,
        exceptions: resolveExceptions(
          _rules.exceptions,
          workcenterId: workcenterId,
          productionLineIds: _rules.linesByWorkcenter[workcenterId] ?? const {},
        ),
      ),
      schedule: schedule,
    );
  }
}
