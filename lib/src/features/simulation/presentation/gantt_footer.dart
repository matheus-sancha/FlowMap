import 'package:material_ui/material_ui.dart';

import '../../../common/part_palette.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/gantt_chart.dart';

/// The legend, the floor note and the zoom cluster.
class GanttFooter extends StatelessWidget {
  const GanttFooter({
    super.key,
    required this.chart,
    required this.studies,
    required this.flooredBars,
    required this.canZoomOut,
    required this.canZoomIn,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.showLanes,
    required this.onShowLanes,
  });

  final GanttChart chart;
  final Map<String, String> studies;
  final int flooredBars;
  final bool canZoomOut;
  final bool canZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final bool showLanes;
  final ValueChanged<bool> onShowLanes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // The rule the Parts table's Study column follows (§8.1.2): a part number
    // identifies a part only inside its study, and on a one-study run every
    // entry would carry the same answer.
    final showStudy = studies.length > 1;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final part in chart.parts)
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: _LegendEntry(
                        part: part,
                        study: showStudy ? studies[part.studyId] : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Only while it is true. A permanent note would be a lie at the
          // ceiling, where every bar is drawn to scale.
          if (flooredBars > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Tooltip(
                message: l10n.simGanttFlooredHelp,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.simGanttFloored(flooredBars),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Beside the zoom, because both are view controls over the same
          // chart. **One toggle rather than two labelled segments**: the labels
          // are 216 px the footer does not have, and taking them squeezed the
          // legend to nothing and overflowed the row. The tooltip carries what
          // the labels would have said, including which state it is in.
          IconButton(
            isSelected: showLanes,
            icon: const Icon(Icons.view_stream_outlined),
            selectedIcon: const Icon(Icons.table_rows_outlined),
            tooltip:
                '${showLanes ? l10n.simGanttRowsWithLanes : l10n.simGanttRowsWorkcenters}'
                ' — ${l10n.simGanttRowsHelp}',
            onPressed: () => onShowLanes(!showLanes),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_out),
            tooltip: l10n.simGanttZoomOut,
            // Dead at the floor, which is the whole run: there is nothing past
            // it to show.
            onPressed: canZoomOut ? onZoomOut : null,
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            tooltip: l10n.simGanttZoomIn,
            onPressed: canZoomIn ? onZoomIn : null,
          ),
        ],
      ),
    );
  }
}

class _LegendEntry extends StatelessWidget {
  const _LegendEntry({required this.part, required this.study});

  final GanttPart part;
  final String? study;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: partColour(part.colourIndex).fill,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          study == null ? part.partNumber : '${part.partNumber} · $study',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
