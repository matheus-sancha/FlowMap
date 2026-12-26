import 'dart:math' as math;

import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_app.dart';

/// Zooming the map in and back out, by the wheel, a pinch and the buttons
/// (DESIGN.md §12.2, #140).
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  final map = find.byType(InteractiveViewer);
  final boxes = find.descendant(
    of: map,
    matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_StepBox'),
  );

  Future<void> open(
    WidgetTester tester, {
    int study = 0,
    Size window = const Size(1440, 900),
  }) => app.pump(
    tester,
    location:
        '/projects/${app.projectId}/studies/${app.studies[study].id}/flow',
    window: window,
  );

  TransformationController viewOf(WidgetTester tester) =>
      tester.widget<InteractiveViewer>(map).transformationController!;
  double zoomOf(WidgetTester tester) =>
      viewOf(tester).value.getMaxScaleOnAxis();

  /// All that is drawn, on the screen.
  Rect drawnOf(WidgetTester tester) => tester.getRect(
    find.descendant(of: map, matching: find.byType(SizedBox)).first,
  );

  /// All of the map is in the canvas, and as large as that lets it be.
  void expectWhole(WidgetTester tester, String reason) {
    final canvas = tester.getRect(map);
    final drawn = drawnOf(tester);
    expect(
      canvas.inflate(0.01).expandToInclude(drawn),
      canvas.inflate(0.01),
      reason: reason,
    );
    expect(
      math.min(canvas.width - drawn.width, canvas.height - drawn.height),
      closeTo(0, 0.01),
      reason: reason,
    );
  }

  void expectView(WidgetTester tester, Matrix4 view, String reason) {
    for (final (i, value) in viewOf(tester).value.storage.indexed) {
      expect(value, closeTo(view.storage[i], 0.001), reason: reason);
    }
  }

  /// A place on the canvas, from its left edge at 0 to its right at 1.
  Offset along(WidgetTester tester, double part) {
    final canvas = tester.getRect(map);
    return Offset(canvas.left + canvas.width * part, canvas.center.dy);
  }

  /// One notch of the wheel is 100, and up is in.
  Future<void> wheel(WidgetTester tester, Offset at, double by) async {
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
    await tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
    await app.settle(tester);
  }

  Future<void> pinch(WidgetTester tester, Offset at, double by) async {
    final fingers = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await fingers.panZoomStart(at);
    for (var i = 1; i <= 10; i++) {
      await fingers.panZoomUpdate(
        at,
        scale: math.pow(by, i / 10).toDouble(),
        timeStamp: Duration(milliseconds: 100 * i),
      );
    }
    // Held still, so that nothing runs on.
    await fingers.panZoomUpdate(
      at,
      scale: by,
      timeStamp: const Duration(seconds: 3),
    );
    await fingers.panZoomEnd(timeStamp: const Duration(seconds: 4));
    await app.settle(tester);
  }

  // The panel takes most of the canvas's height, and the smaller window some of
  // both. Cell 2D is too long for either, and opens at its start.
  for (final (study, cell) in [(0, 'Cell 2B'), (2, 'Cell 2D')]) {
    for (final window in [
      const Size(1440, 900),
      WindowGeometry.minimumSizeAt(1),
    ]) {
      for (final panel in [false, true]) {
        testWidgets('$cell zoomed in goes back out, at '
            '${window.width.round()} x ${window.height.round()}'
            '${panel ? ', over the panel' : ''}', (tester) async {
          await open(tester, study: study, window: window);
          expect(app.studies[study].name, cell);
          if (panel) await app.tap(tester, boxes.first);
          final fitted = viewOf(tester).value.clone();
          final scale = zoomOf(tester);

          final button = {
            true: find.bySemanticsLabel(l10n.flowZoomIn),
            false: find.bySemanticsLabel(l10n.flowZoomOut),
          };
          final ways = <String, Future<void> Function(Offset, bool)>{
            'wheel': (at, zoomIn) => wheel(tester, at, zoomIn ? -100 : 100),
            'pinch': (at, zoomIn) => pinch(tester, at, zoomIn ? 1.6 : 1 / 1.6),
            'button': (_, zoomIn) => app.tap(tester, button[zoomIn]!),
          };
          for (final MapEntry(key: way, value: zoom) in ways.entries) {
            // As far out as it went in, over one place: as it was.
            for (final zoomIn in [true, true, false, false]) {
              await zoom(along(tester, 0.3), zoomIn);
              expect(
                zoomOf(tester),
                zoomIn ? greaterThan(scale) : greaterThan(scale - 0.001),
                reason: way,
              );
            }
            expectView(tester, fitted, way);

            // And over another place, as far as it goes: all of it.
            for (var i = 0; i < 3; i++) {
              await zoom(along(tester, 0.1), true);
            }
            for (var i = 0; i < 12; i++) {
              await zoom(along(tester, 0.9), false);
            }
            expect(zoomOf(tester), lessThan(scale + 0.001), reason: way);
            expectWhole(tester, way);
            expect(
              tester
                  .widget<IconButton>(
                    find.ancestor(
                      of: button[false]!,
                      matching: find.byType(IconButton),
                    ),
                  )
                  .onPressed,
              isNull,
              reason: way,
            );
            await app.tap(tester, find.bySemanticsLabel(l10n.flowFitToScreen));
          }
        });
      }
    }
  }

  testWidgets('a zoom goes as far as it was turned, under the pointer', (
    tester,
  ) async {
    await open(tester);
    final scale = zoomOf(tester);
    final box = tester.getCenter(boxes.at(5));
    await wheel(tester, box, -40);
    // A fifth of the 200 the viewer takes a zoom of e for.
    expect(zoomOf(tester), closeTo(scale * 1.2214, 0.001));
    expect((tester.getCenter(boxes.at(5)) - box).distance, lessThan(0.01));
  });

  testWidgets('a pinch let go of at speed runs on to the whole map', (
    tester,
  ) async {
    await open(tester);
    await wheel(tester, along(tester, 0.1), -100);
    final fingers = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    final at = along(tester, 0.9);
    await fingers.panZoomStart(at);
    for (var i = 1; i <= 5; i++) {
      await fingers.panZoomUpdate(
        at,
        scale: 1 - i * 0.07,
        timeStamp: Duration(milliseconds: 10 * i),
      );
    }
    final held = zoomOf(tester);
    await fingers.panZoomEnd(timeStamp: const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(zoomOf(tester), lessThan(held));
    expectWhole(tester, 'let go');
  });

  testWidgets('zooming out never makes the map larger', (tester) async {
    await open(tester, window: WindowGeometry.minimumSizeAt(1));
    for (var i = 0; i < 4; i++) {
      await wheel(tester, along(tester, 0.5), 100);
    }
    final chosen = viewOf(tester).value.clone();
    // The window is made larger round a view that is the reader's.
    tester.view.physicalSize = const Size(1440, 900);
    await app.settle(tester);
    expect(viewOf(tester).value, chosen);

    await wheel(tester, along(tester, 0.5), 100);
    expect(zoomOf(tester), closeTo(chosen.getMaxScaleOnAxis(), 1e-9));
  });

  testWidgets('the map cannot be dragged out of sight', (tester) async {
    await open(tester);
    for (final by in const [Offset(5000, 3000), Offset(-5000, -3000)]) {
      for (var i = 0; i < 3; i++) {
        await tester.dragFrom(
          tester.getRect(map).topLeft + const Offset(4, 4),
          by,
        );
        await app.settle(tester);
      }
      expect(tester.getRect(map).overlaps(drawnOf(tester)), isTrue);
    }
  });
}
