import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../application/simulation_providers.dart';
import 'run_header.dart';
import 'runs_menu.dart';

/// The one row over every view of a run: which run it is, what it is narrowed
/// to, and the ones before it (DESIGN.md §12.1).
///
/// It takes a second line where one is too short, the run's own line first.
class RunBar extends StatelessWidget {
  const RunBar({super.key, required this.run, required this.filters});

  final StoredRun run;

  /// The filters' own control, whose state is the workspace's.
  final Widget filters;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xl,
          vertical: Space.xs,
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.lg,
          children: [
            // Clear of the border when it has a line to itself.
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xs),
              child: RunLine(run: run),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.xs,
              children: [
                filters,
                RunsMenu(projectId: run.projectId),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
