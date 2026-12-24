import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/sidebar_entry.dart';
import '../../../app/tokens.dart';
import '../../../common/dialogs.dart';
import '../../../common/help_icon.dart';
import '../../../common/unsaved_edits.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/application/templates_providers.dart';
import '../../documents/presentation/templates_screen.dart';
import '../../resources/application/resources_providers.dart';
import '../../studies/application/studies_providers.dart';

/// The project's studies in the sidebar, and where a new one is made
/// (DESIGN.md §12.1).
class StudiesSidebar extends ConsumerWidget {
  const StudiesSidebar({
    super.key,
    required this.project,
    required this.studies,
    required this.selectedId,
    required this.onOpen,
    this.collapsed = false,
  });

  final Project project;
  final List<Study> studies;

  /// The study on screen, or null when what is on screen is not a study.
  final String? selectedId;

  /// Opens a study's location.
  final ValueChanged<String> onOpen;

  /// Whether to stand as one icon with the studies behind it.
  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lines =
        ref.watch(plantLinesProvider(project.plantId)).value ??
        const <PlantLine>[];
    final linesById = {for (final line in lines) line.line.id: line};
    final create = lines.isEmpty
        ? null
        : () => _createStudy(context, ref, project, lines, studies);

    // **The bare study location**, which the router redirects to Flow (#7). So
    // picking a study lands on its map rather than on whichever tab the
    // previous study was showing.
    void open(Study study) =>
        onOpen('/projects/${study.projectId}/studies/${study.id}');

    if (collapsed) {
      return MenuAnchor(
        builder: (context, controller, _) => SidebarEntry(
          label: l10n.navStudies,
          icon: Icons.account_tree_outlined,
          collapsed: true,
          selected: selectedId != null,
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
        menuChildren: [
          for (final study in studies)
            MenuItemButton(
              onPressed: () => open(study),
              child: Text(study.name),
            ),
          Tooltip(
            message: create == null ? l10n.studyNeedsLine : '',
            child: MenuItemButton(
              leadingIcon: const Icon(Icons.add),
              onPressed: create,
              child: Text(l10n.studyNew),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.sm),
        SizedBox(
          height: SidebarEntry.height,
          child: Row(
            children: [
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  l10n.navStudies,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              SizedBox.square(
                dimension: SidebarEntry.height,
                child: IconButton(
                  // Says why while there is nowhere to put one, rather than
                  // standing there greyed.
                  tooltip: create == null ? l10n.studyNeedsLine : l10n.studyNew,
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  icon: Icon(Icons.add, semanticLabel: l10n.studyNew),
                  onPressed: create,
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final study in studies)
                _StudyTile(
                  key: ValueKey(study.id),
                  study: study,
                  line: linesById[study.productionLineId],
                  selected: study.id == selectedId,
                  onOpen: () => open(study),
                  // Its siblings' names, so a rename or a duplicate can refuse
                  // one the project already holds. Its own is not taken.
                  takenNames: {
                    for (final other in studies)
                      if (other.id != study.id) other.name.toLowerCase(),
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudyTile extends ConsumerStatefulWidget {
  const _StudyTile({
    super.key,
    required this.study,
    required this.line,
    required this.selected,
    required this.onOpen,
    required this.takenNames,
  });

  final Study study;
  final PlantLine? line;
  final bool selected;
  final VoidCallback onOpen;

  /// Lower-cased names of the other studies in this project.
  final Set<String> takenNames;

  @override
  ConsumerState<_StudyTile> createState() => _StudyTileState();
}

class _StudyTileState extends ConsumerState<_StudyTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final study = widget.study;

    // **The menu is drawn on the row being pointed at and on the open study**,
    // because one on every row is a column of dots beside the names. It is
    // always there to the keyboard and to a screen reader.
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: SidebarEntry(
          label: study.name,
          icon: Icons.account_tree_outlined,
          selected: widget.selected,
          // The line it sits on, which its row no longer has a second line for.
          tooltip: widget.line?.qualifiedName,
          onTap: widget.onOpen,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // **Shown here, set on Study Settings.** Which studies a run will
              // cover is seen at a glance across the whole list, which is a
              // different question from setting one of them (§12.1).
              if (study.includeInSimulation)
                Tooltip(
                  message: l10n.studyInRun,
                  child: Icon(
                    Icons.play_circle,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              Opacity(
                opacity: widget.selected || _hovered || _focused ? 1 : 0,
                alwaysIncludeSemantics: true,
                child: SizedBox.square(
                  dimension: SidebarEntry.height,
                  child: _menu(l10n),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(AppLocalizations l10n) {
    final study = widget.study;
    final repository = ref.read(studiesRepositoryProvider);
    final taken = widget.takenNames;
    final name = l10n.studyActions(study.name);

    return PopupMenuButton<String>(
      popUpAnimationStyle: Motion.menu,
      // Inside its edge, like the row's own: the list would cut off one that
      // stood clear of it.
      style: ButtonStyle(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? SidebarEntry.focusRing(context)
              : null,
        ),
      ),
      tooltip: name,
      padding: EdgeInsets.zero,
      iconSize: 18,
      icon: Icon(Icons.more_horiz, semanticLabel: name),
      onSelected: (action) async {
        switch (action) {
          case 'duplicate':
            final name = await promptForName(
              context,
              title: l10n.actionDuplicate,
              label: l10n.fieldName,
              initialValue: '${study.name} (copy)',
              // The copy needs a free name too, and here the original's own
              // name is taken as well.
              validate: (value) =>
                  taken.contains(value.toLowerCase()) ||
                      value.toLowerCase() == study.name.toLowerCase()
                  ? l10n.validationNameTaken
                  : null,
            );
            if (name == null || !mounted) return;
            // Before the copy is made, so that what is saved now is in it.
            if (!await ref.read(unsavedEditsProvider).mayLeave()) return;
            final copyId = await repository.duplicateStudy(
              study.id,
              newName: name,
            );
            if (mounted) {
              context.go('/projects/${study.projectId}/studies/$copyId');
            }
          case 'template':
            if (!mounted) return;
            // §10.2's opt-in, and the only question saving a template asks.
            // Demand is a plant's orders rather than its shape, so a template
            // is flow-only unless someone says otherwise.
            final includeDemand = await askIncludeDemand(context);
            if (includeDemand == null || !mounted) return;
            // The template is of what is saved, as a copy is.
            if (!await ref.read(unsavedEditsProvider).mayLeave()) return;
            if (!mounted) return;
            final messenger = ScaffoldMessenger.of(context);
            final container = ProviderScope.containerOf(
              context,
              listen: false,
            );
            try {
              await ref
                  .read(templatesRepositoryProvider)
                  .saveStudy(
                    studyId: study.id,
                    includeDemand: includeDemand,
                  );
              refreshTemplateShelf(container);
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.templatesSaved)),
              );
            } catch (_) {
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.templatesSaveFailed)),
              );
            }
          case 'delete':
            if (!mounted) return;
            final confirmed = await confirmAction(
              context,
              title: l10n.confirmDeleteTitle(study.name),
              message: l10n.studyDeleteBody,
              confirmLabel: l10n.actionDelete,
              destructive: true,
            );
            if (confirmed) await repository.deleteStudy(study.id);
        }
      },
      // **Only what acts on the study as an object.** Include and Rename
      // are fields, and Study Settings owns the study's fields (§12.1) —
      // round four removed the `Run settings` dialog on the rule that two
      // ways to set one thing is how the two come to disagree, and then left
      // two of them here. Duplicate and Delete stay: neither sets a value,
      // and neither belongs on a page that would vanish underneath the
      // reader as it ran.
      itemBuilder: (context) => [
        PopupMenuItem(value: 'duplicate', child: Text(l10n.actionDuplicate)),
        // Saving a template acts on the study as an object, like the other
        // two — it makes a file out of it rather than setting a value on it.
        PopupMenuItem(
          value: 'template',
          child: Text(l10n.templatesSaveStudy),
        ),
        PopupMenuItem(value: 'delete', child: Text(l10n.actionDelete)),
      ],
    );
  }
}

/// What the workspace shows in place of a study when there is none.
class NoStudyYet extends ConsumerWidget {
  const NoStudyYet({super.key, required this.project});

  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lines =
        ref.watch(plantLinesProvider(project.plantId)).value ??
        const <PlantLine>[];

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.account_tree_outlined,
            size: 48,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            lines.isEmpty ? l10n.studyNeedsLine : l10n.studiesEmpty,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          if (lines.isEmpty)
            FilledButton.icon(
              onPressed: () => context.go('/resources'),
              icon: const Icon(Icons.arrow_forward),
              label: Text(l10n.navResources),
            )
          else
            FilledButton.icon(
              onPressed: () =>
                  _createStudy(context, ref, project, lines, const []),
              icon: const Icon(Icons.add),
              label: Text(l10n.studyNew),
            ),
        ],
      ),
    );
  }
}

Future<void> _createStudy(
  BuildContext context,
  WidgetRef ref,
  Project project,
  List<PlantLine> lines,
  List<Study> existing,
) async {
  final draft = await showDialog<({String name, PlantLine line})>(
    context: context,
    builder: (context) => _StudyDialog(
      lines: lines,
      takenNames: existing.map((s) => s.name.toLowerCase()).toSet(),
    ),
  );
  if (draft == null) return;

  final id = await ref
      .read(studiesRepositoryProvider)
      .createStudy(
        projectId: project.id,
        productionCellId: draft.line.cell.id,
        productionLineId: draft.line.line.id,
        name: draft.name,
      );
  if (context.mounted) context.go('/projects/${project.id}/studies/$id');
}

class _StudyDialog extends StatefulWidget {
  const _StudyDialog({required this.lines, required this.takenNames});

  final List<PlantLine> lines;
  final Set<String> takenNames;

  @override
  State<_StudyDialog> createState() => _StudyDialogState();
}

class _StudyDialogState extends State<_StudyDialog> {
  final _name = TextEditingController();
  late PlantLine _line = widget.lines.first;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _name.text.trim();
    if (value.isEmpty || widget.takenNames.contains(value.toLowerCase())) {
      return;
    }
    Navigator.of(context).pop((name: value, line: _line));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = _name.text.trim();
    final taken = widget.takenNames.contains(value.toLowerCase());

    return AlertDialog(
      title: Text(l10n.studyNew),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.fieldName,
                hintText: l10n.studyNameHint,
                errorText: taken ? l10n.validationNameTaken : null,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              elevation: 0,
              initialValue: _line.line.id,
              decoration: InputDecoration(
                labelText: l10n.productionLine,
                suffixIcon: helpIcon(context, l10n.studyLineHelp),
              ),
              items: [
                for (final line in widget.lines)
                  DropdownMenuItem(
                    value: line.line.id,
                    child: Text(line.qualifiedName),
                  ),
              ],
              onChanged: (id) => setState(
                () => _line = widget.lines.firstWhere((l) => l.line.id == id),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: value.isEmpty || taken ? null : _submit,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
