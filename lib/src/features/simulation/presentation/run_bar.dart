import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../application/simulation_providers.dart';
import 'run_header.dart';
import 'runs_menu.dart';

/// The one row over every view of a run: which run it is, what it is narrowed
/// to, and the ones before it (DESIGN.md §12.1).
///
/// The words beside *Filter* give way first, down to what [_controls] leaves them,
/// and only then does the row take a second line, the run's own line above.
class RunBar extends StatelessWidget {
  const RunBar({super.key, required this.run, required this.filters});

  final StoredRun run;

  /// The filters' own control, whose state is the workspace's.
  final Widget filters;

  /// The least that is worth having beside the run's line: the three buttons in
  /// the longest of the languages, and a few words of what is filtered.
  static const _controls = 440.0;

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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final line = RunLine(run: run);
            final earlier = RunsMenu(projectId: run.projectId);
            final beside =
                constraints.maxWidth - line.widthIn(context) - Space.lg;
            if (beside >= _controls) {
              return Row(
                spacing: Space.lg,
                children: [
                  line,
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: Space.xs,
                      children: [
                        Flexible(child: filters),
                        earlier,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Clear of the border now that it has a line to itself.
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xs),
                  child: line,
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.xs,
                  children: [filters, earlier],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
