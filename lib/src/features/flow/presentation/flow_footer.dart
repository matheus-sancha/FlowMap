part of 'flow_tab.dart';

/// The metrics band along the bottom of the mockup.
class _FooterMetrics extends ConsumerWidget {
  const _FooterMetrics({required this.study});

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(flowViewProvider(study.id)).value;
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (view == null) return const SizedBox(height: 56);

    final takt = view.takt;
    return Container(
      height: 56,
      color: theme.colorScheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const SizedBox(width: 16),
            _Metric(
              label: l10n.takt,
              value: takt == null
                  ? '—'
                  : '${_number(takt.value)} ${taktUnitShort(l10n, takt.unit)}',
              help: l10n.footerTaktHelp,
              warning: view.taktMissing,
            ),
            // Measured in the same days as the rungs above them, so the footer
            // is the sum of the ladder rather than a second opinion about it
            // (DESIGN.md §17.4).
            _Metric(
              label: l10n.footerProcessTime,
              value: formatAdaptiveDuration(
                l10n,
                view.processTime,
                workingDay: view.processTimeWorkingDay,
              ),
              help: l10n.footerProcessTimeHelp,
            ),
            // Two lead times, and the second is the first restated. The map
            // states the planning convention, seven over the days the pattern
            // works, rather than measuring the calendar — a walk was built
            // first and rejected in use, and `FlowView.runningDayFactor` records
            // why.
            //
            // Both render against the same working-day divisor, so the running
            // figure reads as exactly 1.4× the working one on a five-day
            // pattern and a reader can check it. PCE divides the working
            // figure, which is also on screen, so that stays checkable too.
            //
            // **The sum of the rungs, not a walk.** An elapsed calendar span sat
            // in this slot for a while, under a label reading *working days* and
            // counting the weekends — §17.2 has the story, and it is why both
            // figures here are stated in the same working day.
            _Metric(
              label: l10n.footerLeadTime,
              value: formatAdaptiveDuration(
                l10n,
                view.leadTime,
                workingDay: view.leadTimeWorkingDay,
              ),
              help: l10n.footerLeadTimeHelp,
            ),
            _Metric(
              label: l10n.footerLeadTimeRunning,
              value: formatAdaptiveDuration(
                l10n,
                view.leadTimeInRunningDays,
                workingDay: view.leadTimeWorkingDay,
              ),
              help: l10n.footerLeadTimeRunningHelp,
            ),
            if (view.flowEquivalence != null)
              _Metric(
                label: l10n.footerEquivalence,
                value: view.flowEquivalence!.toStringAsFixed(2),
                help: l10n.footerEquivalenceHelp,
              ),
            _Metric(
              label: l10n.footerPce,
              value:
                  '${(view.processCycleEfficiency * 100).toStringAsFixed(1)}%',
              help: l10n.footerPceHelp,
            ),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }

  /// `3` rather than `3.0` — a takt is written the way it is spoken.
  static String _number(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.help,
    this.warning = false,
  });

  final String label;
  final String value;

  /// What the figure means, on hover. These are derived numbers whose
  /// definitions are decisions (DESIGN.md §6.1, §8) — a label alone leaves the
  /// reader guessing which of several plausible readings is meant.
  final String help;

  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: help,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            Text(
              value,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                color: warning ? theme.colorScheme.error : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
