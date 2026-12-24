import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../common/dialogs.dart';
import '../../../common/resource_row_menu.dart';
import '../../../common/workcenter_icons.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/resources_providers.dart';
import 'workcenter_editor.dart';
import '../../../common/help_icon.dart';

/// The Plant → Cells → Lines → Workcenters tree.
///
/// Three streams feed the whole tree — cells, every line in the plant, every
/// workcenter in the plant — and the nesting is done here. A stream per node
/// would multiply subscriptions with the tree for data that is one join away.
class PlantStructureView extends ConsumerWidget {
  const PlantStructureView({super.key, required this.plantId});

  final String plantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final cells = ref.watch(cellsProvider(plantId));
    final lines = ref.watch(plantLinesProvider(plantId));
    final workcenters = ref.watch(workcentersProvider(plantId));

    if (cells.isLoading || lines.isLoading || workcenters.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = cells.error ?? lines.error ?? workcenters.error;
    if (error != null) return Center(child: Text('$error'));

    final cellList = cells.requireValue;
    final lineList = lines.requireValue;
    final workcenterList = workcenters.requireValue;

    final linesByCell = <String, List<PlantLine>>{};
    for (final line in lineList) {
      linesByCell.putIfAbsent(line.cell.id, () => []).add(line);
    }
    // A workcenter is drawn under every line it belongs to, and under
    // "Not filed under a line" when it belongs to none. Membership is a set,
    // so `CLD-01` shared by two lines appears twice — which is the point.
    final membership = ref.watch(workcenterLinesProvider(plantId)).value ?? {};
    final workcentersByLine = <String?, List<Workcenter>>{};
    for (final workcenter in workcenterList) {
      final lines = membership[workcenter.id] ?? const <String>{};
      if (lines.isEmpty) {
        workcentersByLine.putIfAbsent(null, () => []).add(workcenter);
        continue;
      }
      for (final lineId in lines) {
        workcentersByLine.putIfAbsent(lineId, () => []).add(workcenter);
      }
    }

    // **A new project starts empty, and says what to do about it.** The
    // 2026-09-13 drive asked for this by name: without it the first thing a new
    // document shows is a blank page with an unexplained `+`, which reads as a
    // dead end rather than as a beginning.
    if (workcenterList.isEmpty && cellList.isEmpty) {
      return _NothingYet(plantId: plantId);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        for (final cell in cellList)
          _CellTile(
            plantId: plantId,
            cell: cell,
            lines: linesByCell[cell.id] ?? const [],
            workcentersByLine: workcentersByLine,
            allLines: lineList,
          ),
        _UnassignedSection(
          plantId: plantId,
          workcenters: workcentersByLine[null] ?? const [],
          allLines: lineList,
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _createCell(context, ref, plantId, cellList),
              icon: const Icon(Icons.add),
              label: Text(l10n.productionCellNew),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _createCell(
  BuildContext context,
  WidgetRef ref,
  String plantId,
  List<ProductionCell> existing,
) async {
  final l10n = AppLocalizations.of(context);
  final taken = existing.map((c) => c.name.toLowerCase()).toSet();
  final name = await promptForName(
    context,
    title: l10n.productionCellNew,
    label: l10n.fieldName,
    validate: (value) =>
        taken.contains(value.toLowerCase()) ? l10n.validationNameTaken : null,
  );
  if (name == null) return;
  await ref
      .read(resourcesRepositoryProvider)
      .createCell(plantId: plantId, name: name);
}

class _CellTile extends ConsumerWidget {
  const _CellTile({
    required this.plantId,
    required this.cell,
    required this.lines,
    required this.workcentersByLine,
    required this.allLines,
  });

  final String plantId;
  final ProductionCell cell;
  final List<PlantLine> lines;
  final Map<String?, List<Workcenter>> workcentersByLine;
  final List<PlantLine> allLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(resourcesRepositoryProvider);

    return ExpansionTile(
      initiallyExpanded: true,
      leading: const Icon(Icons.hub_outlined),
      title: ResourceTitle(
        text: cell.name,
        isArchived: cell.archivedAt != null,
      ),
      subtitle: Text(l10n.productionCell),
      trailing: ResourceRowMenu(
        isArchived: cell.archivedAt != null,
        editLabel: l10n.actionRename,
        onEdit: () async {
          final name = await promptForName(
            context,
            title: l10n.actionRename,
            label: l10n.fieldName,
            initialValue: cell.name,
          );
          if (name != null) await repository.renameCell(cell.id, name);
        },
        onSetArchived: (archived) =>
            repository.setCellArchived(cell.id, archived),
        onDelete: () async {
          final confirmed = await confirmAction(
            context,
            title: l10n.confirmDeleteTitle(cell.name),
            message: l10n.confirmDeleteBody,
            confirmLabel: l10n.actionDelete,
            destructive: true,
          );
          if (confirmed) await repository.deleteCell(cell.id);
        },
      ),
      children: [
        for (final line in lines)
          _LineTile(
            plantId: plantId,
            line: line,
            workcenters: workcentersByLine[line.line.id] ?? const [],
            allLines: allLines,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 4, 16, 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                final taken = lines
                    .map((l) => l.line.name.toLowerCase())
                    .toSet();
                final name = await promptForName(
                  context,
                  title: l10n.productionLineNew,
                  label: l10n.fieldName,
                  validate: (value) => taken.contains(value.toLowerCase())
                      ? l10n.validationNameTaken
                      : null,
                );
                if (name != null) {
                  await repository.createLine(cellId: cell.id, name: name);
                }
              },
              icon: const Icon(Icons.add),
              label: Text(l10n.productionLineNew),
            ),
          ),
        ),
      ],
    );
  }
}

class _LineTile extends ConsumerWidget {
  const _LineTile({
    required this.plantId,
    required this.line,
    required this.workcenters,
    required this.allLines,
  });

  final String plantId;
  final PlantLine line;
  final List<Workcenter> workcenters;
  final List<PlantLine> allLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(resourcesRepositoryProvider);

    return Padding(
      padding: const EdgeInsets.only(left: 32),
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: const Icon(Icons.linear_scale_outlined),
        title: ResourceTitle(
          text: line.line.name,
          isArchived: line.line.archivedAt != null,
        ),
        subtitle: Text(l10n.productionLine),
        trailing: ResourceRowMenu(
          isArchived: line.line.archivedAt != null,
          editLabel: l10n.actionRename,
          onEdit: () async {
            final name = await promptForName(
              context,
              title: l10n.actionRename,
              label: l10n.fieldName,
              initialValue: line.line.name,
            );
            if (name != null) await repository.renameLine(line.line.id, name);
          },
          onSetArchived: (archived) =>
              repository.setLineArchived(line.line.id, archived),
          onDelete: () async {
            final confirmed = await confirmAction(
              context,
              title: l10n.confirmDeleteTitle(line.line.name),
              message: l10n.confirmDeleteBody,
              confirmLabel: l10n.actionDelete,
              destructive: true,
            );
            if (confirmed) await repository.deleteLine(line.line.id);
          },
        ),
        children: [
          for (final workcenter in workcenters)
            _WorkcenterTile(
              plantId: plantId,
              workcenter: workcenter,
              allLines: allLines,
              filedUnder: line,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 4, 16, 12),
            // Two lines of buttons when one is too narrow for both, which is what
            // the sidebar leaves of a small window at 150 % (§12.1).
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => _addWorkcenter(
                      context,
                      ref,
                      plantId: plantId,
                      allLines: allLines,
                      initialLineId: line.line.id,
                    ),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.workcenterNew),
                  ),
                  // A workcenter belongs to the plant, not to this line, so an
                  // existing one can be shown here **as well as** wherever else
                  // it is filed — a workcenter that genuinely serves two lines is
                  // drawn under both.
                  TextButton.icon(
                    onPressed: () => _showExistingWorkcenter(
                      context,
                      ref,
                      plantId: plantId,
                      lineId: line.line.id,
                    ),
                    icon: const Icon(Icons.playlist_add),
                    label: Text(l10n.workcenterAddExisting),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Also draws an existing plant workcenter under this line.
///
/// **Adds, never moves.** Membership is a set: a workcenter that genuinely serves
/// two lines belongs under both, and the single home line this replaces meant
/// filing it here silently took it out of the other one.
///
/// It changes **where it is drawn, not what may use it**: any study of any line
/// can already target any workcenter of the plant, and that sharing is what a
/// combined simulation contends over (DESIGN.md §7.7).
Future<void> _showExistingWorkcenter(
  BuildContext context,
  WidgetRef ref, {
  required String plantId,
  required String lineId,
}) async {
  final l10n = AppLocalizations.of(context);
  final all = ref.read(workcentersProvider(plantId)).value ?? const [];
  final membership = ref.read(workcenterLinesProvider(plantId)).value ?? {};
  final candidates = all
      .where((w) => !(membership[w.id] ?? const <String>{}).contains(lineId))
      .toList();

  if (candidates.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.workcenterNoneToAdd)));
    return;
  }

  final chosen = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      // **One canonical sentence, said once** (§12.7b). This dialog and the
      // workcenter editor each carried their own paragraph making the same
      // claim in different words — a workcenter belongs to the plant, lines
      // are organisational — so neither read as authoritative. They share
      // `workcenterLinesHelp` now, beside the name in both places.
      title: namedHelp(
        context,
        l10n.workcenterAddExisting,
        l10n.workcenterLinesHelp,
      ),
      children: [
        for (final workcenter in candidates)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(workcenter.id),
            child: Text(workcenter.name),
          ),
      ],
    ),
  );
  if (chosen == null) return;

  await ref
      .read(resourcesRepositoryProvider)
      .addWorkcenterToLine(chosen, lineId);
}

class _UnassignedSection extends ConsumerWidget {
  const _UnassignedSection({
    required this.plantId,
    required this.workcenters,
    required this.allLines,
  });

  final String plantId;
  final List<Workcenter> workcenters;
  final List<PlantLine> allLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ExpansionTile(
      initiallyExpanded: workcenters.isNotEmpty,
      leading: const Icon(Icons.inventory_2_outlined),
      title: namedHelp(
        context,
        l10n.resourcesUnassigned,
        l10n.resourcesUnassignedHelp,
      ),
      children: [
        for (final workcenter in workcenters)
          _WorkcenterTile(
            plantId: plantId,
            workcenter: workcenter,
            allLines: allLines,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 4, 16, 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _addWorkcenter(
                context,
                ref,
                plantId: plantId,
                allLines: allLines,
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.workcenterNew),
            ),
          ),
        ),
      ],
    );
  }
}

class _WorkcenterTile extends ConsumerWidget {
  const _WorkcenterTile({
    required this.plantId,
    required this.workcenter,
    required this.allLines,
    this.filedUnder,
  });

  final String plantId;
  final Workcenter workcenter;
  final List<PlantLine> allLines;

  /// The line this row is drawn under, when it is drawn under one. Only that
  /// row can offer "take out of this line" — the same workcenter may be filed
  /// elsewhere, and the row has to be specific about which filing it removes.
  final PlantLine? filedUnder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(resourcesRepositoryProvider);
    final types = ref.watch(workcenterTypesProvider).value ?? const [];
    final type = types.where((t) => t.id == workcenter.typeId).firstOrNull;
    final membership = ref.watch(workcenterLinesProvider(plantId)).value ?? {};
    final lines = membership[workcenter.id] ?? const <String>{};

    return Padding(
      padding: const EdgeInsets.only(left: 32),
      child: ListTile(
        // The type's own glyph, so a lathe and a furnace are told apart at a
        // glance in a tree of fifty rows.
        leading: Icon(
          type?.icon == null
              ? fallbackWorkcenterIcon
              : workcenterIconGlyph(type!.icon!),
        ),
        title: ResourceTitle(
          text: workcenter.name,
          isArchived: workcenter.archivedAt != null,
        ),
        subtitle: Text(
          [
            type?.name ?? l10n.workcenterTypeUnset,
            // Said on the row, so a reader of one line's group knows this
            // workcenter is shared before they plan around it.
            if (lines.length > 1) l10n.workcenterOnLines('${lines.length}'),
          ].join(' · '),
        ),
        trailing: ResourceRowMenu(
          isArchived: workcenter.archivedAt != null,
          extraActions: [
            if (filedUnder != null)
              ResourceRowAction(
                label: l10n.workcenterRemoveFromLine(filedUnder!.line.name),
                onSelected: () => repository.removeWorkcenterFromLine(
                  workcenter.id,
                  filedUnder!.line.id,
                ),
              ),
          ],
          onEdit: () async {
            final workcenters =
                ref.read(workcentersProvider(plantId)).value ?? const [];
            final draft = await showWorkcenterEditor(
              context,
              lines: allLines,
              types: types,
              takenNames: workcenters
                  .where((w) => w.id != workcenter.id)
                  .map((w) => w.name.toLowerCase())
                  .toSet(),
              existing: workcenter,
              initialLineIds: lines,
            );
            if (draft != null) {
              await repository.updateWorkcenter(
                workcenter.id,
                name: draft.name,
                typeId: draft.typeId,
                parallelCapacity: draft.parallelCapacity,
                lineIds: draft.lineIds,
              );
            }
          },
          onSetArchived: (archived) =>
              repository.setWorkcenterArchived(workcenter.id, archived),
          onDelete: () async {
            final confirmed = await confirmAction(
              context,
              title: l10n.confirmDeleteTitle(workcenter.name),
              // Deleting removes the workcenter from the plant, not just from
              // this line — a distinction the tree now has to make, since a row
              // here may be one of several.
              message: l10n.workcenterDeleteBody,
              confirmLabel: l10n.actionDelete,
              destructive: true,
            );
            if (confirmed) await repository.deleteWorkcenter(workcenter.id);
          },
        ),
      ),
    );
  }
}

Future<void> _addWorkcenter(
  BuildContext context,
  WidgetRef ref, {
  required String plantId,
  required List<PlantLine> allLines,
  String? initialLineId,
}) async {
  final types = ref.read(workcenterTypesProvider).value ?? const [];
  final existing = ref.read(workcentersProvider(plantId)).value ?? const [];
  final draft = await showWorkcenterEditor(
    context,
    lines: allLines,
    types: types,
    takenNames: existing.map((w) => w.name.toLowerCase()).toSet(),
    initialLineIds: {?initialLineId},
  );
  if (draft == null) return;
  await ref
      .read(resourcesRepositoryProvider)
      .createWorkcenter(
        plantId: plantId,
        name: draft.name,
        typeId: draft.typeId,
        parallelCapacity: draft.parallelCapacity,
        lineIds: draft.lineIds,
      );
}


/// What a plant with nothing in it says.
class _NothingYet extends ConsumerWidget {
  const _NothingYet({required this.plantId});

  final String plantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.precision_manufacturing_outlined,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.resourcesNoWorkcenters,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            // Names the other way in as well as this one. Building a plant by
            // hand is the long road; opening an existing project and saving a
            // copy is the short one.
            Text(
              l10n.resourcesNoWorkcentersHelp,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            // **Both ways in, on the page that tells you to use them.** This
            // state replaced the whole tree, and the tree is where the add
            // buttons were — so it told the reader to add a workcenter and
            // left nothing to press (field report, 2026-09-13).
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () =>
                      _createCell(context, ref, plantId, const []),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.productionCellNew),
                ),
                OutlinedButton.icon(
                  onPressed: () => _addWorkcenter(
                    context,
                    ref,
                    plantId: plantId,
                    allLines: const [],
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.workcenterNew),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
