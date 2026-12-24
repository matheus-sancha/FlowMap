import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../projects/presentation/workspace_tabs.dart';
import '../application/run_filter.dart';
import '../application/simulation_providers.dart';
import 'run_bar.dart';
import 'run_filter_control.dart';
import 'run_report_pdf.dart';
import 'runs_menu.dart';
import 'simulation_tab.dart';

/// The whole project's run, filtered (DESIGN.md §12.1).
///
/// **A destination in the sidebar rather than a tab or an overlay.** A
/// run spans studies (§7.7), so it does not belong inside one of them; and it is
/// deep-linkable like every other route, because a filtered view and a run's
/// history are both things worth sending someone a link to.
///
/// It reads the same `StoredRun` a study's own Simulation tab reads, through the
/// same `filterRun` — so the two cannot report different numbers for the same
/// study. Simulate stays in the header, on every view of the project: §12.1's
/// rule is that starting a run must not require navigating somewhere first,
/// which is the complaint that moved the button there in the first place.
class SimulationWorkspace extends ConsumerStatefulWidget {
  const SimulationWorkspace({
    super.key,
    required this.project,
    required this.tab,
    this.initialStudyId,
    this.onSimulate,
  });

  final Project project;

  /// Which of the five results tabs the location names (#7).
  ///
  /// **Passed in rather than held.** The tab is a fact about the URL, so a
  /// chart is linkable and the window reopens on the one that was being read —
  /// which is the gap §12.1 claimed was closed and was not.
  final SimulationTab tab;

  /// The study to narrow to on arrival, from the route's `?study=`.
  ///
  /// **This is what replaced the study's Simulation tab.** That tab was this
  /// widget with one filter pre-applied, so the tab became a link rather than a
  /// screen — and because both read one `StoredRun` through one `RunFilter`,
  /// the slice a study shows is the same slice it always showed.
  final String? initialStudyId;

  /// Makes a run, from the page that says there is none.
  final VoidCallback? onSimulate;

  @override
  ConsumerState<SimulationWorkspace> createState() =>
      SimulationWorkspaceState();
}

/// Public for [exportReport], which the workspace's header offers.
class SimulationWorkspaceState extends ConsumerState<SimulationWorkspace> {
  late final Set<String> _studies = {?widget.initialStudyId};
  final _cells = <String>{};
  final _lines = <String>{};

  /// §7.5's three. Unlike the studies, cells and lines above, these are values
  /// out of the **run** rather than out of the plant — so they have nothing to
  /// offer until a run exists, and a run replaced by a newer one may not contain
  /// what is selected.
  final _projects = <String>{};
  final _parts = <String>{};
  final _orders = <int>{};

  /// **#9's two, promoted out of the Occupation view.** They were
  /// `OccupationWorkcenters`, owned by that view and reaching nothing else — so a
  /// reader narrowing to one workcenter narrowed a chart and left the Gantt and
  /// the queue tables drawing the whole plant. They are structural filters like
  /// the cells and lines beside them, and every surface whose rows are workcenters
  /// obeys them now.
  final _types = <String>{};
  final _workcenters = <String>{};

  DateTimeRange? _period;

  /// The run [_period] was opened for (#31). A newer run opens on its own
  /// release → delivery range; Clear on the same run stays cleared.
  String? _periodRunId;

  /// **Copied, every one of them.** The pickers above mutate these sets in
  /// place, so handing the instances over would give a value object a live view
  /// of state that changes under it — which is what made a slice taken before an
  /// edit report the identity of the slice after it. `FilteredRun` now fixes its
  /// signature when it is built, so this is no longer what stands between the
  /// Gantt and a stale chart; it is here because a filter that shares its
  /// caller's mutable state is a trap for the next thing that compares two.
  RunFilter get _filter => RunFilter(
    studyIds: {..._studies},
    cellIds: {..._cells},
    lineIds: {..._lines},
    customerProjects: {..._projects},
    partNumbers: {..._parts},
    orderNumbers: {..._orders},
    typeIds: {..._types},
    workcenterIds: {..._workcenters},
    from: _period?.start,
    to: _period?.end,
  );

  /// Saves the PDF report of what is on screen: the slice, like the plan's Excel
  /// button, because a reader who filtered to one line is printing that line
  /// (§13, #27).
  Future<void> exportReport() async {
    final run = ref.read(simulationRunnerProvider(widget.project.id)).value;
    if (run == null) return;
    await exportRunReport(
      context,
      slice: filterRun(run, _filter),
      projectName: widget.project.name,
    );
  }

  void _open(SimulationTab tab) => context.go(
    tab.location(widget.project.id, studyId: widget.initialStudyId),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final runner = ref.watch(simulationRunnerProvider(widget.project.id));
    final input = ref.watch(simRunInputProvider(widget.project.id)).value;

    // **Opened once per run, then the reader's** (#31). The Clear button and the
    // whole-run caveat show on arrival as a result, and that is true: the view
    // *is* narrowed, to the months the plant is busy with this demand.
    final current = runner.value;
    if (current != null && current.id != _periodRunId) {
      _periodRunId = current.id;
      _period = openingPeriod(runMonths(current), current.result.orders);
    }

    final slice = current == null ? null : filterRun(current, _filter);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (slice == null)
          // Nothing to say about a run that is not here, and still the way to an
          // earlier one, which is what a run that failed leaves behind.
          Align(
            alignment: Alignment.centerRight,
            child: RunsMenu(projectId: widget.project.id),
          )
        else
          RunBar(
            run: slice.run,
            filters: RunFilterControl(
              run: slice.run,
              filter: slice.filter,
              studies: _studies,
              cells: _cells,
              lines: _lines,
              projects: _projects,
              parts: _parts,
              orders: _orders,
              types: _types,
              workcenters: _workcenters,
              period: _period,
              onChanged: () => setState(() {}),
              onClear: () => setState(() {
                _studies.clear();
                _cells.clear();
                _lines.clear();
                _projects.clear();
                _parts.clear();
                _orders.clear();
                _types.clear();
                _workcenters.clear();
                _period = null;
              }),
              onOrders: (values) => setState(() {
                _orders
                  ..clear()
                  ..addAll(values);
              }),
              onPeriod: (range) => setState(() => _period = range),
            ),
          ),
        Expanded(
          child: switch (runner) {
            AsyncError(:final error) => _Message(
              icon: Icons.error_outline,
              title: '$error',
            ),
            AsyncLoading() => const Center(child: CircularProgressIndicator()),
            // **Nothing to run and nothing run yet are different problems**, and
            // this screen used to draw both as one blank pane — the deleted
            // Simulation tab was the only thing that told them apart, so the
            // distinction moved here with its body rather than dying with it.
            AsyncValue(value: null) when input?.isEmpty ?? false => _Message(
              icon: Icons.playlist_add_check_outlined,
              title: l10n.simulationNoStudies,
              detail: l10n.simulationNoStudiesHelp,
            ),
            AsyncValue(value: null) => _Message(
              icon: Icons.timeline_outlined,
              title: l10n.simulationNeverRun,
              detail: l10n.simulationNeverRunHelp,
              // Not where the run could not be made: what is in the way is in
              // the strip above, and on the header's button.
              action: input?.canRun ?? false
                  ? OutlinedButton(
                      onPressed: widget.onSimulate,
                      child: Text(l10n.simulationRun),
                    )
                  : null,
            ),
            // **Not keyed on the slice.** It was, on the argument that the
            // results widget holds the reader's zoom and view choice against the
            // slice it was given — so a new slice should discard them. That
            // threw away the *view choice* as well, and a reader who filters
            // while reading the Gantt was dropped back onto the tables at every
            // keystroke, which is what the field reported.
            //
            // The argument was also unnecessary. `GanttView.didUpdateWidget`
            // already compares `slice.signature` and rebuilds its chart, refits
            // its zoom and drops its hover and selection when it changes — so
            // the state that genuinely must not survive a new slice is discarded
            // by the widget that owns it, and the state that should survive now
            // does.
            AsyncValue() => RunResults(
              slice: slice!,
              projectName: widget.project.name,
              project: widget.project,
              tab: widget.tab,
              // Into the filter the reader already has, so that the rest of the
              // slice comes along and the bar says what was added to it.
              onOpenGantt: (workcenter) {
                setState(() {
                  _workcenters
                    ..clear()
                    ..add(workcenter);
                });
                _open(SimulationTab.gantt);
              },
              onOpenOccupation: () => _open(SimulationTab.occupation),
            ),
          },
        ),
      ],
    );
  }
}

/// An empty state: an icon, a sentence, and optionally an explanation and what
/// to do about it.
///
/// Moved here with the Simulation tab's body (§12.1). It is the deleted tab
/// that knew "nothing is flagged for a run" was worth saying rather than
/// leaving as an empty screen, and dropping it with the tab would have lost
/// that distinction — nothing to run and nothing run yet read identically as a
/// blank pane and are different problems.
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.outline),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.bodyLarge),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
          if (action case final action?) ...[
            const SizedBox(height: 16),
            action,
          ],
        ],
      ),
    );
  }
}
