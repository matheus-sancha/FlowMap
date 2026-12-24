import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/help_icon.dart';
import '../../../common/period_varies_caption.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../demand/application/demand_providers.dart';
import '../application/flow_data_source.dart';
import '../application/flow_providers.dart';
import 'flow_pdf.dart';
import 'period_label.dart';

/// What the map is showing, and one way to get it out (DESIGN.md §12.1).
///
/// **Two controls, from eight.** The period stepper and its granularity moved
/// to the header, where one control serves the whole workspace instead of a
/// copy per tab. What is left were never two choices: `Part` only exists under
/// `FlowDataSource.singlePart`, so a source dropdown and a part dropdown were
/// one decision split across two controls with a label in front of each. They
/// are one list now — the yardstick, the mix, then the parts — and a dropdown
/// reading `Weighted mix` does not need the words `Data source` beside it.
class FlowToolbar extends ConsumerWidget {
  const FlowToolbar({super.key, required this.study});

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final source = ref.watch(flowDataSourceSelectionProvider(study.id));
    final view = ref.watch(flowViewProvider(study.id)).value;
    final parts =
        ref.watch(demandPartsProvider(study.id)).value ?? const <DemandPart>[];
    // The view resolves "no choice made" to the first part; the picker has to
    // show the same one, or it would read as unset.
    final selectedPart =
        parts
            .where(
              (p) => p.id == ref.watch(selectedDemandPartProvider(study.id)),
            )
            .firstOrNull
            ?.id ??
        parts.firstOrNull?.id;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // **More than one line when one is too narrow**, which is what the
          // sidebar leaves of a small window at 150 %, and sooner in a longer
          // language or beside a batch (§12.1). The export keeps its corner.
          Expanded(
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.flowShowing,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                _ShowingPicker(
                  study: study,
                  source: source,
                  parts: parts,
                  selectedPart: selectedPart,
                ),
                // How many pieces the boxes are costing (§7.6). Beside the part,
                // because it is the other half of "which order is this" — and
                // absent under the flow equivalent, whose dummy part is one piece
                // by definition (§6.1) and for which a lot size would be
                // meaningless.
                if (source.isDemandPart)
                  _BatchField(study: study, batch: view?.demandBatchSize ?? 1),
                // The schedule varies inside the period the map is drawn for, so
                // the figures are one moment of several (§4.2). A takt change
                // reads in words (§7.7.3); a staffing-only change keeps the icon.
                // A caption longer than a whole line ellipsises rather than
                // overflowing.
                if (view != null &&
                    (view.taktChange != null || view.scheduleVariesInPeriod))
                  PeriodVariesCaption(
                    taktChange: view.taktChange,
                    scheduleVaries: view.scheduleVariesInPeriod,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.exportPdf,
            onPressed: view == null
                ? null
                : () => exportFlowPdf(context, ref, view: view),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
    );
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
class _ShowingPicker extends ConsumerWidget {
  const _ShowingPicker({
    required this.study,
    required this.source,
    required this.parts,
    required this.selectedPart,
  });

  final Study study;
  final FlowDataSource source;
  final List<DemandPart> parts;
  final String? selectedPart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // A part is identified by `part:<id>`, so one dropdown can hold two kinds
    // of choice without a sentinel that could collide with a real id.
    final value = source == FlowDataSource.singlePart && selectedPart != null
        ? 'part:$selectedPart'
        : source.name;

    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        elevation: 0,
        value: value,
        onChanged: (choice) {
          if (choice == null) return;
          if (choice.startsWith('part:')) {
            ref
                .read(selectedDemandPartProvider(study.id).notifier)
                .select(choice.substring(5));
            ref
                .read(flowDataSourceSelectionProvider(study.id).notifier)
                .select(FlowDataSource.singlePart);
            return;
          }
          ref
              .read(flowDataSourceSelectionProvider(study.id).notifier)
              .select(FlowDataSource.values.byName(choice));
        },
        items: [
          DropdownMenuItem(
            value: FlowDataSource.flowEquivalent.name,
            child: Text(
              flowDataSourceLabel(l10n, FlowDataSource.flowEquivalent),
            ),
          ),
          DropdownMenuItem(
            value: FlowDataSource.weightedVariants.name,
            // Offered but dead until there is demand to weight, so the shape of
            // the choice stays visible and the reason is in the tooltip rather
            // than in a support call.
            enabled: parts.isNotEmpty,
            child: Tooltip(
              message: parts.isEmpty ? l10n.flowSourceNeedsDemand : '',
              child: Text(
                flowDataSourceLabel(l10n, FlowDataSource.weightedVariants),
              ),
            ),
          ),
          // The parts themselves, under a rule: they are the same kind of
          // choice as the two above and a different kind of thing.
          if (parts.isNotEmpty)
            const DropdownMenuItem(enabled: false, child: Divider(height: 1)),
          for (final part in parts)
            DropdownMenuItem(
              value: 'part:${part.id}',
              child: Text(part.partNumber),
            ),
        ],
      ),
    );
  }
}
