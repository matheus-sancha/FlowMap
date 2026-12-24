import 'package:material_ui/material_ui.dart';

import '../../../common/date_style_scope.dart';
import '../../../common/unit_labels.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_metrics.dart';
import '../application/simulation_providers.dart';
import '../application/sim_result.dart';
import 'run_figures.dart';

/// When the run was made, what it ran under, and where it sat in time.
class RunHeader extends StatelessWidget {
  const RunHeader({super.key, required this.run});

  final StoredRun run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    final date = dateStyle.format(run.createdAt);
    final queues = runQueueLabel(l10n, run.queues);

    // **What it ran at, read off the orders rather than the study rows**
    // (§7.9). A study row carries the takt of its *first* release, which was
    // the whole run's until an order took the takt in force when it opened —
    // so a run that crossed 1 April reads `4 → 5 days` here and the study row
    // would have said `4 days` and stopped.
    //
    // Falls back to the study rows where no order carries one, which is every
    // run stored before v22: those really did hold one takt throughout.
    final sequences = taktSequences([
      for (final order in run.result.orders)
        (
          studyId: order.studyId,
          at: order.released,
          value: order.taktValue,
          unit: order.taktUnit?.name,
        ),
    ]);
    final takt = sequences.isEmpty
        ? runTaktLabel(l10n, run.studies)
        : taktLabelForValues(l10n, sequences);

    // Studies whose cadence ran out before their sequence did (§7.9.2). Named
    // rather than counted: a missing schedule row and a jammed plant produce
    // the same unreleased orders and want opposite responses.
    final stalled = [
      for (final study in run.studies)
        if (study.cadenceEndedAt case final at?)
          (
            name: study.name,
            at: at,
            unopened: run.result.orders
                .where((o) => o.studyId == study.studyId && o.released == null)
                .length,
          ),
    ];
    // Only where the change actually falls inside what this run covered. The
    // column records the schedule's next change after the study's start (§7.7.3),
    // and a change three years after the last order is not this run's caveat.
    final taktChange = run.studies
        .map((s) => s.nextTaktChange)
        .nonNulls
        .where((at) => at.isBefore(run.result.end))
        .fold<DateTime?>(
          null,
          (earliest, at) =>
              earliest == null || at.isBefore(earliest) ? at : earliest,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${queues == null ? date : l10n.simRunLabel(date, queues)}'
          '  ·  '
          '${l10n.simRunSpan(dateStyle.format(run.result.start), dateStyle.format(run.result.end))}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        // **What this run ran at, and when that stops being true** (§7.7.2,
        // §7.7.3). A run keeps one cadence throughout (§18.3), so the takt is
        // the parameter the whole experiment turns on — and until v20 a stored
        // run could not say it, which is why a Gantt drawn at one takt could not
        // be told from a Gantt drawn at another.
        //
        // A line rather than an icon, deliberately: the same caveat lived behind
        // a hover on the map and cost an evening.
        if (takt != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                l10n.simRunTakt(takt),
                if (taktChange != null)
                  l10n.simRunTaktChanges(dateStyle.format(taktChange)),
              ].join('  ·  '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: taktChange == null
                    ? theme.colorScheme.outline
                    : theme.colorScheme.tertiary,
              ),
            ),
          ),
        // **A study that stopped opening orders for want of a takt** (§7.9.2).
        // §11.1's horizon warning cannot stand in for this: it compares the
        // run's *end* against the horizon, and a run that stops releasing early
        // may well end before it with the warning silent. In the tertiary
        // colour, like the takt caveat, because it qualifies every figure
        // beneath it.
        for (final study in stalled)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.simRunCadenceEnded(
                study.name,
                dateStyle.format(study.at),
                study.unopened,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ),
        // Which workcenter dispatched by what, and only when they disagree. A
        // header saying `mixed` without saying what the mixture was tells the
        // reader the run is not one thing without telling them what it is;
        // repeating one shared rule per workcenter would be the same word ten
        // times (§7.3).
        if (run.queues.isMixed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                for (final workcenter in run.queues.workcenters)
                  l10n.simRunQueueRow(
                    workcenter.name,
                    dispatchRuleLabel(l10n, workcenter.rule),
                  ),
              ].join('  ·  '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }
}

/// Why the run did not deliver everything (§7.8), whether something stopped it
/// or it ran out of things to do — stated rather than left for the reader to
/// infer from a low delivery figure.
class IncompleteRunBanner extends StatelessWidget {
  const IncompleteRunBanner({super.key, required this.result});

  final SimRunResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Card(
      color: theme.colorScheme.errorContainer,
      child: ListTile(
        leading: Icon(Icons.report_outlined, color: theme.colorScheme.error),
        title: Text(switch (result.abort) {
          SimAbortReason.horizonExceeded => l10n.simulationAbortHorizon(
            '${result.undelivered.length}',
          ),
          SimAbortReason.nothingToRun => l10n.simulationAbortNothingToRun,
          null => l10n.simulationUndelivered(result.undelivered.length),
        }),
      ),
    );
  }
}

/// The run went past the last schedule anyone defined (DESIGN.md §11.1).
///
/// **A warning rather than an error.** Schedule periods are finite while a run
/// goes until the last order completes, so refusing here would make an
/// overloaded plant unsimulatable exactly when the simulation is most
/// informative — and the reader cannot know how far to extend their periods
/// until they have run it. What the app owes them is to say which figures are
/// standing on capacity nobody defined.
class ScheduleTailBanner extends StatelessWidget {
  const ScheduleTailBanner({super.key, required this.result});

  final SimRunResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: ListTile(
        leading: Icon(
          Icons.event_busy_outlined,
          color: theme.colorScheme.tertiary,
        ),
        title: Text(
          l10n.simScheduleTail(
            result.ordersPastHorizon.length,
            dateStyle.format(result.scheduleHorizon),
          ),
        ),
        subtitle: Text(l10n.simScheduleTailHelp),
      ),
    );
  }
}

/// The one figure a reader takes away.
class RunHeadline extends StatelessWidget {
  const RunHeadline({super.key, required this.metrics});

  final RunMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final bottleneck = metrics.bottleneck;
    final perfect = metrics.onTime == metrics.orders && metrics.orders > 0;

    return Card(
      color: perfect ? null : theme.colorScheme.errorContainer,
      child: ListTile(
        leading: Icon(
          perfect ? Icons.check_circle_outline : Icons.warning_amber,
          color: perfect ? null : theme.colorScheme.error,
        ),
        title: Text(
          '${l10n.simOnTimeDelivery}: ${runPercent(metrics.onTimeDelivery)}',
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          '${l10n.simOnTimeOfOrders('${metrics.onTime}', '${metrics.orders}')}'
          '${bottleneck == null ? '' : '  ·  ${l10n.summaryBottleneck(bottleneck.name, runPercent(bottleneck.utilization))}'}',
        ),
      ),
    );
  }
}
