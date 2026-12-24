part of 'flow_tab.dart';

/// A process box: its name, then as many of its data rows as the zoom has room
/// for (DESIGN.md §5.4).
class _StepBox extends ConsumerWidget {
  const _StepBox({
    required this.nodeId,
    required this.study,
    required this.detail,
  });

  final String nodeId;
  final Study study;
  final FlowDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final step = ref.watch(
      flowViewProvider(study.id).select((flow) => flow.value?.stepAt(nodeId)),
    );
    final open = ref.watch(
      openStepProvider(study.id).select(
        (open) => open != null && !open.isNew && open.nodeId == nodeId,
      ),
    );
    if (step == null) return const SizedBox.shrink();
    final hasProblem = step.problems.isNotEmpty;
    final notes = step.node.notes;
    final brief = detail == FlowDetail.brief;
    final stroke = detail.symbolScale;
    // **The step the panel is open on has its title bar inverted** (§5.4): ink
    // where the others have ground, and ground for what is written on it.
    final ink = open ? theme.colorScheme.surface : theme.colorScheme.onSurface;

    final box = Tooltip(
      // A note is the reader's own writing and outranks the box's description
      // of itself — but never a problem, which is a reason the map cannot be
      // trusted yet (§11).
      message: hasProblem
          ? _problemText(l10n, step.problems)
          : (notes?.isNotEmpty ?? false)
          ? notes!
          : _targetText(l10n, step),
      child: InkWell(
        onTap: () => ref.read(openStepProvider(study.id).notifier).edit(nodeId),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: hasProblem
                  ? theme.colorScheme.error
                  : theme.colorScheme.outline,
              width: (hasProblem ? 1.6 : 1) * stroke,
            ),
            color: theme.colorScheme.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: brief
                    ? FlowMetrics.nodeBriefHeaderHeight
                    : FlowMetrics.nodeHeaderHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: open ? theme.colorScheme.onSurface : null,
                  border: Border(
                    bottom: BorderSide(
                      color: theme.colorScheme.outline,
                      width: stroke,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        step.title,
                        style: mapTextStyle(
                          context,
                          detail,
                        ).copyWith(fontWeight: FontWeight.w600, color: ink),
                        textAlign: TextAlign.center,
                        maxLines: brief ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // A pool is several machines behind one box, and a reader
                    // comparing two boxes has to know which one is four
                    // workcenters. `#4` is how a shop floor writes it — drawn
                    // rather than chipped, so it is part of the map.
                    if (step.poolMemberCount != null) ...[
                      SizedBox(width: 6 * stroke),
                      SizedBox(
                        width: 28 * stroke,
                        height: 20 * stroke,
                        child: CustomPaint(
                          painter: _PoolBadgePainter(
                            count: step.poolMemberCount!,
                            color: ink,
                            detail: detail,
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
                      SizedBox(width: 6 * stroke),
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 14 * stroke,
                        color: open ? ink : theme.colorScheme.tertiary,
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
                    horizontal: 5,
                    vertical: FlowMetrics.nodeDataPadding,
                  ),
                  child: Column(
                    children: [
                      for (final row in (brief ? stepRowsInBrief : stepRows)(
                        l10n,
                        step,
                        occupation: watchOccupation(ref, study.id, step),
                      ))
                        _DataRow(
                          detail: detail,
                          label: row.label,
                          value: row.value,
                          help: row.help,
                          warning: row.warning,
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
    // The bar's colours say nothing to a reader who cannot see them.
    return open ? Semantics(selected: true, child: box) : box;
  }

  /// The box's name in full and what it is: the workcenter's type, or how many
  /// workcenters a pool holds.
  ///
  /// The name again, because a pool's can be too long for the box.
  static String _targetText(AppLocalizations l10n, FlowStepView step) {
    final what = stepKind(l10n, step) ?? l10n.workcenterTypeUnset;
    return '${step.title}\n$what';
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
    required this.detail,
    required this.label,
    required this.value,
    this.warning = false,
    this.help,
  });

  final FlowDetail detail;
  final String label;
  final String value;

  /// Colours the value, for the one figure on the box that can be a hard
  /// constraint: occupation above 100 % (DESIGN.md §8.1).
  final bool warning;

  /// Said on hover where the figure is not simply what somebody typed — §7.4's
  /// rebalanced process time is the case it was added for.
  ///
  /// A bare `Tooltip` with no affordance, which is the convention the
  /// map's own figures already use. The box has no room for an info icon and
  /// the mark on the label is the affordance.
  final String? help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = mapTextStyle(context, detail);
    final row = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: style.copyWith(color: theme.colorScheme.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          value,
          maxLines: 1,
          style: warning
              ? style.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                )
              : style,
        ),
      ],
    );
    final described = help == null ? row : Tooltip(message: help!, child: row);
    // Four rows share the box between them; of the rest there are seven or eight,
    // and one that comes and goes must not move the others.
    return detail == FlowDetail.brief
        ? Expanded(child: described)
        : SizedBox(height: FlowMetrics.nodeDataRowHeight, child: described);
  }
}

class _PoolBadgePainter extends CustomPainter {
  const _PoolBadgePainter({
    required this.count,
    required this.color,
    required this.detail,
  });

  final int count;
  final Color color;
  final FlowDetail detail;

  @override
  void paint(Canvas canvas, Size size) {
    // Inset by half the stroke so the square's edge lands inside the box
    // rather than being clipped in half by it.
    final stroke = 1.2 * detail.symbolScale;
    VsmSymbols.drawPoolBadge(
      canvas,
      (Offset.zero & size).deflate(stroke / 2),
      count,
      color: color,
      labelSize: detail.textSize,
      strokeWidth: stroke,
    );
  }

  @override
  bool shouldRepaint(_PoolBadgePainter old) =>
      old.count != count || old.color != color || old.detail != detail;
}
