import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../common/dialogs.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../../studies/application/studies_providers.dart';
import '../data/flow_queues_repository.dart';
import '../application/flow_providers.dart';
import '../application/flow_step_view.dart';
import 'step_dialog.dart';
import 'step_draft.dart';

/// Adds a process step to the spine, and the queue in front of it.
///
/// **There is one thing to insert now** (§7.3). This offered a choice of two —
/// a step or an inventory — and an inventory is no longer a node: every step has
/// a queue in front of it, and the type of that queue is chosen here, when the
/// workcenter is. A menu of one is a dialog with an extra click in it, so the
/// step dialog opens directly.
Future<void> showInsertNodeMenu(
  BuildContext context,
  WidgetRef ref, {
  required Study study,
  required int position,
  required Map<String, ProjectQueue> queues,
}) async {
  final targets = await ref.read(flowTargetsProvider(study.id).future);
  if (!context.mounted) return;

  final draft = await showDialog<StepDraft>(
    context: context,
    builder: (context) => StepDialog(
      workcenters: targets.workcenters,
      pools: targets.pools,
      queues: queues,
    ),
  );
  if (draft == null) return;

  // **Both repositories, before the first await.** After it the dialog has
  // closed and this `ref` belongs to an unmounted widget; see `_saveQueue`.
  final queueWrites = ref.read(flowQueuesRepositoryProvider);
  await ref
      .read(studiesRepositoryProvider)
      .insertStep(
        studyId: study.id,
        atPosition: position,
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
  await _saveQueue(queueWrites, projectId: study.projectId, draft: draft);
}

/// Writes the step's queue, and only when the dialog says it changed.
///
/// **A step's dialog is opened to change its notes or its times far more often
/// than to change a queue**, and the row it would write is shared by every study
/// whose flow reaches that target (§7.3) — five of them on the real database.
/// Writing on every save would let one study revert another's capacity without
/// either of them seeing it happen. So `StepDraft.queue` is null unless a queue
/// field actually differs from what the dialog loaded, and a target nobody has
/// described keeps no row at all.
///
/// **Takes the repository rather than the `ref` it came from**, and that is the
/// whole of a defect the field hit four times in one evening: *"I'm trying to
/// input the lane capacity to 2, but it's not saving."* This runs after the
/// step has been written, which is an `await` — by then the dialog has closed
/// and the widget that owns the `ref` is unmounted, so `ref.read` throws
/// `Using "ref" when a widget is about to or has been unmounted is unsafe`.
/// The step row moved and the queue row did not, with nothing on screen to say
/// why.
///
/// The caller reads both repositories **before** the first await, which is what
/// `studiesRepositoryProvider` already did one line above and is why *it*
/// survived.
Future<void> _saveQueue(
  FlowQueuesRepository queueWrites, {
  required String projectId,
  required StepDraft draft,
}) async {
  final queue = draft.queue;
  final targetId = draft.targetId;
  if (queue == null || targetId == null) return;

  // **Caught, because the alternative is silence.** This is awaited inside an
  // async gap with no handler above it: a throw here unwinds into the framework,
  // the dialog has already closed, and the only symptom is a row that did not
  // move. Whatever else goes wrong with a queue write, it now says so.
  try {
    await queueWrites.saveQueue(
          projectId: projectId,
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
}

/// Edits, moves or removes a process step — and the queue in front of it.
///
/// **[queues] is handed in rather than fetched here.** The canvas is already
/// watching them — it cannot draw a channel without them — so the map has the
/// answer before the click, and a dialog that went and asked again would be a
/// second read of something already on screen. It also keeps this function
/// testable without a database, which is what the queue section is worth
/// testing through.
///
/// **The queue is set here, not on the connector** (§7.3, revised). It was on
/// the channel, which is where a queue is *drawn* and where a planner is looking
/// when they think of one; the field's answer was that choosing the type is part
/// of putting a workcenter on the map, so it belongs in the same dialog as the
/// workcenter. Clicking the channel opens this. _Rejected: both._ Two write
/// paths into one shared row is how the two come to disagree (§12.6).
Future<void> showStepEditor(
  BuildContext context,
  WidgetRef ref, {
  required Study study,
  required FlowStepView step,
  required Map<String, ProjectQueue> queues,
}) async {
  final targets = await ref.read(flowTargetsProvider(study.id).future);
  if (!context.mounted) return;

  final result = await showDialog<StepResult>(
    context: context,
    builder: (context) => StepDialog(
      workcenters: targets.workcenters,
      pools: targets.pools,
      queues: queues,
      existing: step,
    ),
  );
  if (result == null) return;

  final repository = ref.read(studiesRepositoryProvider);
  // Read here rather than after the step is written: by then this `ref` is an
  // unmounted widget's and reading it throws. See `_saveQueue`.
  final queueWrites = ref.read(flowQueuesRepositoryProvider);
  switch (result) {
    case StepDraft draft:
      await repository.updateStep(
        step.node.id,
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
      await _saveQueue(queueWrites, projectId: study.projectId, draft: draft);
      case MoveNode move:
      await repository.moveNode(
        study.id,
        step.position,
        step.position + move.by,
      );
    case DeleteNode():
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);
      final confirmed = await confirmAction(
        context,
        title: l10n.flowDeleteNodeTitle,
        message: l10n.confirmDeleteBody,
        confirmLabel: l10n.actionDelete,
        destructive: true,
      );
      if (confirmed) await repository.deleteNode(study.id, step.node.id);
  }
}
