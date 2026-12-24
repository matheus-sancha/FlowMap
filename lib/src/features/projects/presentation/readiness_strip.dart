import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../simulation/application/sim_assembly.dart';
import '../../simulation/presentation/simulation_tab.dart';

/// §11's readiness as a strip under the app bar, whenever any study cannot run
/// (#7) or runs otherwise than it says (#55).
///
/// **It replaces `_RunSettingsButton`**, the tune icon with a badge whose panel
/// held this same list plus a count of the studies in the run. That control was
/// two clicks from a disabled button and named nothing until it was opened; the
/// strip is always the list, and always visible while it has something to say.
/// The button's tooltip still names the first thing in the way — a tooltip is a
/// sentence, this is the list.
///
/// **Tested on its own**, for `RunBanner`'s reason: mounting the workspace
/// needs a project, a study list and a database, and none of that is what the
/// rule here is about. The rule is that a study which cannot run says so *by
/// name*.
class ReadinessStrip extends StatelessWidget {
  const ReadinessStrip({super.key, required this.input});

  /// The run as it would be assembled now, or null while it is still loading.
  final SimRunInput? input;

  @override
  Widget build(BuildContext context) {
    final input = this.input;
    if (input == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final caution = FlowStatus.of(context).warning;
    final blocked = [
      for (final study in input.readiness)
        if (!study.isReady) study,
    ];
    final warned = [
      for (final study in input.readiness)
        if (study.isReady && study.warnings.isNotEmpty) study,
    ];

    // **Silent while everything is ready, and silent while nothing is
    // flagged.** A project with no study in the run is not a project with a
    // fault in it, and a strip that appears for both cannot be read as meaning
    // either.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // **The first problem per study, not all of them.** A strip is a
        // summary; the study's own tab is where a reader fixes the thing, and a
        // band that grows to twelve lines stops being chrome and starts being
        // the screen.
        if (blocked.isNotEmpty)
          _ReadinessBand(
            fill: scheme.errorContainer,
            ink: scheme.onErrorContainer,
            title: l10n.simulationStudiesNotReady(blocked.length),
            lines: [
              for (final study in blocked)
                '${study.name}: '
                    '${simProblemLabel(l10n, study.problems.first)}',
            ],
          ),
        // **Its own band, in the caution colour**, because Simulate is still
        // enabled: a warning under the red heading would read as a reason it is
        // not. A study that cannot run says only why, being paced by nothing
        // yet.
        if (warned.isNotEmpty)
          _ReadinessBand(
            fill: caution.fill,
            ink: caution.ink,
            lines: [
              for (final study in warned)
                '${study.name}: '
                    '${simWarningLabel(l10n, study.warnings.first)}',
            ],
          ),
      ],
    );
  }
}

/// One colour's worth of [ReadinessStrip].
class _ReadinessBand extends StatelessWidget {
  const _ReadinessBand({
    required this.fill,
    required this.ink,
    required this.lines,
    this.title,
  });

  final Color fill;
  final Color ink;
  final String? title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: fill,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber, size: 18, color: ink),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title case final title?)
                    Text(
                      title,
                      style: theme.textTheme.labelLarge?.copyWith(color: ink),
                    ),
                  for (final line in lines)
                    Text(
                      line,
                      style: theme.textTheme.bodySmall?.copyWith(color: ink),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
