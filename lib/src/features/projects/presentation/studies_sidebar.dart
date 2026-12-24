import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/dialogs.dart';
import '../../../common/help_icon.dart';
import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/application/templates_providers.dart';
import '../../documents/data/documents_directory.dart';
import '../../documents/presentation/templates_screen.dart';
import '../../resources/application/resources_providers.dart';
import '../../resources/data/resources_repository.dart';
import '../../studies/application/studies_providers.dart';

/// The project's studies, and where a new one is made.
class StudiesSidebar extends ConsumerWidget {
  const StudiesSidebar({
    super.key,
    required this.project,
    required this.studies,
    required this.selectedId,
  });

  final Project project;
  final List<Study> studies;
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lines =
        ref.watch(plantLinesProvider(project.plantId)).value ??
        const <PlantLine>[];
    final linesById = {for (final line in lines) line.line.id: line};

    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              for (final study in studies)
                _StudyTile(
                  study: study,
                  line: linesById[study.productionLineId],
                  selected: study.id == selectedId,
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
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: lines.isEmpty
                  ? null
                  : () => _createStudy(context, ref, project, lines, studies),
              icon: const Icon(Icons.add),
              label: Text(l10n.studyNew),
            ),
          ),
        ),
        // **The Simulation destination is gone from here** (v2.0). It sat under
        // New study as the unfiltered way into the run, and put a second way to
        // the results a few hundred pixels from the strip's own one. The run is
        // reached from where it is read: Simulation results on the tab strip,
        // and the banner a finished run raises.
        // **The exceptions button is gone from here** (§10.1). It sat at the
        // bottom of this sidebar because there was nowhere better — there is
        // now, and the calendar is a section of Project Settings rather than a
        // destination competing with the run for the same strip of chrome.
      ],
    );
  }
}

class _StudyTile extends ConsumerWidget {
  const _StudyTile({
    required this.study,
    required this.line,
    required this.selected,
    required this.takenNames,
  });

  final Study study;
  final PlantLine? line;
  final bool selected;

  /// Lower-cased names of the other studies in this project.
  final Set<String> takenNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(studiesRepositoryProvider);
    final taken = takenNames;

    return ListTile(
      selected: selected,
      leading: Icon(
        study.includeInSimulation
            ? Icons.play_circle
            : Icons.play_circle_outline,
        // The flag is the study's most consequential property — only one per
        // line may carry it — so it earns the leading slot rather than a
        // checkbox buried in a menu.
        //
        // **Shown here, set on Study Settings.** That was always the argument
        // for the leading slot: it is about seeing at a glance which studies a
        // run will cover, across the whole list, which is a different question
        // from setting one of them (§12.1).
        color: study.includeInSimulation
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outline,
      ),
      title: Text(study.name),
      subtitle: Text(line?.qualifiedName ?? '—'),
      // **The bare study location**, which the router redirects to Flow (#7).
      // So picking a study in the sidebar lands on its map rather than on
      // whichever tab the previous study was showing — the behaviour
      // `_StudyTabs.didUpdateWidget` used to have to arrange by hand, now a
      // property of where the link points.
      onTap: () =>
          context.go('/projects/${study.projectId}/studies/${study.id}'),
      trailing: PopupMenuButton<String>(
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
              if (name == null) return;
              final copyId = await repository.duplicateStudy(
                study.id,
                newName: name,
              );
              if (context.mounted) {
                context.go('/projects/${study.projectId}/studies/$copyId');
              }
            case 'template':
              if (!context.mounted) return;
              // §10.2's opt-in, and the only question saving a template asks.
              // Demand is a plant's orders rather than its shape, so a template
              // is flow-only unless someone says otherwise.
              final includeDemand = await askIncludeDemand(context);
              if (includeDemand == null || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              final container = ProviderScope.containerOf(
                context,
                listen: false,
              );
              try {
                await saveStudyAsTemplate(
                  ref.read(appDatabaseProvider),
                  await templatesDirectory(),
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
              if (!context.mounted) return;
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
      ),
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
