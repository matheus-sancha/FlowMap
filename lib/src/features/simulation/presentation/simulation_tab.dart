import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../common/help_icon.dart';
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
import 'run_report_pdf.dart';

/// Everything §8 asks a run to report, in **five tabs of one destination**
/// (#7).
///
/// **The run header, the incomplete-run banner and the headline stay put**,
/// because they describe *the run* rather than a view of it; the strip switches
/// only the body beneath them. That is what lets the Gantt take the full body
/// height — it was a section below the production plan in the first draft, which
/// would have needed a height cap, a second vertical scrollbar and a nested
/// scroll to fit.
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
  });

  /// The project whose float thresholds colour §10.4's matrix.
  final Project project;

  /// The run as this view of it reads (§12.1).
  final FilteredRun slice;

  /// Stamped into the workbook the plan exports to (§13).
  final String projectName;

  /// Which tab the location names (#7).
  final SimulationTab tab;

  @override
  Widget build(BuildContext context) {
    // The header, the incomplete-run banner and the horizon warning describe
    // *the run* rather than a view of it, so they read the unfiltered one.
    final run = slice.run;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: RunHeader(run: run)),
                  // **The report of this view, beside what it reports** (§13,
                  // #27): the slice, like the plan's Excel button, because a
                  // reader who filtered to one line is printing that line.
                  TextButton.icon(
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(AppLocalizations.of(context).simReportExport),
                    onPressed: () => exportRunReport(
                      context,
                      slice: slice,
                      projectName: projectName,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!run.result.completed) ...[
                IncompleteRunBanner(result: run.result),
                const SizedBox(height: 12),
              ],
              // Beneath the incomplete-run banner and above the headline,
              // because it qualifies every figure below it rather than
              // replacing them.
              if (run.result.ordersPastHorizon.isNotEmpty) ...[
                ScheduleTailBanner(result: run.result),
                const SizedBox(height: 12),
              ],
              RunHeadline(metrics: slice.metrics),
            ],
          ),
        ),
        _ResultsTabBar(project: project, tab: tab),
        Expanded(
          child: IndexedStack(
            index: tab.index,
            sizing: StackFit.expand,
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: RunOverview(slice: slice),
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

/// The five tabs, each of them a location (#7).
///
/// Scrollable for the same reason the study strip is: five labels of this length
/// do not fit a narrow window, and a tab falling off the end is a screen with no
/// way to it.
class _ResultsTabBar extends StatefulWidget {
  const _ResultsTabBar({required this.project, required this.tab});

  final Project project;
  final SimulationTab tab;

  @override
  State<_ResultsTabBar> createState() => _ResultsTabBarState();
}

class _ResultsTabBarState extends State<_ResultsTabBar>
    with SingleTickerProviderStateMixin {
  /// Paints the indicator and nothing else — the location decides which tab is
  /// showing, and `onTap` navigates. Driven *from* the route on every build.
  late final TabController _tabs = TabController(
    length: SimulationTab.values.length,
    initialIndex: widget.tab.index,
    vsync: this,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_tabs.index != widget.tab.index) _tabs.index = widget.tab.index;

    return TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      // **`?study=` is carried across**, or moving between tabs would silently
      // widen a reader's filter from one study to the whole run.
      onTap: (index) {
        final study = GoRouterState.of(context).uri.queryParameters['study'];
        context.go(
          '/projects/${widget.project.id}/simulation'
          '/${SimulationTab.values[index].slug}'
          '${study == null ? '' : '?study=$study'}',
        );
      },
      // **Each tab carries its own definition, not a caption above the table**
      // (§12.7b). A results tab has no heading widget — the strip *is* the
      // heading — so the `ⓘ` hangs here, beside the name of the thing it
      // explains. Occupation has none: its chart and grid say what they are.
      tabs: [
        // The destination is *Simulation results* and this tab is *Simulation
        // Overview*, deliberately not the same words — so the way in and the
        // first thing inside never read as one thing (#7).
        Tab(
          child: namedHelp(context, l10n.simTabOverview, l10n.simRankingsHelp),
        ),
        Tab(
          child: namedHelp(
            context,
            l10n.simTabPlan,
            l10n.simProductionPlanHelp,
          ),
        ),
        Tab(child: namedHelp(context, l10n.simGanttView, l10n.simGanttGapHelp)),
        Tab(text: l10n.occupationView),
        Tab(
          child: namedHelp(
            context,
            l10n.floatMatrixTitle,
            l10n.floatMatrixHelp,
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
