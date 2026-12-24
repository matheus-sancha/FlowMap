import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../../studies/application/studies_providers.dart';
import '../application/flow_providers.dart';
import 'step_draft.dart';

/// What stores a [StepDraft]: over the step [nodeId], or as a new step at the
/// stored position [insertAt], and then the queue in front of it.
///
/// **Reads both repositories now, not when it writes**, and that is the whole of
/// a defect the field hit four times in one evening: *"I'm trying to input the
/// lane capacity to 2, but it's not saving."* The queue is written after the
/// step, which is an `await`, and by then the widget that owns [ref] can be gone,
/// so `ref.read` throws `Using "ref" when a widget is about to or has been
/// unmounted is unsafe`. The step row moved and the queue row did not, with
/// nothing on screen to say why.
Future<void> Function(StepDraft draft) stepSaver(
  WidgetRef ref, {
  required Study study,
  required String? nodeId,
  required int insertAt,
}) {
  final studies = ref.read(studiesRepositoryProvider);
  final queues = ref.read(flowQueuesRepositoryProvider);
  return (draft) async {
    if (nodeId == null) {
      await studies.insertStep(
        studyId: study.id,
        atPosition: insertAt,
        workcenterId: draft.workcenterId,
        poolId: draft.poolId,
        setupValue: draft.setupValue,
        setupUnit: draft.setupUnit,
        teardownValue: draft.teardownValue,
        teardownUnit: draft.teardownUnit,
        samePartPercent: draft.samePartPercent,
        balanceDisabled: draft.balanceDisabled,
        equivalentValue: draft.equivalentValue,
        equivalentUnit: draft.equivalentUnit,
        notes: draft.notes,
      );
    } else {
      await studies.updateStep(
        nodeId,
        workcenterId: draft.workcenterId,
        poolId: draft.poolId,
        setupValue: draft.setupValue,
        setupUnit: draft.setupUnit,
        teardownValue: draft.teardownValue,
        teardownUnit: draft.teardownUnit,
        samePartPercent: draft.samePartPercent,
        balanceDisabled: draft.balanceDisabled,
        equivalentValue: draft.equivalentValue,
        equivalentUnit: draft.equivalentUnit,
        notes: draft.notes,
      );
    }

    // **Only when the panel says it changed.** A step is opened to change its
    // notes or its times far more often than to change a queue, and the row is
    // shared by every study whose flow reaches that target (§7.3), five of them
    // on the real database. Writing on every save would let one study revert
    // another's capacity without either of them seeing it happen. So
    // [StepDraft.queue] is null unless a queue field differs from what the panel
    // loaded, and a target nobody has described keeps no row at all.
    final queue = draft.queue;
    final targetId = draft.targetId;
    if (queue == null || targetId == null) return;

    // **Said in the log, because the step is already stored by now.** A row that
    // did not move beside one that did is what a reader reports, and this is the
    // only trace of why.
    try {
      await queues.saveQueue(
        projectId: study.projectId,
        targetId: targetId,
        rule: queue.rule,
        capacity: queue.capacity,
        stockMode: queue.stockMode,
        stockQuantity: queue.stockQuantity,
        stockSeconds: queue.stockSeconds,
        stockUnit: queue.stockUnit,
      );
    } catch (error, stack) {
      Diag.error('queue.save', error, stack);
      rethrow;
    }
  };
}
