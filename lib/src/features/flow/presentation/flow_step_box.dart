part of 'flow_tab.dart';

/// A process box: header, then the data rows of the mockup.
class _StepBox extends ConsumerWidget {
  const _StepBox({required this.nodeId, required this.study});

  final String nodeId;
  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final step = ref.watch(
      flowViewProvider(
        study.id,
      ).select((flow) => flow.value?.stepAt(nodeId)),
    );
    if (step == null) return const SizedBox.shrink();
    final hasProblem = step.problems.isNotEmpty;
    final notes = step.node.notes;

    return Tooltip(
      // A note is the reader's own writing and outranks the box's description
      // of itself — but never a problem, which is a reason the map cannot be
      // trusted yet (§11).
      message: hasProblem
          ? _problemText(l10n, step.problems)
          : (notes?.isNotEmpty ?? false) ? notes! : _targetText(l10n, step),
      child: InkWell(
        onTap: () => showStepEditor(
          context,
          ref,
          study: study,
          step: step,
          queues: _queuesNow(ref, study),
        ),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: hasProblem
                  ? theme.colorScheme.error
                  : theme.colorScheme.outline,
              width: hasProblem ? 1.6 : 1,
            ),
            color: theme.colorScheme.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: FlowMetrics.nodeHeaderHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: theme.colorScheme.outline),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        step.title,
                        style: theme.textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // A pool is several machines behind one box, and a reader
                    // comparing two boxes has to know which one is four
                    // workcenters. `#4` is how a shop floor writes it — drawn
                    // rather than chipped, so it is part of the map.
                    if (step.poolMemberCount != null) ...[
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 22,
                        height: 16,
                        child: CustomPaint(
                          painter: _PoolBadgePainter(
                            count: step.poolMemberCount!,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                    // That there *is* a note has to be visible without
                    // hovering — a finding nobody can see is a finding nobody
                    // acts on. The words themselves are in the tooltip and on
                    // the PDF, because a box sized for eight data rows has no
                    // room for a paragraph.
                    if (notes?.isNotEmpty ?? false) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 14,
                        color: theme.colorScheme.tertiary,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  // The vertical half is what `FlowMetrics.nodeHeight` budgets
                  // for, so the two are the same number rather than two that
                  // happen to agree.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: FlowMetrics.nodeDataPadding,
                  ),
                  child: Column(
                    children: [
                      _DataRow(
                        // A step whose equivalent is its own, not one takt,
                        // is marked — a reader comparing two boxes has to know
                        // one of them is not measured in takts.
                        //
                        // **And a rebalanced step is marked too** (§7.4). What
                        // is shown there is the group's work split against the
                        // takt, not what was measured at this workcenter, so a
                        // reader comparing the box with the demand grid would
                        // otherwise find two numbers and no explanation — which
                        // is exactly how §7.6's inverted metric survived.
                        label: switch (step) {
                          _ when step.isBalanced =>
                            '${l10n.stepProcessTime} ${l10n.stepBalancedMark}',
                          _ when step.usesLocalEquivalent =>
                            '${l10n.stepProcessTime} *',
                          _ => l10n.stepProcessTime,
                        },
                        help: step.isBalanced
                            ? l10n.stepBalancedHelp(
                                step.typeName ?? '',
                                formatDurationHms(
                                  step.measuredProcessTime ?? Duration.zero,
                                ),
                              )
                            : null,
                        value: step.processTime == null
                            ? '—'
                            : formatDurationHms(step.processTime!),
                      ),
                      // One takt of this workcenter's own capacity (§6.1) — the
                      // yardstick the row above is measured against. Shown
                      // whatever the data source, so a part's process time can
                      // be read against the takt without changing anything;
                      // under the flow equivalent the two are the same number
                      // by construction, which is itself worth seeing.
                      _DataRow(
                        label: l10n.stepCycleTime,
                        value: step.equivalentProcessTime == null
                            ? '—'
                            : formatDurationHms(step.equivalentProcessTime!),
                      ),
                      // How many takts of this workcenter's capacity the part
                      // actually consumes (DESIGN.md §6.2). Only under a demand
                      // source: the equivalent's own equivalence is 1.00 by
                      // construction, and a row of ones says nothing.
                      if (step.dataSource.isDemandPart)
                        _DataRow(
                          label: l10n.stepEquivalence,
                          value: step.equivalence == null
                              ? '—'
                              : step.equivalence!.toStringAsFixed(2),
                        ),
                      _DataRow(
                        label: l10n.stepChangeover,
                        value: formatDurationHms(step.changeover),
                      ),
                      _DataRow(
                        label: l10n.availability,
                        value: step.availability == null
                            ? '—'
                            : '${(step.availability! * 100).round()}%',
                      ),
                      _DataRow(
                        label: l10n.stepOperators,
                        value: step.operatorsPerShift.isEmpty
                            ? '—'
                            : formatOperatorsPerShift(step.operatorsPerShift),
                      ),
                      _DataRow(
                        label: l10n.scheduleShifts,
                        value: step.operatorsPerShift.isEmpty
                            ? '—'
                            : '${step.staffedShiftCount}',
                      ),
                      // Required hours over available productive hours for
                      // the period (§8.1). It comes from the Summary because
                      // that is the only thing that knows what demand asks of
                      // this workcenter; a workcenter two steps both visit reports
                      // the load of both, because it is one machine.
                      _DataRow(
                        label: l10n.occupation,
                        value: _occupation(ref, step),
                        warning: (_occupationValue(ref, step) ?? 0) > 1,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double? _occupationValue(WidgetRef ref, FlowStepView step) {
    final targetId = demandTargetOf(step.node);
    if (targetId == null) return null;
    return ref
        .watch(
          summaryViewProvider(
            study.id,
          ).select((summary) => summary?.occupationByTarget[targetId]),
        );
  }

  String _occupation(WidgetRef ref, FlowStepView step) {
    final value = _occupationValue(ref, step);
    // A dash, never a zero: a workcenter nobody has given demand to is not idle,
    // it is unmeasured, and the two must not look alike.
    return value == null ? '—' : '${(value * 100).round()}%';
  }

  /// What the box is, beyond what it is called: the workcenter's type, or how
  /// many workcenters a pool holds.
  ///
  /// The name itself is already the box's header, so repeating it in the
  /// tooltip would answer a question nobody asked.
  static String _targetText(AppLocalizations l10n, FlowStepView step) {
    if (step.poolMemberCount != null) {
      return l10n.stepPoolMembers('${step.poolMemberCount}');
    }
    return step.typeName ?? l10n.workcenterTypeUnset;
  }

  static String _problemText(
    AppLocalizations l10n,
    List<StepProblem> problems,
  ) {
    return problems
        .map(
          (problem) => switch (problem) {
            StepProblem.unbound => l10n.stepProblemUnbound,
            StepProblem.archivedTarget => l10n.stepProblemArchived,
            StepProblem.noSchedule => l10n.stepProblemNoSchedule,
            StepProblem.emptyPool => l10n.stepProblemEmptyPool,
            StepProblem.noProcessTime => l10n.stepProblemNoProcessTime,
          },
        )
        .join('\n');
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.label,
    required this.value,
    this.warning = false,
    this.help,
  });

  final String label;
  final String value;

  /// Colours the value, for the one figure on the box that can be a hard
  /// constraint: occupation above 100 % (DESIGN.md §8.1).
  final bool warning;

  /// Said on hover where the figure is not simply what somebody typed — §7.4's
  /// rebalanced process time is the case it was added for.
  ///
  /// A bare `Tooltip` with no affordance, which is the convention the flow
  /// footer's `_Metric` already uses. The box has no room for an info icon and
  /// the mark on the label is the affordance.
  final String? help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label, style: style, overflow: TextOverflow.ellipsis),
          ),
          Text(
            value,
            style: warning
                ? style?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  )
                : style,
          ),
        ],
      ),
    );
    return help == null ? row : Tooltip(message: help!, child: row);
  }
}

class _PoolBadgePainter extends CustomPainter {
  const _PoolBadgePainter({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Inset by half the stroke so the square's edge lands inside the box
    // rather than being clipped in half by it.
    VsmSymbols.drawPoolBadge(
      canvas,
      Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
      count,
      color: color,
    );
  }

  @override
  bool shouldRepaint(_PoolBadgePainter old) =>
      old.count != count || old.color != color;
}
