import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/app/sidebar.dart';
import 'package:flowmap/src/app/sidebar_edge.dart';
import 'package:flowmap/src/app/sidebar_entry.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/projects/presentation/workspace_header.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'shell_app.dart';

/// The sidebar's edge, and the width it is dragged to (DESIGN.md §12.1, #138).
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  String flow() =>
      '/projects/${app.projectId}/studies/${app.studies.first.id}/flow';

  final sidebar = find.byType(Sidebar);
  final edge = find.byType(SidebarEdge);

  double widthOf(WidgetTester tester) => tester.getSize(sidebar).width;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  Future<TestGesture> press(WidgetTester tester) => tester.startGesture(
    tester.getCenter(edge),
    kind: PointerDeviceKind.mouse,
  );

  Future<void> drag(WidgetTester tester, double by) async {
    final mouse = await press(tester);
    await mouse.moveBy(Offset(by, 0));
    await mouse.up();
    await app.settle(tester);
  }

  Map<String, Object?> stored() =>
      (jsonDecode(
                File(
                  p.join(app.folder.path, WindowGeometry.fileName),
                ).readAsStringSync(),
              )
              as Map)
          .cast();

  void store(Map<String, Object?> window) => File(
    p.join(app.folder.path, WindowGeometry.fileName),
  ).writeAsStringSync(jsonEncode(window));

  group('dragging the edge', () {
    testWidgets('takes the sidebar with it, and the screen has the rest', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      expect(widthOf(tester), 224);

      final mouse = await press(tester);
      var width = 224.0;
      for (final by in [30.0, 50.0, -70.0, -40.0, 6.0]) {
        await mouse.moveBy(Offset(by, 0));
        // One frame, with no time passed: nothing is on its way there.
        await tester.pump();
        width += by;
        expect(widthOf(tester), width);
        final screen = tester.getRect(find.byType(WorkspaceHeader));
        expect(screen.left, width + 1);
        expect(screen.right, 1440);
        expect(tester.takeException(), isNull);
      }
      await mouse.up();
      await app.settle(tester);
      expect(widthOf(tester), 200);
    });

    testWidgets('stops at the limits, and starts again where it stopped', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      final mouse = await press(tester);

      await mouse.moveBy(const Offset(300, 0));
      await tester.pump();
      expect(widthOf(tester), 420);
      // Back to 104 past the limit, and then 10 short of it.
      await mouse.moveBy(const Offset(-50, 0));
      await tester.pump();
      expect(widthOf(tester), 420);
      await mouse.moveBy(const Offset(-64, 0));
      await tester.pump();
      expect(widthOf(tester), 410);

      await mouse.moveBy(const Offset(-400, 0));
      await tester.pump();
      expect(widthOf(tester), 176);
      await mouse.up();
      await app.settle(tester);
    });

    testWidgets('keeps the edge under the pointer when zoomed', (tester) async {
      await app.pump(
        tester,
        location: flow(),
        window: const Size(2160, 1350),
        scale: 1.5,
      );
      await drag(tester, 75);
      expect(widthOf(tester), 274);
    });

    testWidgets('refits a map that nobody has zoomed, and no other', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      TransformationController view() => tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      double zoom() => view().value.getMaxScaleOnAxis();

      final fitted = zoom();
      await drag(tester, 100);
      expect(zoom(), lessThan(fitted));

      final chosen = Matrix4.diagonal3Values(0.9, 0.9, 0.9);
      view().value = chosen;
      await drag(tester, -60);
      expect(view().value, chosen);
    });

    testWidgets('is not possible while it is collapsed', (tester) async {
      await app.pump(tester, location: flow());
      await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      expect(widthOf(tester), Sidebar.collapsedWidth);
      expect(tester.getSize(edge).width, 0);

      await tester.dragFrom(
        const Offset(Sidebar.collapsedWidth - 2, 450),
        const Offset(100, 0),
        kind: PointerDeviceKind.mouse,
      );
      await app.settle(tester);
      expect(widthOf(tester), Sidebar.collapsedWidth);
      expect(stored(), isNot(contains('sidebarWidth')));
    });
  });

  testWidgets('a double-click puts the width back', (tester) async {
    await app.pump(tester, location: flow());
    await drag(tester, 90);
    expect(widthOf(tester), 314);

    for (var i = 0; i < 2; i++) {
      await tester.tap(edge, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
    }
    await app.settle(tester);
    expect(widthOf(tester), 224);
    expect(stored()['sidebarWidth'], 224);
  });

  group('the width', () {
    testWidgets('outlives a collapse and a restart', (tester) async {
      await app.pump(tester, location: flow());
      await drag(tester, 76);

      await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      expect(widthOf(tester), Sidebar.collapsedWidth);
      await app.tap(tester, find.byTooltip(l10n.sidebarExpand));
      expect(widthOf(tester), 300);

      await tester.pumpWidget(const SizedBox());
      await app.pump(tester, location: flow());
      expect(widthOf(tester), 300);
    });

    testWidgets('is 224 for a file from before it could be chosen', (
      tester,
    ) async {
      store({'maximized': true, 'studiesPaneCollapsed': false});
      await app.pump(tester, location: flow());
      expect(widthOf(tester), 224);
    });

    testWidgets('gives way in a small window, and comes back', (tester) async {
      store({'sidebarWidth': 420});
      // The smallest window at 100 % has room for all of it.
      await app.pump(
        tester,
        location: flow(),
        window: WindowGeometry.minimumSize,
      );
      expect(widthOf(tester), 420);

      // Zoomed in it has not, and there the sidebar is as it opens.
      await app.pump(
        tester,
        location: flow(),
        window: WindowGeometry.minimumSize,
        scale: 1.5,
      );
      expect(widthOf(tester), moreOrLessEquals(224));
      // Pulling at an edge that has nowhere to go chooses nothing.
      await drag(tester, 60);
      expect(widthOf(tester), moreOrLessEquals(224));
      expect(stored()['sidebarWidth'], 420);

      tester.view.physicalSize = const Size(2160, 1350);
      await app.settle(tester);
      expect(widthOf(tester), 420);
    });
  });

  group('the edge', () {
    final focus = Palette.of(Brightness.light).focus;

    bool isLit(WidgetTester tester) => tester
        .widgetList<VerticalDivider>(
          find.descendant(of: edge, matching: find.byType(VerticalDivider)),
        )
        .any((line) => line.color == focus);

    MouseCursor? cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);

    testWidgets('says that it can be dragged', (tester) async {
      await app.pump(tester, location: flow());
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer(location: const Offset(700, 450));
      await tester.pump();
      expect(isLit(tester), isFalse);
      expect(cursor(), isNot(SystemMouseCursors.resizeLeftRight));

      await mouse.moveTo(tester.getCenter(edge));
      await tester.pump();
      expect(isLit(tester), isTrue);
      expect(cursor(), SystemMouseCursors.resizeLeftRight);

      // Dragged past its limit, where the pointer is no longer over it.
      await mouse.down(tester.getCenter(edge));
      await mouse.moveBy(const Offset(400, 0));
      await tester.pump();
      await tester.pump();
      expect(isLit(tester), isTrue);

      await mouse.up();
      await app.settle(tester);
      expect(isLit(tester), isFalse);
      await mouse.removePointer();
    });

    testWidgets('takes no room from the rows beside it', (tester) async {
      await app.pump(tester, location: flow());
      final row = tester.getRect(find.byType(SidebarEntry).first);
      expect(row.right, lessThan(tester.getRect(edge).left));
      expect(tester.getRect(edge).right, 225);
    });

    testWidgets('comes after the sidebar with Tab, and moves with the arrows', (
      tester,
    ) async {
      await app.pump(tester, location: flow());

      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await app.settle(tester);
      }

      bool within<T extends Widget>() =>
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<T>() !=
          null;

      // From the first control to the edge, with every one of them before it:
      // the mark's, the project, New study, three studies and their menus, two
      // places of the project, four at the foot, and the scale.
      Focus.of(tester.element(find.byIcon(Icons.menu_open))).requestFocus();
      await tester.pump();
      var stops = 0;
      while (within<Sidebar>() && stops < 40) {
        stops++;
        await key(LogicalKeyboardKey.tab);
      }
      expect(stops, 16);
      expect(within<SidebarEdge>(), isTrue);
      expect(isLit(tester), isTrue);

      await key(LogicalKeyboardKey.arrowRight);
      expect(widthOf(tester), 240);
      await key(LogicalKeyboardKey.arrowLeft);
      await key(LogicalKeyboardKey.arrowLeft);
      expect(widthOf(tester), 208);
      expect(stored()['sidebarWidth'], 208);
      for (var i = 0; i < 5; i++) {
        await key(LogicalKeyboardKey.arrowLeft);
      }
      expect(widthOf(tester), 176);

      await key(LogicalKeyboardKey.tab);
      expect(within<SidebarEdge>(), isFalse);
      expect(within<Sidebar>(), isFalse);
      expect(isLit(tester), isFalse);
    });

    for (final (language, name) in [
      ('en', 'Sidebar width'),
      ('es', 'Ancho de la barra lateral'),
      ('pt', 'Largura da barra lateral'),
    ]) {
      testWidgets('has a name and a value to a screen reader in $language', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await app.pump(tester, location: flow(), locale: Locale(language));

        final node = find.semantics.byLabel(name);
        expect(
          node,
          isSemantics(
            label: name,
            value: '224 px',
            increasedValue: '240 px',
            decreasedValue: '208 px',
            isSlider: true,
            isFocusable: true,
            hasIncreaseAction: true,
            hasDecreaseAction: true,
          ),
        );
        tester.semantics.increase(node);
        await app.settle(tester);
        expect(widthOf(tester), 240);
        semantics.dispose();
      });
    }
  });

  group('at its narrowest', () {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('the sidebar has room for itself in $locale', (tester) async {
        await app.storeRun();
        store({'sidebarWidth': 176});
        await app.pump(
          tester,
          location: flow(),
          window: WindowGeometry.minimumSize,
          scale: 1.5,
          locale: locale,
        );
        expect(widthOf(tester), 176);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a name that is cut off is said in full on hover', (
      tester,
    ) async {
      await (app.db.update(
        app.db.studies,
      )..where((s) => s.id.equals(app.studies.first.id))).write(
        const StudiesCompanion(name: Value('Cell 2B with one shift more')),
      );
      await app.pump(tester, location: flow());

      // Not `byTooltip`, which goes by what a screen reader is told.
      Finder tooltip(String message) => find.descendant(
        of: sidebar,
        matching: find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == message,
        ),
      );
      // Above the line it is on, which is the row's own.
      const whole = 'Cell 2B with one shift more\nCell 2 · Line 2B';
      expect(tooltip(whole), findsOneWidget);
      expect(tooltip('Cell 2C\nCell 2 · Line 2C'), findsNothing);

      await drag(tester, 150);
      expect(tooltip(whole), findsNothing);
      expect(tooltip('Cell 2 · Line 2B'), findsOneWidget);
    });
  });
}
