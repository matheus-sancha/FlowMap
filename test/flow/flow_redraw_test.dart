import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/enums.dart';
import 'package:flowmap/src/features/flow/application/flow_layout.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_step_view.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/application/takt_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// When two states of the map are the same one (DESIGN.md §16.25).
///
/// A box, a queue and the canvas are each left as they are while what they draw
/// is equal to what it was. So equality that forgets a field is a figure that
/// stays on screen after it stopped being true, and equality that is never true
/// draws everything again at every edit.
void main() {
  final now = DateTime(2026, 8);

  FlowNode node(int position, {String? id, String? notes}) => FlowNode(
    id: id ?? 'node-$position',
    studyId: 'study-1',
    position: position,
    kind: FlowNodeKind.step,
    workcenterId: 'CLD-01',
    changeoverSeconds: 0,
    inventoryUsesWorkingTime: false,
    notes: notes,
    createdAt: now,
    updatedAt: now,
  );

  /// What a constructor calls the things it is given.
  Set<String> namesOf(Function constructor) => {
    for (final name in RegExp(
      r'(\w+)(?=[,}])',
    ).allMatches('${constructor.runtimeType}'.split('{').last))
      name.group(1)!,
  };

  /// The name a [Symbol] was written with: `Symbol("title")`.
  String nameOf(Symbol symbol) => '$symbol'.split('"')[1];

  final queue = <Symbol, Object?>{
    #targetId: 'CLD-01',
    #targetName: 'CLD-01',
    #wait: const Duration(hours: 4),
    #rule: DispatchRule.fifo,
    #capacity: 3,
    #quantity: 2,
    #unit: DurationUnit.hours,
    #isCalendarWait: false,
    #referenceWorkingDay: const Duration(hours: 15),
  };
  final otherQueue = <Symbol, Object?>{
    #targetId: 'CLD-02',
    #targetName: 'CLD-02',
    #wait: const Duration(hours: 5),
    #rule: DispatchRule.lifo,
    #capacity: 4,
    #quantity: 1,
    #unit: DurationUnit.days,
    #isCalendarWait: true,
    #referenceWorkingDay: const Duration(hours: 16),
  };
  FlowQueueView queueWith([Map<Symbol, Object?> changed = const {}]) =>
      Function.apply(FlowQueueView.new, const [], {...queue, ...changed})
          as FlowQueueView;

  // Lists made afresh each time, as every map computed has its own.
  Map<Symbol, Object?> step() => {
    #title: 'CLD-01',
    #typeName: 'Cladding',
    #poolMemberCount: null,
    #dataSource: FlowDataSource.flowEquivalent,
    #processTime: const Duration(hours: 6),
    #measuredProcessTime: const Duration(hours: 6),
    #standing: BalanceStanding.noLikeNeighbour,
    #equivalentProcessTime: const Duration(hours: 6),
    #changeover: const Duration(hours: 1),
    #samePartFraction: 0.0,
    #openPerWorkingDay: const Duration(hours: 22),
    #productivePerWorkingDay: const Duration(hours: 18),
    #openInPeriod: const Duration(hours: 480),
    #capacityInPeriod: const Duration(hours: 380),
    #labourPaced: false,
    #crewOnWork: 1,
    #crewInPeriod: 1.0,
    #operatorsAllocated: 3,
    #operatorsPerShift: [1, 1, 1],
    #availability: 0.8,
    #rework: 0.1,
    #problems: [StepProblem.noProcessTime],
    #usesLocalEquivalent: false,
    #scheduleCarriedForward: false,
    #queue: queueWith(),
  };
  final otherStep = <Symbol, Object?>{
    #title: 'CLD-02',
    #typeName: 'Machining - HBM',
    #poolMemberCount: 2,
    #dataSource: FlowDataSource.singlePart,
    #processTime: const Duration(hours: 7),
    #measuredProcessTime: const Duration(hours: 7),
    #standing: BalanceStanding.values.last,
    #equivalentProcessTime: const Duration(hours: 7),
    #changeover: const Duration(hours: 2),
    #samePartFraction: 0.5,
    #openPerWorkingDay: const Duration(hours: 21),
    #productivePerWorkingDay: const Duration(hours: 17),
    #openInPeriod: const Duration(hours: 470),
    #capacityInPeriod: const Duration(hours: 370),
    #labourPaced: true,
    #crewOnWork: 2,
    #crewInPeriod: 2.0,
    #operatorsAllocated: 4,
    #operatorsPerShift: [1, 1, 2],
    #availability: 0.7,
    #rework: 0.2,
    #problems: [StepProblem.unbound],
    #usesLocalEquivalent: true,
    #scheduleCarriedForward: true,
    #queue: queueWith({#wait: const Duration(hours: 5)}),
  };
  FlowStepView stepWith([
    Map<Symbol, Object?> changed = const {},
    FlowNode? row,
  ]) =>
      Function.apply(
            FlowStepView.new,
            [row ?? node(0)],
            {...step(), ...changed},
          )
          as FlowStepView;

  group('a queue', () {
    test('is the same one when every figure is', () {
      expect(queueWith(), queueWith());
      expect(queueWith().hashCode, queueWith().hashCode);
    });

    for (final MapEntry(key: field, value: changed) in otherQueue.entries) {
      test('is another when its ${nameOf(field)} is', () {
        expect(queueWith({field: changed}), isNot(queueWith()));
      });
    }

    test('has no figure this leaves out', () {
      expect(otherQueue.keys.map(nameOf), namesOf(FlowQueueView.new));
    });
  });

  group('a box', () {
    test('is the same one when every figure is', () {
      expect(stepWith(), stepWith());
      expect(stepWith().hashCode, stepWith().hashCode);
    });

    test('is another when anything on its step is', () {
      expect(
        stepWith(const {}, node(0, notes: 'Two passes')),
        isNot(stepWith()),
      );
    });

    for (final MapEntry(key: field, value: changed) in otherStep.entries) {
      test('is another when its ${nameOf(field)} is', () {
        expect(stepWith({field: changed}), isNot(stepWith()));
      });
    }

    test('has no figure this leaves out', () {
      expect(otherStep.keys.map(nameOf), namesOf(FlowStepView.new));
    });
  });

  group('the shape of the map', () {
    FlowShape shape(
      List<FlowStepView> nodes, {
      FlowEndStockView? inbound,
      FlowEndStockView? outbound,
    }) => FlowShape(
      layoutFlow(
        FlowView(
          study: Study(
            id: 'study-1',
            projectId: 'project-1',
            productionCellId: 'cell-1',
            productionLineId: 'line-1',
            name: 'Cell 2B',
            includeInSimulation: false,
            startBufferDays: 0,
            createdAt: now,
            updatedAt: now,
          ),
          nodes: nodes,
          asOf: now,
          periodEnd: DateTime(2026, 8, 31),
          granularity: PeriodGranularity.month,
          dataSource: FlowDataSource.flowEquivalent,
          takt: null,
          taktMissing: true,
          taktCarriedForward: false,
          scheduleVariesInPeriod: false,
          inbound: inbound,
          outbound: outbound,
        ),
      ),
    );
    FlowEndStockView pile(FlowEnd end, {int pieces = 5}) =>
        FlowEndStockView(end: end, quantity: pieces, wait: Duration.zero);

    final two = shape([
      stepWith(),
      stepWith({#queue: null}, node(1)),
    ]);

    test('is the same while only figures move', () {
      final moved = shape([
        stepWith({
          for (final field in otherStep.entries) field.key: field.value,
        }, node(0, notes: 'Two passes')),
        stepWith({#queue: null}, node(1)),
      ]);
      // A process time moves a rung's label and not the rung.
      expect(moved, two);
      expect(moved.hashCode, two.hashCode);
    });

    test('is another when a step is another, or stands elsewhere', () {
      expect(
        shape([
          stepWith(const {}, node(0, id: 'node-9')),
          stepWith({#queue: null}, node(1)),
        ]),
        isNot(two),
      );
      expect(
        shape([
          stepWith(),
          stepWith({#queue: null}, node(2, id: 'node-1')),
        ]),
        isNot(two),
      );
      expect(shape([stepWith()]), isNot(two));
    });

    test('is another when a link gains or loses its queue', () {
      // One nobody has set a rule for, whose link is drawn as an arrow is.
      final unruled = queueWith({#targetId: 'CLD-02', #rule: null});
      expect(
        shape([
          stepWith(),
          stepWith({#queue: unruled}, node(1)),
        ]),
        isNot(two),
      );
    });

    test('is another when an end is counted, and not when it is recounted', () {
      final five = shape([stepWith()], inbound: pile(FlowEnd.inbound));
      expect(five, isNot(shape([stepWith()])));
      expect(
        shape([stepWith()], outbound: pile(FlowEnd.outbound)),
        isNot(shape([stepWith()])),
      );
      expect(
        shape([stepWith()], inbound: pile(FlowEnd.inbound, pieces: 6)),
        five,
      );
    });
  });
}
