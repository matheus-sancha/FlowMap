import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/help_icon.dart';
import '../../../common/unit_labels.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/takt_balance.dart' show BalanceStanding;

/// Whether this step shares its work with the like machines beside it (§7.7.4).
///
/// **Greyed with a reason rather than hidden** where it cannot apply. The switch
/// is on by default and does nothing on a workcenter that has no like neighbour —
/// but "does nothing" is exactly what a reader needs told, because the question
/// this round came out of was *why is my workcenter not being rebalanced?* and the
/// answer was invisible in all three of its forms.
class RebalanceField extends StatelessWidget {
  const RebalanceField({
    super.key,
    required this.value,
    required this.standing,
    required this.workcenterName,
    required this.typeName,
    required this.onChanged,
    this.filled,
    this.capacity,
    this.rework,
  });

  final bool value;

  /// Why the step is or is not taking a share, from the same walk that computed
  /// the split — so the caption cannot disagree with the figure on the box.
  ///
  /// Null on a step being inserted, which has no place in the flow yet and so
  /// no neighbours to be like.
  final BalanceStanding? standing;

  final String workcenterName;
  final String? typeName;

  /// What the balance filled this workcenter to, what one takt of its capacity is,
  /// and the rework between them (§9.8).
  ///
  /// **Carried so the caption can say what the box cannot.** A workcenter filled
  /// to its takt shows one whole takt, and with 3.7 % rework only 87.9 h of a
  /// 91.1 h takt is work moved here. [filled] is the box's own figure, rework in
  /// it, so the caption takes the rework out again to name the 87.9 (#69).
  ///
  /// [rework] is null where the box shows the flow equivalent, which pays none,
  /// and where a crew shares the work, so that the fill is not a whole takt.
  final Duration? filled;
  final Duration? capacity;
  final double? rework;

  final ValueChanged<bool> onChanged;

  /// What the switch takes of its line, and so where the reason under it starts.
  static const _box = 24.0;

  /// `87.9 h`, which is how the process box writes a time of this size.
  static String _hours(Duration d) =>
      '${(d.inMinutes / 60).toStringAsFixed(1)} h';

  /// What to say under the switch, or null where the label already says it.
  String? _reason(AppLocalizations l10n) => switch (standing) {
    null => null,
    BalanceStanding.balanced =>
      // The plain sentence wherever there is no rework to explain — which is
      // every workcenter that balanced exactly as it always did.
      (rework ?? 0) <= 0 || filled == null || capacity == null
          ? l10n.stepRebalanceOn(typeName ?? '')
          : l10n.stepRebalanceOnWithRework(
              typeName ?? '',
              _hours(filled! * (1 / (1 + rework!))),
              _hours(capacity!),
              (rework! * 100).toStringAsFixed(1),
            ),
    // **The last member holds the remainder, not a fill**, so the sentence
    // above would be false of it: it says the content shown uses one whole
    // takt, and the remainder is *"allowed to be under or over"* (§7.4). Read
    // on HBM-12 while driving §9.5, where it claimed 165.2 h used one takt of
    // 90.7 h.
    BalanceStanding.balancedRemainder =>
      filled == null || capacity == null
          ? l10n.stepRebalanceOn(typeName ?? '')
          // Over when the *charged* content passes a takt, not the measured
          // content: rework is what the workcenter pays on top, and it is in
          // [filled] already (#69).
          : (filled! > capacity!
                ? l10n.stepRebalanceRemainderOver
                : l10n.stepRebalanceRemainder)(
              typeName ?? '',
              _hours(filled!),
              _hours(capacity!),
            ),
    BalanceStanding.noType => l10n.stepRebalanceNoType(workcenterName),
    BalanceStanding.noWorkHere => l10n.stepRebalanceNoWork,
    BalanceStanding.noLikeNeighbour => l10n.stepRebalanceNoNeighbour(
      typeName ?? '',
    ),
    // Pinned is the user's own decision and the unticked box already says it.
    BalanceStanding.pinned => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Nothing to share with, so the switch is inert — but visible, and
    // captioned with why. A pinned workcenter keeps its switch live so it can be
    // unpinned again.
    final canApply =
        standing == null ||
        standing == BalanceStanding.balanced ||
        standing == BalanceStanding.balancedRemainder ||
        standing == BalanceStanding.pinned;
    final reason = _reason(l10n);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: Space.sm,
          children: [
            SizedBox.square(
              dimension: _box,
              child: Checkbox(
                semanticLabel: l10n.stepRebalance,
                value: value,
                onChanged: canApply ? (next) => onChanged(next ?? true) : null,
              ),
            ),
            Expanded(
              child: Text(
                l10n.stepRebalance,
                style: canApply ? null : TextStyle(color: theme.disabledColor),
              ),
            ),
            ?helpIcon(context, l10n.stepRebalanceHelp),
          ],
        ),
        if (reason != null)
          Padding(
            padding: const EdgeInsets.only(left: _box + Space.sm, top: 2),
            child: Text(
              reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }
}

/// A heading over a run of related fields, which stand under one another.
///
/// Setup and teardown are two halves of one operation and read wrong as two
/// unrelated numbers between a takt and a queue.
class FieldGroup extends StatelessWidget {
  const FieldGroup({super.key, required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    spacing: Space.md,
    children: [
      Semantics(
        header: true,
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      ...children,
    ],
  );
}

/// A field under its own name (DESIGN.md §12.2).
///
/// **The name is over the field and not in its border.** A label in the border is
/// one line and is cut where it does not fit, and four groups side by side leave
/// a number half the width it had in the dialog. Here it wraps.
///
/// Said of [child] too, to a reader who cannot see it over it.
class NamedField extends StatelessWidget {
  const NamedField({
    super.key,
    required this.label,
    required this.child,
    this.unit,
    this.help,
  });

  final String label;

  /// What the field means, on the `ⓘ` beside its name (§12.7).
  final String? help;

  final Widget child;

  /// What [child] is counted in, beside it and with a name of its own.
  final Widget? unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final named = Semantics(label: label, child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: Space.xs,
      children: [
        namedHelp(
          context,
          label,
          help,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (unit case final unit?)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.sm,
            children: [
              Expanded(child: named),
              unit,
            ],
          )
        else
          named,
      ],
    );
  }
}

/// What every field of the panel is typed in, at the size of a table's cells: a
/// step has a dozen of them, and the map has to stay in sight above.
///
/// Its line is as tall as a dropdown's, so that a number and its unit are level.
TextStyle? stepFieldStyle(BuildContext context) {
  final cells = Theme.of(context).textTheme.bodyMedium;
  return cells?.copyWith(height: 24 / cells.fontSize!);
}

InputDecoration stepFieldDecoration({
  String? hint,
  String? error,
  String? suffix,
}) => InputDecoration(
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(
    horizontal: Space.md,
    vertical: Space.sm,
  ),
  hintText: hint,
  // Whole in a narrow group too, and taking no room once there is a number.
  hintMaxLines: 3,
  maintainHintSize: false,
  errorText: error,
  // An error is a sentence, in half of a narrow group.
  errorMaxLines: 3,
  suffixText: suffix,
);

/// One of a list.
///
/// **A name too long for the field goes on to another line**, in the field and in
/// the list. A dropdown gives what is chosen one line, and cut the name of a pool
/// off in most windows.
class StepChoice<T> extends StatelessWidget {
  const StepChoice({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.unavailable,
  });

  final T value;

  /// What each is called, in the order they are listed.
  final Map<T, String> choices;

  /// One that is listed and cannot be chosen.
  final T? unavailable;

  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    elevation: 0,
    initialValue: value,
    isExpanded: true,
    // As tall as what is chosen, and not as one line of it.
    isDense: false,
    style: stepFieldStyle(context),
    decoration: stepFieldDecoration(),
    // Every one of these is laid out, and the tallest sets the height.
    selectedItemBuilder: (context) => [
      for (final MapEntry(key: each, value: name) in choices.entries)
        each == value ? Text(name) : const SizedBox.shrink(),
    ],
    items: [
      for (final MapEntry(key: each, value: name) in choices.entries)
        DropdownMenuItem(
          value: each,
          enabled: unavailable == null || each != unavailable,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Text(
              name,
              style: unavailable != null && each == unavailable
                  ? TextStyle(color: Theme.of(context).disabledColor)
                  : null,
            ),
          ),
        ),
    ],
    onChanged: (value) => onChanged(value as T),
  );
}

/// A number, and what it is counted in beside it.
class _ValueAndUnit<T> extends StatelessWidget {
  const _ValueAndUnit({
    required this.controller,
    required this.unit,
    required this.units,
    required this.label,
    required this.invalid,
    required this.onChanged,
    required this.onUnitChanged,
    this.hint,
    this.help,
  });

  final TextEditingController controller;
  final T unit;
  final Map<T, String> units;
  final String label;
  final bool invalid;
  final VoidCallback onChanged;
  final ValueChanged<T> onUnitChanged;
  final String? hint;
  final String? help;

  /// The longest unit of the three languages, with its arrow.
  static const _unitWidth = 112.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NamedField(
      label: label,
      help: help,
      unit: SizedBox(
        width: _unitWidth,
        child: Semantics(
          label: l10n.taktUnit,
          child: StepChoice<T>(
            value: unit,
            choices: units,
            onChanged: onUnitChanged,
          ),
        ),
      ),
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: stepFieldStyle(context),
        decoration: stepFieldDecoration(
          hint: hint,
          error: invalid ? l10n.validationNumber : null,
        ),
        onChanged: (_) => onChanged(),
      ),
    );
  }
}

/// A number and the [TaktUnit] it is written in, which is how all three of a
/// step's durations are stored (§6.1, §7.6).
///
/// **The help is an icon, not a line of text under the field.** Field feedback
/// was that the dialogs explain too much; the rule that came out of it is that
/// help restating a label is deleted and help carrying a *definition* keeps an
/// affordance. `days` is the definition that matters here — it means this
/// workcenter's productive day in all three fields, and §17.4 is the scar that
/// makes saying so non-optional.
class ValueAndUnit extends StatelessWidget {
  const ValueAndUnit({
    super.key,
    required this.controller,
    required this.unit,
    required this.label,
    required this.invalid,
    required this.onChanged,
    required this.onUnitChanged,
    this.hint,
    this.help,
  });

  final TextEditingController controller;
  final TaktUnit unit;
  final String label;
  final bool invalid;
  final VoidCallback onChanged;
  final ValueChanged<TaktUnit> onUnitChanged;
  final String? hint;
  final String? help;

  @override
  Widget build(BuildContext context) => _ValueAndUnit(
    controller: controller,
    unit: unit,
    units: {
      for (final unit in TaktUnit.values)
        unit: taktUnitLabel(AppLocalizations.of(context), unit),
    },
    label: label,
    invalid: invalid,
    onChanged: onChanged,
    onUnitChanged: onUnitChanged,
    hint: hint,
    help: help,
  );
}

/// What the queue-type picker offers (§7.3).
///
/// **Its own type rather than a nullable `DispatchRule`**, because two of the
/// six entries are not rules: a push is the absence of one, and a supermarket is
/// a rule the engine cannot honour yet. A dropdown asserts exactly one item
/// matches its value, so two entries sharing `null` throws at mount — which is
/// what the test that opens the panel found.
enum QueueTypeChoice {
  /// **Renamed from `push` in v27** (#5). The dropdown says what the lane *is*;
  /// `FlowConnectionKind.push` and the striped VSM arrow keep the word, because
  /// §5.2's symbols say how material *moves* into a lane and push is the
  /// standard VSM word for that. The same null still draws a *pull* arrow when
  /// the study has a WIP cap.
  queue(null),
  fifo(DispatchRule.fifo),
  lifo(DispatchRule.lifo),
  earliestDueDate(DispatchRule.earliestDueDate),
  shortestProcessing(DispatchRule.shortestProcessing),
  supermarket(null);

  const QueueTypeChoice(this.rule);

  /// What is stored, or null for the two that store nothing.
  final DispatchRule? rule;

  /// Null is an untyped queue rather than a supermarket: an unset row is a line
  /// nobody has given a rule to, and the one entry that cannot be chosen can
  /// never be what was stored.
  static QueueTypeChoice of(DispatchRule? rule) => switch (rule) {
    null => QueueTypeChoice.queue,
    DispatchRule.fifo => QueueTypeChoice.fifo,
    DispatchRule.lifo => QueueTypeChoice.lifo,
    DispatchRule.earliestDueDate => QueueTypeChoice.earliestDueDate,
    DispatchRule.shortestProcessing => QueueTypeChoice.shortestProcessing,
  };
}

/// The queue in front of one dispatch target (§7.3, §5.5).
///
/// Four things, in two groups the schema keeps apart for a reason: the
/// **discipline and the capacity** are rules about the future, and the **stock**
/// is an observation of today. They share a unit and mean opposite things
/// (§16.16), and §5.5's correction was precisely that an observation must not be
/// read as a rule — so the stock has a name of its own here as it has a column of
/// its own there.
/// The queue-type picker, on the step panel (§7.3).
///
/// Its own widget because the list has a shape: five things that can be chosen
/// and one that is named and cannot.
class QueueTypeField extends StatelessWidget {
  const QueueTypeField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final QueueTypeChoice value;
  final ValueChanged<QueueTypeChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NamedField(
      label: l10n.flowQueueType,
      help: l10n.flowQueueTypeHelp,
      child: StepChoice(
        value: value,
        choices: {
          for (final type in QueueTypeChoice.values)
            type: switch (type) {
              QueueTypeChoice.queue => l10n.queueTypeQueue,
              QueueTypeChoice.supermarket => l10n.queueTypeSupermarket,
              _ => dispatchRuleLabel(l10n, type.rule!),
            },
        },
        // **Supermarket is named and not selectable** (§7.3). It is the type the
        // field asked for and the one the engine cannot honour: it decouples —
        // downstream withdraws from stock rather than waiting for a specific
        // order — and it needs stock levels, a replenishment trigger and stockout
        // metrics (§9). A supermarket symbol over FIFO behaviour would be a map
        // that lies about the plant. Listed rather than omitted so a reader
        // looking for it finds out why it is not there.
        unavailable: QueueTypeChoice.supermarket,
        onChanged: onChanged,
      ),
    );
  }
}

/// [ValueAndUnit] for a plain duration rather than a takt.
///
/// A separate widget rather than a generic one: `days` means this workcenter's
/// productive day in a [TaktUnit] and a flat 24 hours in a [DurationUnit]
/// (§17.3), and a control that took either would be one edit away from
/// offering the wrong meaning of the word.
class ValueAndUnitDuration extends StatelessWidget {
  const ValueAndUnitDuration({
    super.key,
    required this.controller,
    required this.unit,
    required this.label,
    required this.invalid,
    required this.onChanged,
    required this.onUnitChanged,
    this.help,
  });

  final TextEditingController controller;
  final DurationUnit unit;
  final String label;
  final String? help;
  final bool invalid;
  final VoidCallback onChanged;
  final ValueChanged<DurationUnit> onUnitChanged;

  @override
  Widget build(BuildContext context) => _ValueAndUnit(
    controller: controller,
    unit: unit,
    units: {
      for (final unit in DurationUnit.values)
        unit: durationUnitLabel(AppLocalizations.of(context), unit),
    },
    label: label,
    invalid: invalid,
    onChanged: onChanged,
    onUnitChanged: onUnitChanged,
    help: help,
  );
}
