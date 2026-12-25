part of 'flow_tab.dart';

/// The map's own totals, over it (DESIGN.md §12.2).
///
/// **Above the map because they are the answer** and the map is how it was come
/// to. They stood along the foot of the screen, under everything else on it.
class _FlowFigures extends ConsumerWidget {
  const _FlowFigures({required this.study});

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(flowViewProvider(study.id)).value;
    final l10n = AppLocalizations.of(context);
    if (view == null) return const SizedBox.shrink();

    final takt = view.takt;
    return Wrap(
      spacing: Space.lg,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Metric(
          label: l10n.takt,
          value: takt == null
              ? '—'
              : '${_number(takt.value)} ${taktUnitShort(l10n, takt.unit)}',
          help: l10n.footerTaktHelp,
          warning: view.taktMissing,
        ),
        // Measured in the same days as the rungs under them, so each is the sum
        // of the ladder rather than a second opinion about it (DESIGN.md §17.4).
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
          value: '${(view.processCycleEfficiency * 100).toStringAsFixed(1)}%',
          help: l10n.footerPceHelp,
        ),
        // The schedule varies inside the period the map is drawn for, so the
        // figures are one moment of several (§4.2). A takt change reads in words
        // (§7.7.3); a staffing-only change keeps the icon. A caption longer than a
        // whole line ellipsises rather than overflowing.
        if (view.taktChange != null || view.scheduleVariesInPeriod)
          PeriodVariesCaption(
            taktChange: view.taktChange,
            scheduleVaries: view.scheduleVariesInPeriod,
          ),
      ],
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              color: warning ? theme.colorScheme.error : null,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
