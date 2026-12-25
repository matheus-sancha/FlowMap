import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/tokens.dart';
import '../../../common/help_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_filter.dart';
import '../application/run_filter_options.dart';
import '../application/simulation_providers.dart';

/// What the run on screen is narrowed to, in words, the button that opens every
/// filter there is, and the way back to the whole run (DESIGN.md §12.1).
class RunFilterControl extends StatefulWidget {
  const RunFilterControl({
    super.key,
    required this.run,
    required this.filter,
    required this.studies,
    required this.cells,
    required this.lines,
    required this.projects,
    required this.parts,
    required this.orders,
    required this.types,
    required this.workcenters,
    required this.period,
    required this.onChanged,
    required this.onClear,
    required this.onOrders,
    required this.onPeriod,
  });

  final StoredRun run;

  /// What is already narrowed, so each picker can offer what would still
  /// narrow further (§7.6).
  final RunFilter filter;

  final Set<String> studies;
  final Set<String> cells;
  final Set<String> lines;
  final Set<String> projects;
  final Set<String> parts;
  final Set<int> orders;
  final Set<String> types;
  final Set<String> workcenters;
  final DateTimeRange? period;
  final VoidCallback onChanged;
  final VoidCallback onClear;
  final ValueChanged<Set<int>> onOrders;
  final ValueChanged<DateTimeRange?> onPeriod;

  @override
  State<RunFilterControl> createState() => _RunFilterControlState();
}

class _RunFilterControlState extends State<RunFilterControl> {
  /// As much of the active filters as is said beside the button. The rest is in
  /// its tooltip.
  static const _summaryWidth = 280.0;

  final _panel = OverlayPortalController();
  final _button = FocusNode();
  final _fields = FocusScopeNode();

  /// Takes the focus into the panel by hand, once the panel is there:
  /// `autofocus` gives way to whatever has it already, and after Enter on the
  /// button that is the button.
  void _open() {
    _panel.show();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel.isShowing) _fields.requestFocus();
    });
  }

  @override
  void dispose() {
    _button.dispose();
    _fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final summary = runFilterSummary(
      l10n,
      widget.run,
      widget.filter,
      Localizations.localeOf(context).toString(),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _summaryWidth),
            child: Tooltip(
              message: summary.qualified,
              child: Text(
                summary.words,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        OverlayPortal.overlayChildLayoutBuilder(
          controller: _panel,
          overlayChildBuilder: (context, button) => _FilterPanel(
            under: MatrixUtils.transformRect(
              button.childPaintTransform,
              Offset.zero & button.childSize,
            ),
            within: button.overlaySize,
            focus: _fields,
            onDismiss: _panel.hide,
            onEscape: () {
              _panel.hide();
              _button.requestFocus();
            },
            child: _FilterFields(filters: widget),
          ),
          child: OutlinedButton.icon(
            focusNode: _button,
            onPressed: _open,
            icon: const Icon(Icons.filter_list, size: 18),
            label: Text(l10n.simFilter),
          ),
        ),
        if (!widget.filter.isWholeRun)
          TextButton(
            onPressed: widget.onClear,
            child: Text(l10n.simFilterReset),
          ),
      ],
    );
  }
}

/// What [filter] leaves of [run], in words: the name of what is chosen where one
/// thing is, and how many where several are.
///
/// A study goes by its bare name in `words`, and with its cell and line (#29) in
/// `qualified`: they are two thirds of its length, and would leave no room for
/// what else is filtered.
({String words, String qualified}) runFilterSummary(
  AppLocalizations l10n,
  StoredRun run,
  RunFilter filter,
  String locale,
) {
  if (filter.isWholeRun) {
    return (words: l10n.simFilterNothing, qualified: l10n.simFilterNothing);
  }

  // Unfiltered, so that every choice has its name here whatever the others are.
  final names = runFilterOptions(run, const RunFilter());
  String? chosen(String label, Set<String> ids, Map<String, String> names) =>
      switch (ids.length) {
        0 => null,
        1 => names[ids.single] ?? ids.single,
        final count => '$label: $count',
      };

  String withStudies(Map<String, String> studies) => [
    ?chosen(l10n.simFilterStudies, filter.studyIds, studies),
    ?chosen(l10n.simFilterCells, filter.cellIds, names.cells),
    ?chosen(l10n.simFilterLines, filter.lineIds, names.lines),
    ?chosen(l10n.occupationType, filter.typeIds, names.types),
    ?chosen(l10n.occupationWorkcenter, filter.workcenterIds, names.workcenters),
    ?chosen(l10n.simFilterProjects, filter.customerProjects, {
      ...names.projects,
      RunFilter.noProject: l10n.simFilterNoProject,
    }),
    ?chosen(l10n.simFilterParts, filter.partNumbers, names.parts),
    if (filter.orderNumbers.isNotEmpty)
      '${l10n.simFilterOrders}: '
          '${(filter.orderNumbers.toList()..sort()).join(', ')}',
    if ((filter.from, filter.to) case (final from?, final to?))
      // Not `yMMM`, which is `jul. de 2025` in Portuguese and as long as a study.
      _monthSpan(DateFormat('MMM y', locale), from, to),
  ].join(', ');

  return (
    words: withStudies({
      for (final study in run.studies) study.studyId: study.name,
    }),
    qualified: withStudies(names.studies),
  );
}

String _monthSpan(DateFormat month, DateTime from, DateTime to) =>
    '${month.format(from)} → ${month.format(to)}';

/// The filters, floating under the button that opened them.
///
/// **Behind it lies a barrier and not a tap region.** The pickers in here open
/// menus and the months open a calendar, all of them outside the panel's own
/// edges, and a tap in one of those must not close what it was opened from.
class _FilterPanel extends StatelessWidget {
  const _FilterPanel({
    required this.under,
    required this.within,
    required this.focus,
    required this.onDismiss,
    required this.onEscape,
    required this.child,
  });

  static const _width = 480.0;

  /// The button, in a space of the size [within].
  final Rect under;
  final Size within;
  final FocusScopeNode focus;
  final VoidCallback onDismiss;
  final VoidCallback onEscape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = math.min(_width, within.width - Space.sm * 2);
    final top = under.bottom + Space.xs;

    return Stack(
      children: [
        ModalBarrier(
          onDismiss: onDismiss,
          semanticsLabel: MaterialLocalizations.of(
            context,
          ).modalBarrierDismissLabel,
        ),
        Positioned(
          top: top,
          left: math.max(Space.sm, under.right - width),
          width: width,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(0, within.height - top - Space.sm),
            ),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): onEscape,
              },
              child: FocusScope(
                node: focus,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Motion.base,
                  curve: Motion.curve,
                  builder: (context, opacity, child) =>
                      Opacity(opacity: opacity, child: child),
                  child: Material(
                    key: runFilterPanelKey,
                    color: scheme.surfaceContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: const BorderRadius.all(
                        Radius.circular(Radii.md),
                      ),
                      side: BorderSide(color: scheme.outlineVariant),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(Space.lg),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

@visibleForTesting
const runFilterPanelKey = ValueKey('run-filters');

/// Every filter over a run, two to a row.
class _FilterFields extends StatelessWidget {
  const _FilterFields({required this.filters});

  final RunFilterControl filters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final RunFilterControl(:run, :filter, :onChanged) = filters;

    // **Every picker offers what could still narrow what is on screen** (§7.6),
    // computed from the run rather than from the plant. Two complaints from the
    // field are one rule: the Cells and Lines menus used to list every cell and
    // line in the *plant*, most of which no study had ever used, and choosing a
    // study left the Part numbers menu offering parts that study never makes.
    //
    // `studiesProvider` and `plantLinesProvider` are no longer read here at all.
    // §7.10 puts each study's cell and line on the run precisely so a filter
    // survives the plant being re-organised, and the run's studies are by
    // definition the ones that have a simulation.
    final options = runFilterOptions(run, filter);

    // The sentinel keeps its key and takes its label here, so it reads in the
    // reader's language and sorts to the top rather than under whatever `(no
    // project)` is called in Portuguese.
    final projectOptions = <String, String>{
      if (options.projects.containsKey(RunFilter.noProject))
        RunFilter.noProject: l10n.simFilterNoProject,
      for (final entry in options.projects.entries)
        if (entry.key != RunFilter.noProject) entry.key: entry.value,
    };

    Widget picker(
      String label,
      Map<String, String> options,
      Set<String> selected,
    ) => _MultiPicker(
      label: label,
      options: options,
      selected: selected,
      onChanged: onChanged,
    );

    final fields = [
      picker(l10n.simFilterStudies, options.studies, filters.studies),
      // **A cell or line filter is a study filter one level up** (§7.10):
      // workcenters belong to a plant, not to a cell, so these narrow which
      // studies are in view and the workcenters follow from them.
      picker(l10n.simFilterCells, options.cells, filters.cells),
      picker(l10n.simFilterLines, options.lines, filters.lines),
      // **#9's two, beside the other structural filters** — these choose the
      // workcenter set, so demand and capacity move together and a cell still
      // reads everyone's demand over that workcenter's full capacity. Next to
      // Cells and Lines rather than next to §7.5's three, because what a filter
      // *does* is the thing worth grouping by: these narrow the plant, the
      // three after them narrow the orders.
      picker(l10n.occupationType, options.types, filters.types),
      picker(
        l10n.occupationWorkcenter,
        options.workcenters,
        filters.workcenters,
      ),
      // §7.5's three, after the plant's and before the period, so the panel
      // reads from what the plant *is* to what this run put through it.
      picker(l10n.simFilterProjects, projectOptions, filters.projects),
      picker(l10n.simFilterParts, options.parts, filters.parts),
      // **Typed rather than picked.** A 190-order run would make a menu of 190
      // entries, which is a list to scroll rather than a filter to use — and a
      // planner reaching for an order number already knows the number.
      _OrderNumberField(
        values: filters.orders,
        // How many studies the *other* filters leave in view, so the warning
        // counts what a number would actually match.
        studiesInView: options.studiesInView,
        onChanged: filters.onOrders,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: Space.md,
      children: [
        for (var i = 0; i < fields.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.md,
            children: [
              Expanded(child: fields[i]),
              Expanded(child: fields[i + 1]),
            ],
          ),
        _PeriodSlicer(
          months: runMonths(run),
          period: filters.period,
          onChanged: filters.onPeriod,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: filter.isWholeRun ? null : filters.onClear,
            icon: const Icon(Icons.clear, size: 18),
            label: Text(l10n.simFilterClear),
          ),
        ),
      ],
    );
  }
}

/// A dropdown of checkboxes, showing how many are chosen.
///
/// A `DropdownButton` cannot hold a multiple selection, and a row of chips per
/// study would be wider than the panel on a plant with a dozen of them.
///
/// **No `StatefulBuilder` around the items, and that was the bug.** Each item
/// was wrapped in one so the tick could repaint itself before the parent
/// rebuilt. But `CheckboxMenuButton` closes the menu when it is activated,
/// which disposes that builder — and `State.setState` asserts it is still
/// mounted *before* it runs the callback it was given. So the line that added
/// the study to the set never ran, and the `onChanged()` after it never ran
/// either. The filter did nothing at all, in every build since it shipped,
/// while the picker's own label counted the selection correctly enough to look
/// like it was working.
///
/// The selection is the parent's state, so the parent's rebuild is what should
/// repaint the tick. There was never a second piece of state to keep in step.
class _MultiPicker extends StatelessWidget {
  const _MultiPicker({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final Map<String, String> options;
  final Set<String> selected;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      menuChildren: [
        for (final entry in options.entries)
          CheckboxMenuButton(
            // **The menu stays open**, so several studies can be ticked in one
            // visit rather than one reopening per choice. Not what fixed the
            // bug above — removing the builder is — but it is why the builder
            // looked necessary in the first place.
            closeOnActivate: false,
            value: selected.contains(entry.key),
            onChanged: (checked) {
              if (checked ?? false) {
                selected.add(entry.key);
              } else {
                selected.remove(entry.key);
              }
              onChanged();
            },
            child: Text(entry.value),
          ),
      ],
      builder: (context, controller, _) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        child: Row(
          children: [
            Expanded(
              // Empty means every one of them, which is what the whole run is —
              // so the button says `all` rather than `0`.
              child: Text(
                selected.isEmpty
                    ? '$label · ${l10n.simFilterAll}'
                    : '$label · ${selected.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}

/// The order-number field, which is the one filter control a test cannot reach
/// by its label — the others are buttons carrying their own text.
@visibleForTesting
const orderFilterFieldKey = ValueKey('filter-order-numbers');

/// The order-number filter (§7.5), typed rather than picked.
///
/// A 190-order run would make a menu of 190 entries, which is a list to scroll
/// rather than a filter to use — and a planner reaching for an order number
/// already knows the number. Commas or spaces separate several.
///
/// **It says that a number is not unique.** An order number is a position in
/// *one* study's release sequence, so with two studies in view `5` selects order
/// five of each — every 190-order run in the live database has each number
/// twice. Narrowing to one is what the Studies filter beside it is for, and the
/// field says so rather than letting the reader assume it found one thing.
class _OrderNumberField extends StatefulWidget {
  const _OrderNumberField({
    required this.values,
    required this.studiesInView,
    required this.onChanged,
  });

  final Set<int> values;

  /// How many studies the rest of the filter leaves in view, which is how many
  /// orders one number names.
  final int studiesInView;

  final ValueChanged<Set<int>> onChanged;

  @override
  State<_OrderNumberField> createState() => _OrderNumberFieldState();
}

class _OrderNumberFieldState extends State<_OrderNumberField> {
  late final _controller = TextEditingController(text: _format(widget.values));

  static String _format(Set<int> values) =>
      (values.toList()..sort()).join(', ');

  /// **Anything that is not a positive number is dropped, not refused.** The
  /// field narrows a view rather than writing a row, so §9.2's "forgiving is not
  /// guessing" applies at its most forgiving end: a half-typed `5,` means five
  /// while the comma is being typed, and stopping to complain about it would
  /// fight the reader mid-keystroke.
  static Set<int> _parse(String text) => {
    for (final piece in text.split(RegExp(r'[,;\s]+')))
      if (int.tryParse(piece.trim()) case final n? when n > 0) n,
  };

  @override
  void didUpdateWidget(_OrderNumberField old) {
    super.didUpdateWidget(old);
    // Cleared from outside — the Clear button — rather than by typing.
    if (widget.values.isEmpty && _parse(_controller.text).isNotEmpty) {
      _controller.clear();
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
    final ambiguous = widget.values.isNotEmpty && widget.studiesInView > 1;

    return TextField(
      key: orderFilterFieldKey,
      controller: _controller,
      decoration: InputDecoration(
        isDense: true,
        labelText: l10n.simFilterOrders,
        hintText: l10n.simFilterOrdersHint,
        // Said only while it is true, which is the rule the Gantt's floored-bar
        // note already follows: a permanent caveat is one a reader stops
        // seeing.
        helperText: ambiguous
            ? l10n.simFilterOrdersEachStudy(widget.studiesInView)
            : null,
        helperMaxLines: 3,
        suffixIcon: widget.values.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear, size: 16),
                onPressed: () {
                  _controller.clear();
                  widget.onChanged(const {});
                },
              ),
      ),
      keyboardType: TextInputType.number,
      onChanged: (text) => widget.onChanged(_parse(text)),
    );
  }
}

/// The period slicer: a range over the run's own months (#17).
///
/// **It replaced `showDateRangePicker`, and the reason is a defect.** The modal
/// picked *days* while the button beside it printed only year and month, so
/// choosing 15 January to 20 February read back as `2026-01 → 2026-02` — a
/// control accepting precision it never showed. Snapping to whole months makes
/// the control say exactly what it takes, and it is the resolution every
/// surface downstream buckets by in any case.
///
/// **The stops are the run's own months**, from [runMonths], so a range outside
/// the run cannot be expressed and the empty slice this filter used to be able
/// to produce is now unreachable. Other filters can still empty a run; this one
/// cannot, which is why `occupationUngraphable` keeps meaning what it says —
/// *this run predates v25* — rather than acquiring a second meaning.
///
/// _Rejected: day resolution over the span._ ~450 stops in a filter panel is a
/// pixel a day, so no one lands on a date by dragging and the label would have
/// to become the real control.
/// _Rejected: a sparkline of orders per month behind the track._ It reads well
/// and it is a chart in a filter panel — a new painter, nothing in the suite
/// renders a pixel, and it would land unverified.
class _PeriodSlicer extends StatelessWidget {
  const _PeriodSlicer({
    required this.months,
    required this.period,
    required this.onChanged,
  });

  /// Ascending, one entry per month the run holds anything for.
  final List<DateTime> months;
  final DateTimeRange? period;
  final ValueChanged<DateTimeRange?> onChanged;

  /// The last instant of [month], so `to` includes the whole of it.
  static DateTime _endOf(DateTime month) =>
      DateTime(month.year, month.month + 1, 0, 23, 59, 59);

  int _indexFor(DateTime date, {required int fallback}) {
    final key = DateTime(date.year, date.month);
    final at = months.indexWhere((m) => !m.isBefore(key));
    if (at < 0) return fallback;
    return at;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    // **A run with one month has no range to drag**, and `RangeSlider` asserts
    // on min == max. Nothing is lost by omitting it: the only range a one-month
    // run can express is the one it already has.
    if (months.length < 2) return const SizedBox.shrink();

    final last = months.length - 1;
    final start = period == null ? 0 : _indexFor(period!.start, fallback: 0);
    final end = period == null ? last : _indexFor(period!.end, fallback: last);
    final values = RangeValues(
      start.clamp(0, last).toDouble(),
      end.clamp(0, last).toDouble(),
    );
    final whole = values.start == 0 && values.end == last;
    final format = DateFormat.yMMM(Localizations.localeOf(context).toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The one thing about this filter a reader has to know, and it cannot be
        // guessed from the control: it selects by **need date**, which is the
        // only one of an order's dates that is never null — so an order the run
        // never completed still appears in its period rather than vanishing.
        namedHelp(
          context,
          whole
              ? '${l10n.simFilterPeriod} · ${l10n.simFilterAll}'
              : _monthSpan(
                  format,
                  months[values.start.round()],
                  months[values.end.round()],
                ),
          l10n.simFilterPeriodHelp,
          style: theme.textTheme.bodySmall,
        ),
        RangeSlider(
          values: values,
          min: 0,
          max: last.toDouble(),
          divisions: last,
          labels: RangeLabels(
            format.format(months[values.start.round()]),
            format.format(months[values.end.round()]),
          ),
          onChanged: (next) {
            final lo = next.start.round();
            final hi = next.end.round();
            // The whole span is *no filter*, not a filter that happens to match
            // everything — so `isWholeRun` stays true and every surface that
            // asks whether anything narrowed keeps its answer (§12.1).
            if (lo == 0 && hi == last) return onChanged(null);
            onChanged(
              DateTimeRange(start: months[lo], end: _endOf(months[hi])),
            );
          },
        ),
        // **Two selections under the track, and the track follows them.** The
        // slider is a good way to sweep and a poor way to land: a run's span
        // became 36 stops when capacity started following the schedule, about
        // eleven pixels a month. The fields are how you name a month; the slider
        // is how you feel where it sits.
        Row(
          spacing: Space.sm,
          children: [
            Expanded(
              child: _MonthField(
                month: months[values.start.round()],
                first: months.first,
                last: _endOf(months.last),
                tooltip: l10n.simFilterPeriodStart,
                // The push rule and the whole-span rule are `periodAfterPick`'s,
                // out in `run_filter.dart` where they can be asserted.
                onPicked: (picked) => onChanged(
                  periodAfterPick(
                    months: months,
                    start: values.start.round(),
                    end: values.end.round(),
                    picked: picked,
                    movingStart: true,
                  ),
                ),
              ),
            ),
            const Icon(Icons.arrow_forward, size: 14),
            Expanded(
              child: _MonthField(
                month: months[values.end.round()],
                first: months.first,
                last: _endOf(months.last),
                tooltip: l10n.simFilterPeriodEnd,
                onPicked: (picked) => onChanged(
                  periodAfterPick(
                    months: months,
                    start: values.start.round(),
                    end: values.end.round(),
                    picked: picked,
                    movingStart: false,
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

/// One end of the period, as a field with a calendar behind it.
///
/// **The calendar shows days and the field answers with a month**, which is the
/// whole of the arrangement. #17 deleted `showDateRangePicker` because the
/// control *kept showing* a day it had already thrown away — 15 January read
/// back as `2026-01` while the field still said the 15th. Snapping the display
/// rather than the picker keeps Flutter's own calendar, which is free and
/// familiar, and stops it promising a precision the grid does not use: you may
/// land on any day you like, and the field tells you what was taken.
///
/// **Bounded to the run's own months**, so a date outside it cannot be picked
/// and the empty slice the slider cannot express stays unreachable from here
/// too — which is what lets `occupationUngraphable` keep its single meaning.
class _MonthField extends StatelessWidget {
  const _MonthField({
    required this.month,
    required this.first,
    required this.last,
    required this.tooltip,
    required this.onPicked,
  });

  final DateTime month;
  final DateTime first;
  final DateTime last;
  final String tooltip;
  final ValueChanged<DateTime> onPicked;

  @override
  Widget build(BuildContext context) {
    final format = DateFormat.yMMM(Localizations.localeOf(context).toString());
    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.calendar_today_outlined, size: 16),
        label: Text(format.format(month)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: month,
            firstDate: first,
            lastDate: last,
            helpText: tooltip,
          );
          if (picked == null) return;
          onPicked(DateTime(picked.year, picked.month));
        },
      ),
    );
  }
}
