import '../../../data/database/enums.dart';

/// What the step dialog gives back.
sealed class StepResult {}

/// Reordering is expressed as a relative move rather than a target index: the
/// gesture on the canvas is "one to the left", and a relative move needs no
/// knowledge of the list's length.
class MoveNode implements StepResult {
  const MoveNode(this.by);

  final int by;
}

/// Take the step off the flow.
class DeleteNode implements StepResult {
  const DeleteNode();
}

/// Every field of the dialog, as it was saved.
class StepDraft implements StepResult {
  const StepDraft({
    this.workcenterId,
    this.poolId,
    this.setupValue,
    this.setupUnit,
    this.teardownValue,
    this.teardownUnit,
    this.samePartPercent,
    this.balanceDisabled,
    this.equivalentValue,
    this.equivalentUnit,
    this.notes,
    this.queue,
  });

  /// The queue in front of [targetId], or **null when nothing about it
  /// changed** — which is the usual case, because a step dialog is opened to
  /// change a label far more often than to retune a floor space.
  final QueueDraft? queue;

  final String? workcenterId;
  final String? poolId;

  /// The two halves of a changeover, each a value and a [TaktUnit] (§7.6).
  /// Null is none, which is what every step had before v17.
  final double? setupValue;
  final TaktUnit? setupUnit;
  final double? teardownValue;
  final TaktUnit? teardownUnit;

  /// Pinned out of §6.2.1's takt rebalancing (§7.7.4). Null is off, so
  /// rebalancing is on — the default every step already in the tree has.
  final bool? balanceDisabled;

  /// How much of the pair a repeat of the same part still pays. Null is 0 %.
  final double? samePartPercent;

  /// Null follows the line's takt — the usual case.
  final double? equivalentValue;
  final TaktUnit? equivalentUnit;


  /// What a current-state walk found here — a problem, an opportunity, a
  /// question to come back to (§5.4). Free text, on the node, affecting no
  /// number.
  final String? notes;

  /// What the step targets — the pool when there is one, exactly as
  /// `demandTargetOf` resolves it, because a queue forms at a pool and not at
  /// whichever member stands for it (§3.1).
  String? get targetId => poolId ?? workcenterId;
}

/// A whole queue row, as the dialog gives it back.
///
/// **Every field, every time.** The dialog is over the whole queue, so a null
/// here means "unset" rather than "leave alone" — which is what keeps one write
/// path into a row two studies read (§12.6).
class QueueDraft {
  const QueueDraft({
    this.rule,
    this.capacity,
    this.stockMode,
    this.stockQuantity,
    this.stockSeconds,
    this.stockUnit,
  });

  /// How the workcenter ahead picks out of it, or null for an untyped queue:
  /// material piles up and nobody has decided in what order it comes off (§7.3).
  final DispatchRule? rule;

  /// Orders that fit, or null for unlimited.
  final int? capacity;

  /// What is standing here, as an observation of today (§5.5). Its own figure,
  /// never read as a rule about the future.
  final InventoryMode? stockMode;
  final int? stockQuantity;
  final int? stockSeconds;

  /// The unit a fixed wait was typed in, kept so it reads back the same way.
  final DurationUnit? stockUnit;

  /// **Compared by value**, because that comparison is the rule: the dialog
  /// keeps what it loaded and writes nothing when the two are equal, so editing
  /// a step cannot rewrite a queue row two studies share (§12.6).
  @override
  bool operator ==(Object other) =>
      other is QueueDraft &&
      other.rule == rule &&
      other.capacity == capacity &&
      other.stockMode == stockMode &&
      other.stockQuantity == stockQuantity &&
      other.stockSeconds == stockSeconds &&
      other.stockUnit == stockUnit;

  @override
  int get hashCode => Object.hash(
    rule,
    capacity,
    stockMode,
    stockQuantity,
    stockSeconds,
    stockUnit,
  );
}
