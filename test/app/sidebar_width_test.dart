import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flowmap/src/app/sidebar.dart';
import 'package:flowmap/src/app/sidebar_edge.dart';
import 'package:flowmap/src/app/sidebar_entry.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/flow/presentation/flow_tab.dart';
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

  /// Whether the edge has its line in the focus colour.
  bool isLit(WidgetTester tester) => tester
      .widgetList<VerticalDivider>(
        find.descendant(of: edge, matching: find.byType(VerticalDivider)),
      )
      .any((line) => line.color == Palette.of(Brightness.light).focus);

  /// Whether what has the keyboard is in a [T].
  bool within<T extends Widget>() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<T>() !=
      null;

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await app.settle(tester);
  }

  Future<void> focusOn(WidgetTester tester, Finder control) async {
    Focus.of(tester.element(control)).requestFocus();
    await app.settle(tester);
  }

  /// Collapses or opens the sidebar with the keyboard, which leaves the pointer
  /// where it is.
  Future<void> toggleWithKeys(WidgetTester tester, IconData icon) async {
    await focusOn(tester, find.byIcon(icon));
    await key(tester, LogicalKeyboardKey.enter);
  }

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  Future<TestGesture> press(
    WidgetTester tester, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) => tester.startGesture(tester.getCenter(edge), kind: kind);

  Future<void> drag(
    WidgetTester tester,
    double by, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) async {
    final pointer = await press(tester, kind: kind);
    await pointer.moveBy(Offset(by, 0));
    await pointer.up();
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

    for (final kind in const [
      PointerDeviceKind.mouse,
      PointerDeviceKind.touch,
      PointerDeviceKind.stylus,
    ]) {
      testWidgets('works by ${kind.name}', (tester) async {
        await app.pump(tester, location: flow());
        await drag(tester, 40, kind: kind);
        expect(widthOf(tester), 264);
        expect(stored()['sidebarWidth'], 264);
      });
    }

    testWidgets('is not what a two-finger scroll over it does', (tester) async {
      await app.pump(tester, location: flow());
      store({});
      final at = tester.getCenter(edge);
      final fingers = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await fingers.panZoomStart(at);
      // Down, and a little to the side, as a hand does.
      for (var i = 1; i <= 10; i++) {
        await fingers.panZoomUpdate(at, pan: Offset(i * 1.0, i * 15.0));
        await tester.pump();
        expect(widthOf(tester), 224);
      }
      await fingers.panZoomEnd();
      await app.settle(tester);
      expect(widthOf(tester), 224);
      expect(stored(), isEmpty);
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

    testWidgets('is written when the pointer lets go, not on the way', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      store({});
      final mouse = await press(tester);
      for (var i = 0; i < 3; i++) {
        await mouse.moveBy(const Offset(20, 0));
        await app.settle(tester);
        expect(stored(), isEmpty);
      }
      await mouse.up();
      await app.settle(tester);
      expect(stored(), {'sidebarWidth': 284});
    });

    testWidgets('is kept when the sidebar is collapsed in the middle of it', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      final mouse = await press(tester);
      await mouse.moveBy(const Offset(40, 0));
      await tester.pump();

      await toggleWithKeys(tester, Icons.menu_open);
      expect(widthOf(tester), Sidebar.collapsedWidth);
      expect(stored()['sidebarWidth'], 264);
      // The button is still down, and there is nothing under it to drag.
      await mouse.moveBy(const Offset(40, 0));
      await mouse.up();
      await app.settle(tester);

      await toggleWithKeys(tester, Icons.menu);
      expect(widthOf(tester), 264);
      expect(isLit(tester), isFalse);
      expect(stored()['sidebarWidth'], 264);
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

  group('a double-click', () {
    Future<void> click(WidgetTester tester, Offset wander) async {
      final mouse = await press(tester);
      if (wander != Offset.zero) await mouse.moveBy(wander);
      await tester.pump();
      await mouse.up();
      await tester.pump();
    }

    // How far the hand moves in the first press and in the second.
    for (final (first, second) in const [
      (Offset.zero, Offset.zero),
      (Offset(2, 0), Offset.zero),
      (Offset.zero, Offset(-3, 0)),
      (Offset(4, 1), Offset(3, -2)),
      (Offset(6, 0), Offset(6, 0)),
    ]) {
      testWidgets('puts the width back with a hand moving $first and $second', (
        tester,
      ) async {
        await app.pump(tester, location: flow());
        await drag(tester, 90);
        expect(widthOf(tester), 314);

        await click(tester, first);
        await tester.pump(const Duration(milliseconds: 120));
        await click(tester, second);
        await app.settle(tester);
        expect(widthOf(tester), 224);
        expect(stored()['sidebarWidth'], 224);
      });
    }

    testWidgets('is not one with a press that went further than 6 px', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      await drag(tester, 90);

      await click(tester, const Offset(7, 0));
      await click(tester, Offset.zero);
      await app.settle(tester);
      expect(widthOf(tester), 321);

      await click(tester, Offset.zero);
      await click(tester, const Offset(7, 0));
      await app.settle(tester);
      expect(widthOf(tester), 328);
      expect(stored()['sidebarWidth'], 328);
    });

    testWidgets('is two clicks, and one alone writes nothing', (tester) async {
      await app.pump(tester, location: flow());
      store({});
      await click(tester, Offset.zero);
      await app.settle(tester);
      expect(widthOf(tester), 224);
      expect(stored(), isEmpty);
    });

    testWidgets('is not two clicks apart, nor a click beside a drag', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      await drag(tester, 90);

      await click(tester, Offset.zero);
      await tester.pump(const Duration(milliseconds: 400));
      await click(tester, Offset.zero);
      await app.settle(tester);
      expect(widthOf(tester), 314);

      await click(tester, Offset.zero);
      await click(tester, const Offset(-30, 0));
      await click(tester, Offset.zero);
      await app.settle(tester);
      expect(widthOf(tester), 284);
      expect(stored()['sidebarWidth'], 284);
    });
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

    testWidgets('takes 160 ms to collapse and to open again', (tester) async {
      await app.pump(tester, location: flow());
      for (final (control, end) in [
        (l10n.sidebarCollapse, 56.0),
        (l10n.sidebarExpand, 224.0),
      ]) {
        await tester.tap(find.byTooltip(control));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(widthOf(tester), inExclusiveRange(56, 224));
        await tester.pump(const Duration(milliseconds: 80));
        expect(widthOf(tester), end);
        await app.settle(tester);
      }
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

    testWidgets('is dragged from where a small window draws it', (
      tester,
    ) async {
      store({'sidebarWidth': 420});
      await app.pump(
        tester,
        location: flow(),
        window: WindowGeometry.minimumSize,
        scale: 1.5,
      );
      expect(widthOf(tester), moreOrLessEquals(224));
      // 30 px of the app's own, at 150 %.
      await drag(tester, -45);
      expect(widthOf(tester), moreOrLessEquals(194));
      expect(stored()['sidebarWidth'], moreOrLessEquals(194));
    });
  });

  group('the edge', () {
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

    testWidgets('is not lit by a keyboard that was on it before a collapse', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      await focusOn(
        tester,
        find.descendant(of: edge, matching: find.byType(MouseRegion)),
      );
      expect(isLit(tester), isTrue);

      await app.tap(tester, find.byTooltip(l10n.sidebarCollapse));
      await app.tap(tester, find.byTooltip(l10n.sidebarExpand));
      expect(within<SidebarEdge>(), isFalse);
      expect(isLit(tester), isFalse);
    });

    testWidgets('is not lit by a pointer that left while it was collapsed', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(edge));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(isLit(tester), isTrue);

      await toggleWithKeys(tester, Icons.menu_open);
      await mouse.moveTo(const Offset(700, 450));
      await toggleWithKeys(tester, Icons.menu);
      expect(isLit(tester), isFalse);
    });

    testWidgets('is passed by the arrows on the way to the screen', (
      tester,
    ) async {
      await app.pump(tester, location: flow());
      for (final row in [l10n.navResults, l10n.navResources]) {
        await focusOn(
          tester,
          find.descendant(of: sidebar, matching: find.text(row)),
        );
        expect(within<Sidebar>(), isTrue);
        await key(tester, LogicalKeyboardKey.arrowRight);
        expect(within<FlowTab>(), isTrue, reason: row);
        await key(tester, LogicalKeyboardKey.arrowRight);
        expect(widthOf(tester), 224);
      }

      // And not by Tab, from the last control before it.
      await focusOn(
        tester,
        find.descendant(of: sidebar, matching: find.text('100%')),
      );
      await key(tester, LogicalKeyboardKey.tab);
      expect(within<SidebarEdge>(), isTrue);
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

      // From the first control to the edge, with every one of them before it:
      // the mark's, the project, New study, three studies and their menus, two
      // places of the project, four at the foot, and the scale.
      await focusOn(tester, find.byIcon(Icons.menu_open));
      var stops = 0;
      while (within<Sidebar>() && stops < 40) {
        stops++;
        await key(tester, LogicalKeyboardKey.tab);
      }
      expect(stops, 16);
      expect(within<SidebarEdge>(), isTrue);
      expect(isLit(tester), isTrue);

      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(widthOf(tester), 240);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      expect(widthOf(tester), 208);
      expect(stored()['sidebarWidth'], 208);
      for (var i = 0; i < 5; i++) {
        await key(tester, LogicalKeyboardKey.arrowLeft);
      }
      expect(widthOf(tester), 176);

      await key(tester, LogicalKeyboardKey.tab);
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

        // Every line that is cut off says all of itself on hover, the app's own
        // name included.
        final cut = <String>[];
        for (final line in tester.elementList(
          find.descendant(of: sidebar, matching: find.byType(RichText)),
        )) {
          final paragraph = line.renderObject! as RenderParagraph;
          final whole = paragraph.getMaxIntrinsicWidth(double.infinity);
          if (whole <= paragraph.size.width + 0.01) continue;
          final said = paragraph.text.toPlainText();
          cut.add(said);
          expect(
            line.findAncestorWidgetOfExactType<Tooltip>()?.message,
            startsWith(said),
          );
        }
        expect(cut, contains('FlowMap'));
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
      await app.db
          .update(app.db.projects)
          .write(
            const ProjectsCompanion(name: Value('Cladding with a third shift')),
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
      final project = 'Cladding with a third shift\n${l10n.projectMenu}';
      expect(tooltip(project), findsOneWidget);
      expect(tooltip('Cell 2C\nCell 2 · Line 2C'), findsNothing);

      await drag(tester, 150);
      expect(tooltip(whole), findsNothing);
      expect(tooltip(project), findsNothing);
      expect(tooltip('Cell 2 · Line 2B'), findsOneWidget);
    });
  });
}
