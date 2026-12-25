import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/help_icon.dart';
import '../../../common/unsaved_edits.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../demand/application/demand_providers.dart';
import '../application/flow_data_source.dart';
import '../application/flow_providers.dart';
import '../application/open_step.dart';
import 'flow_pdf.dart';
import 'period_label.dart';

/// What the map is showing, one more step on it, and one way to get it out
/// (DESIGN.md §12.2).
///
/// **One choice where there were two.** `Part` only exists under
/// `FlowDataSource.singlePart`, so a source dropdown and a part dropdown were one
/// decision split across two controls. They are one list — the yardstick, the
/// mix, then the parts.
///
/// **Each says what it is in words.** The export was a picture of a page, and a
/// step could only be added from the map itself.
class FlowToolbar extends ConsumerWidget {
  const FlowToolbar({super.key, required this.study});

  final Study study;

  /// Half of Material's, so that the row is still one line in a longer language.
  static const _padding = EdgeInsets.symmetric(horizontal: Space.md);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final source = ref.watch(flowDataSourceSelectionProvider(study.id));
    final view = ref.watch(flowViewProvider(study.id)).value;

    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ShowingMenu(study: study, source: source),
        // How many pieces the boxes are costing (§7.6). Beside the part, because
        // it is the other half of "which order is this" — and absent under the
        // flow equivalent, whose dummy part is one piece by definition (§6.1) and
        // for which a lot size would be meaningless.
        if (source.isDemandPart)
          _BatchField(study: study, batch: view?.demandBatchSize ?? 1),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: _padding),
          onPressed: view == null
              ? null
              // At the end, which is where a flow is written from. Anywhere else
              // is on the link itself.
              : () => ref.read(openStepProvider(study.id).notifier).add(),
          icon: const Icon(Icons.add, size: 18),
          label: Text(l10n.flowAddStep),
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          ),
          onPressed: view == null ? null : () => _export(context, ref),
          child: Text(l10n.exportPdf),
        ),
      ],
    );
  }

  /// Prints the map, once a step with something typed in it is saved or put down:
  /// the page would have the figures from before it (§12.2).
  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (!await container.read(unsavedEditsProvider).mayLeave()) return;
    final view = await storedFlowView(container, study);
    if (view == null || !context.mounted) return;
    await exportFlowPdf(context, ref, view: view);
  }
}

/// How many pieces a box is costing (DESIGN.md §7.6).
///
/// **Shows the batch in force, whether or not anyone typed it.** It opens on the
/// one the selected part's orders actually use, so the map reconciles with a run
/// without being told to; typing over it is the lot-sizing experiment, and
/// emptying it hands the question back to the demand table.
class _BatchField extends ConsumerStatefulWidget {
  const _BatchField({required this.study, required this.batch});

  final Study study;

  /// What the map is using — the override if there is one, else the demand's.
  final int batch;

  @override
  ConsumerState<_BatchField> createState() => _BatchFieldState();
}

class _BatchFieldState extends ConsumerState<_BatchField> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.batch}',
  );

  @override
  void didUpdateWidget(_BatchField old) {
    super.didUpdateWidget(old);
    // Follows the demand when nothing has been typed — switching parts has to
    // move the number, or the field would show the last part's lot.
    final override = ref.read(flowBatchOverrideProvider(widget.study.id));
    if (override == null && _controller.text != '${widget.batch}') {
      _controller.text = '${widget.batch}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: 120,
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: l10n.demandBatchSize,
          isDense: true,
          suffixIcon: helpIcon(context, l10n.flowBatchHelp),
        ),
        onChanged: (text) {
          final value = int.tryParse(text.trim());
          ref
              .read(flowBatchOverrideProvider(widget.study.id).notifier)
              // Blank, or anything that is not a lot, hands the question back
              // to the demand table rather than freezing the map at one piece.
              .set(value != null && value >= 1 ? value : null);
        },
      ),
    );
  }
}

/// The source and the part, as the single choice they always were.
///
/// A part number is only meaningful under [FlowDataSource.singlePart], so
/// choosing one *is* choosing that source — which is why the two dropdowns
/// could be merged without inventing a state either of them could not express.
///
/// A menu on a button, not a `DropdownButton`: that is as wide as the longest
/// thing in its list whatever is chosen, and here it was half of the row.
class _ShowingMenu extends ConsumerWidget {
  const _ShowingMenu({required this.study, required this.source});

  final Study study;
  final FlowDataSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final parts =
        ref.watch(demandPartsProvider(study.id)).value ?? const <DemandPart>[];
    final chosen = ref.watch(selectedDemandPartProvider(study.id));
    // The view resolves "no choice made" to the first part; this has to show the
    // same one, or it would read as unset.
    final part = source == FlowDataSource.singlePart
        ? parts.where((p) => p.id == chosen).firstOrNull ?? parts.firstOrNull
        : null;

    void show(FlowDataSource source) => ref
        .read(flowDataSourceSelectionProvider(study.id).notifier)
        .select(source);

    return MenuAnchor(
      menuChildren: [
        _choice(
          flowDataSourceLabel(l10n, FlowDataSource.flowEquivalent),
          chosen: source == FlowDataSource.flowEquivalent,
          onPressed: () => show(FlowDataSource.flowEquivalent),
        ),
        // Offered but dead until there is demand to weight, so the shape of the
        // choice stays visible and the reason is in the tooltip rather than in a
        // support call.
        Tooltip(
          message: parts.isEmpty ? l10n.flowSourceNeedsDemand : '',
          child: _choice(
            flowDataSourceLabel(l10n, FlowDataSource.weightedVariants),
            chosen: source == FlowDataSource.weightedVariants,
            onPressed: parts.isEmpty
                ? null
                : () => show(FlowDataSource.weightedVariants),
          ),
        ),
        // The parts themselves, under a rule: they are the same kind of choice as
        // the two above and a different kind of thing.
        if (parts.isNotEmpty) const Divider(height: 1),
        for (final each in parts)
          _choice(
            each.partNumber,
            chosen: each.id == part?.id,
            onPressed: () {
              ref
                  .read(selectedDemandPartProvider(study.id).notifier)
                  .select(each.id);
              show(FlowDataSource.singlePart);
            },
          ),
      ],
      builder: (context, menu, _) => OutlinedButton(
        style: OutlinedButton.styleFrom(padding: FlowToolbar._padding),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.flowShowing,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                part?.partNumber ?? flowDataSourceLabel(l10n, source),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: Space.xs),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
  }

  static Widget _choice(
    String label, {
    required bool chosen,
    required VoidCallback? onPressed,
  }) => MenuItemButton(
    onPressed: onPressed,
    leadingIcon: Icon(
      Icons.check,
      size: 18,
      // Kept as a space where it is not, so the labels stay in one column.
      color: chosen ? null : Colors.transparent,
    ),
    child: Text(label),
  );
}
