import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/tokens.dart';
import '../../../common/cut_text.dart';
import '../../../common/unsaved_edits.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../projects/application/projects_providers.dart';
import '../application/documents_providers.dart';
import 'documents_screen.dart' show reportClosedToo, reportConflictCopy;
import 'opening_screen.dart';

/// The open project by name, and what can be done with it as a whole: its
/// settings, its calendar, a copy of it, and putting it down (DESIGN.md §12.1).
///
/// **There is no Save here and there never will be** (#37). The file follows
/// the database on its own; what this does to the document is the two acts that
/// are not editing — making a separate copy, and closing it.
///
/// It was two icons at the top right, a page and a gear, which said what they
/// were only on hover. The name of the project is what both were about.
class ProjectMenu extends ConsumerWidget {
  const ProjectMenu({super.key, this.name, this.collapsed = false});

  /// The project's name as it stands. Null while it is still being read, when
  /// the document's own is shown.
  final String? name;

  /// Whether to stand as an icon, in a collapsed sidebar.
  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(openDocumentProvider);
    if (session == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final label = name ?? session.projectName;
    final settings = '/projects/${session.projectId}/settings';

    return MenuAnchor(
      builder: (context, controller, _) {
        void toggle() =>
            controller.isOpen ? controller.close() : controller.open();
        if (collapsed) {
          final name = '${l10n.projectMenu} · $label';
          return IconButton(
            tooltip: name,
            iconSize: 20,
            icon: Icon(Icons.description_outlined, semanticLabel: name),
            onPressed: toggle,
          );
        }
        return Tooltip(
          message: l10n.projectMenu,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurface,
              minimumSize: const Size.fromHeight(40),
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              textStyle: theme.textTheme.titleSmall,
            ),
            onPressed: toggle,
            child: Row(
              children: [
                Expanded(child: CutText(label, tooltip: l10n.projectMenu)),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        );
      },
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.settings_outlined),
          onPressed: () => context.go(settings),
          child: Text(l10n.projectSettings),
        ),
        // **A section of the settings rather than a screen** (§4.3), so this
        // goes there and asks for that section to be brought into view.
        MenuItemButton(
          leadingIcon: const Icon(Icons.event_busy_outlined),
          onPressed: () {
            ref.read(calendarExceptionsAskedProvider.notifier).ask();
            context.go(settings);
          },
          child: Text(l10n.projectCalendarExceptions),
        ),
        const Divider(height: Space.sm),
        MenuItemButton(
          leadingIcon: const Icon(Icons.save_as_outlined),
          onPressed: () => _saveAs(context, ref),
          child: Text(l10n.documentsSaveAs),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.close),
          onPressed: () => _close(context, ref),
          child: Text(l10n.documentsClose),
        ),
      ],
    );
  }

  Future<void> _saveAs(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final session = ref.read(openDocumentProvider);
    if (session == null) return;

    final location = await getSaveLocation(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'FlowMap', extensions: ['flowmap']),
      ],
      initialDirectory: (await documentsDirectory()).path,
      suggestedName: '${session.projectName}.flowmap',
    );
    if (location == null || !context.mounted) return;
    // The copy is of what is saved, and this closes the one on screen.
    final may = await ref.read(unsavedEditsProvider).mayLeave();
    if (!may || !context.mounted) return;

    var path = location.path;
    if (!path.toLowerCase().endsWith('.flowmap')) path = '$path.flowmap';
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);

    try {
      // The copy is a separate project with its own id, so its runs are its own
      // — which is what makes "open a reference and save a copy" give you your
      // plant rather than a second window onto somebody else's.
      final outcome = await whileOpening(
        context,
        projectNameFor(path),
        () => ref
            .read(openDocumentProvider.notifier)
            .saveAs(
              path,
              user:
                  Platform.environment['USERNAME'] ??
                  Platform.environment['USER'] ??
                  'someone',
              machine: Platform.localHostname,
            ),
      );
      if (outcome.unsaved) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.documentsCurrentUnsaved)),
        );
        return;
      }
      reportConflictCopy(messenger, l10n, outcome.conflictCopy);
      if (outcome.taken) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.documentsTakenHelp)),
        );
        if (reportClosedToo(ref, messenger, l10n, session)) {
          router.go('/projects');
        }
        return;
      }
      final opened = ref.read(openDocumentProvider);
      if (opened != null) router.go('/projects/${opened.projectId}');
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.documentsOpenFailed)));
      if (reportClosedToo(ref, messenger, l10n, session)) {
        router.go('/projects');
      }
    }
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    // Before the question, which waits for a person: this menu may be gone by
    // the time it is answered.
    final document = ref.read(openDocumentProvider.notifier);
    if (!await ref.read(unsavedEditsProvider).mayLeave()) return;
    // Closing flushes and releases the lock before it returns, so the next
    // person opens a file that is current rather than one edit behind.
    final kept = await document.close();
    reportConflictCopy(messenger, l10n, kept);
    router.go('/projects');
  }
}
