/// How wide the reader has made the sidebar, across every screen and every
/// launch (DESIGN.md §12.1, #138).
///
/// Kept beside its collapse, in `window.json` and for the same reasons
/// (`sidebar_collapsed.dart`, §12.9). The two are apart so that collapsing the
/// sidebar and opening it again comes back to the width it had.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'app_scale.dart';
import 'window_geometry.dart';

part 'sidebar_width.g.dart';

@Riverpod(keepAlive: true)
class SidebarWidth extends _$SidebarWidth {
  /// Until the reader chooses one, and what a double-click goes back to.
  static const standard = 224.0;

  static const minimum = 176.0;
  static const maximum = 420.0;

  /// The line between the sidebar and the screen beside it.
  static const hairline = 1.0;

  /// What a screen is never given less of: what the smallest window at the
  /// largest scale leaves beside a sidebar of [standard] width. Every screen
  /// lays out in that, and the Flow view's own row in hardly less (§12.10).
  static final double _screen =
      WindowGeometry.minimumSize.width / AppScale.steps.last -
      hairline -
      standard;

  /// The widest the sidebar may be in a window [window] wide, as the app sees
  /// it: [maximum] in any window at 100 %, and less in a small one zoomed in.
  static double maximumIn(double window) =>
      (window - hairline - _screen).clamp(standard, maximum);

  /// [chosen] as it is drawn in a window [window] wide. The choice itself stays,
  /// and is drawn again once there is room for it.
  static double shownIn(double window, double chosen) =>
      math.min(chosen, maximumIn(window));

  /// Starts at [standard] and corrects itself once the file has been read, as
  /// the collapse does.
  @override
  double build() {
    unawaited(
      WindowChrome.sidebarWidth().then((stored) {
        // One chosen before the answer came stays.
        if (!_chosen && stored != null) state = _within(stored);
      }),
    );
    return standard;
  }

  bool _chosen = false;

  static double _within(double width) => width.clamp(minimum, maximum);

  /// Takes a width on the way to the one that is wanted. Nothing is written
  /// until [keep], or a drag would write the file at every pixel.
  void follow(double width) {
    _chosen = true;
    state = _within(width);
  }

  /// Remembers the width as it stands.
  void keep() => unawaited(WindowChrome.setSidebarWidth(state));

  void choose(double width) {
    follow(width);
    keep();
  }
}
