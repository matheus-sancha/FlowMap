import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../common/help_icon.dart';
import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/run_filter.dart';
import '../application/run_filter_options.dart';
import '../application/simulation_providers.dart';
import 'runs_menu.dart';

/// The filters over a run: what it is narrowed to, and what else it could be.
class RunFilterBar extends StatelessWidget {
  const RunFilterBar({
    super.key,
    required this.project,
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

  final Project project;

  /// Null until a run exists, which is what leaves §7.5's three with nothing to
  /// offer. **The right dependency rather than an awkward one**: offering a part
  /// number the run never made would be a filter that returns nothing and looks
  /// broken, which is the argument §7.10 makes for a run joining to nothing,
  /// read from the other end.
  final StoredRun? run;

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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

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

    final anyFilter =
        studies.isNotEmpty ||
        cells.isNotEmpty ||
        lines.isNotEmpty ||
        projects.isNotEmpty ||
        parts.isNotEmpty ||
        orders.isNotEmpty ||
        types.isNotEmpty ||
        workcenters.isNotEmpty ||
        period != null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _MultiPicker(
                    label: l10n.simFilterStudies,
                    options: options.studies,
                    selected: studies,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  // **A cell or line filter is a study filter one level up**
                  // (§7.10): workcenters belong to a plant, not to a cell, so
                  // these narrow which studies are in view and the workcenters
                  // follow from them.
                  _MultiPicker(
                    label: l10n.simFilterCells,
                    options: options.cells,
                    selected: cells,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  _MultiPicker(
                    label: l10n.simFilterLines,
                    options: options.lines,
                    selected: lines,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  // **#9's two, beside the other structural filters** — these
                  // choose the workcenter set, so demand and capacity move
                  // together and a cell still reads everyone's demand over that
                  // workcenter's full capacity. Next to Cells and Lines rather
                  // than next to §7.5's three, because what a filter *does* is
                  // the thing worth grouping by: these four narrow the plant,
                  // the three after them narrow the orders.
                  _MultiPicker(
                    label: l10n.occupationType,
                    options: options.types,
                    selected: types,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  _MultiPicker(
                    label: l10n.occupationWorkcenter,
                    options: options.workcenters,
                    selected: workcenters,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  // §7.5's three, after the plant's and before the period, so
                  // the bar reads outward from what the plant *is* to what this
                  // run put through it.
                  _MultiPicker(
                    label: l10n.simFilterProjects,
                    options: projectOptions,
                    selected: projects,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  _MultiPicker(
                    label: l10n.simFilterParts,
                    options: options.parts,
                    selected: parts,
                    onChanged: onChanged,
                  ),
                  const SizedBox(width: 8),
                  // **Typed rather than picked.** A 190-order run would make a
                  // menu of 190 entries, which is a list to scroll rather than a
                  // filter to use — and a planner reaching for an order number
                  // already knows the number.
                  _OrderNumberField(
                    values: orders,
                    enabled: run != null,
                    // How many studies the *other* filters leave in view, so
                    // the warning counts what a number would actually match.
                    studiesInView: options.studiesInView,
                    onChanged: onOrders,
                  ),
                  const SizedBox(width: 8),
                  _PeriodSlicer(
                    months: run == null ? const [] : runMonths(run!),
                    period: period,
                    onChanged: onPeriod,
                  ),
                  if (anyFilter) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: onClear,
                      icon: const Icon(Icons.clear, size: 18),
                      label: Text(l10n.simFilterClear),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          // **Which run is being read**, beside the filters that narrow it.
          //
          // Simulate itself is not here: the app bar's button is the one
          // trigger now, and two buttons for one action about 200 px apart is
          // what the field reported on opening this screen (§12.1).
          RunsMenu(projectId: project.id),
        ],
      ),
    );
  }
}

/// A dropdown of checkboxes, showing how many are chosen.
///
/// A `DropdownButton` cannot hold a multiple selection, and a row of chips per
/// study would be wider than the bar on a plant with a dozen of them.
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
      builder: (context, controller, _) => OutlinedButton.icon(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.arrow_drop_down, size: 18),
        iconAlignment: IconAlignment.end,
        // Empty means every one of them, which is what the whole run is — so
        // the button says `all` rather than `0`.
        label: Text(
          selected.isEmpty
              ? '$label · ${l10n.simFilterAll}'
              : '$label · ${selected.length}',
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
    required this.enabled,
    required this.studiesInView,
    required this.onChanged,
  });

  final Set<int> values;
  final bool enabled;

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

    return SizedBox(
      width: 168,
      child: TextField(
        key: orderFilterFieldKey,
        controller: _controller,
        enabled: widget.enabled,
        decoration: InputDecoration(
          isDense: true,
          border: const OutlineInputBorder(),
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
      ),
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
/// _Rejected: day resolution over the span._ ~450 stops in a filter bar is a
/// pixel a day, so no one lands on a date by dragging and the label would have
/// to become the real control.
/// _Rejected: a sparkline of orders per month behind the track._ It reads well
/// and it is a chart in a filter bar — a new painter, nothing in the suite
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

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              whole
                  ? '${l10n.simFilterPeriod} · ${l10n.simFilterAll}'
                  : '${format.format(months[values.start.round()])}'
                        ' → ${format.format(months[values.end.round()])}',
              style: theme.textTheme.bodySmall,
            ),
            SizedBox(
              width: 220,
              child: RangeSlider(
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
                  // The whole span is *no filter*, not a filter that happens to
                  // match everything — so `isWholeRun` stays true and every
                  // surface that asks whether anything narrowed keeps its
                  // answer (§12.1).
                  if (lo == 0 && hi == last) return onChanged(null);
                  onChanged(
                    DateTimeRange(start: months[lo], end: _endOf(months[hi])),
                  );
                },
              ),
            ),
          ],
        ),
        // **Two selections beside the track, and the track follows them.**
        // The slider is a good way to sweep and a poor way to land: it holds
        // the run's whole span in 220 pt, which was 15 stops and became 36 when
        // capacity started following the schedule — about six pixels a month.
        // The fields are how you name a month; the slider is how you feel where
        // it sits.
        const SizedBox(width: 12),
        _MonthField(
          month: months[values.start.round()],
          first: months.first,
          last: _endOf(months.last),
          tooltip: l10n.simFilterPeriodStart,
          // The push rule and the whole-span rule are `periodAfterPick`'s, out
          // in `run_filter.dart` where they can be asserted.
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
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Icon(Icons.arrow_forward, size: 14),
        ),
        _MonthField(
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
        // The one thing about this filter a reader has to know, and it cannot be
        // guessed from the control: it selects by **need date**, which is the
        // only one of an order's dates that is never null — so an order the run
        // never completed still appears in its period rather than vanishing.
        helpIcon(context, l10n.simFilterPeriodHelp) ?? const SizedBox.shrink(),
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
