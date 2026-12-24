import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/demand/data/demand_repository.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/data/flow_queues_repository.dart';
import 'package:flowmap/src/features/projects/data/projects_repository.dart';
import 'package:flowmap/src/features/resources/data/resources_repository.dart';
import 'package:flowmap/src/features/schedules/data/schedules_repository.dart';
import 'package:flowmap/src/features/studies/data/studies_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// Every SELECT the database has been asked, for the tests that count them.
class Selects extends QueryInterceptor {
  final List<String> seen = [];

  String? _held;
  Completer<void>? _release;

  /// Keeps every SELECT from [table] waiting until [release].
  void hold(String table) {
    _held = table;
    _release = Completer();
  }

  void release() => _release!.complete();

  /// The table whose every SELECT fails, if any.
  String? failing;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    seen.add(statement);
    if (statement.contains('FROM "$_held"')) await _release!.future;
    if (statement.contains('FROM "$failing"')) throw StateError(failing!);
    return super.runSelect(executor, statement, args);
  }

  /// The ones that read what a calendar or a schedule is made of.
  Iterable<String> get ofCalendars => seen.where(
    RegExp(
      'shift_patterns|pattern_shifts|calendar_exceptions|workcenter_lines'
      '|workcenter_schedule_periods',
    ).hasMatch,
  );
}

/// A small plant with one study, in a real database: CLD-01, then HBM-01, then
/// a pool of CLD-02 and CLD-03. The first period is August 2026.
class StoredPlant {
  StoredPlant._(this.db, this.selects);

  final AppDatabase db;
  final Selects selects;

  late final resources = ResourcesRepository(db);
  late final projects = ProjectsRepository(db);
  late final schedules = SchedulesRepository(db, resources);
  late final studies = StudiesRepository(db);
  late final demand = DemandRepository(db);
  late final queues = FlowQueuesRepository(db);

  late final String plantId;
  late final String cellId;
  late final String line1;
  late final String line2;
  late final String cld01;
  late final String hbm01;
  late final String cld02;
  late final String cld03;
  late final String poolId;
  late final String claddingId;

  /// Three shifts, Monday to Friday.
  late final String abc;

  /// Two shifts, every day.
  late final String abcd;
  late final String projectId;
  late final String studyId;
  late final List<String> steps;
  late final String partId;
  late final String taktId;
  late final String cld01Schedule;

  static Future<StoredPlant> create() async {
    final selects = Selects();
    final plant = StoredPlant._(
      AppDatabase(NativeDatabase.memory().interceptWith(selects)),
      selects,
    );
    await plant._fill();
    return plant;
  }

  Future<void> _fill() async {
    plantId = await resources.createPlant(name: 'Demo Plant');
    cellId = await resources.createCell(plantId: plantId, name: 'Cell 1');
    line1 = await resources.createLine(cellId: cellId, name: 'Line 1A');
    line2 = await resources.createLine(cellId: cellId, name: 'Line 1B');
    final types = await resources.watchWorkcenterTypes().first;
    claddingId = types.firstWhere((t) => t.name == 'Cladding').id;
    final patterns = await resources.watchShiftPatterns().first;
    abc = patterns.firstWhere((p) => p.name == 'ABC').id;
    abcd = patterns.firstWhere((p) => p.name == 'ABCD').id;
    projectId = await projects.createProject(
      name: 'FlowMap example',
      plantId: plantId,
      shiftPatternId: abc,
    );

    Future<String> workcenter(String name, {String? typeId}) =>
        resources.createWorkcenter(
          plantId: plantId,
          name: name,
          typeId: typeId,
          lineIds: {line1},
        );
    cld01 = await workcenter('CLD-01', typeId: claddingId);
    hbm01 = await workcenter('HBM-01');
    cld02 = await workcenter('CLD-02');
    cld03 = await workcenter('CLD-03');
    poolId = await resources.createPool(
      plantId: plantId,
      name: 'Cladding pool',
    );
    await resources.setPoolMembers(poolId, {cld02, cld03});

    cld01Schedule = await staff(cld01);
    for (final id in [hbm01, cld02, cld03]) {
      await staff(id);
    }
    taktId = await schedules.createTaktPeriod(
      projectId: projectId,
      productionLineId: line1,
      startDate: DateTime(2026),
      endDate: DateTime(2026, 12, 31),
      takt: 2,
      unit: TaktUnit.days,
    );

    final study = await addStudy(projectId, name: 'Cell 2B');
    studyId = study.id;
    steps = study.steps;
    partId = await demand.createPart(studyId: studyId, partNumber: 'PN-1001');
    for (final step in steps) {
      await demand.setProcessTime(
        partId: partId,
        nodeId: step,
        time: const Duration(hours: 5),
      );
    }
    await demand.createOrder(
      studyId: studyId,
      partId: partId,
      needDate: DateTime(2026, 8, 20),
      batchSize: 2,
    );
    // Two hours of setup, so that an order's figure on a box is not only its
    // process time.
    await studies.updateStep(
      steps.first,
      workcenterId: cld01,
      setupValue: 2,
      setupUnit: TaktUnit.hours,
    );
  }

  /// One person on every shift of [workcenterId] all through 2026.
  Future<String> staff(String workcenterId, {String? project}) =>
      schedules.createWorkcenterSchedulePeriod(
        projectId: project ?? projectId,
        workcenterId: workcenterId,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        operatorsPerShift: const [1, 1, 1],
        availability: 0.8,
        rework: 0.1,
      );

  /// Another study of the same three steps, on line 1 unless [line] says.
  Future<({String id, List<String> steps})> addStudy(
    String project, {
    required String name,
    String? line,
  }) async {
    final id = await studies.createStudy(
      projectId: project,
      productionCellId: cellId,
      productionLineId: line ?? line1,
      name: name,
    );
    return (
      id: id,
      steps: [
        await studies.insertStep(
          studyId: id,
          atPosition: 0,
          workcenterId: cld01,
        ),
        await studies.insertStep(
          studyId: id,
          atPosition: 1,
          workcenterId: hbm01,
        ),
        await studies.insertStep(studyId: id, atPosition: 2, poolId: poolId),
      ],
    );
  }

  /// Everything the app keeps between reads, over this database.
  ///
  /// A provider that fails is not tried again: Riverpod would, for half a minute,
  /// before saying so.
  ProviderContainer open([List<Override> overrides = const []]) =>
      ProviderContainer(
        retry: (_, _) => null,
        overrides: [appDatabaseProvider.overrideWithValue(db), ...overrides],
      );
}

/// One study's map kept open, as the Flow tab keeps it, with every state it has
/// been in.
class OpenMap {
  OpenMap(this.container, this.studyId) {
    // Kept alive as the toolbar keeps them.
    container
      ..listen(viewedPeriodProvider(studyId), (_, _) {})
      ..listen(flowDataSourceSelectionProvider(studyId), (_, _) {})
      ..listen(flowBatchOverrideProvider(studyId), (_, _) {});
    _map = container.listen(
      flowViewProvider(studyId),
      (_, next) => states.add(next),
    );
    final period = container.read(viewedPeriodProvider(studyId).notifier);
    while (_shown.isAfter(DateTime(2026, 8))) {
      period.previous();
    }
    while (_shown.isBefore(DateTime(2026, 8))) {
      period.next();
    }
  }

  final ProviderContainer container;
  final String studyId;
  final List<AsyncValue<FlowView?>> states = [];
  late final ProviderSubscription<AsyncValue<FlowView?>> _map;

  /// Leaves the map, as another tab does: nothing listens to it any more.
  void close() => _map.close();

  DateTime get _shown => container.read(viewedPeriodProvider(studyId)).anchor;

  FlowView? get view => container.read(flowViewProvider(studyId)).value;

  /// The map once it has one, and once nothing has read the database or redrawn
  /// it for [quiet] turns.
  Future<FlowView> settled(Selects selects, {int quiet = 8}) async {
    var still = 0;
    var reads = -1;
    var drawn = -1;
    for (var i = 0; i < 2000 && (still < quiet || view == null); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      still = reads == selects.seen.length && drawn == states.length
          ? still + 1
          : 0;
      reads = selects.seen.length;
      drawn = states.length;
    }
    return view!;
  }
}

/// Everything [view] draws, to compare two of them by.
///
/// The boxes and the queues in front of them compare themselves by every field.
/// When the study was last touched is left out: nothing shows it, and it does not
/// redraw the map on its own.
List<Object?> drawn(FlowView view) => [
  view.study.copyWith(updatedAt: view.study.createdAt),
  ...view.nodes,
  for (final stock in view.endStock) ...[
    stock.end,
    stock.quantity,
    stock.wait,
    stock.referenceWorkingDay,
  ],
  view.asOf,
  view.periodEnd,
  view.takt?.value,
  view.takt?.unit,
  view.taktMissing,
  view.taktCarriedForward,
  view.taktChange?.at,
  view.taktChange?.to.value,
  view.scheduleVariesInPeriod,
  view.workingDaysPerWeek,
  view.dataSource,
  view.selectedPartNumber,
  view.demandBatchSize,
];
