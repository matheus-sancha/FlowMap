import 'package:material_ui/material_ui.dart';

/// Runs [work], which happens on another isolate, with the window covered so
/// that nothing in it can be pressed meanwhile (DESIGN.md §13).
///
/// **The app stays awake through an export or an import, so a second click
/// would land**: two of them would run and ask for two file names. Nothing is
/// drawn at first, because most are over before anyone looks. After a moment a
/// bar says that the click did land.
Future<T> whileBusy<T>(BuildContext context, Future<T> Function() work) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final cover = RawDialogRoute<void>(
    barrierDismissible: false,
    barrierColor: null,
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => const PopScope(canPop: false, child: _Busy()),
  );
  navigator.push(cover);
  try {
    return await work();
  } finally {
    if (cover.isActive) navigator.removeRoute(cover);
  }
}

class _Busy extends StatelessWidget {
  const _Busy();

  @override
  Widget build(BuildContext context) => Center(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: const Interval(0.7, 1),
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: const Card(
        elevation: 6,
        child: Padding(
          padding: EdgeInsets.all(24),
          child: SizedBox(width: 160, child: LinearProgressIndicator()),
        ),
      ),
    ),
  );
}
