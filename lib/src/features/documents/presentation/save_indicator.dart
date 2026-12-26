import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../common/cut_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/document_session.dart';
import '../application/documents_providers.dart';

/// The whole of the app's save vocabulary: `saved 14:22`, `saving…`, or a
/// failure that says the file is behind.
///
/// **There is no Save button and this is not one** (#37). Every edit commits to
/// the database as it always has; this only reports whether the file has caught
/// up. §12 has never had a Save, and unsaved work would be new vocabulary on
/// every screen for people who cannot be walked through recovery.
///
/// It shows nothing at all when no document is open, because there is then
/// nothing to be behind.
class SaveIndicator extends ConsumerWidget {
  const SaveIndicator({super.key, this.compact = false});

  /// The icon alone, its words behind a tooltip, for a collapsed sidebar. The
  /// state is never put away with the names: a failed save has to be seen.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(openDocumentProvider);
    if (session == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return StreamBuilder<SaveState>(
      stream: session.states,
      initialData: session.state,
      builder: (context, snapshot) {
        final state = snapshot.data ?? SaveState.saved;

        return switch (state) {
          SaveState.saving => _Line(
            compact: compact,
            icon: SizedBox.square(
              dimension: 12,
              child: CircularProgressIndicator(strokeWidth: 2, color: muted),
            ),
            text: l10n.documentsSaving,
            color: muted,
          ),
          SaveState.saved => _Line(
            compact: compact,
            icon: Icon(Icons.cloud_done_outlined, size: 16, color: muted),
            text: l10n.documentsSaved(
              session.savedAt == null
                  ? ''
                  : DateFormat.Hm(
                      Localizations.localeOf(context).toString(),
                    ).format(session.savedAt!),
            ),
            color: muted,
          ),
          // **Not a failure to retry.** The file is somebody else's now, so
          // nothing is written to it; the work waits in the database and goes
          // beside the file, as its own copy, when the project is left.
          SaveState.conflict => _Line(
            compact: compact,
            help: l10n.documentsSaveConflictHelp,
            icon: Icon(
              Icons.difference_outlined,
              size: 16,
              color: theme.colorScheme.error,
            ),
            text: l10n.documentsSaveConflict,
            color: theme.colorScheme.error,
          ),
          // **Never silent, and never calmer than what is true.** The work is
          // in the database and the next change tries again, but if closing
          // cannot write it either, it is lost.
          SaveState.failed => _Line(
            compact: compact,
            help: l10n.documentsSaveFailedHelp,
            icon: Icon(
              Icons.sync_problem_outlined,
              size: 16,
              color: theme.colorScheme.error,
            ),
            text: l10n.documentsSaveFailed,
            color: theme.colorScheme.error,
          ),
        };
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.compact,
    required this.icon,
    required this.text,
    required this.color,
    this.help,
  });

  final bool compact;
  final Widget icon;
  final String text;
  final Color color;

  /// What the state means and what to do about it, on hover.
  final String? help;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: [if (compact) text, ?help].join('\n'),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 8),
      child: compact
          ? icon
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 8),
                Flexible(
                  child: CutText(
                    text,
                    tooltip: help,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: color),
                  ),
                ),
              ],
            ),
    ),
  );
}
