import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flowmap/src/app/app_scale.dart';
import 'package:flowmap/src/app/sidebar_collapsed.dart';
import 'package:flowmap/src/app/sidebar_width.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// `window.json` gained a second writer (#18), and that is the whole risk.
///
/// The studies pane's collapse moved in beside `maximized` because the file
/// exists for exactly this — chrome that is not domain state and would
/// otherwise cost a schema migration per field. But [WindowGeometry.save] wrote
/// the file wholesale, so the next window move would have dropped the pane key
/// without a word. That fault would only ever have been reported as *"it
/// forgets, sometimes"*, which is the hardest kind of bug to be handed.
///
/// **No pixel is drawn here.** Whether a collapsed pane survives a mode switch
/// is a property of a file and a provider, which is what this ticket claimed
/// and what these assert.
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('flowmap-chrome');
    PathProviderPlatform.instance = _FakePathProvider(temp.path);
  });

  tearDown(() async {
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  File file() => File(p.join(temp.path, WindowGeometry.fileName));

  Map<String, Object?> onDisk() =>
      (jsonDecode(file().readAsStringSync()) as Map).cast<String, Object?>();

  const geometry = WindowGeometry(
    bounds: Rect.fromLTWH(100, 80, 1600, 1000),
    maximized: true,
  );

  test('a missing file reads as not collapsed', () async {
    // The state a reader can act on. Hiding the study list because there is no
    // json file yet would be the app losing a pane on a first run.
    expect(file().existsSync(), isFalse);
    expect(await WindowChrome.sidebarCollapsed(), isFalse);
  });

  test('the collapse round-trips through the file', () async {
    await WindowChrome.setSidebarCollapsed(true);
    expect(await WindowChrome.sidebarCollapsed(), isTrue);

    await WindowChrome.setSidebarCollapsed(false);
    expect(await WindowChrome.sidebarCollapsed(), isFalse);
  });

  test('saving geometry does not drop the pane', () async {
    // **The reason `save` merges.** Written the obvious way, the next window
    // move after a collapse would have quietly restored the pane.
    await WindowChrome.setSidebarCollapsed(true);
    await geometry.save();

    expect(await WindowChrome.sidebarCollapsed(), isTrue);
    expect(onDisk()['maximized'], isTrue);
    expect(onDisk()['left'], 100);
  });

  test('setting the pane does not drop the geometry', () async {
    // And the other way round, which is the half that would have shown up as
    // the window forgetting where it was.
    await geometry.save();
    await WindowChrome.setSidebarCollapsed(true);

    final restored = WindowGeometry.fromJson(onDisk());
    expect(restored, isNotNull);
    expect(restored!.bounds, geometry.bounds);
    expect(restored.maximized, isTrue);
    expect(onDisk()['studiesPaneCollapsed'], isTrue);
  });

  test('a hand-edited value is rejected rather than thrown on', () async {
    // Same rule `fromJson` already follows: this file is plain text in a folder
    // users are told to open when sending diagnostics.
    file().writeAsStringSync('{"studiesPaneCollapsed": "yes please"}');
    expect(await WindowChrome.sidebarCollapsed(), isFalse);
  });

  test('a corrupt file loses nothing but the file', () async {
    file().writeAsStringSync('{not json at all');
    expect(await WindowChrome.sidebarCollapsed(), isFalse);

    // And writing over it recovers, rather than failing forever.
    await WindowChrome.setSidebarCollapsed(true);
    expect(await WindowChrome.sidebarCollapsed(), isTrue);
  });

  /// The width the sidebar is dragged to (#138), which `sidebar_width_test.dart`
  /// drags. Here it is only what the file and the provider make of it.
  group('the width of the sidebar', () {
    Future<double> opensAt(Object? stored) async {
      file().writeAsStringSync(jsonEncode({'sidebarWidth': stored}));
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(sidebarWidthProvider);
      await WindowGeometry.written;
      await pumpEventQueue();
      return container.read(sidebarWidthProvider);
    }

    test('goes in beside the other keys, and comes back', () async {
      expect(await WindowChrome.sidebarWidth(), isNull);
      WindowChrome.launchDisplayId = 'panel';
      final asked = [
        geometry.save(),
        WindowChrome.setSidebarCollapsed(true),
        WindowChrome.setSidebarWidth(300),
        WindowChrome.setScale(0.9),
      ];
      await Future.wait(asked);

      expect(await WindowChrome.sidebarWidth(), 300);
      final json = onDisk();
      expect(json['studiesPaneCollapsed'], isTrue);
      expect(json['scales'], {'panel': 0.9});
      expect(json['width'], geometry.bounds.width);
    });

    test('is brought inside its limits, whatever the file says', () async {
      expect(await opensAt(300), 300);
      expect(await opensAt(20), 176);
      expect(await opensAt(4000), 420);
      expect(await opensAt('wide please'), 224);
      expect(await opensAt(null), 224);
    });

    test('stays as chosen when the file answers late', () async {
      file().writeAsStringSync('{"sidebarWidth": 300}');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(sidebarWidthProvider);
      container.read(sidebarWidthProvider.notifier).choose(400);
      await WindowGeometry.written;
      await pumpEventQueue();

      expect(container.read(sidebarWidthProvider), 400);
      expect(onDisk()['sidebarWidth'], 400);
    });

    test('is 508 px short of a small window, and never under 224', () {
      // The smallest window at 100, 125 and 150 %, and one smaller still.
      expect(SidebarWidth.maximumIn(1100), 420);
      expect(
        SidebarWidth.maximumIn(880),
        moreOrLessEquals(370.67, epsilon: .01),
      );
      expect(SidebarWidth.maximumIn(1100 / 1.5), moreOrLessEquals(224));
      expect(SidebarWidth.maximumIn(600), 224);
    });
  });

  /// None of the callers waits for its change, so two can be asked for at once
  /// (#78). Each reads the whole file and writes it back.
  group('changes asked for at the same time', () {
    test('all reach the file', () async {
      WindowChrome.launchDisplayId = 'panel';
      final asked = [
        geometry.save(),
        WindowChrome.setScale(0.9),
        WindowChrome.setSidebarCollapsed(true),
      ];
      await WindowGeometry.written;

      final json = onDisk();
      expect(json['width'], geometry.bounds.width);
      expect(json['scales'], {'panel': 0.9});
      expect(json['studiesPaneCollapsed'], isTrue);
      await Future.wait(asked);
    });

    test('and so does one asked for while the last is still waiting', () async {
      WindowChrome.launchDisplayId = 'panel';
      final first = WindowChrome.setScale(0.9);
      final waiting = geometry.save();
      await first;
      await WindowChrome.setSidebarCollapsed(true);
      await waiting;

      final json = onDisk();
      expect(json['studiesPaneCollapsed'], isTrue);
      expect(json['scales'], {'panel': 0.9});
      expect(json['width'], geometry.bounds.width);
    });

    test('are read back by whoever asks after them', () async {
      final asked = WindowChrome.setSidebarCollapsed(true);
      expect(await WindowChrome.sidebarCollapsed(), isTrue);
      await asked;
    });

    test('are not held up by one that fails', () async {
      final failing = WindowGeometry.saveMeasured(
        () async => throw StateError('no window'),
      );
      await WindowChrome.setSidebarCollapsed(true);

      expect(onDisk()['studiesPaneCollapsed'], isTrue);
      await failing;
    });

    test('a pane toggled before the file was read stays put', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(sidebarCollapsedProvider), isFalse);
      container.read(sidebarCollapsedProvider.notifier).toggle();
      await WindowGeometry.written;
      await pumpEventQueue();

      expect(container.read(sidebarCollapsedProvider), isTrue);
      expect(onDisk()['studiesPaneCollapsed'], isTrue);
    });

    test('a pane left alone takes the file\'s answer', () async {
      file().writeAsStringSync('{"studiesPaneCollapsed": true}');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(sidebarCollapsedProvider), isFalse);
      await WindowGeometry.written;
      await pumpEventQueue();

      expect(container.read(sidebarCollapsedProvider), isTrue);
    });
  });

  /// The scale moved in beside the pane (#48), and the file now has a third
  /// writer — which is the risk this whole file was written about. Since #56
  /// it is one scale per display, so each test names the display it is on.
  group('the scale', () {
    // A 14" laptop at 150 % and the 27" panel it docks to.
    const laptop = Display(
      id: r'MONITOR\LEN40B2\{4d36e96e}\0000',
      size: Size(1280, 720),
      visibleSize: Size(1280, 672),
    );
    const panel = Display(
      id: r'MONITOR\DEL40F4\{4d36e96e}\0003',
      size: Size(2560, 1440),
      visibleSize: Size(2560, 1392),
    );

    // Under `flutter test` there is no window to ask which display it is on,
    // so `setScale` falls back to the one the app launched on.
    void launchedOn(Display display) =>
        WindowChrome.launchDisplayId = display.id;

    test('a stored value is read back, and wins', () async {
      launchedOn(laptop);
      await WindowChrome.setScale(0.9);
      expect(await WindowChrome.scaleFor(laptop), 0.9);
    });

    test('each display keeps its own', () async {
      // **The case #56 exists for.** A laptop that first ran docked carried
      // the panel's 100 % onto its own screen, the cramped case this whole
      // effort is about.
      launchedOn(panel);
      await WindowChrome.setScale(1.25);
      launchedOn(laptop);
      await WindowChrome.setScale(0.7);

      expect(await WindowChrome.scaleFor(panel), 1.25);
      expect(await WindowChrome.scaleFor(laptop), 0.7);
    });

    test('a display never seen is measured, not given the last one', () async {
      launchedOn(panel);
      await WindowChrome.setScale(1.5);
      // The panel's choice is the other screen's answer, so it is exactly the
      // wrong thing to hand the laptop.
      expect(await WindowChrome.scaleFor(laptop), 0.8);
      // And the measurement is written down, so it is a stored value now.
      expect((onDisk()['scales'] as Map)[laptop.id], 0.8);
    });

    test('a scale from before #56 is adopted, not re-derived', () async {
      file().writeAsStringSync('{"scale": 0.9, "maximized": true}');
      expect(await WindowChrome.scaleFor(laptop), 0.9);

      final json = onDisk();
      expect(json.containsKey('scale'), isFalse);
      expect((json['scales'] as Map)[laptop.id], 0.9);
      expect(json['maximized'], isTrue);
      // Adopted once: the next display is measured.
      expect(await WindowChrome.scaleFor(panel), AppScale.noScale);
    });

    test('does not drop the keys beside it', () async {
      launchedOn(laptop);
      await geometry.save();
      await WindowChrome.setSidebarCollapsed(true);
      await WindowChrome.setScale(0.9);

      final json = onDisk();
      expect((json['scales'] as Map)[laptop.id], 0.9);
      expect(json['studiesPaneCollapsed'], isTrue);
      expect(json['maximized'], geometry.maximized);
      expect(json['width'], geometry.bounds.width);
    });

    test('and is not dropped BY the keys beside it', () async {
      launchedOn(laptop);
      await WindowChrome.setScale(0.7);
      // A window move writes geometry through a different path entirely.
      await geometry.save();
      expect(await WindowChrome.scaleFor(laptop), 0.7);
    });

    test('an out-of-range value is clamped, not honoured', () async {
      launchedOn(laptop);
      await WindowChrome.setScale(9);
      expect(await WindowChrome.scaleFor(laptop), AppScale.maxScale);
    });

    test(
      'a hand-edited value that is not a number is treated as absent',
      () async {
        file().writeAsStringSync(
          jsonEncode({
            'scales': {laptop.id: 'big please'},
          }),
        );
        expect(await WindowChrome.scaleFor(laptop), 0.8);
      },
    );

    test(
      'a hand-edited table that is not a map is treated as absent',
      () async {
        file().writeAsStringSync('{"scales": [0.7]}');
        expect(await WindowChrome.scaleFor(laptop), 0.8);
      },
    );
  });

  /// Which display a scale is read for at launch (#56): the one the window is
  /// about to open on, by the rule `restore` places it.
  group('the display a window opens on', () {
    const primary = Display(
      id: 'panel',
      size: Size(2560, 1440),
      visibleSize: Size(2560, 1392),
    );
    const laptop = Display(
      id: 'laptop',
      size: Size(1280, 720),
      visiblePosition: Offset(2560, 0),
      visibleSize: Size(1280, 672),
    );
    const both = [primary, laptop];

    Display on(Rect? bounds, [List<Display> displays = both]) =>
        WindowGeometry.displayFor(bounds, displays, primary);

    test('is the one the stored window covers most', () {
      expect(on(const Rect.fromLTWH(2600, 20, 1200, 600)).id, 'laptop');
      // Straddling: the larger share wins.
      expect(on(const Rect.fromLTWH(2400, 20, 1200, 600)).id, 'laptop');
      expect(on(const Rect.fromLTWH(1800, 20, 1200, 600)).id, 'panel');
    });

    test('is the primary on a first run', () {
      // **Not only a first run's default.** Before #56 the first-run scale
      // was measured on the primary even when the window then restored onto
      // the laptop's own panel.
      expect(on(null).id, 'panel');
    });

    test('is the primary when the stored display has gone', () {
      // Undocked: `restore` fits the default to the primary, so the scale
      // must be the primary's too.
      expect(
        on(const Rect.fromLTWH(2600, 20, 1200, 600), [primary]).id,
        'panel',
      );
    });
  });

  /// The first-run default (#48), which is arithmetic and needs no file.
  group('the scale a screen deserves', () {
    double forWorkArea(double w, double h) =>
        WindowChrome.defaultScaleIn(Rect.fromLTWH(0, 0, w, h));

    test('a 14-inch laptop opens at the scale #49 measured', () {
      // 1920x1080 at Windows' default 150 % scaling is a 1280x720 *screen*, and
      // a ~48 px taskbar leaves this **work area** — which is what the
      // derivation is handed. #50 lowered `comfortableSize`'s height to 840 for
      // exactly this: at 900 the height term dragged the target to 0.7, one
      // step below what #49 measured on this very screen.
      expect(forWorkArea(1280, 672), 0.8);
      // And the full-screen figure, for a machine with the taskbar hidden.
      expect(forWorkArea(1280, 720), 0.8);
    });

    test('other real screens, work area rather than panel', () {
      expect(forWorkArea(1366, 720), 0.8);
      expect(forWorkArea(1536, 816), 0.9);
      expect(forWorkArea(1920, 1032), AppScale.noScale);
    });

    test('never zooms in on a large monitor', () {
      // Wanting it bigger is a preference, not a fit problem, and guessing at a
      // preference is how a setting gets a reputation for meddling.
      expect(forWorkArea(2560, 1080), AppScale.noScale);
      expect(forWorkArea(3840, 2160), AppScale.noScale);
    });

    test('the short axis decides, not the wide one', () {
      // An ultrawide is not a big screen vertically, and height is what a short
      // work area is actually short of.
      expect(forWorkArea(3440, 900), AppScale.noScale);
      expect(forWorkArea(3440, 800), 0.9);
      expect(forWorkArea(3440, 640), 0.7);
    });

    test('a screen smaller than any step still gets the floor', () {
      expect(forWorkArea(800, 480), AppScale.steps.first);
    });
  });

  /// What the window may shrink to, now that the scale changes how much of the
  /// app a given window holds (#50).
  group('the floor moves with the scale, downwards only', () {
    test('zooming out lowers it', () {
      // Compared with a tolerance: 1100 * 0.7 is 770.0000000000001 in binary
      // floating point, and a window minimum does not care about the tail.
      void expectFloor(double scale, double w, double h) {
        final floor = WindowGeometry.minimumSizeAt(scale);
        expect(floor.width, moreOrLessEquals(w));
        expect(floor.height, moreOrLessEquals(h));
      }

      expectFloor(0.8, 880, 560);
      expectFloor(0.7, 770, 490);
    });

    test('at 100 % it is the floor this section always had', () {
      expect(
        WindowGeometry.minimumSizeAt(AppScale.noScale),
        WindowGeometry.minimumSize,
      );
    });

    test('zooming IN never raises it', () {
      // The reason for the min(scale, 1): proportional both ways would demand
      // 1650x1050 at 150 %, which is larger than the whole screen of the 14"
      // laptop this effort exists for.
      expect(WindowGeometry.minimumSizeAt(1.25), WindowGeometry.minimumSize);
      expect(WindowGeometry.minimumSizeAt(1.5), WindowGeometry.minimumSize);
    });

    test('a nonsense scale cannot lower the floor to nothing', () {
      expect(
        WindowGeometry.minimumSizeAt(double.nan),
        WindowGeometry.minimumSize,
      );
      // Clamped to minScale rather than honoured, so the floor is half the
      // original and not nothing.
      expect(
        WindowGeometry.minimumSizeAt(0.0001).width,
        moreOrLessEquals(WindowGeometry.minimumSize.width * AppScale.minScale),
      );
    });

    test('FlowMap can now be half of a 1920 screen', () {
      // One of the cases that opened this map: 960 wide, beside a spreadsheet.
      // At 100 % the floor still refuses it, which is correct — the tree would
      // see 960 and the grids cannot lay out in that.
      const half = Rect.fromLTWH(0, 0, 960, 1032);
      expect(WindowGeometry.fitSize(const Size(1600, 1000), half).width, 1100);
      expect(
        WindowGeometry.fitSize(const Size(1600, 1000), half, scale: 0.8).width,
        960,
      );
    });

    test('the default no longer hangs off a short work area', () {
      // 1280x672 is the target laptop. At 100 % the 700 px floor won over the
      // work area and the window was 28 px taller than the screen — deliberate
      // once (the caption stays reachable) but no longer necessary, because the
      // machine opens at 80 % where the floor is 560.
      const work = Rect.fromLTWH(0, 0, 1280, 672);
      expect(
        WindowGeometry.fitSize(WindowGeometry.defaultSize, work).height,
        700,
      );
      expect(
        WindowGeometry.fitSize(
          WindowGeometry.defaultSize,
          work,
          scale: 0.8,
        ).height,
        672,
      );
    });
  });
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
