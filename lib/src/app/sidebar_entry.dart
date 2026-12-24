import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// One line of the sidebar: a place to go, filled when it is where the reader is
/// (DESIGN.md §12.1).
///
/// **Words while the sidebar is open and an icon once it is collapsed**, and in
/// both it says its name: collapsed, [label] is the tooltip and what a screen
/// reader hears, so no icon stands for something nobody can look up.
class SidebarEntry extends StatelessWidget {
  const SidebarEntry({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.collapsed = false,
    this.selected = false,
    this.detail,
    this.tooltip,
    this.trailing,
  });

  /// The height of a row, here and in the headings between them. Eleven of them,
  /// the project and the brand fit the shortest window at 150 % (§12.10).
  static const height = 32.0;

  final String label;

  /// What the entry is once the sidebar is collapsed.
  final IconData icon;

  /// Null when there is nowhere to go, which [tooltip] then has to explain.
  final VoidCallback? onTap;

  final bool collapsed;
  final bool selected;

  /// A quiet word at the right of the label, such as the last run's figure.
  final String? detail;

  final String? tooltip;

  /// Controls of the entry's own, outside what opens it. Not shown collapsed.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = onTap == null
        ? theme.disabledColor
        : selected
        ? scheme.onSurface
        : scheme.onSurfaceVariant;

    final name = [label, ?detail].join(' · ');

    return Material(
      color: selected ? scheme.surfaceContainerHighest : Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.md),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              child: Tooltip(
                message: tooltip ?? (collapsed ? name : ''),
                child: Semantics(
                  container: true,
                  button: true,
                  selected: selected,
                  enabled: onTap != null,
                  label: collapsed ? name : null,
                  child: InkWell(
                    onTap: onTap,
                    child: collapsed
                        ? Center(child: Icon(icon, size: 20, color: ink))
                        : Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.md,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: ink,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : null,
                                    ),
                                  ),
                                ),
                                if (detail case final detail?) ...[
                                  const SizedBox(width: Space.sm),
                                  Text(
                                    detail,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
            if (!collapsed) ?trailing,
          ],
        ),
      ),
    );
  }
}
