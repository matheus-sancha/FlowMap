import 'package:material_ui/material_ui.dart';

import '../../../common/help_icon.dart';
import '../../../common/unit_labels.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../diagnostics/application/diagnostics.dart';
import '../application/flow_step_view.dart';
import 'step_dialog_fields.dart';
import 'step_draft.dart';

/// One step of the flow, new or existing: what it targets, the queue in front of
/// it, and what it costs there. Pops a [StepResult].
class StepDialog extends StatefulWidget {
  const StepDialog({
    super.key,
    required this.workcenters,
    required this.pools,
    this.queues = const {},
    this.existing,
  });

  final List<Workcenter> workcenters;
  final List<WorkcenterPool> pools;

  /// Every queue the project has, by target (§7.3).
  ///
  /// The whole map's worth rather than this step's, because the target picker
  /// above can be changed while the dialog is open and the queue section has to
  /// follow it — including onto a workcenter another study has already described.
  final Map<String, ProjectQueue> queues;

  final FlowStepView? existing;

  @override
  State<StepDialog> createState() => _StepDialogState();
}

class _StepDialogState extends State<StepDialog> {
  /// `wc:<id>` or `pool:<id>` — one control rather than two, because a step
  /// targets exactly one of them and two dropdowns would let a user pick both.
  late String? _target = _initialTarget();

  late final TextEditingController _setup = TextEditingController(
    text: widget.existing?.node.setupValue == null
        ? ''
        : _formatNumber(widget.existing!.node.setupValue!),
  );
  late TaktUnit _setupUnit =
      widget.existing?.node.setupUnit ?? TaktUnit.minutes;
  late final TextEditingController _teardown = TextEditingController(
    text: widget.existing?.node.teardownValue == null
        ? ''
        : _formatNumber(widget.existing!.node.teardownValue!),
  );
  late TaktUnit _teardownUnit =
      widget.existing?.node.teardownUnit ?? TaktUnit.minutes;
  late final TextEditingController _samePart = TextEditingController(
    text: widget.existing?.node.samePartPercent == null
        ? ''
        : _formatNumber(widget.existing!.node.samePartPercent!),
  );
  late final TextEditingController _equivalent = TextEditingController(
    text: widget.existing?.node.equivalentValue == null
        ? ''
        : _formatNumber(widget.existing!.node.equivalentValue!),
  );
  late TaktUnit _equivalentUnit =
      widget.existing?.node.equivalentUnit ?? TaktUnit.hours;

  /// §7.7.4's pin, held as the positive question the checkbox asks. Null in
  /// storage means off, so a step that has never been asked reads as on.
  late bool _rebalances = !(widget.existing?.node.balanceDisabled ?? false);
  late final TextEditingController _notes = TextEditingController(
    text: widget.existing?.node.notes ?? '',
  );

  // --- the queue in front of this step (§7.3) ------------------------------
  //
  // Loaded from whatever the target picker is on, and reloaded whenever it
  // moves, so the heading and the row that Save writes are always the same
  // workcenter. The controllers are rebuilt in place rather than recreated: a
  // `TextEditingController` outlives the value it is showing.
  final TextEditingController _queueCapacity = TextEditingController();
  final TextEditingController _stockQuantity = TextEditingController();
  final TextEditingController _stockWait = TextEditingController();
  QueueTypeChoice _queueType = QueueTypeChoice.queue;
  InventoryMode _stockMode = InventoryMode.quantity;
  DurationUnit _stockUnit = DurationUnit.hours;

  /// What the queue section held when it was last loaded from a target.
  ///
  /// Compared on save so an untouched queue is not written at all — see
  /// `flow_node_editor.dart` for why a shared row must not be rewritten by a
  /// label edit.
  QueueDraft? _loadedQueue;

  static String _formatNumber(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';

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
  /// A step with neither half shows five fields, exactly as it did before —
  /// which is what "optional for the user" has to mean on a dialog that already
  /// scrolls at the app's 700 px minimum height.
  bool get _hasChangeover => _setupValue != null || _teardownValue != null;

  String? _initialTarget() {
    final node = widget.existing?.node;
    if (node == null) return null;
    if (node.workcenterId != null) return 'wc:${node.workcenterId}';
    if (node.poolId != null) return 'pool:${node.poolId}';
    return null;
  }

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
    return id;
  }

  @override
  void initState() {
    super.initState();
    _loadQueue();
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
  /// than a wrong message: the button greys out and the dialog does not say why.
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

  @override
  void dispose() {
    _setup.dispose();
    _teardown.dispose();
    _samePart.dispose();
    _equivalent.dispose();
    _notes.dispose();
    _queueCapacity.dispose();
    _stockQuantity.dispose();
    _stockWait.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(
        widget.existing == null ? l10n.flowInsertStep : l10n.flowStep,
      ),
      // Scrolls because the dialog can outgrow a short window: the app's
      // minimum height is 700, and helper text wraps to three lines.
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String?>(
                elevation: 0,
                initialValue: _target,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.flowStepTarget,
                  suffixIcon: helpIcon(context, l10n.flowStepTargetHelp),
                ),
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.valueNone)),
                  for (final workcenter in widget.workcenters)
                    DropdownMenuItem(
                      value: 'wc:${workcenter.id}',
                      child: Text(workcenter.name),
                    ),
                  for (final pool in widget.pools)
                    DropdownMenuItem(
                      value: 'pool:${pool.id}',
                      child: Text('${pool.name} (${l10n.workcenterPool})'),
                    ),
                ],
                // **The queue section follows this picker.** Repointing a step
                // from CLD-11 to CLD-07 means the fields on screen describe a
                // workcenter the step no longer feeds, so they are reloaded from
                // the new target — including from a row another study has
                // already configured, which is then shown rather than
                // overwritten. What the heading names is what Save writes.
                onChanged: (value) => setState(() {
                  _target = value;
                  _loadQueue();
                }),
              ),
              const SizedBox(height: 12),
              // **No Label field** (#5, v27). What this step *is* was the
              // workcenter above; what it costs is below. The caption in between
              // let a box be called something its workcenter was not, and was only
              // ever used to shorten a target name that did not fit.
              ValueAndUnit(
                controller: _equivalent,
                unit: _equivalentUnit,
                label: l10n.stepEquivalentTime,
                hint: l10n.stepEquivalentFollowsTakt,
                // `days` here is this workcenter's productive day, exactly as for
                // takt — so `1 day` equals one takt-day, and the same is true of
                // the two fields below (§6.1.1, §17.4). A definition a wrong
                // answer depends on, so it keeps an affordance rather than being
                // deleted with the rest of the helper text.
                help: l10n.stepEquivalentHelp,
                invalid: _equivalentInvalid,
                onChanged: () => setState(() {}),
                onUnitChanged: (unit) => setState(() => _equivalentUnit = unit),
              ),
              const SizedBox(height: 8),
              // §7.7.4. **Always here, greyed with a reason where it cannot
              // apply** — the field asked for this switch after an evening
              // spent unable to find out why a workcenter was not being
              // rebalanced, and the three reasons are all things the app knows.
              // Hiding it (§2.1's rule for the same-part percentage) would
              // protect the dialog's height and leave all three silent.
              RebalanceField(
                value: _rebalances,
                standing: widget.existing?.standing,
                workcenterName: _targetName,
                typeName: widget.existing?.typeName,
                filled: widget.existing?.processTime,
                capacity: widget.existing?.equivalentProcessTime,
                rework: widget.existing?.dataSource.isDemandPart ?? false
                    ? widget.existing?.rework
                    : null,
                onChanged: (value) => setState(() => _rebalances = value),
              ),
              const SizedBox(height: 16),
              FieldGroup(label: l10n.stepChangeover),
              const SizedBox(height: 8),
              ValueAndUnit(
                controller: _setup,
                unit: _setupUnit,
                label: l10n.stepSetup,
                help: l10n.stepSetupHelp,
                invalid: _invalid(_setup),
                onChanged: () => setState(() {}),
                onUnitChanged: (unit) => setState(() => _setupUnit = unit),
              ),
              const SizedBox(height: 12),
              ValueAndUnit(
                controller: _teardown,
                unit: _teardownUnit,
                label: l10n.stepTeardown,
                help: l10n.stepTeardownHelp,
                invalid: _invalid(_teardown),
                onChanged: () => setState(() {}),
                onUnitChanged: (unit) => setState(() => _teardownUnit = unit),
              ),
              // Revealed rather than always shown: it modifies a changeover, and
              // a step with neither half has nothing for it to modify.
              if (_hasChangeover) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _samePart,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.stepSamePart,
                    suffixText: '%',
                    suffixIcon: helpIcon(context, l10n.stepSamePartHelp),
                    errorText: _samePartInvalid ? l10n.validationNumber : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              // --- the queue in front of this step (§7.3) ---
              //
              // Only on a bound step: there is no floor space in front of a step
              // that names no workcenter, and nothing to key a row by.
              if (_targetId != null) ...[
                const SizedBox(height: 16),
                // **Headed by the caption the map will draw** (#5, v27), so the
                // dialog and the box cannot disagree about what this queue is
                // called — and so choosing a type visibly renames it.
                FieldGroup(
                  label: flowQueueCaption(
                    queueTypeShortLabel(l10n, _queueType.rule),
                    _targetName,
                  ),
                ),
                const SizedBox(height: 4),
                // **Said, not left to be discovered.** One queue per workcenter is
                // the whole correction §7.3 made, and a planner editing this
                // from inside one study has to know the other study's orders
                // stand in the same line.
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.flowQueueShared(_targetName),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                QueueTypeField(
                  value: _queueType,
                  onChanged: (type) => setState(() => _queueType = type),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _queueCapacity,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.laneCapacity,
                    suffixIcon: helpIcon(context, l10n.laneCapacityHelp),
                    // **Zero really is refused here**, and this is the one
                    // field where it is: a queue that holds nothing would stop
                    // the line for good, and is far more likely to be a typo
                    // than an intention (§5.5). Blank is unlimited. So the
                    // message says what is wrong rather than claiming a field
                    // nobody has to fill in is required.
                    errorText: _queueCapacityInvalid
                        ? l10n.validationAboveZero
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                // **One section, not two** (#5, v27). The discipline and the
                // stock were never two rows — `project_queues` has held both
                // since v19 — and a second heading was what made them look like
                // two things. §16.16's correction survives untouched: an
                // observation must not be read as a rule, and it lives in this
                // label and the help text on the fields, which is where it was
                // actually put.
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.flowQueueStock,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<InventoryMode>(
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
                  onSelectionChanged: (s) =>
                      setState(() => _stockMode = s.first),
                ),
                const SizedBox(height: 12),
                if (_stockMode == InventoryMode.quantity)
                  TextField(
                    controller: _stockQuantity,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.inventoryPieces,
                      // How a pile becomes days of stock (§5.5).
                      suffixIcon: helpIcon(context, l10n.inventoryPiecesHelp),
                    ),
                    onChanged: (_) => setState(() {}),
                  )
                else ...[
                  ValueAndUnitDuration(
                    controller: _stockWait,
                    unit: _stockUnit,
                    label: l10n.inventoryWait,
                    // A day here is 24 h — §12.7's own `days` case, and the
                    // reason that rule refuses to delete this class of text.
                    // The working-time switch the inventory node carried has
                    // not come across: `project_queues` stores no such flag,
                    // and §5.5 leaves a genuine process delay open rather than
                    // inventing the column inside a re-model.
                    help: l10n.inventoryWaitHelp,
                    invalid: _stockInvalid,
                    onChanged: () => setState(() {}),
                    onUnitChanged: _changeStockUnit,
                  ),
                ],
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.flowNodeNotes,
                  alignLabelWithHint: true,
                ),
              ),
              if (widget.existing != null) ...[
                const Divider(height: 24),
                const _NodeActionsRow(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed:
              _equivalentInvalid ||
                  _invalid(_setup) ||
                  _invalid(_teardown) ||
                  _samePartInvalid ||
                  _queueCapacityInvalid ||
                  _stockInvalid
              ? null
              : () {
                  final notes = _notes.text.trim();
                  final equivalent = _equivalentValue;
                  final queue = _targetId == null ? null : _queueDraft();
                  // **A write that decides to do nothing leaves no trace**,
                  // and this one decides on a comparison the reader cannot
                  // see. The field reported typing a lane capacity and saving,
                  // and the step row moved while the queue row did not — which
                  // is exactly what this branch does and exactly what nothing
                  // recorded. One line either way, so the next report arrives
                  // with its own answer.
                  Diag.event(
                    'queue.save',
                    queue == null
                        ? 'no target'
                        : queue == _loadedQueue
                        ? 'unchanged, not written '
                              '(capacity ${_loadedQueue?.capacity})'
                        : 'writing capacity ${_loadedQueue?.capacity} '
                              '-> ${queue.capacity}, rule ${queue.rule?.name}',
                  );
                  Navigator.of(context).pop(
                    StepDraft(
                      workcenterId: _target?.startsWith('wc:') ?? false
                          ? _target!.substring(3)
                          : null,
                      poolId: _target?.startsWith('pool:') ?? false
                          ? _target!.substring(5)
                          : null,
                      setupValue: _setupValue,
                      // The unit is meaningless without a value, and storing one
                      // beside a null would leave a figure nobody typed.
                      setupUnit: _setupValue == null ? null : _setupUnit,
                      teardownValue: _teardownValue,
                      teardownUnit: _teardownValue == null
                          ? null
                          : _teardownUnit,
                      // Discarded with the changeover it modified, so a step
                      // cleared of both halves does not keep a percentage that
                      // now applies to nothing.
                      samePartPercent: _hasChangeover ? _samePartValue : null,
                      // Stored as the negative so null reads as on (§7.7.4),
                      // and written as null rather than `false` when it is on
                      // so an untouched step keeps the blank it has always had.
                      balanceDisabled: _rebalances ? null : true,
                      equivalentValue: equivalent,
                      // The unit is meaningless without a value, so it is only
                      // stored alongside one.
                      equivalentUnit: equivalent == null
                          ? null
                          : _equivalentUnit,
                      // Emptying the box clears the note rather than storing a
                      // blank one, so "no findings here" and "a finding that
                      // happens to be empty" stay the same thing.
                      notes: notes.isEmpty ? null : notes,
                      // Null unless a queue field moved. The caller writes
                      // nothing then, so a target nobody has described keeps no
                      // row and one study cannot revert another's by saving a
                      // label (§7.3, §12.6).
                      queue: queue == _loadedQueue ? null : queue,
                    ),
                  );
                },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Move and delete, for a node that already exists.
///
/// Lives in the dialog's *content*, not its `actions`. `AlertDialog` lays
/// actions out in an `OverflowBar`, so a `Spacer` there — which is a `Flexible`
/// — throws `_OverflowBarParentData is not a subtype of FlexParentData` on
/// mount and leaves a blank grey dialog. Content is a Column; a Row inside it
/// can space things however it likes.
class _NodeActionsRow extends StatelessWidget {
  const _NodeActionsRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: l10n.flowMoveLeft,
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(const MoveNode(-1)),
        ),
        IconButton(
          tooltip: l10n.flowMoveRight,
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(const MoveNode(1)),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(const DeleteNode()),
          icon: const Icon(Icons.delete_outline),
          label: Text(l10n.actionDelete),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }
}
