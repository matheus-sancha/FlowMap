import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../data/studies_repository.dart';

part 'studies_providers.g.dart';

@riverpod
StudiesRepository studiesRepository(Ref ref) =>
    StudiesRepository(ref.watch(documentDatabaseProvider));

// Hand-written, not generated: riverpod_generator cannot emit a provider whose
// return type is a Drift class from the same build pass.

final studiesProvider = StreamProvider.family<List<Study>, String>(
  (ref, projectId) =>
      ref.watch(studiesRepositoryProvider).watchStudies(projectId),
);

final studyProvider = StreamProvider.family<Study?, String>(
  (ref, studyId) => ref.watch(studiesRepositoryProvider).watchStudy(studyId),
);

final flowNodesProvider = StreamProvider.family<List<FlowNode>, String>(
  (ref, studyId) => ref.watch(studiesRepositoryProvider).watchNodes(studyId),
);

final flowAnnotationsProvider =
    StreamProvider.family<List<FlowAnnotation>, String>(
      (ref, studyId) =>
          ref.watch(studiesRepositoryProvider).watchAnnotations(studyId),
    );

/// Which study the workspace is about, whichever view is showing (#18).
///
/// **Two ids reach the workspace and only one of them is a path parameter.** A
/// study's own views carry it in the path; Results carries it in `?study=`
/// (§12.1) and leaves the path one null. Reading only the path made this *the
/// first study in the list* the moment the reader crossed into the results, and
/// nothing said so.
///
/// Falls back to the first study, which is what a project opened at its bare
/// location shows and what an unknown id has to resolve to — the same
/// forgiving rule §12.1 applies to a stale tab slug. The sidebar fills the entry
/// this answers, so the two cannot name different studies.
Study? selectedStudy(
  List<Study> studies, {
  required String? pathStudyId,
  required String? queryStudyId,
}) {
  final wanted = pathStudyId ?? queryStudyId;
  return studies.where((s) => s.id == wanted).firstOrNull ??
      studies.firstOrNull;
}
