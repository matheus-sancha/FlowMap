import 'dart:ui' show lerpDouble;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database/database.dart';
import '../features/documents/application/documents_providers.dart';
import '../features/documents/presentation/project_menu.dart';
import '../features/documents/presentation/save_indicator.dart';
import '../features/projects/application/projects_providers.dart';
import '../features/projects/presentation/studies_sidebar.dart';
import '../features/simulation/application/simulation_providers.dart';
import '../features/simulation/presentation/run_figures.dart';
import '../features/studies/application/studies_providers.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_scale_button.dart';
import 'flowmap_mark.dart';
import 'sidebar_collapsed.dart';
import 'sidebar_entry.dart';
import 'sidebar_width.dart';
import 'tokens.dart';

/// The app's one piece of navigation, beside every screen (DESIGN.md §12.1).
///
/// Top to bottom: the brand, the open project's menu, its studies, its run and
/// its comparison, and at the foot what belongs to the window rather than to a
/// project. With nothing open only the brand and the foot are left, because
/// everything between them is about a project.
class Sidebar extends ConsumerWidget {
  const Sidebar({super.key, required this.location, required this.onOpen});

  /// Room for one icon and what a row needs around it.
  static const collapsedWidth = 56.0;

  /// Where the reader is, which is what decides the entry that is filled.
  final Uri location;

  /// Goes to a place in the open project, or back to where the reader was in it.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final session = ref.watch(openDocumentProvider);
    final project = session == null
        ? null
        : ref.watch(projectProvider(session.projectId)).value;
    final inset = collapsed ? Space.sm : Space.md;
    final open = SidebarWidth.shownIn(
      MediaQuery.sizeOf(context).width,
      ref.watch(sidebarWidthProvider),
    );
    final width = collapsed ? collapsedWidth : open;

    // **The collapse is animated and the content is not laid out again for it**:
    // it takes its final width at once and the edge moves over it, so nothing
    // wraps or overflows on the way. A width that is dragged is not animated, or
    // the edge would trail the pointer.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: collapsed ? 0 : 1),
      duration: Motion.base,
      curve: Motion.curve,
      builder: (context, opened, child) => ClipRect(
        child: SizedBox(
          width: lerpDouble(collapsedWidth, open, opened),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: width,
            maxWidth: width,
            child: child,
          ),
        ),
      ),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: Padding(
          padding: EdgeInsets.fromLTRB(inset, 0, inset, Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Brand(collapsed: collapsed),
              // **Always here, and nothing while no project is open**: opening
              // a copy closes the project it was made from, and the menu has
              // to outlive that to say how it went (§16.25).
              ProjectMenu(name: project?.name, collapsed: collapsed),
              Expanded(
                child: project == null
                    ? const SizedBox.shrink()
                    : _ProjectPlaces(
                        project: project,
                        location: location,
                        onOpen: onOpen,
                        collapsed: collapsed,
                      ),
              ),
              _Foot(location: location, collapsed: collapsed),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mark, the name and the way to put the names away.
class _Brand extends ConsumerWidget {
  const _Brand({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = collapsed ? l10n.sidebarExpand : l10n.sidebarCollapse;
    final toggle = IconButton(
      tooltip: name,
      iconSize: 20,
      icon: Icon(collapsed ? Icons.menu : Icons.menu_open, semanticLabel: name),
      onPressed: ref.read(sidebarCollapsedProvider.notifier).toggle,
    );

    if (collapsed) {
      return Column(
        children: [
          const SizedBox(
            height: SidebarEntry.height + Space.md,
            child: Center(child: FlowmapMark(size: 24)),
          ),
          toggle,
        ],
      );
    }
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: Space.sm),
          const FlowmapMark(size: 24),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              l10n.appTitle,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          toggle,
        ],
      ),
    );
  }
}

/// The open project's studies, its run and its comparison.
class _ProjectPlaces extends ConsumerWidget {
  const _ProjectPlaces({
    required this.project,
    required this.location,
    required this.onOpen,
    required this.collapsed,
  });

  final Project project;
  final Uri location;
  final ValueChanged<String> onOpen;
  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final studies =
        ref.watch(studiesProvider(project.id)).value ?? const <Study>[];
    final onTime = ref.watch(lastRunOnTimeProvider(project.id)).value;

    final path = location.pathSegments;
    final here = path.length > 1 && path[1] == project.id;
    final section = !here
        ? null
        : path.length > 2
        ? path[2]
        // A project's bare location shows its first study.
        : 'studies';
    final open = section != 'studies'
        ? null
        : selectedStudy(
            studies,
            pathStudyId: path.length > 3 ? path[3] : null,
            queryStudyId: null,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The studies scroll and the two below them do not: a project with
        // many studies must not push its results out of the window.
        Flexible(
          child: StudiesSidebar(
            project: project,
            studies: studies,
            selectedId: open?.id,
            onOpen: onOpen,
            collapsed: collapsed,
          ),
        ),
        const Divider(height: Space.lg),
        SidebarEntry(
          label: l10n.navResults,
          icon: Icons.insights_outlined,
          detail: onTime == null
              ? null
              : l10n.navResultsOnTime(runPercent(onTime)),
          selected: section == 'simulation',
          collapsed: collapsed,
          // **The whole run**, which is what the figure beside it counts. A
          // study's own slice is what a finished run's notice opens, and one
          // filter away from here.
          onTap: () => onOpen('/projects/${project.id}/simulation'),
        ),
        SidebarEntry(
          label: l10n.navCompare,
          icon: Icons.compare_arrows,
          selected: section == 'compare',
          collapsed: collapsed,
          onTap: () => onOpen('/projects/${project.id}/compare'),
        ),
      ],
    );
  }
}

/// What belongs to the window rather than to a project: the other screens, the
/// save state and the scale.
class _Foot extends ConsumerWidget {
  const _Foot({required this.location, required this.collapsed});

  final Uri location;
  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // **Resources belongs to the open document** (#37). The plant *is* the
    // document, so with nothing open there is no plant to show — and what used
    // to be shown was the last document's, left behind and belonging to
    // nothing. Settings stays reachable because the theme, the language and
    // About are genuinely the machine's.
    final hasDocument = ref.watch(openDocumentProvider) != null;

    SidebarEntry entry(
      String path,
      String label,
      IconData icon, {
      bool enabled = true,
      String? tooltip,
      bool selected = false,
    }) => SidebarEntry(
      label: label,
      icon: icon,
      tooltip: tooltip,
      collapsed: collapsed,
      selected: selected || location.path == path,
      onTap: enabled ? () => context.go(path) : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        entry('/projects', l10n.navAllProjects, Icons.folder_outlined),
        entry('/templates', l10n.navTemplates, Icons.dashboard_outlined),
        entry(
          '/resources',
          l10n.navResources,
          Icons.precision_manufacturing_outlined,
          enabled: hasDocument,
          // Says *why* rather than just refusing — a greyed entry with no
          // explanation is the shape of §12.7's complaint.
          tooltip: hasDocument ? null : l10n.resourcesNeedDocument,
        ),
        entry(
          '/settings',
          l10n.navSettings,
          Icons.settings_outlined,
          // About is a page of Settings now, and this is the way back from it.
          selected: location.path == '/about',
        ),
        const SizedBox(height: Space.xs),
        // The save state belongs to the window rather than to any one screen,
        // because every screen can change the document (#37), and so does the
        // scale (#51). `SaveIndicator` is nothing while no document is open.
        if (collapsed) ...[
          const Center(child: SaveIndicator(compact: true)),
          const Center(child: AppScaleButton(compact: true)),
        ] else
          const Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SaveIndicator(),
                ),
              ),
              AppScaleButton(),
            ],
          ),
      ],
    );
  }
}
