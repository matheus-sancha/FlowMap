import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// One line of the sidebar: a place to go, filled when it is where the reader is
/// (DESIGN.md §12.1).
///
/// **Words while the sidebar is open and an icon once it is collapsed**, and in
/// both it says its name: collapsed, [label] is the tooltip and what a screen
/// reader hears, so no icon stands for something nobody can look up.
///
/// **Its focus ring is inside it.** The rows stand edge to edge, which leaves no
/// room for one clear of them (§12.11).
class SidebarEntry extends StatefulWidget {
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

  /// The focus ring of a row and of a control in it, drawn inside its edge.
  static BorderSide focusRing(BuildContext context) => BorderSide(
    color: Palette.of(Theme.of(context).brightness).focus,
    width: 2,
  );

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
  State<SidebarEntry> createState() => _SidebarEntryState();
}

class _SidebarEntryState extends State<SidebarEntry> {
  static const _corners = BorderRadius.all(Radius.circular(Radii.sm));

  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final SidebarEntry(
      :label,
      :icon,
      :onTap,
      :collapsed,
      :selected,
      :detail,
      :tooltip,
      :trailing,
    ) = widget;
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
      borderRadius: _corners,
      child: SizedBox(
        height: SidebarEntry.height,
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
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: _corners,
                      border: _focused
                          ? Border.fromBorderSide(
                              SidebarEntry.focusRing(context),
                            )
                          : null,
                    ),
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: _corners,
                      onFocusChange: (focused) =>
                          setState(() => _focused = focused),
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
                                      style:
                                          (selected
                                                  ? theme.textTheme.labelLarge
                                                  : theme.textTheme.bodyMedium)
                                              ?.copyWith(color: ink),
                                    ),
                                  ),
                                  if (detail case final detail?) ...[
                                    const SizedBox(width: Space.sm),
                                    Text(
                                      detail,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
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
            ),
            if (!collapsed) ?trailing,
          ],
        ),
      ),
    );
  }
}
