import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/dialogs.dart';
import '../../../common/unit_labels.dart';
import '../../../common/unsaved_edits.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../../studies/application/studies_providers.dart';
import '../application/flow_step_view.dart';
import '../application/flow_view.dart';
import '../application/open_step.dart';
import 'period_label.dart';
import 'step_draft.dart';
import 'step_fields.dart';
import 'step_rows.dart';
import 'step_saver.dart';

/// One step of the flow, new or existing, docked under the map: what it targets,
/// what it costs there, the queue in front of it, and what the map works out for
/// it (DESIGN.md §12.2).
///
/// **Under the map and not over it.** It was a dialog, which hid the neighbours of
/// the step being changed.
///
/// Its fields are written by *Save step* and by nothing else, so this holds what
/// was typed until then and asks before it is lost ([UnsavedEdits]).
class StepPanel extends ConsumerStatefulWidget {
  const StepPanel({
    super.key,
    required this.view,
    required this.target,
    required this.workcenters,
    required this.pools,
    required this.queues,
  });

  /// The map the panel is under.
  final FlowView view;

  final PanelTarget target;

  final List<Workcenter> workcenters;
  final List<WorkcenterPool> pools;

  /// Every queue the project has, by target (§7.3).
  ///
  /// The whole map's worth rather than this step's, because the target picker can
  /// be changed and the queue section has to follow it — including onto a
  /// workcenter another study has already described.
  final Map<String, ProjectQueue> queues;

  /// The step the panel is on, or null for one still to be added.
  FlowStepView? get step => target.isNew ? null : view.stepAt(target.nodeId!);

  @override
  ConsumerState<StepPanel> createState() => _StepPanelState();
}

/// What is done with edits nobody has saved.
enum _Leaving { save, discard }

class _StepPanelState extends ConsumerState<StepPanel> {
  /// `wc:<id>` or `pool:<id>` — one control rather than two, because a step
  /// targets exactly one of them and two dropdowns would let a user pick both.
  String? _target;

  final _setup = TextEditingController();
  final _teardown = TextEditingController();
  final _samePart = TextEditingController();
  final _equivalent = TextEditingController();
  final _notes = TextEditingController();
  TaktUnit _setupUnit = TaktUnit.minutes;
  TaktUnit _teardownUnit = TaktUnit.minutes;
  TaktUnit _equivalentUnit = TaktUnit.hours;

  /// §7.7.4's pin, held as the positive question the checkbox asks. Null in
  /// storage means off, so a step that has never been asked reads as on.
  bool _rebalances = true;

  // --- the queue in front of this step (§7.3) ------------------------------
  //
  // Loaded from whatever the target picker is on, and reloaded whenever it
  // moves, so the heading and the row that Save writes are always the same
  // workcenter.
  final _queueCapacity = TextEditingController();
  final _stockQuantity = TextEditingController();
  final _stockWait = TextEditingController();
  QueueTypeChoice _queueType = QueueTypeChoice.queue;
  InventoryMode _stockMode = InventoryMode.quantity;
  DurationUnit _stockUnit = DurationUnit.hours;

  /// What the queue section held when it was last loaded from a target.
  ///
  /// Compared on save so an untouched queue is not written at all — see
  /// `step_saver.dart` for why a shared row must not be rewritten by an edit to a
  /// time.
  QueueDraft? _loadedQueue;

  /// What every field held when the panel was last loaded.
  late Object _loaded;

  /// Held, since it is let go of when there is no `ref` left to ask for it.
  late final _unsaved = ref.read(unsavedEditsProvider);

  /// A save under way, which whoever would leave waits for.
  Future<bool>? _saving;

  /// What is said of a save that failed, while it is on screen.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _saidFailed;

  /// Has the keyboard when none of the fields does, so that Escape is heard
  /// after a click on the map.
  final _focus = FocusNode(debugLabel: 'step panel', skipTraversal: true);

  static String _formatNumber(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';

  static String _optional(double? value) =>
      value == null ? '' : _formatNumber(value);

  @override
  void initState() {
    super.initState();
    _load();
    _unsaved.hold(_mayLeave);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(StepPanel old) {
    super.didUpdateWidget(old);
    // Another step; or this one changed elsewhere, with nothing typed over it.
    if (widget.target != old.target ||
        (!_edited && _storedIn(widget) != _storedIn(old))) {
      _load();
    }
  }

  /// The rows the fields are read from.
  static (FlowNode?, ProjectQueue?) _storedIn(StepPanel panel) {
    final node = panel.step?.node;
    return (node, panel.queues[node?.poolId ?? node?.workcenterId]);
  }

  /// Fills every field from what is stored.
  void _load() {
    final node = widget.step?.node;
    _target = switch (node) {
      FlowNode(:final workcenterId?) => 'wc:$workcenterId',
      FlowNode(:final poolId?) => 'pool:$poolId',
      _ => null,
    };
    _setup.text = _optional(node?.setupValue);
    _setupUnit = node?.setupUnit ?? TaktUnit.minutes;
    _teardown.text = _optional(node?.teardownValue);
    _teardownUnit = node?.teardownUnit ?? TaktUnit.minutes;
    _samePart.text = _optional(node?.samePartPercent);
    _equivalent.text = _optional(node?.equivalentValue);
    _equivalentUnit = node?.equivalentUnit ?? TaktUnit.hours;
    _rebalances = !(node?.balanceDisabled ?? false);
    _notes.text = node?.notes ?? '';
    _loadQueue();
    _loaded = _typed();
  }

  /// Every field as it stands.
  ///
  /// As it was typed and not as it would be stored: `soon` in a number is
  /// something to lose too, and it stores as nothing.
  Object _typed() => (
    _target,
    (_setup.text, _setupUnit),
    (_teardown.text, _teardownUnit),
    _samePart.text,
    (_equivalent.text, _equivalentUnit),
    _rebalances,
    _notes.text,
    (_queueType, _queueCapacity.text),
    (_stockMode, _stockQuantity.text, _stockWait.text, _stockUnit),
  );

  bool get _edited => _typed() != _loaded;

  /// Blank means "follow the line's takt", and **so does zero**: a step that
  /// consumes none of the flow's capacity is not a thing to state, so the two
  /// ways of typing nothing agree rather than one of them erroring.
  double? get _equivalentValue => _amountOrNull(_equivalent);

  bool get _equivalentInvalid => _invalid(_equivalent);

  /// **Blank and zero both mean none**, so neither is an error.
  ///
  /// Zero used to be refused, and the field then said `Required` on an optional
  /// field — reported from the field, and the two halves of a changeover are the
  /// place it bites, because clearing a number very often lands on `0` rather
  /// than on an empty box. A setup of zero *is* no setup; it is stored as
  /// nothing, which is what the field already did with a blank.
  double? _amountOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text.replaceAll(',', '.'));
    return value != null && value > 0 ? value : null;
  }

  /// Only what cannot be read as a duration at all: letters, or a negative.
  bool _invalid(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return false;
    final value = double.tryParse(text.replaceAll(',', '.'));
    return value == null || value < 0;
  }

  double? get _setupValue => _amountOrNull(_setup);
  double? get _teardownValue => _amountOrNull(_teardown);

  /// A percentage, so zero is a meaningful answer and the > 0 rule above does
  /// not apply: `0 %` and blank both mean a repeat is free, and a user who
  /// types the zero deliberately should see it stay.
  double? get _samePartValue {
    final text = _samePart.text.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text.replaceAll(',', '.'));
    return value != null && value >= 0 && value <= 100 ? value : null;
  }

  bool get _samePartInvalid =>
      _samePart.text.trim().isNotEmpty && _samePartValue == null;

  /// Whether a changeover exists at all, which is what reveals the percentage.
  bool get _hasChangeover => _setupValue != null || _teardownValue != null;

  /// The dispatch target the queue is keyed by — the pool where there is one,
  /// never whichever member stands for it on the map (§3.1).
  String? get _targetId => switch (_target) {
    final value? when value.startsWith('wc:') => value.substring(3),
    final value? when value.startsWith('pool:') => value.substring(5),
    _ => null,
  };

  /// `CLD-01` or `CLD Pool` — what the section is headed with, and what the
  /// shared-queue line names. The workcenter's own name rather than the step's
  /// label: the other study's step may call its visit something else, and both
  /// wait in this one line.
  String get _targetName {
    final id = _targetId;
    if (id == null) return '';
    for (final pool in widget.pools) {
      if (pool.id == id) return pool.name;
    }
    for (final workcenter in widget.workcenters) {
      if (workcenter.id == id) return workcenter.name;
    }
    // No longer offered, or not read yet: the step still says what it is.
    return widget.step?.title ?? '';
  }

  /// Fills the queue section from the target the picker is on.
  ///
  /// **An absent row is a push with nothing in it**, which is what a floor space
  /// nobody has described is (§7.3) — not an error, and not a reason to hide the
  /// section on a step that is bound.
  void _loadQueue() {
    final row = widget.queues[_targetId];
    _queueType = QueueTypeChoice.of(row?.rule);
    _queueCapacity.text = row?.capacity?.toString() ?? '';
    _stockMode = row?.stockMode ?? InventoryMode.quantity;
    _stockQuantity.text = '${row?.stockQuantity ?? 0}';
    _stockUnit = row?.stockUnit ?? DurationUnit.hours;
    _stockWait.text = _formatNumber(
      durationIn(Duration(seconds: row?.stockSeconds ?? 0), _stockUnit),
    );
    _loadedQueue = _queueDraft();
  }

  /// The queue section as it stands, ready to be stored or compared.
  QueueDraft _queueDraft() {
    final isDuration = _stockMode == InventoryMode.duration;
    return QueueDraft(
      rule: _queueType.rule,
      capacity: _queueCapacityValue,
      stockMode: _stockMode,
      stockQuantity: isDuration
          ? null
          : (int.tryParse(_stockQuantity.text.trim()) ?? 0),
      stockSeconds: isDuration
          ? durationFrom(_stockWaitValue ?? 0, _stockUnit).inSeconds
          : null,
      stockUnit: isDuration ? _stockUnit : null,
    );
  }

  /// Blank is unlimited; anything else has to be a positive whole number of
  /// orders. Zero is refused rather than treated as unlimited — a queue that
  /// holds nothing would stop the line for good, and is far more likely to be a
  /// typo than an intention.
  int? get _queueCapacityValue {
    final text = _queueCapacity.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    return value != null && value > 0 ? value : null;
  }

  bool get _queueCapacityInvalid =>
      _queueCapacity.text.trim().isNotEmpty && _queueCapacityValue == null;

  double? get _stockWaitValue {
    final value = double.tryParse(_stockWait.text.trim().replaceAll(',', '.'));
    return value != null && value >= 0 ? value : null;
  }

  /// An emptied stock field is **nothing standing there**, not an error.
  ///
  /// It used to disable Save with no message against it at all, which is worse
  /// than a wrong message: the button greys out and nothing says why.
  bool get _stockInvalid {
    if (_targetId == null) return false;
    final text =
        (_stockMode == InventoryMode.quantity ? _stockQuantity : _stockWait)
            .text
            .trim();
    if (text.isEmpty) return false;
    final value = double.tryParse(text.replaceAll(',', '.'));
    return value == null || value < 0;
  }

  /// Rewrites the field so the number keeps its meaning when the unit changes:
  /// `48 hours` becomes `2 days`, not `48 days`.
  void _changeStockUnit(DurationUnit unit) {
    final current = _stockWaitValue;
    setState(() {
      if (current != null) {
        _stockWait.text = _formatNumber(
          durationIn(durationFrom(current, _stockUnit), unit),
        );
      }
      _stockUnit = unit;
    });
  }

  bool get _canSave =>
      !_equivalentInvalid &&
      !_invalid(_setup) &&
      !_invalid(_teardown) &&
      !_samePartInvalid &&
      !_queueCapacityInvalid &&
      !_stockInvalid;

  /// The step as it would be stored.
  StepDraft _draft() {
    final notes = _notes.text.trim();
    final equivalent = _equivalentValue;
    final queue = _targetId == null ? null : _queueDraft();
    // **A write that decides to do nothing leaves no trace**, and this one
    // decides on a comparison the reader cannot see. The field reported typing a
    // lane capacity and saving, and the step row moved while the queue row did
    // not — which is exactly what this branch does and exactly what nothing
    // recorded. One line either way, so the next report arrives with its own
    // answer.
    Diag.event(
      'queue.save',
      queue == null
          ? 'no target'
          : queue == _loadedQueue
          ? 'unchanged, not written (capacity ${_loadedQueue?.capacity})'
          : 'writing capacity ${_loadedQueue?.capacity} '
                '-> ${queue.capacity}, rule ${queue.rule?.name}',
    );
    return StepDraft(
      workcenterId: _target?.startsWith('wc:') ?? false ? _targetId : null,
      poolId: _target?.startsWith('pool:') ?? false ? _targetId : null,
      setupValue: _setupValue,
      // The unit is meaningless without a value, and storing one beside a null
      // would leave a figure nobody typed.
      setupUnit: _setupValue == null ? null : _setupUnit,
      teardownValue: _teardownValue,
      teardownUnit: _teardownValue == null ? null : _teardownUnit,
      // Discarded with the changeover it modified, so a step cleared of both
      // halves does not keep a percentage that now applies to nothing.
      samePartPercent: _hasChangeover ? _samePartValue : null,
      // Stored as the negative so null reads as on (§7.7.4), and written as null
      // rather than `false` when it is on so an untouched step keeps the blank it
      // has always had.
      balanceDisabled: _rebalances ? null : true,
      equivalentValue: equivalent,
      // The unit is meaningless without a value, so it is only stored alongside
      // one.
      equivalentUnit: equivalent == null ? null : _equivalentUnit,
      // Emptying the box clears the note rather than storing a blank one, so "no
      // findings here" and "a finding that happens to be empty" stay the same
      // thing.
      notes: notes.isEmpty ? null : notes,
      // Null unless a queue field moved. Nothing is written then, so a target
      // nobody has described keeps no row and one study cannot revert another's
      // by saving a time (§7.3, §12.6).
      queue: queue == _loadedQueue ? null : queue,
    );
  }

  String get _studyId => widget.view.study.id;

  OpenStep get _open => ref.read(openStepProvider(_studyId).notifier);

  /// Closes the panel, with nothing in it to lose any more: whoever is waiting to
  /// go on does so before the panel is off the screen, and would be asked again.
  void _close() {
    _loaded = _typed();
    _open.cancel();
  }

  /// Stores the step and closes the panel, and answers whether it did. Where it
  /// could not it says so, and the panel stays as it is, and so does whoever would
  /// have gone on.
  Future<bool> _save() =>
      _saving ??= _write().whenComplete(() => _saving = null);

  Future<bool> _write() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // What an earlier try said, which this one may put right. Nothing else that is
    // said there: that a run failed stays until the next one (§12.1).
    if (_saidFailed != null) messenger.hideCurrentSnackBar();
    // Before the first await: see `step_saver.dart`.
    final save = stepSaver(
      ref,
      study: widget.view.study,
      nodeId: widget.step?.id,
      insertAt: _insertAt,
    );
    try {
      await save(_draft());
    } catch (error, stack) {
      Diag.error('step.save', error, stack);
      // Gone with the whole app, when that is what is being closed.
      if (messenger.mounted) {
        // In place of what is there, which it would wait behind.
        messenger.hideCurrentSnackBar();
        final said = _saidFailed = messenger.showSnackBar(
          SnackBar(content: Text(l10n.stepSaveFailed)),
        );
        unawaited(
          said.closed.whenComplete(() {
            if (_saidFailed == said) _saidFailed = null;
          }),
        );
      }
      return false;
    }
    if (mounted) _close();
    return true;
  }

  /// The stored position a new step takes: that of the step it goes in front of,
  /// or past the last one (§5.3).
  int get _insertAt {
    final nodes = widget.view.nodes;
    final before = nodes.where((n) => n.id == widget.target.nodeId).firstOrNull;
    return before?.position ?? (nodes.isEmpty ? 0 : nodes.last.position + 1);
  }

  /// Whether the panel may be left, having asked about edits nobody has saved.
  FutureOr<bool> _mayLeave() {
    if (_saving case final saving?) return saving;
    return _edited ? _askToLeave() : true;
  }

  Future<bool> _askToLeave() async {
    final l10n = AppLocalizations.of(context);
    final canSave = _canSave;
    final answer = await showDialog<_Leaving>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.stepUnsavedTitle(_title(l10n))),
        content: Text(canSave ? l10n.stepUnsavedBody : l10n.stepUnsavedInvalid),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.stepUnsavedKeep),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_Leaving.discard),
            child: Text(l10n.stepUnsavedDiscard),
          ),
          FilledButton(
            onPressed: canSave
                ? () => Navigator.of(context).pop(_Leaving.save)
                : null,
            child: Text(l10n.stepSave),
          ),
        ],
      ),
    );
    if (!mounted || answer == null) return false;
    if (answer == _Leaving.save) return _save();
    _close();
    return true;
  }

  /// Puts the step where [neighbour] stands.
  ///
  /// **Where the next step is stored, and not one position along**: a flow made
  /// before queues belonged to steps keeps its old inventory rows (§5.5), and one
  /// position along is then often one of those, which moves nothing on the map.
  Future<void> _move(FlowStepView neighbour) => ref
      .read(studiesRepositoryProvider)
      .moveNode(_studyId, widget.step!.position, neighbour.position);

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final nodeId = widget.step!.id;
    final confirmed = await confirmAction(
      context,
      title: l10n.flowDeleteNodeTitle,
      message: l10n.confirmDeleteBody,
      confirmLabel: l10n.actionDelete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final studies = ref.read(studiesRepositoryProvider);
    // What was typed goes with the step it was typed for.
    _close();
    await studies.deleteNode(_studyId, nodeId);
  }

  @override
  void dispose() {
    _unsaved.release(_mayLeave);
    _focus.dispose();
    for (final controller in [
      _setup,
      _teardown,
      _samePart,
      _equivalent,
      _notes,
      _queueCapacity,
      _stockQuantity,
      _stockWait,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _title(AppLocalizations l10n) =>
      widget.step?.title ?? l10n.stepPanelNew;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Actions(
      // A click outside a field takes the keyboard from it, and would leave it
      // with nothing.
      actions: {
        EditableTextTapOutsideIntent:
            CallbackAction<EditableTextTapOutsideIntent>(
              onInvoke: (_) {
                _focus.requestFocus();
                return null;
              },
            ),
      },
      child: Focus(
        focusNode: _focus,
        includeSemantics: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.xl,
                  Space.md,
                  Space.xl,
                  Space.sm,
                ),
                child: _header(context),
              ),
              Expanded(
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(
                    Space.xl,
                    Space.xs,
                    Space.xl,
                    Space.lg,
                  ),
                  child: _SideBySide(groups: _groups(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Which step this is, the way to the ones beside it, and what can be done with
  /// it.
  Widget _header(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final step = widget.step;
    final nodes = widget.view.nodes;
    final at = step == null ? -1 : nodes.indexWhere((n) => n.id == step.id);
    final previous = at > 0 ? nodes[at - 1] : null;
    final next = at < 0 ? null : nodes.elementAtOrNull(at + 1);
    final kind = step == null ? null : stepKind(l10n, step);
    final before = step != null
        ? null
        : nodes.where((n) => n.id == widget.target.nodeId).firstOrNull?.title ??
              widget.view.study.customerName ??
              l10n.flowCustomer;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.lg,
      runSpacing: Space.xs,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.md,
          children: [
            Semantics(
              header: true,
              child: Text(_title(l10n), style: theme.textTheme.titleLarge),
            ),
            Text(
              before != null
                  ? l10n.stepPanelBefore(before)
                  : [
                      l10n.stepPanelPlace(at + 1, nodes.length),
                      ?kind,
                    ].join(', '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (step != null) ...[
              for (final (label, icon, to) in [
                (l10n.stepPanelPrevious, Icons.chevron_left, previous),
                (l10n.stepPanelNext, Icons.chevron_right, next),
              ])
                IconButton(
                  tooltip: label,
                  icon: Icon(icon, semanticLabel: label),
                  onPressed: to == null ? null : () => _open.edit(to.id),
                ),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.arrow_back),
                    onPressed: previous == null ? null : () => _move(previous),
                    child: Text(l10n.flowMoveLeft),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.arrow_forward),
                    onPressed: next == null ? null : () => _move(next),
                    child: Text(l10n.flowMoveRight),
                  ),
                  MenuItemButton(
                    leadingIcon: Icon(
                      Icons.delete_outline,
                      color: theme.colorScheme.error,
                    ),
                    onPressed: _delete,
                    child: Text(
                      l10n.actionDelete,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
                builder: (context, menu, _) => IconButton(
                  tooltip: l10n.stepPanelMore,
                  icon: Icon(
                    Icons.more_horiz,
                    semanticLabel: l10n.stepPanelMore,
                  ),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
              ),
              const SizedBox(width: Space.sm),
            ],
            TextButton(onPressed: _close, child: Text(l10n.actionCancel)),
            const SizedBox(width: Space.sm),
            // Outlined: the view's one filled button is Simulate (§12.11).
            OutlinedButton(
              onPressed: _canSave ? _save : null,
              child: Text(l10n.stepSave),
            ),
            const SizedBox(width: Space.sm),
            IconButton(
              tooltip: l10n.stepPanelClose,
              icon: Icon(Icons.close, semanticLabel: l10n.stepPanelClose),
              onPressed: _open.close,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _groups(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final step = widget.step;
    final caption = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.outline,
    );
    return [
      FieldGroup(
        label: l10n.stepPanelStep,
        children: [
          _targetField(l10n),
          // **No Label field** (#5, v27). What this step *is* was the workcenter
          // above; what it costs is below. The caption in between let a box be
          // called something its workcenter was not, and was only ever used to
          // shorten a target name that did not fit.
          ValueAndUnit(
            controller: _equivalent,
            unit: _equivalentUnit,
            label: l10n.stepEquivalentTime,
            hint: l10n.stepEquivalentFollowsTakt,
            // `days` here is this workcenter's productive day, exactly as for
            // takt — so `1 day` equals one takt-day, and the same is true of the
            // two fields of the changeover (§6.1.1, §17.4). A definition a wrong
            // answer depends on, so it keeps an affordance rather than being
            // deleted with the rest of the helper text.
            help: l10n.stepEquivalentHelp,
            invalid: _equivalentInvalid,
            onChanged: () => setState(() {}),
            onUnitChanged: (unit) => setState(() => _equivalentUnit = unit),
          ),
          // §7.7.4. **Always here, greyed with a reason where it cannot apply** —
          // the field asked for this switch after an evening spent unable to find
          // out why a workcenter was not being rebalanced, and the three reasons
          // are all things the app knows. Hiding it (§2.1's rule for the
          // same-part percentage) would leave all three silent.
          RebalanceField(
            value: _rebalances,
            standing: step?.standing,
            workcenterName: _targetName,
            typeName: step?.typeName,
            filled: step?.processTime,
            capacity: step?.equivalentProcessTime,
            // Nor where a crew shares the work: the fill is a takt of labour,
            // which holds the workcenter for less than one (§6.2.1).
            rework: step != null &&
                    step.dataSource.isDemandPart &&
                    step.crewOnWork == 1
                ? step.rework
                : null,
            onChanged: (value) => setState(() => _rebalances = value),
          ),
          NamedField(
            label: l10n.flowNodeNotes,
            child: TextField(
              controller: _notes,
              minLines: 1,
              maxLines: 4,
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: stepFieldDecoration(),
            ),
          ),
        ],
      ),
      FieldGroup(
        label: l10n.stepChangeover,
        children: [
          ValueAndUnit(
            controller: _setup,
            unit: _setupUnit,
            label: l10n.stepSetup,
            help: l10n.stepSetupHelp,
            invalid: _invalid(_setup),
            onChanged: () => setState(() {}),
            onUnitChanged: (unit) => setState(() => _setupUnit = unit),
          ),
          ValueAndUnit(
            controller: _teardown,
            unit: _teardownUnit,
            label: l10n.stepTeardown,
            help: l10n.stepTeardownHelp,
            invalid: _invalid(_teardown),
            onChanged: () => setState(() {}),
            onUnitChanged: (unit) => setState(() => _teardownUnit = unit),
          ),
          // Revealed rather than always shown: it modifies a changeover, and a
          // step with neither half has nothing for it to modify.
          if (_hasChangeover)
            NamedField(
              label: l10n.stepSamePart,
              help: l10n.stepSamePartHelp,
              child: TextField(
                controller: _samePart,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: stepFieldStyle(context),
                decoration: stepFieldDecoration(
                  suffix: '%',
                  error: _samePartInvalid ? l10n.validationNumber : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
        ],
      ),
      // --- the queue in front of this step (§7.3) ---
      //
      // Only on a bound step: there is no floor space in front of a step that
      // names no workcenter, and nothing to key a row by.
      if (_targetId != null)
        FieldGroup(
          label: l10n.stepPanelQueue(_targetName),
          children: [
            // **Said, not left to be discovered.** One queue per workcenter is
            // the whole correction §7.3 made, and a planner editing this from
            // inside one study has to know the other study's orders stand in the
            // same line.
            Text(l10n.flowQueueShared(_targetName), style: caption),
            QueueTypeField(
              value: _queueType,
              onChanged: (type) => setState(() => _queueType = type),
            ),
            NamedField(
              label: l10n.laneCapacity,
              help: l10n.laneCapacityHelp,
              child: TextField(
                controller: _queueCapacity,
                keyboardType: TextInputType.number,
                style: stepFieldStyle(context),
                decoration: stepFieldDecoration(
                  // **Zero really is refused here**, and this is the one field
                  // where it is: a queue that holds nothing would stop the line
                  // for good, and is far more likely to be a typo than an
                  // intention (§5.5). Blank is unlimited. So the message says
                  // what is wrong rather than claiming a field nobody has to
                  // fill in is required.
                  error: _queueCapacityInvalid
                      ? l10n.validationAboveZero
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            // **One section, not two** (#5, v27). The discipline and the stock
            // were never two rows — `project_queues` has held both since v19 —
            // and a second heading was what made them look like two things.
            // §16.16's correction survives untouched: an observation must not be
            // read as a rule, and it lives in this label and the help text on the
            // fields, which is where it was actually put.
            NamedField(
              label: l10n.flowQueueStock,
              child: SegmentedButton<InventoryMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: InventoryMode.quantity,
                    label: Text(l10n.inventoryModeQuantity),
                  ),
                  ButtonSegment(
                    value: InventoryMode.duration,
                    label: Text(l10n.inventoryModeDuration),
                  ),
                ],
                selected: {_stockMode},
                onSelectionChanged: (s) => setState(() => _stockMode = s.first),
              ),
            ),
            if (_stockMode == InventoryMode.quantity)
              NamedField(
                label: l10n.inventoryPieces,
                // How a pile becomes days of stock (§5.5).
                help: l10n.inventoryPiecesHelp,
                child: TextField(
                  controller: _stockQuantity,
                  keyboardType: TextInputType.number,
                  style: stepFieldStyle(context),
                  decoration: stepFieldDecoration(
                    error: _stockInvalid ? l10n.validationNumber : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              )
            else
              ValueAndUnitDuration(
                controller: _stockWait,
                unit: _stockUnit,
                label: l10n.inventoryWait,
                // A day here is 24 h — §12.7's own `days` case, and the reason
                // that rule refuses to delete this class of text. The
                // working-time switch the inventory node carried has not come
                // across: `project_queues` stores no such flag, and §5.5 leaves a
                // genuine process delay open rather than inventing the column
                // inside a re-model.
                help: l10n.inventoryWaitHelp,
                invalid: _stockInvalid,
                onChanged: () => setState(() {}),
                onUnitChanged: _changeStockUnit,
              ),
          ],
        ),
      if (step != null) _Calculated(view: widget.view, step: step),
    ];
  }

  Widget _targetField(AppLocalizations l10n) {
    final targets = {
      for (final workcenter in widget.workcenters)
        'wc:${workcenter.id}': workcenter.name,
      for (final pool in widget.pools)
        'pool:${pool.id}': '${pool.name} (${l10n.workcenterPool})',
    };
    return NamedField(
      label: l10n.flowStepTarget,
      help: l10n.flowStepTargetHelp,
      child: StepChoice<String?>(
        value: _target,
        choices: {
          null: l10n.valueNone,
          // What the step stands on, where that is no longer offered: archived
          // since, or the list is still being read.
          if (_target case final target? when !targets.containsKey(target))
            target: _targetName,
          ...targets,
        },
        // **The queue section follows this picker.** Repointing a step from
        // CLD-11 to CLD-07 means the fields on screen describe a workcenter the
        // step no longer feeds, so they are reloaded from the new target —
        // including from a row another study has already configured, which is
        // then shown rather than overwritten. What the heading names is what
        // Save writes.
        onChanged: (value) => setState(() {
          _target = value;
          _loadQueue();
        }),
      ),
    );
  }
}

/// What the map works out for the step, for the period on screen: the figures of
/// its box, whole and at reading size, whatever the zoom.
class _Calculated extends ConsumerWidget {
  const _Calculated({required this.view, required this.step});

  final FlowView view;
  final FlowStepView step;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = stepRows(
      l10n,
      step,
      occupation: watchOccupation(ref, view.study.id, step),
    );
    return FieldGroup(
      label: l10n.stepPanelCalculated(
        periodLabel(context, view.asOf, view.granularity),
      ),
      children: [
        Column(
          children: [
            for (final (i, row) in rows.indexed)
              Tooltip(
                message: row.help ?? '',
                child: MergeSemantics(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: i == 0
                        ? null
                        : BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                    child: Row(
                      spacing: Space.md,
                      children: [
                        Expanded(
                          child: Text(
                            row.label,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          row.value,
                          style: row.warning
                              ? TextStyle(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The groups in one row where they fit, and otherwise two to a row, or one.
///
/// Never three and one: a row is as tall as its tallest group, so the fourth
/// alone would leave most of its own row empty.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.groups});

  final List<Widget> groups;

  /// The least a number and its unit are given.
  static const _least = 216.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final room = (constraints.maxWidth + Space.xl) ~/ (_least + Space.xl);
      final across = room >= groups.length ? groups.length : room.clamp(1, 2);
      return Column(
        spacing: Space.xl,
        children: [
          for (var i = 0; i < groups.length; i += across)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.xl,
              children: [
                for (var j = i; j < i + across; j++)
                  Expanded(
                    child: groups.elementAtOrNull(j) ?? const SizedBox(),
                  ),
              ],
            ),
        ],
      );
    },
  );
}
