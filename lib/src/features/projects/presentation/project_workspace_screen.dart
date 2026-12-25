import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scale.dart';
import '../../../app/window_geometry.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../demand/presentation/demand_tab.dart';
import '../../flow/presentation/flow_tab.dart';
import '../../flow/presentation/period_control.dart';
import '../../schedules/presentation/capacity_tab.dart';
import 'project_settings_screen.dart';
import '../../simulation/application/sim_assembly.dart';
import '../../simulation/application/simulation_providers.dart';
import '../../simulation/presentation/compare_view.dart';
import '../../simulation/presentation/simulation_tab.dart';
import '../../studies/application/studies_providers.dart';
import '../../simulation/presentation/simulation_workspace.dart';
import '../../studies/presentation/study_settings_tab.dart';
import 'readiness_strip.dart';
import 'studies_sidebar.dart';
import 'workspace_header.dart';
import 'workspace_tabs.dart';
import '../../summary/presentation/summary_tab.dart';
import '../application/projects_providers.dart';

/// The project workspace: one header row and, under it, whichever view of the
/// project the location names (DESIGN.md §12.1).
///
/// What there is to go to is the sidebar's ([Sidebar], beside every screen).
/// This says where the reader is, which views of that there are, which period
/// they are about, and runs the project.
class ProjectWorkspaceScreen extends ConsumerStatefulWidget {
  const ProjectWorkspaceScreen({
    super.key,
    required this.projectId,
    this.studyId,
    this.studyTab = StudyTab.flow,
    this.showSimulation = false,
    this.showCompare = false,
    this.simulationTab = SimulationTab.overview,
    this.showSettings = false,
    this.simulationStudyId,
  });

  final String projectId;
  final String? studyId;

  /// Which study tab the location names (#7). Every one of the five is a URL.
  final StudyTab studyTab;

  /// Which of the results' five tabs the location names (#7).
  final SimulationTab simulationTab;

  /// Whether the body is the project's run rather than a study (§12.1).
  /// A destination in the sidebar, so it is part of the location.
  final bool showSimulation;

  /// Whether the body is Compare (#26).
  final bool showCompare;

  /// Whether the body is the project's calendar exceptions (§4.3, §12.1).
  ///
  /// A destination rather than a tab, for the same reason the run is one: an
  /// exception is stored per project and applies to every study in it, so it
  /// was never one study's to edit.
  final bool showSettings;

  /// The study to pre-select in the run's filter, from `?study=`.
  ///
  /// This is how a study reaches its own numbers (§12.1): what a finished run
  /// says over it links here. Null means the whole run, which is what the
  /// sidebar's *Results* links to.
  final String? simulationStudyId;

  @override
  ConsumerState<ProjectWorkspaceScreen> createState() =>
      _ProjectWorkspaceScreenState();
}

/// **No `TabController` here** (#7). The header reads the location, so the tab a
/// reader is on is a fact about the URL rather than about this object — which is
/// what makes it linkable, restorable on reopen, and reachable by back and
/// forward.
class _ProjectWorkspaceScreenState
    extends ConsumerState<ProjectWorkspaceScreen> {
  /// The filters are the results' own, and so is the report of what they leave.
  final _results = GlobalKey<SimulationWorkspaceState>();

  /// Runs the project and says that it has, wherever the reader is by then.
  ///
  /// **A snack bar, and no figure in it** (#119). It was a banner that stood over
  /// the view until it was closed, because the figure it carried had to be read
  /// from it. The sidebar shows that figure now, beside the way to the rest, so
  /// all there is left to say is that the run is over. A failure has nowhere else
  /// to be read outside *Results*, so that one stays until it is closed.
  Future<void> _simulate() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final runner = simulationRunnerProvider(widget.projectId);
    final ran = await ref
        .read(runner.notifier)
        // What was said about the run before this one, a failure above all. Not
        // before there is one: the reader may go back to a step instead (§12.2).
        .run(onStart: messenger.hideCurrentSnackBar);
    // Nothing to report: the last run is an older one. Where a step saved on the
    // way cannot run, the strip under the header says why.
    if (!ran) return;
    // Left for another screen while it ran. The run is stored, and the figure
    // beside *Results* in the sidebar says how it went.
    if (!mounted) return;

    final run = ref.read(runner);
    final failed = run.hasError || run.value == null;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failed ? l10n.simulationRunFailed : l10n.simulationRunFinished,
        ),
        persist: failed,
        showCloseIcon: failed,
        action: failed || widget.showSimulation
            ? null
            : SnackBarAction(label: l10n.navResults, onPressed: _openResults),
      ),
    );
  }

  /// The results, filtered to the study being read if there is one.
  void _openResults() {
    if (!mounted) return;
    final study = selectedStudy(
      ref.read(studiesProvider(widget.projectId)).value ?? const <Study>[],
      pathStudyId: widget.studyId,
      queryStudyId: widget.simulationStudyId,
    );
    context.go(
      SimulationTab.overview.location(widget.projectId, studyId: study?.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectId = widget.projectId;
    final studyId = widget.studyId;
    final l10n = AppLocalizations.of(context);
    final project = ref.watch(projectProvider(projectId));
    final studies = ref.watch(studiesProvider(projectId));

    return project.when(
      // Read again when another document is opened (§16.25), and what is on
      // screen stands until it has been.
      skipLoadingOnReload: true,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(body: Center(child: Text('$error'))),
      data: (project) {
        if (project == null) {
          return Scaffold(body: Center(child: Text(l10n.projectMissing)));
        }

        // **Results carries its study in `?study=`, not in the path** (#18).
        final selected = selectedStudy(
          studies.value ?? const <Study>[],
          pathStudyId: studyId,
          queryStudyId: widget.simulationStudyId,
        );
        final study =
            widget.showSettings || widget.showCompare || widget.showSimulation
            ? null
            : selected;

        return Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorkspaceHeader(
                project: project.name,
                place: widget.showSettings
                    ? l10n.projectSettings
                    : widget.showCompare
                    ? l10n.navCompare
                    : widget.showSimulation
                    ? l10n.navResults
                    : study?.name,
                tabs: widget.showSimulation
                    ? ResultsTabs(
                        project: project,
                        tab: widget.simulationTab,
                        studyId: widget.simulationStudyId,
                      )
                    : study != null
                    ? StudyTabs(study: study, tab: widget.studyTab)
                    : null,
                actions: [
                  // **One period control for the workspace**, not one per tab
                  // (§12.1) — and **hidden rather than greyed** on the views it
                  // does not govern (#7), because a permanently dead control is
                  // worse than an absent one.
                  if (study != null && widget.studyTab.hasPeriod)
                    PeriodControl(studyId: study.id),
                  if (widget.showSimulation)
                    Consumer(
                      builder: (context, ref, _) => TextButton(
                        onPressed:
                            ref
                                    .watch(simulationRunnerProvider(project.id))
                                    .value ==
                                null
                            ? null
                            : () => _results.currentState?.exportReport(),
                        child: Text(l10n.simReportExport),
                      ),
                    ),
                  // A run spans studies and belongs to the project (§7.7), so
                  // its trigger is on every view of the project rather than
                  // inside one of them.
                  _SimulateButton(project: project, onPressed: _simulate),
                ],
              ),
              Expanded(
                child: _Body(
                  // **The readiness strip** (#7): a red band under the header
                  // whenever any study cannot run, listing each one and its
                  // first problem, and an amber one for a study that runs
                  // with a warning (#55). Full width and above everything,
                  // because it is about the project rather than about
                  // whatever is being read.
                  //
                  // *Rejected: putting it on Results, above the run.* It
                  // reads well — readiness describes a run that has not
                  // happened — but it puts the reason a button is disabled
                  // one click from the button, which is the exact fault §12.1
                  // recorded when the panel sat on a tab the reader was not
                  // looking at.
                  //
                  // It watches the run by itself, because an edit to a step
                  // assembles the run again and the map is under this same
                  // build.
                  notice: Consumer(
                    builder: (context, ref, _) => ReadinessStrip(
                      input: ref.watch(simRunInputProvider(project.id)).value,
                    ),
                  ),
                  view: widget.showSettings
                      ? ProjectSettingsScreen(project: project)
                      : widget.showCompare
                      ? CompareView(project: project)
                      : widget.showSimulation
                      ? SimulationWorkspace(
                          key: _results,
                          project: project,
                          tab: widget.simulationTab,
                          // From `?study=`, so a study's own slice is one link
                          // away (§12.1).
                          initialStudyId: widget.simulationStudyId,
                          onSimulate: _simulate,
                        )
                      : study == null
                      ? NoStudyYet(project: project)
                      : _StudyViews(
                          project: project,
                          study: study,
                          tab: widget.studyTab,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// What there is to say about the project, and the view under it with the rest of
/// the room (DESIGN.md §12.10).
///
/// **The view never gets less than the smallest window leaves it with nothing
/// above it.** Under [_viewFloor] the two scroll together, so that what the
/// notice took is one turn of the wheel away. In any window with the room there
/// is nothing to scroll.
///
/// Slivers whatever the height, so that a notice arriving moves the view and
/// does not build it again: what is half typed in it stays.
class _Body extends StatelessWidget {
  const _Body({required this.notice, required this.view});

  final Widget notice;
  final Widget view;

  /// The smallest window at the largest scale, less a header that has wrapped.
  static final double _viewFloor =
      WindowGeometry.minimumSizeAt(AppScale.steps.last).height /
          AppScale.steps.last -
      WorkspaceHeader.height * 2;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    primary: false,
    slivers: [
      SliverToBoxAdapter(child: notice),
      SliverFillRemaining(
        hasScrollBody: false,
        // Its own height only where that is more than what remains.
        child: SizedBox(height: _viewFloor, child: view),
      ),
    ],
  );
}

/// Simulate, in the header of every view of the project (DESIGN.md §12.1).
///
/// **Pressing it never moves the reader.** A run takes a second or two on a
/// background isolate (§7.1), and being thrown out of a half-typed sequence
/// cell to watch it is worse than not seeing the result immediately. The
/// spinner stays on the button until the run is over.
class _SimulateButton extends ConsumerWidget {
  const _SimulateButton({required this.project, required this.onPressed});

  final Project project;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final input = ref.watch(simRunInputProvider(project.id)).value;
    final busy = ref.watch(simulationRunnerProvider(project.id)).isLoading;
    final ready = input?.canRun ?? false;

    // The tooltip names the first thing in the way; the readiness strip under
    // the header is the whole list. A tooltip is a sentence and that is not.
    return Tooltip(
      message: busy || ready ? '' : _blockedBecause(l10n, input),
      child: FilledButton.icon(
        onPressed: busy || !ready ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.play_arrow),
        label: Text(busy ? l10n.simulationRunning : l10n.simulationRun),
      ),
    );
  }

  /// The first thing standing in the way, named with the study it belongs to.
  ///
  /// One rather than all of them: a tooltip is a sentence, the panel is the
  /// list, and "nothing is selected" is not a fault to report as one.
  static String _blockedBecause(AppLocalizations l10n, SimRunInput? input) {
    if (input == null) return '';
    if (input.isEmpty) return l10n.simulationNoStudies;
    for (final study in input.readiness) {
      if (study.problems.isEmpty) continue;
      return '${study.name}: ${simProblemLabel(l10n, study.problems.first)}';
    }
    return '';
  }
}

/// The study's five views, of which the location names one (#7).
class _StudyViews extends StatelessWidget {
  const _StudyViews({
    required this.project,
    required this.study,
    required this.tab,
  });

  final Project project;
  final Study study;
  final StudyTab tab;

  @override
  Widget build(BuildContext context) => IndexedStack(
    // **All five mounted, like the results** (#18). This was a `switch`, so only
    // the current view existed and its state died when the reader looked at
    // another one: the VSM map's zoom and pan (`_fitted`) re-fitted itself, and
    // Demand's `Parts | Sequence | MM3` went back to Parts.
    //
    // **The cost is real and accepted**: the VSM canvas, the demand grid and the
    // summary build on every study open rather than on first sight. That is the
    // same bargain `simulation_tab.dart` already made.
    index: tab.index,
    sizing: StackFit.expand,
    children: [
      for (final view in StudyTab.values)
        switch (view) {
          StudyTab.flow => FlowTab(study: study),
          StudyTab.capacity => CapacityTab(project: project, study: study),
          StudyTab.demand => DemandTab(study: study),
          StudyTab.summary => SummaryTab(study: study),
          StudyTab.settings => StudySettingsTab(project: project, study: study),
        },
    ],
  );
}
