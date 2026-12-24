import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/help_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_metrics.dart';
import 'order_squares.dart';
import 'run_figures.dart';

/// What the run comes to, before any of its detail: how much was on time, where
/// to look next, and the figures behind it (DESIGN.md §8.1.3).
class RunAnswer extends StatelessWidget {
  const RunAnswer({
    super.key,
    required this.metrics,
    required this.onOpenGantt,
    required this.onOpenOccupation,
  });

  final RunMetrics metrics;

  /// Opens the Gantt on one workcenter, by its id.
  final ValueChanged<String> onOpenGantt;

  final VoidCallback onOpenOccupation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    // 0% of nothing would read as every order late.
    if (metrics.orders == 0) {
      return Text(l10n.simFilterNoOrders, style: theme.textTheme.titleLarge);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xl,
      children: [
        Wrap(
          spacing: Space.huge,
          runSpacing: Space.xl,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _OnTime(metrics: metrics),
            OrderSquaresBlock(metrics: metrics),
          ],
        ),
        if (metrics.bottleneck case final bottleneck?)
          _WhereNext(
            bottleneck: bottleneck,
            onOpenGantt: onOpenGantt,
            onOpenOccupation: onOpenOccupation,
          ),
        _KeyFigures(metrics: metrics),
      ],
    );
  }
}

class _OnTime extends StatelessWidget {
  const _OnTime({required this.metrics});

  final RunMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final status = FlowStatus.of(context);
    final late = metrics.orders - metrics.onTime;
    final ink = late == 0 ? status.good.ink : status.critical.ink;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        Text(runPercent(metrics.onTimeDelivery), style: text.displayLarge),
        namedHelp(
          context,
          l10n.simOnTimeOfAll,
          l10n.simOnTimeHelp,
          style: text.titleLarge,
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [
            Icon(
              late == 0 ? Icons.check_circle_outline : Icons.warning_amber,
              size: 18,
              color: ink,
            ),
            Flexible(
              child: Text(
                l10n.simOrdersLate(late, '${metrics.orders}'),
                style: text.titleSmall?.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The one workcenter §8.1 names, and the two views that say more about it.
class _WhereNext extends StatelessWidget {
  const _WhereNext({
    required this.bottleneck,
    required this.onOpenGantt,
    required this.onOpenOccupation,
  });

  final WorkcenterRunMetrics bottleneck;
  final ValueChanged<String> onOpenGantt;
  final VoidCallback onOpenOccupation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final line = BorderSide(color: theme.colorScheme.outlineVariant);

    Widget link(String label, VoidCallback onPressed) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurface,
        textStyle: theme.textTheme.labelLarge?.copyWith(
          decoration: TextDecoration.underline,
        ),
      ),
      onPressed: onPressed,
      child: Text(label),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: line, bottom: line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Wrap(
          spacing: Space.md,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.simBottleneckIs(
                bottleneck.name,
                runPercent(bottleneck.utilization),
              ),
              style: theme.textTheme.titleLarge,
            ),
            link(
              l10n.simOpenInGantt(bottleneck.name),
              () => onOpenGantt(bottleneck.workcenterId),
            ),
            link(l10n.simSeeOccupation, onOpenOccupation),
          ],
        ),
      ),
    );
  }
}

/// The run's six figures, in one row where there is room for one.
class _KeyFigures extends StatelessWidget {
  const _KeyFigures({required this.metrics});

  final RunMetrics metrics;

  /// The least a figure and its label read well in.
  static const _minWidth = 184.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final figures = [
      _Figure(
        label: l10n.simDelivered,
        value: l10n.simDeliveredOf('${metrics.delivered}', '${metrics.orders}'),
      ),
      _Figure(
        label: l10n.simAverageFloat,
        value: runDuration(l10n, metrics.averageFloat),
        help: l10n.simAverageFloatHelp,
      ),
      _Figure(
        label: l10n.simAverageLeadTime,
        value: runDuration(l10n, metrics.averageLeadTime),
        help: l10n.simAverageLeadTimeHelp,
      ),
      _Figure(
        label: l10n.simTheoreticalLeadTime,
        value: runDuration(l10n, metrics.theoreticalLeadTime),
        help: l10n.simTheoreticalLeadTimeHelp,
      ),
      _Figure(
        label: l10n.simLeadTimeEfficiency,
        // A percentage, not a `×` multiple: the figure reads "how much of the
        // standard did the flow beat", and above 100 % is good (§8.7). Printed
        // as `0.73×` it read as a low number for a flow that was running well,
        // which is how a metric shipped upside down and stayed that way.
        value: runPercent(metrics.leadTimeEfficiency),
        help: l10n.simLeadTimeEfficiencyHelp,
      ),
      _Figure(
        label: l10n.simEmptySlots,
        value: '${metrics.emptySlots}',
        help: l10n.simEmptySlotsHelp,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = [
          6,
          3,
          2,
        ].firstWhere((n) => constraints.maxWidth >= n * _minWidth || n == 2);
        return Wrap(
          runSpacing: Space.lg,
          children: [
            for (final (i, figure) in figures.indexed)
              Container(
                // Whole pixels, or six sixths may not fit one row.
                width: (constraints.maxWidth / columns).floorToDouble(),
                padding: EdgeInsets.only(
                  left: i % columns == 0 ? 0 : Space.md,
                  right: Space.xs,
                ),
                decoration: i % columns == 0
                    ? null
                    : BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                child: figure,
              ),
          ],
        );
      },
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.help = ''});

  final String label;
  final String value;
  final String help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: help,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(value, maxLines: 1, style: theme.textTheme.titleLarge),
        ],
      ),
    );
  }
}
