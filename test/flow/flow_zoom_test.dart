import 'dart:math' as math;

import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/features/flow/application/flow_layout.dart';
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

  Finder zoomButton({required bool zoomIn}) =>
      find.bySemanticsLabel(zoomIn ? l10n.flowZoomIn : l10n.flowZoomOut);

  /// The ways there are to zoom in, or else out, over a place.
  Map<String, Future<void> Function(Offset, bool)> waysOf(
    WidgetTester tester,
  ) => {
    'wheel': (at, zoomIn) => wheel(tester, at, zoomIn ? -100 : 100),
    'pinch': (at, zoomIn) => pinch(tester, at, zoomIn ? 1.6 : 1 / 1.6),
    'button': (_, zoomIn) => app.tap(tester, zoomButton(zoomIn: zoomIn)),
  };

  bool canZoomOut(WidgetTester tester) =>
      tester
          .widget<IconButton>(
            find.ancestor(
              of: zoomButton(zoomIn: false),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed !=
      null;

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

          for (final MapEntry(key: way, value: zoom) in waysOf(
            tester,
          ).entries) {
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
            expect(canZoomOut(tester), isFalse, reason: way);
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
    expect(canZoomOut(tester), isFalse);

    // Nor does zooming in make it larger than a press does.
    await app.tap(tester, zoomButton(zoomIn: true));
    expect(zoomOf(tester), closeTo(chosen.getMaxScaleOnAxis() * 1.25, 1e-9));
  });

  testWidgets('every way out stops at the same zoom in a window made larger', (
    tester,
  ) async {
    await open(tester);
    final lowest = zoomOf(tester);
    for (final MapEntry(key: way, value: zoom) in waysOf(tester).entries) {
      tester.view.physicalSize = WindowGeometry.minimumSizeAt(1);
      await app.settle(tester);
      for (var i = 0; i < 6; i++) {
        await zoom(along(tester, 0.5), false);
      }
      expect(zoomOf(tester), lessThan(lowest - 0.1), reason: way);
      tester.view.physicalSize = const Size(1440, 900);
      await app.settle(tester);
      expect(zoomOf(tester), lessThan(lowest - 0.1), reason: way);

      // No further in than past it, where the boxes still have four rows: having
      // eight would build the map again, and the limit with it.
      while (zoomOf(tester) < lowest) {
        await zoom(along(tester, 0.5), true);
      }
      expect(zoomOf(tester), lessThan(FlowDetail.full.minScale), reason: way);
      for (var i = 0; i < 4; i++) {
        await zoom(along(tester, 0.5), false);
      }
      expect(zoomOf(tester), closeTo(lowest, 0.001), reason: way);
      expectWhole(tester, way);
      expect(canZoomOut(tester), isFalse, reason: way);
    }
  });

  Offset corner(WidgetTester tester) =>
      tester.getRect(map).topLeft + const Offset(4, 4);

  Future<void> drag(WidgetTester tester, Offset by) async {
    await tester.dragFrom(corner(tester), by);
    await app.settle(tester);
  }

  for (final way in ['wheel', 'pinch', 'button']) {
    testWidgets(
      'zooming out at the lowest zoom brings back what the step panel '
      'covers, by $way',
      (tester) async {
        await open(tester);
        final lowest = zoomOf(tester);
        for (final zoomIn in [true, true, false, false]) {
          await app.tap(tester, zoomButton(zoomIn: zoomIn));
        }
        expect(canZoomOut(tester), isFalse);
        await app.tap(tester, boxes.first);
        expect(zoomOf(tester), closeTo(lowest, 0.001));
        expect(
          drawnOf(tester).bottom,
          greaterThan(tester.getRect(map).bottom + 50),
        );

        expect(canZoomOut(tester), isTrue);
        await waysOf(tester)[way]!(along(tester, 0.5), false);
        expect(zoomOf(tester), closeTo(lowest, 0.001));
        expectWhole(tester, way);
        expect(canZoomOut(tester), isFalse);
      },
    );

    testWidgets('zooming out at the lowest zoom brings back what was dragged '
        'past the canvas, by $way', (tester) async {
      await open(tester);
      final lowest = zoomOf(tester);
      final zoom = waysOf(tester)[way]!;
      // Zoomed first, because the drag must not be taken for more of it.
      await zoom(along(tester, 0.5), true);
      for (var i = 0; i < 3; i++) {
        await zoom(along(tester, 0.5), false);
      }
      expect(canZoomOut(tester), isFalse);
      // More than one, because at some of them the zoom works the same view out
      // again to the last digit, and the map is not told that it moved.
      for (final by in [90.0, 55.0, 60.0, 85.0, 100.0]) {
        await drag(tester, Offset(by, 0));
        expect(
          drawnOf(tester).right,
          greaterThan(tester.getRect(map).right + 25),
          reason: '$by',
        );

        expect(canZoomOut(tester), isTrue, reason: '$by');
        await zoom(along(tester, 0.5), false);
        expect(zoomOf(tester), closeTo(lowest, 0.001), reason: '$by');
        expectWhole(tester, '$way, $by');
        expect(canZoomOut(tester), isFalse, reason: '$by');
      }
    });
  }

  testWidgets('zooming out is possible with only a little of the map out of '
      'the canvas', (tester) async {
    await open(tester);
    expect(canZoomOut(tester), isFalse);
    final out = drawnOf(tester).right - tester.getRect(map).right;
    expect(out, closeTo(0, 0.01));

    await tester.dragFrom(
      corner(tester),
      const Offset(5, 0),
      kind: PointerDeviceKind.mouse,
    );
    await app.settle(tester);
    expect(
      drawnOf(tester).right - tester.getRect(map).right,
      inExclusiveRange(1, 6),
    );
    expect(canZoomOut(tester), isTrue);

    await app.tap(tester, zoomButton(zoomIn: false));
    expectWhole(tester, 'a little out');
    expect(canZoomOut(tester), isFalse);
  });

  // Smaller than the canvas, as it opened, and then larger both ways.
  for (final notches in [0, 3]) {
    testWidgets('the map can be dragged 200 px of its own past the canvas each '
        'way, zoomed in by $notches notches', (tester) async {
      await open(tester);
      for (var i = 0; i < notches; i++) {
        // Over the corner the drag starts from, which stays clear of the boxes.
        await wheel(tester, corner(tester), -100);
      }
      final canvas = tester.getRect(map);
      final past = 200 * zoomOf(tester);
      final fits = drawnOf(tester).height < canvas.height;
      expect(fits, notches == 0);

      await drag(tester, const Offset(9000, 9000));
      final low = drawnOf(tester);
      expect(low.left - canvas.left, closeTo(past, 0.01));
      expect(
        fits ? low.bottom - canvas.bottom : low.top - canvas.top,
        closeTo(past, 0.01),
      );

      await drag(tester, const Offset(-9000, -9000));
      final high = drawnOf(tester);
      expect(canvas.right - high.right, closeTo(past, 0.01));
      expect(
        fits ? canvas.top - high.top : canvas.bottom - high.bottom,
        closeTo(past, 0.01),
      );
    });
  }
}
