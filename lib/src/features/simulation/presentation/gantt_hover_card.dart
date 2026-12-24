import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../common/date_style_scope.dart';
import '../../../common/formatters.dart';
import '../../../common/part_palette.dart';
import '../../../common/unit_labels.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/gantt_chart.dart';
import '../application/gantt_layout.dart';

/// The hover card's size. The height is used only to keep the card inside the
/// pane; being a few pixels out puts it somewhere slightly less convenient,
/// never off screen.
const _cardWidth = 300.0;

/// Never exact — the card is `mainAxisSize.min` and a lane's lines are not a
/// bar's — so it is the tallest the card gets. It grew by two lines when the
/// project and the description joined it, by one more when the work content did
/// (v21), and by one again when the takt that set that work joined it (v22).
const _cardHeight = 204.0;

/// What the plan knows about an order that the run's steps do not (§8.5).
///
/// A class rather than a record so both fields are named at every use, and so
/// the doc explaining why they are nullable has somewhere to live.
class GanttOrderFacts {
  const GanttOrderFacts({this.project, this.description, this.takt});

  /// The customer project this batch is for — `Project A`, `Project B`.
  ///
  /// **The order's, not the part's.** §16.15 moved it off `demand_parts` on the
  /// field's own correction: a part is a part, and the project is what a given
  /// batch of it is for. Null on a run stored before v12, and null for the 11 %
  /// of live orders that simply have none.
  final String? project;

  /// The part's own description — `Body D S 1.0`. Null before v13.
  ///
  /// It identifies nothing: two parts legitimately share one, which is why it
  /// is a label on the card rather than anything the chart is keyed by.
  final String? description;

  /// The takt this order **opened** under, already written (§7.9).
  ///
  /// **The cause of the figure above it.** Two bars of one part are different
  /// widths because their orders opened under different takts and the balance
  /// split the group's work differently for each — and the card is where that
  /// question gets asked, because the reader is looking at *that bar* wondering
  /// why it differs from the one above.
  ///
  /// Null on a run stored before v22, which held one takt throughout and says
  /// so on its header instead.
  ///
  /// **The figure and its unit, not the words.** These are gathered in
  /// `initState`, where no `AppLocalizations` exists yet — the card formats them
  /// with `taktLabel` at paint time, which is also what keeps this the same
  /// spelling the plan and the run header use.
  final (double, TaktUnit)? takt;
}

/// What the bar under the pointer is.
///
/// **One widget rather than one per bar**, which is the whole objection to a
/// `Tooltip` here — and being a widget rather than a painted box keeps its text
/// localized, themed and findable by a test.
///
/// Anchored to the bar rather than followed to the cursor: it moves only when
/// the answer changes, and a card that jitters under the pointer is harder to
/// read than one sitting still beside what it describes. `IgnorePointer` is what
/// stops it from taking the hover away from the bar it is describing.
class GanttHoverCard extends StatelessWidget {
  const GanttHoverCard({
    super.key,
    required this.hit,
    required this.bandTop,
    required this.bandHeight,
    required this.across,
    required this.down,
    required this.pane,
    required this.paneHeight,
    required this.labelWidth,
    required this.facts,
    required this.studies,
    required this.workcenter,
  });

  /// The bar or the stay in a lane. One card describes both, because a reader
  /// asking "what is this" wants the same six answers either way — which order,
  /// which part, where, when, how long, and what it was doing.
  final GanttHit hit;

  /// The top of the band it sits in, so the card can be put under it without
  /// assuming every band is the same height.
  final double bandTop;

  /// And that band's height, for the same reason.
  final double bandHeight;

  final double across;
  final double down;
  final double pane;
  final double paneHeight;

  /// The frozen column the card is offset past, which is measured per chart
  /// rather than fixed — so the card follows it instead of assuming a constant.
  final double labelWidth;

  /// The plan's answers for this order, or null on a run stored before they
  /// were recorded.
  final GanttOrderFacts? facts;

  final Map<String, String> studies;
  final String workcenter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dateStyle = DateStyleScope.of(context);

    // The band's own top, carried on the hit. It used to be divided back out
    // of the rect, which held only while every band was `rowHeight` tall.
    final rowTop = bandTop;
    final left = (labelWidth + hit.rect.left - across)
        .clamp(
          labelWidth + 4,
          math.max(labelWidth + 4, labelWidth + pane - _cardWidth - 4),
        )
        .toDouble();
    // Below the band, whatever height the band is — a lane's is its depth.
    final top = (rowTop + bandHeight + 6 - down)
        .clamp(0.0, math.max(0.0, paneHeight - _cardHeight))
        .toDouble();

    String instant(DateTime value) =>
        '${dateStyle.format(value)} '
        '${formatMinuteOfDay(value.hour * 60 + value.minute)}';

    // The two kinds, reduced to what the card actually shows. Pulled apart
    // once here rather than switched at every line below.
    final (
      GanttPart part,
      int orderNumber,
      String studyId,
      DateTime from,
      DateTime to,
    ) = switch (hit) {
      GanttPlacedBar(:final bar) => (
        bar.part,
        bar.orderNumber,
        bar.studyId,
        bar.start,
        bar.end,
      ),
      GanttPlacedVisit(:final visit) => (
        visit.part,
        visit.orderNumber,
        visit.studyId,
        visit.entered,
        visit.left,
      ),
    };

    final study = studies.length > 1 ? studies[studyId] ?? studyId : null;

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: SizedBox(
          width: _cardWidth,
          child: Card(
            elevation: 6,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: partColour(part.colourIndex).fill,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${l10n.simGanttOrder('$orderNumber')}'
                          '  ·  ${part.partNumber}',
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  // **Directly under the part number it describes**, and
                  // indented past the swatch so it reads as a subtitle of the
                  // title rather than as the first of the facts below. It is a
                  // label and not a key — two parts legitimately share one — so
                  // it is dimmed like every other line the reader is not meant
                  // to identify the bar by.
                  if (facts?.description case final description?)
                    Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: _CardLine(text: description),
                    ),
                  const SizedBox(height: 6),
                  _CardLine(
                    text: study == null ? workcenter : '$workcenter  ·  $study',
                  ),
                  // What the batch is *for*, which is the order's own answer and
                  // the reason §16.15 moved it off the part. Omitted rather than
                  // blanked when the order has none — a labelled empty value
                  // would read as a project called nothing.
                  if (facts?.project case final project?)
                    _CardValue(label: l10n.simGanttProject, value: project),
                  _CardLine(text: l10n.simRunSpan(instant(from), instant(to))),
                  switch (hit) {
                    // What the workcenter was committed to it for — elapsed, so
                    // closed time is in it (§8.6).
                    GanttPlacedBar(:final bar) => _CardValue(
                      label: l10n.simGanttCommitted,
                      value: formatAdaptiveDuration(l10n, bar.occupied),
                    ),
                    // What it stood in the lane for, which is the same question
                    // the row below answers as `Waited before starting`.
                    GanttPlacedVisit(:final visit) => _CardValue(
                      label: l10n.simGanttWaited,
                      value: formatAdaptiveDuration(l10n, visit.waited),
                    ),
                  },
                  if (hit case GanttPlacedBar(:final bar)) ...[
                    // **The work, above the wait, under the elapsed span it
                    // cannot be read out of** (§7.4, v21). `Committed` is this
                    // laid on the calendar, so the two differ by the nights and
                    // weekends the bar crossed — and only this one says what the
                    // workcenter was asked to do, which is where §7.4's balance
                    // between two like machines becomes checkable at all.
                    // Omitted on a pre-v21 run rather than shown as zero: a step
                    // the part does not route through legitimately records zero
                    // work, and the two must not look alike.
                    if (bar.process case final process?)
                      _CardValue(
                        label: l10n.simGanttProcess,
                        value: formatAdaptiveDuration(l10n, process),
                      ),
                    // **And what set it** (§7.9, v22). The work above is the
                    // balance's split of the group against this figure, so two
                    // bars of one part differing in width differ here first.
                    // Omitted rather than dashed on a pre-v22 run: that run
                    // held one takt throughout and its header says which.
                    if (facts?.takt case final takt?)
                      _CardValue(
                        label: l10n.simGanttTakt,
                        value: taktLabel(l10n, takt.$1, takt.$2),
                      ),
                    _CardValue(
                      label: l10n.simGanttWaited,
                      value: formatAdaptiveDuration(l10n, bar.wait),
                    ),
                    // Said at every scale, including the zooms where the mark
                    // on the bar itself is omitted for want of room.
                    if (bar.changeover)
                      _CardLine(text: l10n.simGanttChangeover),
                  ],
                  if (hit case GanttPlacedVisit(:final lane, :final visit)) ...[
                    // How deep the lane really is, not how deep it is drawn:
                    // §8.6 caps the band, and a reader measuring the stack
                    // against the capacity would otherwise be measuring the cap.
                    _CardLine(
                      text: lane.capacity == null
                          ? l10n.simGanttLaneUncapped
                          : l10n.simGanttLaneHolds(lane.capacity!),
                    ),
                    // The order never left. Its bar ends at the run's end
                    // because that is where the chart stops, not because
                    // anything happened there.
                    if (visit.open) _CardLine(text: l10n.simGanttStillWaiting),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardLine extends StatelessWidget {
  const _CardLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _CardValue extends StatelessWidget {
  const _CardValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style?.copyWith(color: theme.colorScheme.outline),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(value, style: style),
        ],
      ),
    );
  }
}
