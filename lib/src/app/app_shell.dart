import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'sidebar.dart';

/// The sidebar beside whichever screen is open (DESIGN.md §12.1).
///
/// Windows-only app with a 1100px minimum window, so this is always a sidebar —
/// there is no width at which a bottom bar would be the right answer. Branch
/// state is preserved across switches by go_router's [StatefulNavigationShell],
/// which is what lets a user glance at Resources mid-study and come back to the
/// same place.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.location,
  });

  final StatefulNavigationShell navigationShell;

  /// The location the router resolved, for the sidebar to say where that is.
  final Uri location;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// The branch every location of a project is in.
  static const _projects = 0;

  /// Where the reader last was in it.
  String? _lastPlace;

  /// Opens [location], or goes back to the view inside it the reader left.
  ///
  /// **Coming back from Resources to the study you were on returns to its
  /// Demand tab if that is where you were**, which the rail's *Projects* entry
  /// did for whatever was open. A study chosen from inside the project opens on
  /// Flow, as it always has.
  void _open(String location) {
    final last = _lastPlace;
    if (widget.navigationShell.currentIndex != _projects &&
        last != null &&
        (last == location || last.startsWith('$location/'))) {
      widget.navigationShell.goBranch(_projects);
      return;
    }
    context.go(location);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.navigationShell.currentIndex == _projects) {
      _lastPlace = widget.location.path;
    }

    return Scaffold(
      body: Row(
        children: [
          Sidebar(location: widget.location, onOpen: _open),
          const VerticalDivider(width: 1),
          Expanded(child: widget.navigationShell),
        ],
      ),
    );
  }
}
