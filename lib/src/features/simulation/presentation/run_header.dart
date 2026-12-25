import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/date_style_scope.dart';
import '../../../common/unit_labels.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/simulation_providers.dart';
import '../application/sim_result.dart';

/// When the run was made, what it dispatched by, and where it sat in time.
class RunLine extends StatelessWidget {
  const RunLine({super.key, required this.run});

  final StoredRun run;

  /// How wide it is on one line, for the row that has to fit something beside it.
  double widthIn(BuildContext context) => TextPainter.computeWidth(
    text: TextSpan(
      text: _words(context),
      style: DefaultTextStyle.of(context).style,
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );

  String _words(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dates = DateStyleScope.of(context);
    final queues = runQueueLabel(l10n, run.queues);
    return [
      l10n.simRunMade(dates.format(run.createdAt)),
      // The one word `mixed` is enough in a menu row and is no sentence here.
      if (run.queues.isMixed)
        l10n.simRunRulesMixed
      else if (queues != null)
        '$queues.',
      l10n.simRunOrdersSpan(
        dates.format(run.result.start),
        dates.format(run.result.end),
      ),
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) => Text(
    _words(context),
    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

/// What qualifies every figure of [run], whichever view of it is read, or
/// nothing where nothing does (DESIGN.md §12.1).
class RunCaveats extends StatelessWidget {
  const RunCaveats({super.key, required this.run});

  final StoredRun run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);
    final result = run.result;

    // Only where the change actually falls inside what this run covered. The
    // column records the schedule's next change after the study's start (§7.7.3),
    // and a change three years after the last order is not this run's caveat.
    final taktChange = run.studies
        .map((s) => s.nextTaktChange)
        .nonNulls
        .where((at) => at.isBefore(result.end))
        .fold<DateTime?>(
          null,
          (earliest, at) =>
              earliest == null || at.isBefore(earliest) ? at : earliest,
        );

    // A line rather than an icon, deliberately: the same caveat lived behind a
    // hover on the map and cost an evening.
    Widget line(String text) => Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.tertiary,
      ),
    );

    final caveats = [
      if (taktChange != null)
        line(l10n.simRunTaktChanges(dateStyle.format(taktChange))),
      // **A study that stopped opening orders for want of a takt** (§7.9.2).
      // §11.1's horizon warning cannot stand in for this: it compares the run's
      // *end* against the horizon, and a run that stops releasing early may well
      // end before it with the warning silent. Named rather than counted: a
      // missing schedule row and a jammed plant produce the same unreleased
      // orders and want opposite responses.
      for (final study in run.studies)
        if (study.cadenceEndedAt case final at?)
          line(
            l10n.simRunCadenceEnded(
              study.name,
              dateStyle.format(at),
              result.orders
                  .where(
                    (o) => o.studyId == study.studyId && o.released == null,
                  )
                  .length,
            ),
          ),
      if (!result.completed) IncompleteRunBanner(result: result),
      if (result.ordersPastHorizon.isNotEmpty)
        ScheduleTailBanner(result: result),
    ];
    if (caveats.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.sm,
        children: caveats,
      ),
    );
  }
}

/// What the run ran at, where that does not fit its one line: the takt, and
/// which workcenter dispatched by what.
class RunParameters extends StatelessWidget {
  const RunParameters({super.key, required this.run});

  final StoredRun run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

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

    final lines = [
      if (takt != null) l10n.simRunTakt(takt),
      // Which workcenter dispatched by what, and only when they disagree. A run
      // line saying `mixed` without saying what the mixture was tells the reader
      // the run is not one thing without telling them what it is; repeating one
      // shared rule per workcenter would be the same word ten times (§7.3).
      if (run.queues.isMixed)
        [
          for (final workcenter in run.queues.workcenters)
            l10n.simRunQueueRow(
              workcenter.name,
              dispatchRuleLabel(l10n, workcenter.rule),
            ),
        ].join('  ·  '),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          Text(
            line,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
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
