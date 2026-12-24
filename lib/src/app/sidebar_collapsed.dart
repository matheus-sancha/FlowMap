/// Whether the sidebar is collapsed, across every navigation and every launch
/// (#18, #116).
///
/// Field feedback: *"When I click to the simulation it is opening the side
/// pane, keep the same state as it was."* It was a plain `bool` on the
/// workspace's own state, and a navigation to a different route rebuilt that
/// screen and took the flag with it.
///
/// **A provider over a file, not a location.** §12.1 reserves the URL for
/// `?study=` — the one filter you navigate *from* — and #17 re-affirmed that a
/// view setting stays out of it; a collapse is a view setting. The file is
/// `window.json`, beside `maximized`, because it is the same kind of choice:
/// made once, expected to hold tomorrow.
///
/// **Optimistic, and deliberately so.** The toggle moves the sidebar immediately
/// and the write follows; a disk write that fails leaves it where the reader put
/// it for this session and Diag has the error. Making it wait on a file would be
/// an animation gated on I/O.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'window_geometry.dart';

part 'sidebar_collapsed.g.dart';

@Riverpod(keepAlive: true)
class SidebarCollapsed extends _$SidebarCollapsed {
  /// Starts expanded and corrects itself once the file has been read.
  ///
  /// **Not an `AsyncValue`**, because every reader of this is a layout
  /// decision that has to be made on the first frame. Expanded is the honest
  /// default for the moment before the answer arrives: it is what a first run
  /// shows, and a sidebar that appears and then collapses is a smaller wrong
  /// than a window that flashes without its names.
  @override
  bool build() {
    unawaited(
      WindowChrome.sidebarCollapsed().then((collapsed) {
        // A sidebar toggled before the answer came stays where it was put.
        if (!_toggled && collapsed != state) state = collapsed;
      }),
    );
    return false;
  }

  bool _toggled = false;

  void toggle() {
    _toggled = true;
    state = !state;
    unawaited(WindowChrome.setSidebarCollapsed(state));
  }
}
