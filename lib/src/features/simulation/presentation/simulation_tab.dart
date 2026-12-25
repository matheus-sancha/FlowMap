import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../projects/presentation/workspace_tabs.dart';
import '../application/run_filter.dart';
import '../application/sim_assembly.dart';
import '../../../data/database/database.dart';
import 'float_matrix_table.dart';
import 'gantt_view.dart';
import 'occupation_view.dart';
import 'production_plan_tab.dart';
import 'run_header.dart';
import 'run_overview.dart';

/// Everything §8 asks a run to report, in **five tabs of one destination**
/// (#7).
///
/// **What qualifies the run stays put**, because it qualifies every view of it;
/// the tabs, in the workspace's header, switch only the body beneath. That is
/// what lets the Gantt take the full body height — it was a section below the
/// production plan in the first draft, which would have needed a height cap, a
/// second vertical scrollbar and a nested scroll to fit.
///
/// **The on-time figure is the overview's** (#119). It was a card above all five,
/// a row of the window on the four that are about something else, and the sidebar
/// shows it beside every one of them.
///
/// **Five tabs, from three views and a scrolling page.** The production plan and
/// the float matrix were sections inside the Results view, stacked under three
/// tables; each is now a tab of its own, which is what lets the plan be a table
/// rather than a block on a page — wrapped in that scrolling column it inherited
/// `resultTableMaxHeight`'s 360 px cap and used a third of a tall window.
///
/// **The tab is the location, not this object's state.** It was
/// `var _view = _RunView.results` behind a `SegmentedButton`, so three screens
/// had no URL. `IndexedStack` still holds all five, so switching away and back
/// returns the zoom the reader left rather than refitting the chart under them.
///
/// **One screen shows it.** It was public because two did — a study's Simulation
/// tab and the project's workspace — and the whole argument for
/// `run_filter.dart` was that two screens reading one `StoredRun` through one
/// filter could not report different numbers. The tab is gone and the filter is
/// what replaced it (§12.1).
class RunResults extends StatelessWidget {
  const RunResults({
    super.key,
    required this.slice,
    required this.projectName,
    required this.project,
    required this.tab,
    required this.onOpenGantt,
    required this.onOpenOccupation,
  });

  /// The project whose float thresholds colour §10.4's matrix.
  final Project project;

  /// The run as this view of it reads (§12.1).
  final FilteredRun slice;

  /// Stamped into the workbook the plan exports to (§13).
  final String projectName;

  /// Which tab the location names (#7).
  final SimulationTab tab;

  /// Opens the Gantt on one workcenter, by its id.
  final ValueChanged<String> onOpenGantt;

  final VoidCallback onOpenOccupation;

  @override
  Widget build(BuildContext context) {
    final run = slice.run;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Of *the run* rather than of the slice: a filter does not make a run
        // any more complete.
        RunCaveats(run: run),
        Expanded(
          child: IndexedStack(
            index: tab.index,
            sizing: StackFit.expand,
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.all(Space.xl),
                child: RunOverview(
                  slice: slice,
                  onOpenGantt: onOpenGantt,
                  onOpenOccupation: onOpenOccupation,
                ),
              ),
              ProductionPlanTab(slice: slice, projectName: projectName, run: run),
              GanttView(slice: slice),
              OccupationView(slice: slice, project: project),
              _FloatTab(slice: slice, project: project),
            ],
          ),
        ),
      ],
    );
  }
}

/// §10.4's matrix, on a tab of its own (#7).
///
/// It was the last section of a scrolling page, beneath the plan — *"the plan's
/// own Float column read a second way"*, which is true and is why it is the tab
/// next to the plan rather than a place elsewhere.
class _FloatTab extends StatelessWidget {
  const _FloatTab({required this.slice, required this.project});

  final FilteredRun slice;
  final Project project;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: FloatMatrixTable(slice: slice, project: project),
            ),
          ),
        ],
      ),
    );
  }
}

/// Why a study cannot run (DESIGN.md §11).
String simProblemLabel(AppLocalizations l10n, SimAssemblyProblem problem) =>
    switch (problem) {
      SimAssemblyProblem.noTakt => l10n.simProblemNoTakt,
      SimAssemblyProblem.noOrders => l10n.simProblemNoOrders,
      SimAssemblyProblem.unboundStep => l10n.simProblemUnboundStep,
      SimAssemblyProblem.noPaceSetter => l10n.simProblemNoPaceSetter,
    };

/// What to know about a study that runs all the same (DESIGN.md §11).
String simWarningLabel(AppLocalizations l10n, SimAssemblyWarning warning) =>
    switch (warning) {
      SimAssemblyWarning.paceSetterLost => l10n.simWarningPaceSetterLost,
    };
