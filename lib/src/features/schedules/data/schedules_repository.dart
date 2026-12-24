import 'package:drift/drift.dart';

import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../data/database/staffing_codec.dart';
import '../../calendar/application/shift_pattern_spec.dart';
import '../../resources/data/resources_repository.dart';
import '../application/project_calendars.dart';
import '../application/takt_schedule.dart';
import '../application/workcenter_schedule.dart';

/// Takt periods, workcenter schedule periods and calendar exceptions — the
/// project-scoped numbers — plus the one place their rows become what
/// [ProjectCalendars] assembles calendars from.
///
/// That assembly is the seam between M1's engine and project data: the engine
/// knows nothing about projects, and nothing else builds a calendar from one's
/// data.
class SchedulesRepository {
  SchedulesRepository(this._db, this._resources);

  final AppDatabase _db;
  final ResourcesRepository _resources;

  // --- Takt periods -------------------------------------------------------

  Stream<List<TaktPeriod>> watchTaktPeriods(
    String projectId,
    String productionLineId,
  ) =>
      (_db.select(_db.taktPeriods)
            ..where(
              (t) =>
                  t.projectId.equals(projectId) &
                  t.productionLineId.equals(productionLineId),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.startDate)]))
          .watch();

  Future<String> createTaktPeriod({
    required String projectId,
    required String productionLineId,
    required DateTime startDate,
    required DateTime endDate,
    required double takt,
    required TaktUnit unit,
  }) async {
    final id = newId();
    final now = DateTime.now();
    await _db
        .into(_db.taktPeriods)
        .insert(
          TaktPeriodsCompanion.insert(
            id: id,
            projectId: projectId,
            productionLineId: productionLineId,
            startDate: startDate,
            endDate: endDate,
            taktValue: takt,
            taktUnit: unit,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> updateTaktPeriod(
    String id, {
    required DateTime startDate,
    required DateTime endDate,
    required double takt,
    required TaktUnit unit,
  }) => (_db.update(_db.taktPeriods)..where((t) => t.id.equals(id))).write(
    TaktPeriodsCompanion(
      startDate: Value(startDate),
      endDate: Value(endDate),
      taktValue: Value(takt),
      taktUnit: Value(unit),
      updatedAt: Value(DateTime.now()),
    ),
  );

  Future<void> deleteTaktPeriod(String id) =>
      (_db.delete(_db.taktPeriods)..where((t) => t.id.equals(id))).go();

  Future<TaktScheduleSpec> loadTaktSchedule(
    String projectId,
    String productionLineId,
  ) async {
    final rows =
        await (_db.select(_db.taktPeriods)..where(
              (t) =>
                  t.projectId.equals(projectId) &
                  t.productionLineId.equals(productionLineId),
            ))
            .get();
    return taktScheduleOf(rows);
  }

  /// One line's takt rows, as the schedule everything reads.
  static TaktScheduleSpec taktScheduleOf(Iterable<TaktPeriod> rows) =>
      TaktScheduleSpec([
        for (final row in rows)
          TaktPeriodSpec(
            startDate: row.startDate,
            endDate: row.endDate,
            value: row.taktValue,
            unit: row.taktUnit,
          ),
      ]);

  // --- Workcenter schedule periods ----------------------------------------

  Stream<List<WorkcenterSchedulePeriod>> watchWorkcenterSchedule(
    String projectId,
    String workcenterId,
  ) =>
      (_db.select(_db.workcenterSchedulePeriods)
            ..where(
              (s) =>
                  s.projectId.equals(projectId) &
                  s.workcenterId.equals(workcenterId),
            )
            ..orderBy([(s) => OrderingTerm(expression: s.startDate)]))
          .watch();

  /// Every workcenter schedule in the project, for the readiness panel and the
  /// occupation roll-up — one query rather than one per workcenter.
  Stream<List<WorkcenterSchedulePeriod>> watchProjectSchedules(
    String projectId,
  ) => _projectSchedules(projectId).watch();

  SimpleSelectStatement<$WorkcenterSchedulePeriodsTable,
      WorkcenterSchedulePeriod>
  _projectSchedules(String projectId) =>
      _db.select(_db.workcenterSchedulePeriods)
        ..where((s) => s.projectId.equals(projectId))
        ..orderBy([(s) => OrderingTerm(expression: s.startDate)]);

  Future<String> createWorkcenterSchedulePeriod({
    required String projectId,
    required String workcenterId,
    required DateTime startDate,
    required DateTime endDate,
    required List<int> operatorsPerShift,
    required double availability,
    required double rework,
  }) async {
    final id = newId();
    final now = DateTime.now();
    await _db
        .into(_db.workcenterSchedulePeriods)
        .insert(
          WorkcenterSchedulePeriodsCompanion.insert(
            id: id,
            projectId: projectId,
            workcenterId: workcenterId,
            startDate: startDate,
            endDate: endDate,
            operatorsPerShift: formatOperatorsPerShift(operatorsPerShift),
            availability: Value(availability),
            rework: Value(rework),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> updateWorkcenterSchedulePeriod(
    String id, {
    required DateTime startDate,
    required DateTime endDate,
    required List<int> operatorsPerShift,
    required double availability,
    required double rework,
  }) =>
      (_db.update(
        _db.workcenterSchedulePeriods,
      )..where((s) => s.id.equals(id))).write(
        WorkcenterSchedulePeriodsCompanion(
          startDate: Value(startDate),
          endDate: Value(endDate),
          operatorsPerShift: Value(formatOperatorsPerShift(operatorsPerShift)),
          availability: Value(availability),
          rework: Value(rework),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> deleteWorkcenterSchedulePeriod(String id) => (_db.delete(
    _db.workcenterSchedulePeriods,
  )..where((s) => s.id.equals(id))).go();

  /// A project's schedule rows by workcenter, as the schedules calendars walk.
  static Map<String, WorkcenterScheduleSpec> schedulesByWorkcenter(
    Iterable<WorkcenterSchedulePeriod> rows,
  ) {
    final periods = <String, List<WorkcenterSchedulePeriodSpec>>{};
    for (final row in rows) {
      (periods[row.workcenterId] ??= []).add(_toSpec(row));
    }
    return {
      for (final MapEntry(:key, :value) in periods.entries)
        key: WorkcenterScheduleSpec(value),
    };
  }

  static WorkcenterSchedulePeriodSpec _toSpec(WorkcenterSchedulePeriod row) =>
      WorkcenterSchedulePeriodSpec(
        startDate: row.startDate,
        endDate: row.endDate,
        operatorsPerShift: parseOperatorsPerShift(row.operatorsPerShift),
        availability: row.availability,
        rework: row.rework,
      );

  // --- Calendar exceptions ------------------------------------------------

  Stream<List<CalendarException>> watchExceptions(String projectId) =>
      (_db.select(_db.calendarExceptions)
            ..where((e) => e.projectId.equals(projectId))
            ..orderBy([(e) => OrderingTerm(expression: e.date)]))
          .watch();

  /// Adds an exception for every day in `[from, to]`.
  ///
  /// Ranges are expanded on entry rather than stored as intervals, so every
  /// lookup downstream is a map hit instead of an interval search — and the
  /// "one exception per day per scope" rule the schema enforces stays
  /// expressible.
  Future<void> addExceptionRange({
    required String projectId,
    required DateTime from,
    required DateTime to,
    required CalendarExceptionKind kind,
    required CalendarExceptionScope scope,
    String? scopeId,
    List<int>? operatorsPerShift,
    String? note,
  }) async {
    final now = DateTime.now();
    final rows = <CalendarExceptionsCompanion>[];
    for (
      var day = dateOnly(from);
      !day.isAfter(dateOnly(to));
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      rows.add(
        CalendarExceptionsCompanion.insert(
          id: newId(),
          projectId: projectId,
          date: day,
          kind: kind,
          scope: scope,
          // `''` is the plant-wide sentinel; see `CalendarExceptions.scopeId`.
          scopeId: Value(scopeId ?? ''),
          operatorsPerShift: Value(
            operatorsPerShift == null
                ? null
                : formatOperatorsPerShift(operatorsPerShift),
          ),
          note: Value(note),
          createdAt: now,
        ),
      );
    }
    await _db.batch((b) {
      // Re-entering an overlapping range replaces what was there rather than
      // failing on the uniqueness constraint: the user's second answer for a
      // day is the one they mean.
      b.insertAll(
        _db.calendarExceptions,
        rows,
        onConflict: DoUpdate(
          (old) => CalendarExceptionsCompanion(
            kind: rows.first.kind,
            operatorsPerShift: rows.first.operatorsPerShift,
            note: rows.first.note,
          ),
          target: [
            _db.calendarExceptions.projectId,
            _db.calendarExceptions.date,
            _db.calendarExceptions.scope,
            _db.calendarExceptions.scopeId,
          ],
        ),
      );
    });
  }

  Future<void> deleteException(String id) =>
      (_db.delete(_db.calendarExceptions)..where((e) => e.id.equals(id))).go();

  // --- Assembly -----------------------------------------------------------

  /// The pattern a project works and every exception to it, again each time any
  /// of it changes.
  ///
  /// Null when the pattern has gone missing — a state the readiness panel
  /// reports rather than one to throw on mid-render.
  Stream<CalendarRules?> watchCalendarRules({
    required String projectId,
    required String shiftPatternId,
  }) => _calendarRules(projectId, shiftPatternId).watch().map(_rulesOf);

  /// Every workcenter's hours in one project, in two queries however many
  /// workcenters there are. Null where [watchCalendarRules] is.
  Future<ProjectCalendars?> loadProjectCalendars({
    required String projectId,
    required String shiftPatternId,
  }) async {
    final rules = _rulesOf(
      await _calendarRules(projectId, shiftPatternId).get(),
    );
    if (rules == null) return null;
    return ProjectCalendars(
      rules: rules,
      schedules: schedulesByWorkcenter(
        await _projectSchedules(projectId).get(),
      ),
    );
  }

  /// The pattern, its shifts, the project's exceptions and the workcenters a
  /// line's exception reaches, as one query.
  ///
  /// One, so that all four change together: no calendar is ever built from a new
  /// pattern and the old one's shifts. The price is repeated rows, which
  /// [_rulesOf] folds back: an exception comes once for every shift, and a line's
  /// once for every shift and every workcenter on the line.
  JoinedSelectStatement<HasResultSet, dynamic> _calendarRules(
    String projectId,
    String shiftPatternId,
  ) =>
      _db.select(_db.shiftPatterns).join([
          leftOuterJoin(
            _db.patternShifts,
            _db.patternShifts.patternId.equalsExp(_db.shiftPatterns.id),
          ),
          leftOuterJoin(
            _db.calendarExceptions,
            _db.calendarExceptions.projectId.equals(projectId),
          ),
          leftOuterJoin(
            _db.workcenterLines,
            _db.workcenterLines.lineId.equalsExp(
              _db.calendarExceptions.scopeId,
            ),
          ),
        ])
        ..where(_db.shiftPatterns.id.equals(shiftPatternId))
        // `scopeId` decides where two lines both say something about a day at a
        // workcenter they share: the later one wins ([resolveExceptions]).
        ..orderBy([
          OrderingTerm(expression: _db.calendarExceptions.date),
          OrderingTerm(expression: _db.calendarExceptions.scopeId),
        ]);

  CalendarRules? _rulesOf(List<TypedResult> rows) {
    if (rows.isEmpty) return null;
    final shifts = <String, PatternShift>{};
    final exceptions = <String, ScopedCalendarException>{};
    final linesByWorkcenter = <String, Set<String>>{};
    for (final row in rows) {
      final shift = row.readTableOrNull(_db.patternShifts);
      if (shift != null) shifts[shift.id] = shift;
      final exception = row.readTableOrNull(_db.calendarExceptions);
      if (exception != null) {
        exceptions[exception.id] ??= _toException(exception);
      }
      final link = row.readTableOrNull(_db.workcenterLines);
      if (link != null) {
        (linesByWorkcenter[link.workcenterId] ??= {}).add(link.lineId);
      }
    }
    return CalendarRules(
      pattern: _resources.patternSpecOf(
        rows.first.readTable(_db.shiftPatterns),
        shifts.values,
      ),
      exceptions: [...exceptions.values],
      linesByWorkcenter: linesByWorkcenter,
    );
  }

  static ScopedCalendarException _toException(CalendarException row) =>
      ScopedCalendarException(
        date: row.date,
        kind: row.kind,
        scope: row.scope,
        // Back to null at the boundary, so nothing above this line has to know
        // about the sentinel.
        scopeId: row.scopeId.isEmpty ? null : row.scopeId,
        operatorsPerShift: row.operatorsPerShift == null
            ? null
            : parseOperatorsPerShift(row.operatorsPerShift),
      );
}
