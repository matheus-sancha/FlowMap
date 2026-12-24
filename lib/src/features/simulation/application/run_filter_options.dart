import '../data/stored_run.dart';
import 'run_filter.dart';

/// What each of the filter panel's pickers should offer, given what the others
/// have already narrowed to (§7.6).
///
/// Every map is `value → label`, sorted by label, ready to be a menu.
class RunFilterOptions {
  const RunFilterOptions({
    this.studies = const {},
    this.cells = const {},
    this.lines = const {},
    this.projects = const {},
    this.parts = const {},
    this.types = const {},
    this.workcenters = const {},
    this.studiesInView = 0,
  });

  final Map<String, String> studies;
  final Map<String, String> cells;
  final Map<String, String> lines;

  /// Keyed by the project name, or [RunFilter.noProject] for the orders that
  /// have none — offered only when the slice actually contains such an order.
  final Map<String, String> projects;

  final Map<String, String> parts;

  /// **The workcenters, offered from the run rather than from the plant** (#9) —
  /// the same rule as the cells and lines, and for the same reason: a menu
  /// listing every workcenter in the plant would be mostly entries that select
  /// nothing.
  ///
  /// Unlike every other facet, these are read off the run's **workcenters** rather
  /// than its orders: a workcenter the run recorded is a workcenter the run used,
  /// whether or not an order survives the other filters. Narrowing them by the
  /// order-level filters would empty the workcenter menu whenever a part filter
  /// happened to exclude that machine — which is a picker that hides the
  /// workcenters you are trying to look at.
  final Map<String, String> types;
  final Map<String, String> workcenters;

  /// How many studies the other filters leave in view, which is how many orders
  /// one order number names.
  final int studiesInView;
}

/// How a study is named wherever it stands beside a cell or a line (#29).
///
/// **A study's name is not a study's identity, and on the live plant it looks
/// exactly like a cell's.** Study `Cell 2B` belongs to cell `Cell 2` and
/// is scoped to line `Line 2B` — it takes the word from one and the suffix
/// from the other and matches neither. In one filter panel the Studies menu
/// offers `Cell 2B` and the Cells menu offers `Cell 2`, and telling them
/// apart requires knowing which menu you opened.
///
/// That is not hypothetical: on 2026-09-08 a drive check written for *line*
/// `Line 2B` (7 workcenters) was walked against *study* `Cell 2B` (9), so
/// it could not do what it was written to do and the grid read as broken when
/// it was correct. The same conflation had already been written into the v2.0
/// map as one sentence merging a line's name with a study's workcenter count.
///
/// The cell and line are already snapshotted onto the run's study row, so this
/// costs a read. Where either is missing — a run stored before §7.10 carried
/// them — the bare name is still better than a parenthesis with a dash in it.
String qualifiedStudyLabel(String name, String? cell, String? line) {
  if (cell == null && line == null) return name;
  return '$name (${[cell, line].nonNulls.join(' · ')})';
}

/// The options every picker should show for [run] under [filter].
///
/// **A picker offers what could still narrow what you are looking at.** Two
/// complaints from the field are one rule: the Cells and Lines menus listed
/// every cell and line in the *plant*, including those no study has ever used,
/// so most entries selected nothing; and choosing a study left the Part numbers
/// menu offering parts that study never makes. Both are a menu describing
/// something other than the thing on screen.
///
/// **Read off the run, not off the plant.** §7.10 records each study's cell and
/// line on the run precisely so a filter keeps working after the plant is
/// re-organised, and the run's studies are by definition the ones that have a
/// simulation. Before a run exists every menu is empty, which is honest: the
/// pane below says nothing has been run, and there is nothing to filter.
///
/// **Each picker ignores its own selection and honours every other.** That is
/// what keeps a multi-select usable — ticking `Project A` must not make
/// `Project B` vanish from the menu it was ticked in — while still letting a
/// study narrow the parts beside it. It is the standard faceted-search rule, and
/// the alternative was tried in the head and discarded: options narrowed by
/// *all* filters leave every menu holding exactly what is already ticked.
///
/// Computed in one pass over the orders rather than by calling [filterRun] once
/// per picker: this runs on every keystroke of the filter panel, and [filterRun]
/// re-summarises the whole run.
RunFilterOptions runFilterOptions(StoredRun? run, RunFilter filter) {
  if (run == null) return const RunFilterOptions();

  final studyOf = {for (final s in run.studies) s.studyId: s};
  final partNumberOf = {
    for (final part in run.metrics.parts) part.partId: part.partNumber,
  };
  final projectOf = {
    for (final entry in run.plan)
      if (entry case ProductionPlanRow(:final outcome, :final customerProject))
        outcome.orderId: customerProject,
  };

  final studies = <String, String>{};
  final cells = <String, String>{};
  final lines = <String, String>{};
  final projects = <String, String>{};
  final parts = <String, String>{};
  final inView = <String>{};

  for (final outcome in run.result.orders) {
    final study = studyOf[outcome.studyId];
    final project = projectOf[outcome.orderId] ?? RunFilter.noProject;
    final part = partNumberOf[outcome.partId];

    final byStudy =
        filter.studyIds.isEmpty || filter.studyIds.contains(outcome.studyId);
    final byCell =
        filter.cellIds.isEmpty ||
        filter.cellIds.contains(study?.productionCellId);
    final byLine =
        filter.lineIds.isEmpty ||
        filter.lineIds.contains(study?.productionLineId);
    final byDate = filter.includesDate(outcome.needDate);
    final byProject =
        filter.customerProjects.isEmpty ||
        filter.customerProjects.contains(project);
    final byPart =
        filter.partNumbers.isEmpty || filter.partNumbers.contains(part);
    final byOrder =
        filter.orderNumbers.isEmpty ||
        filter.orderNumbers.contains(outcome.sequence + 1);

    // Everything except the facet being offered.
    final others = byDate && byProject && byPart && byOrder;
    final place = byStudy && byCell && byLine;

    if (others && byCell && byLine && study != null) {
      studies[outcome.studyId] = qualifiedStudyLabel(
        study.name,
        study.productionCellName,
        study.productionLineName,
      );
    }
    if (others && byStudy && byLine) {
      if (study?.productionCellId case final id?) {
        cells[id] = study?.productionCellName ?? id;
      }
    }
    if (others && byStudy && byCell) {
      if (study?.productionLineId case final id?) {
        lines[id] = study?.productionLineName ?? id;
      }
    }
    if (place && byDate && byPart && byOrder) projects[project] = project;
    if (place && byDate && byProject && byOrder && part != null) {
      parts[part] = part;
    }
    if (place && others) inView.add(outcome.studyId);
  }

  Map<String, String> sorted(Map<String, String> by) => Map.fromEntries(
    by.entries.toList()..sort((a, b) => a.value.compareTo(b.value)),
  );

  // The run's own workcenters, each offered when the *other* workcenter filter does
  // not exclude it — the same ignore-your-own-facet rule the pickers above use.
  final types = <String, String>{};
  final workcenters = <String, String>{};
  for (final workcenter in run.metrics.workcenters) {
    final byType =
        filter.typeIds.isEmpty || filter.typeIds.contains(workcenter.typeId);
    final byWorkcenter =
        filter.workcenterIds.isEmpty ||
        filter.workcenterIds.contains(workcenter.workcenterId);
    if (byWorkcenter) {
      if (workcenter.typeId case final id? when workcenter.typeName != null) {
        types[id] = workcenter.typeName!;
      }
    }
    if (byType) workcenters[workcenter.workcenterId] = workcenter.name;
  }

  return RunFilterOptions(
    studies: sorted(studies),
    cells: sorted(cells),
    lines: sorted(lines),
    types: sorted(types),
    workcenters: sorted(workcenters),
    // `(no project)` keeps its sentinel key and takes its label from the view,
    // so it sorts first rather than under whatever it is called in Portuguese.
    projects: sorted(projects),
    parts: sorted(parts),
    studiesInView: inView.length,
  );
}
