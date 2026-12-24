import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../data/plant_move.dart';
import '../data/projects_repository.dart';

part 'projects_providers.g.dart';

@riverpod
ProjectsRepository projectsRepository(Ref ref) =>
    ProjectsRepository(ref.watch(documentDatabaseProvider));

@riverpod
PlantMove plantMove(Ref ref) => PlantMove(ref.watch(appDatabaseProvider));

// Hand-written, not generated: riverpod_generator cannot emit a provider whose
// return type is a Drift class from the same build pass.

final projectsListProvider = StreamProvider<List<Project>>(
  (ref) => ref.watch(projectsRepositoryProvider).watchProjects(),
);

final projectProvider = StreamProvider.family<Project?, String>(
  (ref, id) => ref.watch(projectsRepositoryProvider).watchProject(id),
);

/// Whether the project's settings have been asked to show its calendar
/// exceptions, until they have (§12.1).
///
/// **Not in the location.** How far down a page is scrolled is a way of looking
/// at one place and not another place, which is §12.9's rule for what stays out
/// of a URL; and a location asked for twice would scroll once.
final calendarExceptionsAskedProvider =
    NotifierProvider<CalendarExceptionsAsked, bool>(
      CalendarExceptionsAsked.new,
    );

class CalendarExceptionsAsked extends Notifier<bool> {
  @override
  bool build() => false;

  void ask() => state = true;

  void answered() => state = false;
}
