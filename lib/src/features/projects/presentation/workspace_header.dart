import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/help_icon.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'workspace_tabs.dart';

/// The one row above every view of a project (DESIGN.md §12.1): where the reader
/// is, the views there are of it, and what can be done from any of them.
///
/// **It wraps rather than clips.** Once the three no longer fit side by side the
/// tabs go under the other two, on a row of their own.
class WorkspaceHeader extends StatelessWidget {
  const WorkspaceHeader({
    super.key,
    required this.project,
    required this.place,
    required this.tabs,
    required this.actions,
  });

  static const height = 56.0;

  final String project;

  /// The study, or the part of the project that is not one. Null in a project
  /// with no study yet, whose path is its name.
  final String? place;

  final Widget? tabs;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.xl),
        child: _HeaderLayout(
          path: _Path(project: project, place: place),
          tabs: tabs,
          actions: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: actions,
          ),
        ),
      ),
    );
  }
}

enum _Slot { path, tabs, actions }

/// [path] and [tabs] at the left and [actions] at the right in one row, or with
/// [tabs] on a second row when that is wider than there is.
///
/// Its own render object because the choice is made on how wide the three turn
/// out to be, which a [Wrap] does as well but only by moving the *last* of them:
/// that put Simulate alone on a third row in a small window.
class _HeaderLayout
    extends SlottedMultiChildRenderObjectWidget<_Slot, RenderBox> {
  const _HeaderLayout({required this.path, required this.actions, this.tabs});

  final Widget path;
  final Widget? tabs;
  final Widget actions;

  @override
  Iterable<_Slot> get slots => _Slot.values;

  @override
  Widget? childForSlot(_Slot slot) => switch (slot) {
    _Slot.path => path,
    _Slot.tabs => tabs,
    _Slot.actions => actions,
  };

  @override
  _RenderHeaderLayout createRenderObject(BuildContext context) =>
      _RenderHeaderLayout();
}

class _RenderHeaderLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_Slot, RenderBox> {
  static const _row = WorkspaceHeader.height;
  static const _gap = Space.lg;

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final path = childForSlot(_Slot.path)!;
    final tabs = childForSlot(_Slot.tabs);
    final actions = childForSlot(_Slot.actions)!;

    void lay(RenderBox child, double maxWidth) => child.layout(
      BoxConstraints(maxWidth: math.max(0, maxWidth), maxHeight: _row),
      parentUsesSize: true,
    );
    void place(RenderBox child, double left, double top) =>
        (child.parentData! as BoxParentData).offset = Offset(
          left,
          top + (_row - child.size.height) / 2,
        );

    lay(path, width);
    lay(actions, width);
    if (tabs != null) lay(tabs, width);

    final needed =
        path.size.width +
        (tabs == null ? 0 : _gap + tabs.size.width) +
        _gap +
        actions.size.width;
    final wraps = tabs != null && needed > width;
    if (needed > width) lay(path, width - _gap - actions.size.width);

    place(path, 0, 0);
    place(actions, width - actions.size.width, 0);
    if (tabs != null) {
      // Its first label under the path, not its first label's padding.
      place(
        tabs,
        wraps ? -_HeaderTabsState.labelInset : path.size.width + _gap,
        wraps ? _row : 0,
      );
    }
    size = Size(width, wraps ? _row * 2 : _row);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(
        child,
        offset + (child.parentData! as BoxParentData).offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final offset = (child.parentData! as BoxParentData).offset;
      final hit = result.addWithPaintOffset(
        offset: offset,
        position: position,
        hitTest: (result, at) => child.hitTest(result, position: at),
      );
      if (hit) return true;
    }
    return false;
  }
}

/// `project / place`, the place being what the view is of.
class _Path extends StatelessWidget {
  const _Path({required this.project, required this.place});

  /// As wide as either name may be before it is cut short: long enough for the
  /// names people give, and short enough to leave the tabs their row.
  static const _nameWidth = 200.0;

  final String project;
  final String? place;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final name = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    // The place keeps its name longest: it is the half that differs between
    // two views of one project.
    Widget part(String text, TextStyle? style, {int flex = 1}) => Flexible(
      flex: flex,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _nameWidth),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );

    return Semantics(
      header: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          part(project, place == null ? name : quiet),
          if (place case final place?) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              child: Text('/', style: quiet),
            ),
            part(place, name, flex: 3),
          ],
        ],
      ),
    );
  }
}

/// A study's five views, each of them a location (#7).
///
/// **Simulation is not among them.** A run spans studies (§7.7) and is read in
/// one place, *Results*.
class StudyTabs extends StatelessWidget {
  const StudyTabs({super.key, required this.study, required this.tab});

  final Study study;
  final StudyTab tab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _HeaderTabs(
      index: tab.index,
      onChosen: (index) => context.go(
        '/projects/${study.projectId}/studies/${study.id}'
        '/${StudyTab.values[index].slug}',
      ),
      labels: [
        for (final tab in StudyTab.values)
          Text(switch (tab) {
            StudyTab.flow => l10n.studyTabFlow,
            StudyTab.capacity => l10n.studyTabCapacity,
            StudyTab.demand => l10n.studyTabDemand,
            StudyTab.summary => l10n.studyTabSummary,
            StudyTab.settings => l10n.studyTabSettings,
          }),
      ],
    );
  }
}

/// The run's five views, each of them a location (#7).
///
/// **Each tab carries its own definition, not a caption above the table**
/// (§12.7b). A results view has no heading of its own — the tab *is* the
/// heading — so the `ⓘ` hangs here, beside the name of the thing it explains.
/// Occupation has none: its chart and grid say what they are.
class ResultsTabs extends StatelessWidget {
  const ResultsTabs({
    super.key,
    required this.project,
    required this.tab,
    required this.studyId,
  });

  final Project project;
  final SimulationTab tab;

  /// The study the results were arrived at from, in `?study=`.
  final String? studyId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _HeaderTabs(
      index: tab.index,
      // **`?study=` is carried across**, or moving between tabs would silently
      // widen a reader's filter from one study to the whole run.
      onChosen: (index) => context.go(
        '/projects/${project.id}/simulation/${SimulationTab.values[index].slug}'
        '${studyId == null ? '' : '?study=$studyId'}',
      ),
      labels: [
        for (final tab in SimulationTab.values)
          switch (tab) {
            SimulationTab.overview => namedHelp(
              context,
              l10n.simTabOverview,
              l10n.simRankingsHelp,
            ),
            SimulationTab.plan => namedHelp(
              context,
              l10n.simTabPlan,
              l10n.simProductionPlanHelp,
            ),
            SimulationTab.gantt => namedHelp(
              context,
              l10n.simGanttView,
              l10n.simGanttGapHelp,
            ),
            SimulationTab.occupation => Text(l10n.occupationView),
            SimulationTab.float => namedHelp(
              context,
              l10n.floatMatrixTitle,
              l10n.floatMatrixHelp,
            ),
          },
      ],
    );
  }
}

/// Tabs that stand in the header, under a line rather than in a strip.
class _HeaderTabs extends StatefulWidget {
  const _HeaderTabs({
    required this.index,
    required this.labels,
    required this.onChosen,
  });

  final int index;
  final List<Widget> labels;
  final ValueChanged<int> onChosen;

  @override
  State<_HeaderTabs> createState() => _HeaderTabsState();
}

class _HeaderTabsState extends State<_HeaderTabs>
    with SingleTickerProviderStateMixin {
  /// **Kept only to paint the indicator.** `TabBar` needs a controller; what it
  /// must not do is decide which tab is showing, which is the location's job.
  /// So this is driven *from* the route on every build and never the other way
  /// — `onTap` navigates, and the navigation is what moves it.
  late final TabController _tabs = TabController(
    length: widget.labels.length,
    initialIndex: widget.index,
    vsync: this,
  );

  static const _indicator = 2.0;

  /// What stands either side of each label.
  static const labelInset = Space.md;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_tabs.index != widget.index) _tabs.index = widget.index;

    // Scrollable, so that on a row of their own that is still too short for all
    // five, the last one is scrolled to rather than cut off.
    return TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      // The header draws the line under the whole row.
      dividerHeight: 0,
      indicatorWeight: _indicator,
      labelPadding: const EdgeInsets.symmetric(horizontal: labelInset),
      onTap: widget.onChosen,
      tabs: [
        for (final label in widget.labels)
          Tab(height: WorkspaceHeader.height - _indicator, child: label),
      ],
    );
  }
}
