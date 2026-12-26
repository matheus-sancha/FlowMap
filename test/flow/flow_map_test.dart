import 'dart:ui' as ui;

import 'package:flowmap/src/app/tokens.dart';
import 'package:flowmap/src/features/flow/application/flow_data_source.dart';
import 'package:flowmap/src/features/flow/application/flow_layout.dart';
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flowmap/src/features/flow/application/flow_view.dart';
import 'package:flowmap/src/features/flow/presentation/step_panel.dart';
import 'package:flowmap/src/features/studies/application/studies_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flowmap/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_app.dart';

/// The Flow view over the example, in the window the map was drawn for: what can
/// be read on it, and what can be done from it (DESIGN.md §5.2 to §5.4, §12.2).
void main() {
  final l10n = AppLocalizationsEn();
  late ShellApp app;

  setUpAll(loadRealFont);
  setUp(() async => app = await ShellApp.open());
  tearDown(() => app.close());

  final map = find.byType(InteractiveViewer);
  Finder onMap(Finder what) => find.descendant(of: map, matching: what);

  /// The parts of the map, by the names of their widgets.
  Finder part(String name) =>
      onMap(find.byWidgetPredicate((w) => '${w.runtimeType}' == name));

  FlowView viewOf(int study) =>
      app.container.read(flowViewProvider(app.studies[study].id)).value!;

  /// Opens a study's flow in October 2026, which the example has demand for.
  Future<void> open(
    WidgetTester tester, {
    int study = 0,
    Locale locale = const Locale('en'),
  }) async {
    final id = app.studies[study].id;
    await app.pump(
      tester,
      location: '/projects/${app.projectId}/studies/$id/flow',
      locale: locale,
    );
    final period = app.container.read(viewedPeriodProvider(id).notifier);
    while (app.container
        .read(viewedPeriodProvider(id))
        .anchor
        .isAfter(DateTime(2026, 10))) {
      period.previous();
    }
    await app.settle(tester);
  }

  Future<void> show(WidgetTester tester, FlowDataSource source) async {
    app.container
        .read(flowDataSourceSelectionProvider(app.studies.first.id).notifier)
        .select(source);
    await app.settle(tester);
  }

  TransformationController zoomOf(WidgetTester tester) =>
      tester.widget<InteractiveViewer>(map).transformationController!;

  Future<void> zoomTo(WidgetTester tester, double scale) async {
    zoomOf(tester).value = Matrix4.diagonal3Values(scale, scale, scale);
    await app.settle(tester);
  }

  /// Every word on the map and the size it is on the screen, the ones painted
  /// into a symbol included.
  List<({String text, double size})> wordsOf(WidgetTester tester) {
    double scaleOf(RenderObject object) =>
        object.getTransformTo(null).getMaxScaleOnAxis();
    // What Inter stands over its baseline, over its size. Not its line, which
    // the engine rounds to a whole pixel.
    final ascent =
        (TextPainter(
          text: const TextSpan(
            text: 'x',
            style: TextStyle(fontFamily: appFontFamily, fontSize: 100),
          ),
          textDirection: TextDirection.ltr,
        )..layout()).computeLineMetrics().first.ascent /
        100;

    return [
      for (final object in tester.renderObjectList<RenderParagraph>(
        onMap(find.byType(RichText)),
      ))
        if (object.text.style?.fontFamily != 'MaterialIcons')
          (
            text: object.text.toPlainText(),
            size: object.text.style!.fontSize! * scaleOf(object),
          ),
      for (final object in tester.renderObjectList<RenderCustomPaint>(
        onMap(find.byType(CustomPaint)),
      ))
        for (final (paragraph, scale, _) in _painted(object))
          (
            text: 'painted by ${object.painter.runtimeType}',
            size:
                paragraph.computeLineMetrics().first.ascent /
                ascent *
                scale *
                scaleOf(object),
          ),
    ];
  }

  /// Where the words in the channels are, on the screen.
  List<Rect> channelWords(WidgetTester tester) {
    final links = tester
        .renderObjectList<RenderCustomPaint>(onMap(find.byType(CustomPaint)))
        .singleWhere(
          (paint) => '${paint.painter.runtimeType}' == 'FlowConnectionsPainter',
        );
    final toScreen = links.getTransformTo(null);
    return [
      for (final (paragraph, scale, offset) in _painted(links))
        MatrixUtils.transformRect(
          toScreen,
          (offset * scale) &
              Size(paragraph.longestLine, paragraph.height) * scale,
        ),
    ];
  }

  /// Everything readable, with a hair for what a matrix costs in the last digit.
  void expectReadable(WidgetTester tester) {
    final words = wordsOf(tester);
    expect(words.length, greaterThan(40));
    expect(
      words.where((word) => word.size < FlowDetail.minTextOnScreen - 1e-6),
      isEmpty,
    );
  }

  group('opened at 1440 x 900', () {
    /// Every box and both ends inside the canvas, at a size that can be read.
    void expectWhole(WidgetTester tester) {
      expect(viewOf(0).nodes, hasLength(7));
      final view = tester.getRect(map);
      for (final end in [l10n.flowSupplier, l10n.flowCustomer]) {
        final rect = tester.getRect(onMap(find.text(end)));
        expect(view.expandToInclude(rect), view, reason: end);
      }
      final boxes = part('_StepBox');
      expect(boxes, findsNWidgets(7));
      for (var i = 0; i < 7; i++) {
        final rect = tester.getRect(boxes.at(i));
        expect(view.expandToInclude(rect), view);
      }
      // The ladder is the lowest thing on it.
      for (final rung in part('_RungLabel').evaluate()) {
        final rect = tester.getRect(find.byElementPredicate((e) => e == rung));
        expect(view.expandToInclude(rect), view);
      }
      expectReadable(tester);
    }

    testWidgets('the whole map is there, and every word on it can be read', (
      tester,
    ) async {
      await open(tester);
      expectWhole(tester);
    });

    testWidgets('and is there still with the panel of any step under it', (
      tester,
    ) async {
      await open(tester);
      for (var i = 0; i < 7; i++) {
        await app.tap(tester, part('_StepBox').at(i));
        expect(find.byType(StepPanel), findsOneWidget);
        expectWhole(tester);
      }
    });

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('nothing in a row is cut short in $locale', (tester) async {
        await open(tester, locale: locale);
        for (final row in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: part('_DataRow'),
            matching: find.byType(RichText),
          ),
        )) {
          expect(row.didExceedMaxLines, isFalse, reason: '${row.text}');
        }
      });
    }

    testWidgets('no word is written over another, with both ends counted', (
      tester,
    ) async {
      await open(tester);
      final studies = app.container.read(studiesRepositoryProvider);
      for (final inbound in [true, false]) {
        await studies.setFlowEnd(
          app.studies.first.id,
          inbound: inbound,
          name: 'Assembly line 2',
          stock: 120,
        );
      }
      await app.settle(tester);
      for (final scale in [null, 1.0]) {
        if (scale != null) await zoomTo(tester, scale);
        final words = [
          for (final word
              in find
                  .descendant(
                    of: map,
                    matching: find.byType(Text),
                    skipOffstage: false,
                  )
                  .evaluate())
            (
              (word.widget as Text).data!,
              tester.getRect(find.byElementPredicate((e) => e == word)),
            ),
        ];
        expect(words.where((word) => word.$1 == '120'), hasLength(2));
        for (final (i, (text, rect)) in words.indexed) {
          for (final (other, at) in words.skip(i + 1)) {
            expect(
              rect.deflate(0.5).overlaps(at.deflate(0.5)),
              isFalse,
              reason: '$text over $other at $scale',
            );
          }
        }
      }
    });

    testWidgets('a flow too long to be read whole starts at its start', (
      tester,
    ) async {
      await open(tester, study: 2);
      expect(viewOf(2).nodes, hasLength(10));
      expectReadable(tester);
      expect(
        tester.getRect(onMap(find.text(l10n.flowSupplier))).left,
        greaterThan(tester.getRect(map).left),
      );
    });
  });

  group('a box', () {
    /// The rows of the second box, by their labels.
    List<String> rows(WidgetTester tester) => [
      for (final row in tester.widgetList(
        find.descendant(
          of: part('_StepBox').at(1),
          matching: find.byWidgetPredicate(
            (w) => '${w.runtimeType}' == '_DataRow',
          ),
        ),
      ))
        // A step with a takt of its own is starred (§6.1.1).
        ((row as dynamic).label as String).replaceAll(' *', ''),
    ];

    testWidgets('has four rows until eight can be read, and then eight', (
      tester,
    ) async {
      await open(tester);
      // The eighth, Equivalent, is there under a demand source (§6.2).
      await show(tester, FlowDataSource.singlePart);

      await zoomTo(tester, FlowDetail.full.minScale - 0.001);
      expect(rows(tester), ['C/T', 'C/O', 'Avail.', 'Occ.']);
      expectReadable(tester);

      await zoomTo(tester, FlowDetail.full.minScale);
      expect(rows(tester), [
        'Process time',
        'Takt C/T',
        'Equivalent',
        'Changeover',
        'Availability',
        'Operators',
        'Shifts',
        'Occupation',
      ]);
      expectReadable(tester);
    });

    testWidgets('keeps the mark on a process time of its own', (tester) async {
      await open(tester);
      await zoomTo(tester, 1);
      final marked = onMap(find.text('${l10n.stepProcessTime} *'));
      expect(marked, findsWidgets);
      for (final label in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: marked, matching: find.byType(RichText)),
      )) {
        expect(label.didExceedMaxLines, isFalse);
      }
    });

    testWidgets('stays where it is when it says more', (tester) async {
      await open(tester);
      Rect box() => MatrixUtils.transformRect(
        Matrix4.inverted(zoomOf(tester).value),
        tester
            .getRect(part('_StepBox').at(1))
            .shift(-tester.getRect(map).topLeft),
      );
      final brief = box();
      await zoomTo(tester, 1);
      expect(rows(tester), hasLength(7));
      expect(box(), rectMoreOrLessEquals(brief, epsilon: 0.01));
    });
  });

  group('a link', () {
    final add = onMap(find.byIcon(Icons.add));

    Future<TestGesture> mouse(WidgetTester tester) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      return mouse;
    }

    /// Fills in the panel an add control opens, for a step on CLD-05.
    Future<void> addStep(WidgetTester tester) async {
      await tester.tap(find.text(l10n.valueNone).first);
      await app.settle(tester);
      await tester.tap(find.text('CLD-05').last);
      await app.settle(tester);
      await app.tap(tester, find.text(l10n.stepSave));
    }

    List<String> titles() => [for (final n in viewOf(0).nodes) n.title];

    testWidgets('writes the rule in every channel, with nothing over it', (
      tester,
    ) async {
      await open(tester);
      final channels = viewOf(0).nodes.where((n) => n.queue?.rule != null);
      final words = channelWords(tester);
      expect(words, hasLength(channels.length));
      expect(words, hasLength(3));
      expect(add, findsNothing);

      // The control comes up beside the word, not on it.
      final pointer = await mouse(tester);
      for (final word in words) {
        await pointer.moveTo(word.center);
        await app.settle(tester);
        expect(add, findsOneWidget);
        final control = tester.getRect(
          find.ancestor(of: add, matching: find.byType(DecoratedBox)).first,
        );
        expect(control.overlaps(word), isFalse);
      }
    });

    testWidgets('has no add control until the pointer is over it', (
      tester,
    ) async {
      await open(tester);
      expect(add, findsNothing);

      final pointer = await mouse(tester);
      // The last link into a box: the example keeps retired inventory rows, so
      // this is not the sixth row that is stored.
      final before = titles();
      final link = tester.getRect(part('_Link').at(6));
      await pointer.moveTo(link.center);
      await app.settle(tester);
      expect(add, findsOneWidget);

      await tester.tap(add);
      await app.settle(tester);
      await addStep(tester);
      expect(titles(), [...before.take(6), 'CLD-05', before.last]);

      await pointer.moveTo(Offset.zero);
      await app.settle(tester);
      expect(add, findsNothing);
    });

    testWidgets('has one while the keyboard is on it', (tester) async {
      await open(tester);
      final before = titles();
      final control = onMap(
        find.bySemanticsLabel(l10n.flowInsertBefore('HBM-14')),
      );

      // By Tab alone, from the top of the window.
      bool there() => Focus.of(
        tester.element(
          find.descendant(of: control, matching: find.byType(AnimatedSwitcher)),
        ),
      ).hasPrimaryFocus;
      expect(there(), isFalse);
      for (var i = 0; i < 80 && !there(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(there(), isTrue);
      await app.settle(tester);
      expect(add, findsOneWidget);
      expect(find.descendant(of: control, matching: add), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await app.settle(tester);
      await addStep(tester);
      expect(titles(), [...before.take(3), 'CLD-05', ...before.skip(3)]);
    });

    testWidgets('takes a step dropped on it, wherever that is stored', (
      tester,
    ) async {
      await open(tester);
      final before = titles();
      Future<void> drag(int step, int link) async {
        final gesture = await tester.startGesture(
          tester.getCenter(part('_StepBox').at(step)),
        );
        await gesture.moveBy(const Offset(30, 0));
        await tester.pump();
        // Every link offers itself while a step is in the air.
        expect(add, findsNWidgets(8));
        await gesture.moveTo(tester.getCenter(part('_Link').at(link)));
        await tester.pump();
        await gesture.up();
        await app.settle(tester);
      }

      await drag(1, 5);
      final [a, b, c, d, e, f, g] = before;
      expect(titles(), [a, c, d, e, b, f, g]);
      expect(add, findsNothing);
    });

    testWidgets(
      'is not needed for the Add step button, which adds at the end',
      (tester) async {
        await open(tester);
        final before = titles();
        await app.tap(tester, find.text(l10n.flowAddStep));
        await addStep(tester);
        expect(titles(), [...before, 'CLD-05']);
      },
    );
  });

  group('the row over the map', () {
    /// What the foot of the screen said before the figures moved up, read off
    /// that build for this study and month.
    const footer = {
      FlowDataSource.flowEquivalent: {
        'Takt': '4.5 d',
        'Process time': '38.8 d',
        'Lead time (working days)': '61.8 d',
        'Lead time (running days)': '86.5 d',
        'Process efficiency': '56.8%',
      },
      FlowDataSource.singlePart: {
        'Takt': '4.5 d',
        'Process time': '19.9 d',
        'Lead time (working days)': '42.9 d',
        'Lead time (running days)': '60.0 d',
        'Equivalent': '0.49',
        'Process efficiency': '40.6%',
      },
      FlowDataSource.weightedVariants: {
        'Takt': '4.5 d',
        'Process time': '19.3 d',
        'Lead time (working days)': '42.3 d',
        'Lead time (running days)': '59.3 d',
        'Equivalent': '0.47',
        'Process efficiency': '39.8%',
      },
    };

    testWidgets('has the figures the footer had', (tester) async {
      await open(tester);
      final figures = find.byWidgetPredicate(
        (w) => '${w.runtimeType}' == '_Metric',
      );
      for (final MapEntry(key: source, value: figure) in footer.entries) {
        await show(tester, source);
        expect(
          {
            for (final w in tester.widgetList(figures))
              (w as dynamic).label as String: (w as dynamic).value as String,
          },
          figure,
          reason: source.name,
        );
        expect(
          tester.getRect(figures.last).bottom,
          lessThan(tester.getRect(map).top),
        );
      }
    });

    testWidgets('names each thing it does', (tester) async {
      await open(tester);
      final row = tester.getRect(find.text(l10n.footerProcessTime).first);
      for (final label in [
        l10n.flowShowing,
        l10n.flowSourceEquivalent,
        l10n.flowAddStep,
        l10n.exportPdf,
      ]) {
        final button = tester.getRect(find.text(label));
        expect(button.top, lessThan(tester.getRect(map).top), reason: label);
      }
      expect(row.top, lessThan(tester.getRect(map).top));
    });

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('is one row in $locale', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        await open(tester, locale: locale);
        final figures = tester.getRect(find.text(l10n.footerPce));
        for (final label in [
          l10n.flowShowing,
          l10n.flowAddStep,
          l10n.exportPdf,
        ]) {
          final control = tester.getRect(find.text(label));
          expect(control.left, greaterThan(figures.right), reason: label);
        }
      });
    }

    testWidgets('changes what the map shows', (tester) async {
      await open(tester);
      await app.tap(tester, find.text(l10n.flowShowing));
      await app.tap(tester, find.text('PN-1001-1').last);
      expect(viewOf(0).dataSource, FlowDataSource.singlePart);
      expect(find.text('PN-1001-1'), findsOneWidget);
      expect(find.text(l10n.demandBatchSize), findsOneWidget);
    });
  });

  testWidgets('zoom goes a step at a time, and fit goes back', (tester) async {
    await open(tester);
    double zoom() => zoomOf(tester).value.getMaxScaleOnAxis();
    final fitted = zoom();
    expect(fitted, inExclusiveRange(FlowDetail.brief.minScale, 0.6));

    await app.tap(tester, find.bySemanticsLabel(l10n.flowZoomIn));
    expect(zoom(), closeTo(fitted * 1.25, 0.001));
    await app.tap(tester, find.bySemanticsLabel(l10n.flowZoomOut));
    expect(zoom(), closeTo(fitted, 0.001));
    await app.tap(tester, find.bySemanticsLabel(l10n.flowZoomIn));
    expect(zoom(), closeTo(fitted * 1.25, 0.001));
    await app.tap(tester, find.bySemanticsLabel(l10n.flowFitToScreen));
    expect(zoom(), closeTo(fitted, 0.001));
  });
}

/// The words [object] draws for itself, each with the scale it is drawn at and
/// where, before that scale.
Iterable<(ui.Paragraph, double, Offset)> _painted(RenderCustomPaint object) {
  final canvas = TestRecordingCanvas();
  object.painter?.paint(canvas, object.size);
  final scales = [1.0];
  final words = <(ui.Paragraph, double, Offset)>[];
  for (final RecordedInvocation(:invocation) in canvas.invocations) {
    final given = invocation.positionalArguments;
    switch (invocation.memberName) {
      case #save:
        scales.add(scales.last);
      case #restore:
        scales.removeLast();
      case #scale:
        scales.last *= given.first as double;
      case #drawParagraph:
        words.add((given[0] as ui.Paragraph, scales.last, given[1] as Offset));
    }
  }
  return words;
}
