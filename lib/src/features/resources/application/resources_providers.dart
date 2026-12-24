import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../../documents/application/documents_providers.dart';
import '../data/resources_repository.dart';

export '../../../data/database/seed_data.dart' show guessWorkcenterIcon;
export '../data/resources_repository.dart' show PlantLine;

part 'resources_providers.g.dart';

@riverpod
ResourcesRepository resourcesRepository(Ref ref) =>
    ResourcesRepository(ref.watch(documentDatabaseProvider));

// The stream providers below are hand-written rather than generated. Both
// riverpod_generator and drift_dev run in the same build_runner pass, and the
// ordering between builders is not guaranteed — so a generated provider whose
// return type is a Drift class (`Plant`, `Workcenter`, …) cannot be emitted
// reliably. The generator only inspects @riverpod-annotated elements, so these
// are invisible to it. Do not "fix" them back.

final plantsProvider = StreamProvider<List<Plant>>(
  (ref) => ref
      .watch(resourcesRepositoryProvider)
      .watchPlants(includeArchived: ref.watch(showArchivedProvider)),
);

final cellsProvider = StreamProvider.family<List<ProductionCell>, String>(
  (ref, plantId) => ref
      .watch(resourcesRepositoryProvider)
      .watchCells(plantId, includeArchived: ref.watch(showArchivedProvider)),
);

final plantLinesProvider = StreamProvider.family<List<PlantLine>, String>(
  (ref, plantId) => ref
      .watch(resourcesRepositoryProvider)
      .watchPlantLines(
        plantId,
        includeArchived: ref.watch(showArchivedProvider),
      ),
);

/// Which lines each workcenter of a plant is drawn under (DESIGN.md §3).
final workcenterLinesProvider =
    StreamProvider.family<Map<String, Set<String>>, String>(
      (ref, plantId) => ref
          .watch(resourcesRepositoryProvider)
          .watchWorkcenterLines(plantId),
    );

final workcentersProvider = StreamProvider.family<List<Workcenter>, String>(
  (ref, plantId) => ref
      .watch(resourcesRepositoryProvider)
      .watchWorkcenters(
        plantId,
        includeArchived: ref.watch(showArchivedProvider),
      ),
);

final workcenterTypesProvider = StreamProvider<List<WorkcenterType>>(
  (ref) => ref
      .watch(resourcesRepositoryProvider)
      .watchWorkcenterTypes(includeArchived: ref.watch(showArchivedProvider)),
);

/// The types whose crew is their throughput (DESIGN.md §7.5), by id.
///
/// **Archived ones included, whatever the screens are showing.** Archiving takes
/// a type out of the pickers (§3), and a workcenter still of it keeps its pace:
/// the run reads every type, and a figure that has to match the run's cannot
/// change because somebody tidied a list.
final labourPacedTypeIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref
      .watch(resourcesRepositoryProvider)
      .watchWorkcenterTypes(includeArchived: true)
      .map(
        (types) => {
          for (final type in types)
            if (type.isLabourPaced) type.id,
        },
      ),
);

final poolsProvider = StreamProvider.family<List<WorkcenterPool>, String>(
  (ref, plantId) => ref
      .watch(resourcesRepositoryProvider)
      .watchPools(plantId, includeArchived: ref.watch(showArchivedProvider)),
);

/// What every workcenter and pool of a plant is called, by id, each list in name
/// order and the workcenters first.
///
/// **Archived ones included**, for [labourPacedTypeIdsProvider]'s reason: a
/// study may still point at one, and a name missing here means the row is gone.
final targetNamesProvider =
    Provider.family<
      ({Map<String, String> workcenters, Map<String, String> pools})?,
      String
    >((ref, plantId) {
      final workcenters = ref.watch(_everyWorkcenterProvider(plantId)).value;
      final pools = ref.watch(_everyPoolProvider(plantId)).value;
      if (workcenters == null || pools == null) return null;
      return (
        workcenters: {for (final row in workcenters) row.id: row.name},
        pools: {for (final row in pools) row.id: row.name},
      );
    });

final _everyWorkcenterProvider =
    StreamProvider.family<List<Workcenter>, String>(
      (ref, plantId) => ref
          .watch(resourcesRepositoryProvider)
          .watchWorkcenters(plantId, includeArchived: true),
    );

final _everyPoolProvider = StreamProvider.family<List<WorkcenterPool>, String>(
  (ref, plantId) => ref
      .watch(resourcesRepositoryProvider)
      .watchPools(plantId, includeArchived: true),
);

final poolMembershipProvider =
    StreamProvider.family<Map<String, List<String>>, String>(
      (ref, plantId) =>
          ref.watch(resourcesRepositoryProvider).watchPoolMembership(plantId),
    );

final poolMembersProvider = StreamProvider.family<List<Workcenter>, String>(
  (ref, poolId) =>
      ref.watch(resourcesRepositoryProvider).watchPoolMembers(poolId),
);

final shiftPatternsProvider = StreamProvider<List<ShiftPattern>>(
  (ref) => ref
      .watch(resourcesRepositoryProvider)
      .watchShiftPatterns(includeArchived: ref.watch(showArchivedProvider)),
);

final patternShiftsProvider = StreamProvider.family<List<PatternShift>, String>(
  (ref, patternId) =>
      ref.watch(resourcesRepositoryProvider).watchPatternShifts(patternId),
);

/// Whether archived resources are listed.
///
/// Archiving would otherwise be one-way: a row that leaves every list has no
/// affordance left to restore it. One toggle covers every list at once, which
/// is why the stream providers above all read it rather than taking a flag.
@riverpod
class ShowArchived extends _$ShowArchived {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

/// The plant the Resources screen is showing.
///
/// A project specifies one plant (DESIGN.md §3), but a document may hold
/// several, so the screen needs its own selection. Null means **the open
/// project's plant**, resolved where it is read so the initial load needs no
/// write.
///
/// **Forgotten when another document opens.** A plant id picked in one document
/// names nothing in the next, and falling back to the first plant is how
/// Resources came to show a plant the project does not use.
@riverpod
class SelectedPlant extends _$SelectedPlant {
  @override
  String? build() {
    ref.watch(openDocumentProvider);
    return null;
  }

  void select(String? plantId) => state = plantId;
}
