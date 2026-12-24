import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/dialogs.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/simulation_providers.dart';
import 'compare_view.dart';

/// The project's stored runs: open an earlier one, or delete one (§7.10).
///
/// A run is ~4k rows for 500 orders, and nothing else in the app will ever
/// remove one — so the list that makes them reachable is also the only place
/// that can let them go.
class RunsMenu extends ConsumerWidget {
  const RunsMenu({super.key, required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final runs =
        ref.watch(projectRunsProvider(projectId)).value ?? const <RunListing>[];
    if (runs.isEmpty) return const SizedBox.shrink();

    // The date, what the run dispatched by when every workcenter agreed — `mixed`
    // when they did not (§7.3) — and the takt it ran at (§7.7.2). The takt is
    // what tells two runs of one study apart in the menu, which is what makes
    // "run it twice and compare" (§7.7) legible without opening each. A full
    // breakdown does not fit a menu row; the per-workcenter list is on the
    // overview of the run the row opens.
    String label(RunListing listing) => runListingLabel(context, listing);

    Future<void> open(BuildContext button) async {
      final box = button.findRenderObject()! as RenderBox;
      final overlay =
          Navigator.of(button).overlay!.context.findRenderObject()!
              as RenderBox;
      final action = await showMenu<({String runId, bool delete})>(
        context: button,
        popUpAnimationStyle: Motion.menu,
        position: RelativeRect.fromRect(
          box.localToGlobal(Offset(0, box.size.height), ancestor: overlay) &
              Size(box.size.width, 0),
          Offset.zero & overlay.size,
        ),
        items: [
          for (final listing in runs)
            PopupMenuItem(
              value: (runId: listing.run.id, delete: false),
              child: Row(
                children: [
                  Expanded(child: Text(label(listing))),
                  const SizedBox(width: 12),
                  // In the row rather than a second menu: the run being deleted
                  // is the one being read, and a delete two levels away from it
                  // is a delete aimed at the wrong one.
                  IconButton(
                    tooltip: l10n.actionDelete,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop((runId: listing.run.id, delete: true)),
                  ),
                ],
              ),
            ),
        ],
      );
      // Gone while its menu was open: a first run's end puts another in its place.
      if (action == null || !context.mounted) return;

      final runner = ref.read(simulationRunnerProvider(projectId).notifier);
      if (!action.delete) return runner.show(action.runId);

      final run = runs.firstWhere((r) => r.run.id == action.runId);
      final confirmed = await confirmAction(
        context,
        title: l10n.confirmDeleteTitle(label(run)),
        message: l10n.simRunDeleteBody,
        confirmLabel: l10n.actionDelete,
        destructive: true,
      );
      if (confirmed) await runner.delete(action.runId);
    }

    return Builder(
      builder: (button) => TextButton(
        onPressed: () => open(button),
        child: Text(l10n.simEarlierRuns),
      ),
    );
  }
}
