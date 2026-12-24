import 'dart:io';

import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flowmap/src/features/demand/application/demand_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/documents/application/templates_providers.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flow_template.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/projects/application/projects_providers.dart';
import 'package:flowmap/src/features/resources/application/resources_providers.dart';
import 'package:flowmap/src/features/schedules/application/project_calendars.dart';
import 'package:flowmap/src/features/schedules/application/schedules_providers.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'stored_plant.dart';

/// What reaches the map, and what it costs (DESIGN.md §16.25).
///
/// The map is computed from providers and loads nothing, so an input it does not
/// watch is a figure that stays on screen after it stopped being true. Each of
/// them is here: a real database under the real providers, a map held open, one
/// edit written, and the map compared with one opened afresh on what is stored.
void main() {
  late StoredPlant plant;
  late ProviderContainer container;
  late OpenMap map;

  setUp(() async {
    plant = await StoredPlant.create();
    container = plant.open();
    map = OpenMap(container, plant.studyId);
    await map.settled(plant.selects);
  });

  tearDown(() async {
    container.dispose();
    await plant.db.close();
  });

  /// The map of [studyId] as nothing kept from before the edit could draw it.
  Future<List<Object?>> afresh(String studyId) async {
    final other = plant.open();
    try {
      return drawn(await OpenMap(other, studyId).settled(plant.selects));
    } finally {
      other.dispose();
    }
  }

  /// That [edit] moves [figure], and leaves the open map as a fresh one is.
  ///
  /// Every map drawn on the way is one of those two, so no frame puts a figure
  /// from before the edit beside one from after it.
  void reaches(
    String input,
    Future<void> Function() edit,
    Object? Function(FlowView view) figure,
  ) {
    test(input, () async {
      final before = map.view!;
      map.states.clear();

      await edit();
      final after = await map.settled(plant.selects);

      expect(figure(after), isNot(figure(before)));
      final stored = await afresh(plant.studyId);
      expect(drawn(after), stored);
      for (final state in map.states) {
        if (state.value case final view?) {
          expect(drawn(view), anyOf(equals(drawn(before)), equals(stored)));
        }
      }
    });
  }

  Future<void> close(CalendarExceptionScope scope, [String? scopeId]) =>
      plant.schedules.addExceptionRange(
        projectId: plant.projectId,
        from: DateTime(2026, 8, 3),
        to: DateTime(2026, 8, 7),
        kind: CalendarExceptionKind.nonWorking,
        scope: scope,
        scopeId: scopeId,
      );

  Future<void> restaff({
    List<int> operators = const [1, 1, 1],
    double availability = 0.8,
    double rework = 0.1,
  }) => plant.schedules.updateWorkcenterSchedulePeriod(
    plant.cld01Schedule,
    startDate: DateTime(2026),
    endDate: DateTime(2026, 12, 31),
    operatorsPerShift: operators,
    availability: availability,
    rework: rework,
  );

  group('the calendar reaches the map:', () {
    reaches(
      'the weekdays of the shift pattern',
      () => plant.resources.updateShiftPattern(
        plant.abc,
        name: 'ABC',
        cycleType: ShiftCycleType.fixedWeekly,
        workingWeekdays: 0x3f,
      ),
      (view) => view.workingDaysPerWeek,
    );
    reaches(
      'the shifts of the pattern',
      () => plant.resources.setPatternShifts(plant.abc, const [
        ShiftWindow(
          label: 'A',
          position: 0,
          startMinute: 6 * 60,
          endMinute: 14 * 60,
        ),
      ]),
      (view) => view.nodes.first.openPerWorkingDay,
    );
    reaches(
      'the project moved to another pattern',
      () => plant.projects.updateProject(
        plant.projectId,
        name: 'FlowMap example',
        shiftPatternId: plant.abcd,
      ),
      (view) => view.nodes.first.openPerWorkingDay,
    );
    reaches(
      'a day closed for the plant',
      () => close(CalendarExceptionScope.plant),
      (view) => view.nodes.first.openInPeriod,
    );
    reaches(
      'a day closed for the line',
      () => close(CalendarExceptionScope.productionLine, plant.line1),
      (view) => view.nodes.first.openInPeriod,
    );
    reaches(
      'a day closed for one workcenter',
      () => close(CalendarExceptionScope.workcenter, plant.cld01),
      (view) => view.nodes.first.openInPeriod,
    );

    test('a workcenter moved off a closed line', () async {
      await close(CalendarExceptionScope.productionLine, plant.line1);
      final closed = await map.settled(plant.selects);

      await plant.resources.setWorkcenterLines(plant.cld01, {plant.line2});
      final after = await map.settled(plant.selects);

      expect(
        after.nodes.first.openInPeriod,
        greaterThan(closed.nodes.first.openInPeriod),
      );
      expect(drawn(after), await afresh(plant.studyId));
    });

    test('a closed day taken back', () async {
      final open = map.view!;
      await close(CalendarExceptionScope.plant);
      await map.settled(plant.selects);

      for (final day
          in await plant.db.select(plant.db.calendarExceptions).get()) {
        await plant.schedules.deleteException(day.id);
      }

      expect(drawn(await map.settled(plant.selects)), drawn(open));
    });
  });

  group('the schedules reach the map:', () {
    reaches(
      'staffing',
      () => restaff(operators: [2, 1, 0]),
      (view) => view.nodes.first.operatorsPerShift,
    );
    reaches(
      'availability',
      () => restaff(availability: 0.5),
      (view) => view.nodes.first.capacityInPeriod,
    );
    reaches(
      'rework',
      () => restaff(rework: 0.3),
      (view) => view.nodes.first.rework,
    );
    reaches(
      'a schedule deleted',
      () => plant.schedules.deleteWorkcenterSchedulePeriod(plant.cld01Schedule),
      (view) => view.nodes.first.problems,
    );
    reaches(
      'the takt',
      () => plant.schedules.updateTaktPeriod(
        plant.taktId,
        startDate: DateTime(2026),
        endDate: DateTime(2026, 12, 31),
        takt: 3,
        unit: TaktUnit.days,
      ),
      (view) => view.nodes.first.processTime,
    );
  });

  group('the plant reaches the map:', () {
    Future<void> edit({
      String name = 'CLD-01',
      String? typeId,
      int units = 1,
    }) => plant.resources.updateWorkcenter(
      plant.cld01,
      name: name,
      typeId: typeId ?? plant.claddingId,
      parallelCapacity: units,
    );

    reaches(
      'how many machines a workcenter has',
      () => edit(units: 2),
      (view) => view.nodes.first.capacityInPeriod,
    );
    reaches(
      'what a workcenter is called',
      () => edit(name: 'CLD-08'),
      (view) => view.nodes.first.title,
    );
    reaches(
      'a workcenter archived',
      () => plant.resources.setWorkcenterArchived(plant.cld01, true),
      (view) => view.nodes.first.problems,
    );
    reaches(
      'a type paced by its people',
      () => plant.resources.updateWorkcenterType(
        plant.claddingId,
        name: 'Cladding',
        labourPaced: true,
      ),
      (view) => view.nodes.first.labourPaced,
    );
    reaches(
      'what a type is called',
      () =>
          plant.resources.renameWorkcenterType(plant.claddingId, 'Cladding 2'),
      (view) => view.nodes.first.typeName,
    );
    reaches(
      'what a pool is called',
      () => plant.resources.renamePool(
        plant.poolId,
        'Cladding pool · Cell 2B/2C',
      ),
      (view) => view.nodes.last.title,
    );
    reaches(
      'who is in a pool',
      () => plant.resources.setPoolMembers(plant.poolId, {
        plant.cld02,
        plant.cld03,
        plant.hbm01,
      }),
      (view) => view.nodes.last.capacityInPeriod,
    );
    reaches(
      'the queue in front of a workcenter',
      () => plant.queues.saveQueue(
        projectId: plant.projectId,
        targetId: plant.cld01,
        rule: DispatchRule.lifo,
        capacity: 3,
        stockMode: InventoryMode.quantity,
        stockQuantity: 6,
      ),
      (view) => view.nodes.first.queue?.quantity,
    );
  });

  test('a pool is costed by every machine in it', () {
    final [_, mill, pool] = map.view!.nodes;
    expect(pool.poolMemberCount, 2);
    expect(pool.capacityInPeriod, mill.capacityInPeriod * 2);
  });

  group('the study reaches the map:', () {
    reaches(
      'what a step asks for',
      () => plant.studies.updateStep(
        plant.steps.first,
        workcenterId: plant.cld01,
        equivalentValue: 1,
        equivalentUnit: TaktUnit.days,
      ),
      (view) => view.nodes.first.processTime,
    );
    reaches(
      'a step sent to a workcenter the map had not needed',
      () => plant.studies.updateStep(plant.steps[1], workcenterId: plant.cld02),
      (view) => view.nodes[1].title,
    );
    reaches(
      'a step moved',
      () => plant.studies.moveNode(plant.studyId, 0, 2),
      (view) => [for (final step in view.nodes) step.id],
    );
    reaches(
      'a step added',
      () => plant.studies.insertStep(
        studyId: plant.studyId,
        atPosition: 1,
        workcenterId: plant.cld03,
      ),
      (view) => view.nodes.length,
    );
    reaches(
      'a step deleted',
      () => plant.studies.deleteNode(plant.studyId, plant.steps[1]),
      (view) => view.nodes.length,
    );
    reaches(
      'the pile at the end of the line',
      () => plant.studies.setFlowEnd(
        plant.studyId,
        inbound: false,
        name: 'Assembly',
        stock: 12,
      ),
      (view) => view.outbound?.wait,
    );
  });

  group('the demand reaches the map:', () {
    void showing(FlowDataSource source) => setUp(() async {
      container
          .read(flowDataSourceSelectionProvider(plant.studyId).notifier)
          .select(source);
      await map.settled(plant.selects);
    });

    /// That [edit] moves the first box to [hours] of work with its rework.
    void costs(String input, Future<void> Function() edit, num hours) =>
        test(input, () async {
          await edit();
          final view = await map.settled(plant.selects);
          expect(
            view.nodes.first.measuredProcessTime?.inMinutes,
            (hours * 60).round(),
          );
        });

    group('one part', () {
      showing(FlowDataSource.singlePart);

      costs('as it is stored', () async {}, 5 * 2 * 1.1);
      costs(
        'its process time',
        () => plant.demand.setProcessTime(
          partId: plant.partId,
          nodeId: plant.steps.first,
          time: const Duration(hours: 9),
        ),
        9 * 2 * 1.1,
      );
      costs('its batch', () async {
        final order = (await plant.demand.loadOrders(plant.studyId)).single;
        await plant.demand.updateOrder(
          order.id,
          partId: plant.partId,
          needDate: order.needDate,
          batchSize: 4,
        );
      }, 5 * 4 * 1.1);
      costs(
        'a batch typed on the toolbar',
        () async => container
            .read(flowBatchOverrideProvider(plant.studyId).notifier)
            .set(1),
        5 * 1.1,
      );
      costs('another part chosen', () async {
        final other = await plant.demand.createPart(
          studyId: plant.studyId,
          partNumber: 'PN-1002',
        );
        await plant.demand.setProcessTime(
          partId: other,
          nodeId: plant.steps.first,
          time: const Duration(hours: 1),
        );
        container
            .read(selectedDemandPartProvider(plant.studyId).notifier)
            .select(other);
      }, 1 * 1.1);
    });

    group('the mix', () {
      showing(FlowDataSource.weightedVariants);

      test('an order due in the period', () async {
        final other = await plant.demand.createPart(
          studyId: plant.studyId,
          partNumber: 'PN-1002',
        );
        await plant.demand.setProcessTime(
          partId: other,
          nodeId: plant.steps.first,
          time: const Duration(hours: 1),
        );
        final before = await map.settled(plant.selects);

        await plant.demand.createOrder(
          studyId: plant.studyId,
          partId: other,
          needDate: DateTime(2026, 8, 25),
          batchSize: 2,
        );
        final after = await map.settled(plant.selects);

        // Five hours a piece for two pieces, and one for the other two, in
        // orders of two and with a tenth done again.
        expect(before.nodes.first.measuredProcessTime!.inMinutes, 660);
        expect(after.nodes.first.measuredProcessTime!.inMinutes, 396);
      });
    });

    test('the month being looked at', () async {
      final august = map.view!;
      container.read(viewedPeriodProvider(plant.studyId).notifier).next();
      final september = await map.settled(plant.selects);
      expect(september.asOf, DateTime(2026, 9));
      expect(
        september.nodes.first.openInPeriod,
        isNot(august.nodes.first.openInPeriod),
      );
    });
  });

  group('switching', () {
    test('a project shows its own hours, and only its own', () async {
      final weekend = await plant.projects.createProject(
        name: 'Weekend',
        plantId: plant.plantId,
        shiftPatternId: plant.abcd,
      );
      await plant.staff(plant.cld01, project: weekend);
      final other = await plant.addStudy(weekend, name: 'Weekend');
      await close(CalendarExceptionScope.plant);
      final here = await map.settled(plant.selects);

      final there = OpenMap(container, other.id);
      final shown = await there.settled(plant.selects);

      expect(shown.workingDaysPerWeek, 7);
      expect(here.workingDaysPerWeek, 5);
      final stored = await afresh(other.id);
      for (final state in there.states) {
        if (state.value case final view?) expect(drawn(view), stored);
      }
      expect(drawn(map.view!), await afresh(plant.studyId));
    });

    test('a template applied is drawn with the hours of the project', () async {
      final folder = Directory.systemTemp.createTempSync('flowmap');
      addTearDown(() => folder.deleteSync(recursive: true));
      final template = await FlowTemplate.fromDatabase(
        plant.db,
        studyId: plant.studyId,
        includeDemand: true,
      );
      final file = File('${folder.path}/line.flowtemplate')
        ..writeAsBytesSync(template.write());

      final result = await applyTemplate(
        plant.db,
        projectId: plant.projectId,
        file: file,
      );
      final applied = OpenMap(container, result.studyId);
      final view = await applied.settled(plant.selects);

      expect(view.nodes, hasLength(3));
      expect(view.nodes.first.openInPeriod, map.view!.nodes.first.openInPeriod);
      expect(drawn(view), await afresh(result.studyId));
    });

    group('another version of the document opened', () {
      late File file;

      /// Every table the map is drawn from says something else in [file] than in
      /// the plant that is open.
      setUp(() async {
        final folder = Directory.systemTemp.createTempSync('flowmap');
        file = File('${folder.path}/line.flowmap');
        addTearDown(() => folder.deleteSync(recursive: true));
        final original = await DocumentStore(
          plant.db,
        ).capture(projectId: plant.projectId, projectName: 'FlowMap example');

        await close(CalendarExceptionScope.plant);
        await restaff(availability: 0.5);
        await plant.resources.updateWorkcenter(
          plant.cld01,
          name: 'CLD-08',
          typeId: plant.claddingId,
          parallelCapacity: 2,
        );
        await plant.schedules.updateTaktPeriod(
          plant.taktId,
          startDate: DateTime(2026),
          endDate: DateTime(2026, 12, 31),
          takt: 3,
          unit: TaktUnit.days,
        );
        await plant.queues.saveQueue(
          projectId: plant.projectId,
          targetId: plant.cld01,
          rule: DispatchRule.lifo,
          capacity: 3,
          stockMode: InventoryMode.quantity,
          stockQuantity: 12,
        );
        final order = (await plant.demand.loadOrders(plant.studyId)).single;
        await plant.demand.updateOrder(
          order.id,
          partId: plant.partId,
          needDate: order.needDate,
          batchSize: 4,
        );
        await plant.demand.setProcessTime(
          partId: plant.partId,
          nodeId: plant.steps.first,
          time: const Duration(hours: 9),
        );
        final version = await DocumentStore(
          plant.db,
        ).capture(projectId: plant.projectId, projectName: 'FlowMap example');
        file.writeAsBytesSync(version.write());

        await DocumentStore(plant.db).load(original);
        DocumentSession.announceLoad(plant.db);
        await map.settled(plant.selects);
        addTearDown(
          () => container.read(openDocumentProvider.notifier).close(),
        );
      });

      Future<void> open() => container
          .read(openDocumentProvider.notifier)
          .open(file.path, user: 'alice', machine: 'Desktop');

      for (final source in FlowDataSource.values) {
        test('is drawn whole or not at all: ${source.name}', () async {
          container
              .read(flowDataSourceSelectionProvider(plant.studyId).notifier)
              .select(source);
          final before = drawn(await map.settled(plant.selects));
          map.states.clear();

          await open();
          final after = await map.settled(plant.selects);

          expect(after.nodes.first.availability, 0.5);
          final shown = [
            for (final state in map.states)
              if (state.value case final view?) drawn(view),
          ];
          expect(shown, everyElement(drawn(after)));
          expect(drawn(after), isNot(before));
        });
      }

      test('while the map was closed', () async {
        map.close();
        await open();
        final reopened = OpenMap(container, plant.studyId);
        final after = await reopened.settled(plant.selects);

        expect(after.nodes.first.availability, 0.5);
        for (final state in reopened.states) {
          if (state.value case final view?) expect(drawn(view), drawn(after));
        }
      });
    });

    for (final table in const [
      'studies',
      'projects',
      'flow_nodes',
      'shift_patterns',
      'workcenter_schedule_periods',
      'workcenters',
      'workcenter_types',
      'workcenter_pools',
      'workcenter_pool_members',
      'takt_periods',
      'project_queues',
      'demand_orders',
      'demand_parts',
      'part_process_times',
    ]) {
      test('no map until $table is read from the document opened', () async {
        final before = map.view!;
        plant.selects.hold(table);

        DocumentSession.announceLoad(plant.db);
        container.read(documentDatabaseProvider.notifier).replaced();
        for (var i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        expect(map.view, isNull);

        plant.selects.release();
        expect(drawn(await map.settled(plant.selects)), drawn(before));
      });

      test(
        'the error, and no map, when $table cannot be read from it',
        () async {
          final before = map.view!;
          plant.selects.failing = table;
          map.states.clear();

          DocumentSession.announceLoad(plant.db);
          container.read(documentDatabaseProvider.notifier).replaced();
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
          final flow = container.read(flowViewProvider(plant.studyId));
          expect(flow.isLoading, isFalse);
          expect('${flow.error}', contains(table));
          expect(map.states.map((state) => state.value), everyElement(isNull));

          plant.selects.failing = null;
          container.read(documentDatabaseProvider.notifier).replaced();
          expect(drawn(await map.settled(plant.selects)), drawn(before));
        },
      );
    }

    test('no hours until the project says which pattern it works', () async {
      // As the run does, which watches them without a map open.
      final hours = container.listen(
        projectCalendarsProvider(plant.projectId),
        (_, _) {},
      );
      plant.selects.hold('projects');
      DocumentSession.announceLoad(plant.db);
      container.read(documentDatabaseProvider.notifier).replaced();
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(hours.read().isLoading, isTrue);
      plant.selects.release();
      await map.settled(plant.selects);
    });

    test('a study deleted leaves no map', () async {
      await plant.studies.deleteStudy(plant.studyId);
      for (var i = 0; i < 100 && map.view != null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      final flow = container.read(flowViewProvider(plant.studyId));
      expect(flow.hasValue, isTrue);
      expect(flow.value, isNull);
    });
  });

  group('until everything is loaded', () {
    /// A map opened with [override] in it, which never gets as far as a view.
    Future<AsyncValue<FlowView?>> opened(Override override) async {
      final other = plant.open([override]);
      addTearDown(other.dispose);
      final opened = OpenMap(other, plant.studyId);
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(opened.view, isNull);
      return other.read(flowViewProvider(plant.studyId));
    }

    /// Nothing, and never the end of it.
    Stream<T> never<T>() => const Stream.empty();

    final missing = <String, Override Function()>{
      'its study': () =>
          studyProvider(plant.studyId).overrideWith((ref) => never()),
      'its project': () =>
          projectProvider(plant.projectId).overrideWith((ref) => never()),
      'its steps': () =>
          flowNodesProvider(plant.studyId).overrideWith((ref) => never()),
      'its hours': () => calendarRulesProvider((
        projectId: plant.projectId,
        shiftPatternId: plant.abc,
      )).overrideWith((ref) => never()),
      'its staffing': () => projectSchedulesProvider(
        plant.projectId,
      ).overrideWith((ref) => never()),
      'its workcenters': () =>
          workcentersProvider(plant.plantId).overrideWith((ref) => never()),
      'its pools': () =>
          poolsProvider(plant.plantId).overrideWith((ref) => never()),
      'who is in its pools': () =>
          poolMembershipProvider(plant.plantId).overrideWith((ref) => never()),
      'its types': () => workcenterTypesProvider.overrideWith((ref) => never()),
      'which types people pace': () =>
          labourPacedTypeIdsProvider.overrideWith((ref) => never()),
      'its takt': () => taktPeriodsProvider((
        projectId: plant.projectId,
        productionLineId: plant.line1,
      )).overrideWith((ref) => never()),
      'its queues': () =>
          projectQueuesProvider(plant.projectId).overrideWith((ref) => never()),
      'its orders': () =>
          demandOrdersProvider(plant.studyId).overrideWith((ref) => never()),
      'its parts': () =>
          demandPartsProvider(plant.studyId).overrideWith((ref) => never()),
      'its process times': () =>
          processTimesProvider(plant.studyId).overrideWith((ref) => never()),
    };
    for (final MapEntry(key: input, value: without) in missing.entries) {
      test('the map is loading, not drawn without $input', () async {
        final flow = await opened(without());
        expect(flow.isLoading, isTrue);
        expect(flow.hasError, isFalse);
      });
    }

    test('the hours are loading too, rather than missing', () async {
      final other = plant.open([missing['its project']!()]);
      addTearDown(other.dispose);
      expect(
        other
            .listen(projectCalendarsProvider(plant.projectId), (_, _) {})
            .read(),
        isA<AsyncLoading<ProjectCalendars?>>(),
      );
    });

    test('and missing once the project is gone', () async {
      final other = plant.open([
        projectProvider(
          plant.projectId,
        ).overrideWith((ref) => Stream.value(null)),
      ]);
      addTearDown(other.dispose);
      final hours = other.listen(
        projectCalendarsProvider(plant.projectId),
        (_, _) {},
      );
      await other.read(projectProvider(plant.projectId).future);
      await other.pump();
      expect(hours.read(), const AsyncData<ProjectCalendars?>(null));

      final map = OpenMap(other, plant.studyId);
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(map.states.last, const AsyncData<FlowView?>(null));
    });

    test('a read that fails says so', () async {
      final flow = await opened(
        projectSchedulesProvider(
          plant.projectId,
        ).overrideWith((ref) => Stream.error('no such table')),
      );
      expect(flow.error, 'no such table');
    });
  });

  group('what an edit costs:', () {
    /// Forgets what opening the map cost.
    void ready() {
      plant.selects.seen.clear();
      map.states.clear();
    }

    test(
      'opening a map reads its calendars and schedules in two queries',
      () async {
        for (var i = 0; i < 12; i++) {
          final id = await plant.resources.createWorkcenter(
            plantId: plant.plantId,
            name: 'CLD-${'${i + 4}'.padLeft(2, '0')}',
            lineIds: {plant.line1, plant.line2},
          );
          await plant.staff(id);
          await plant.studies.insertStep(
            studyId: plant.studyId,
            atPosition: 0,
            workcenterId: id,
          );
        }
        await close(CalendarExceptionScope.plant);
        plant.selects.seen.clear();

        final other = plant.open();
        addTearDown(other.dispose);
        final view = await OpenMap(other, plant.studyId).settled(plant.selects);

        expect(view.nodes, hasLength(15));
        expect(plant.selects.ofCalendars, hasLength(2));
      },
    );

    test('a process time redraws the map once and reads no calendar', () async {
      container
          .read(flowDataSourceSelectionProvider(plant.studyId).notifier)
          .select(FlowDataSource.singlePart);
      await map.settled(plant.selects);
      ready();

      await plant.demand.setProcessTime(
        partId: plant.partId,
        nodeId: plant.steps.first,
        time: const Duration(hours: 9),
      );
      final view = await map.settled(plant.selects);

      expect(view.nodes.first.measuredProcessTime!.inHours, 19);
      expect(map.states, hasLength(1));
      expect(plant.selects.ofCalendars, isEmpty);
    });

    test('so does a step, which touches its study as well', () async {
      ready();

      await plant.studies.updateStep(
        plant.steps.first,
        workcenterId: plant.cld01,
        setupValue: 3,
        setupUnit: TaktUnit.hours,
      );
      final view = await map.settled(plant.selects);

      expect(view.nodes.first.node.setupValue, 3);
      expect(map.states, hasLength(1));
      expect(plant.selects.ofCalendars, isEmpty);
    });

    test('the hours already worked out are kept across it', () async {
      final kept = container.read(projectCalendarsProvider(plant.projectId));
      // The days a calendar has walked are in the calendar.
      expect(
        kept.requireValue!.of(plant.cld01).calendar,
        same(kept.requireValue!.of(plant.cld01).calendar),
      );
      await plant.studies.updateStep(plant.steps.first, setupValue: 3);
      await map.settled(plant.selects);
      expect(
        container.read(projectCalendarsProvider(plant.projectId)).value,
        same(kept.value),
      );
    });

    test(
      'renaming the project opens nothing, so it reads no calendar',
      () async {
        final kept = container.read(projectCalendarsProvider(plant.projectId));
        ready();
        await plant.projects.updateProject(
          plant.projectId,
          name: 'FlowMap example 2',
          shiftPatternId: plant.abc,
        );
        await map.settled(plant.selects);
        expect(plant.selects.ofCalendars, isEmpty);
        expect(
          container.read(projectCalendarsProvider(plant.projectId)).value,
          same(kept.value),
        );
      },
    );

    test('an edit in another study leaves this map alone', () async {
      final other = await plant.addStudy(plant.projectId, name: 'Cell 2C');
      await map.settled(plant.selects);
      ready();

      await plant.studies.updateStep(
        other.steps.first,
        workcenterId: plant.cld01,
        setupValue: 3,
        setupUnit: TaktUnit.hours,
      );
      await map.settled(plant.selects);

      expect(map.states, isEmpty);
    });
  });
}
