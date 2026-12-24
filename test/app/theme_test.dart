import 'dart:convert';
import 'dart:io';

import 'package:flowmap/src/app/theme.dart';
import 'package:flowmap/src/app/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The look, held to the design system's own file (DESIGN.md §12.11).
///
/// `design/tokens.json` is a copy nobody edits by hand, so it is the
/// independent half of every comparison here: a colour retyped wrongly in
/// `tokens.dart` disagrees with it.
void main() {
  final tokens =
      jsonDecode(File('design/tokens.json').readAsStringSync())
          as Map<String, dynamic>;

  /// The token's value in [theme], `light` or `dark`.
  Color token(String name, String theme) {
    final colours = (tokens['color'] as Map)['tokens'] as List;
    final found = colours.cast<Map<String, dynamic>>().singleWhere(
      (t) => t['name'] == name,
    );
    final hex = (found['value'] as Map)[theme] as String;
    return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
  }

  double pixels(Object? value) =>
      double.parse((value! as String).replaceAll('px', ''));

  /// WCAG contrast. `computeLuminance` is the WCAG luminance.
  double contrast(Color a, Color b) {
    final [darker, lighter] = [a.computeLuminance(), b.computeLuminance()]
      ..sort();
    return (lighter + 0.05) / (darker + 0.05);
  }

  final themes = {'light': FlowMapTheme.light(), 'dark': FlowMapTheme.dark()};

  test('no scheme is derived from a seed', () {
    final seeded = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains(
              RegExp(r'ColorScheme\.fromSeed\('),
            ))
          file.path,
    ];
    expect(seeded, isEmpty);
  });

  for (final MapEntry(key: name, value: theme) in themes.entries) {
    group(name, () {
      final scheme = theme.colorScheme;

      test('is for its own brightness', () {
        expect(theme.brightness.name, name);
        expect(scheme.brightness.name, name);
      });

      test('takes its colours from the design system', () {
        final ground = token('ground', name);
        final surface1 = token('surface-1', name);
        final surface2 = token('surface-2', name);
        final line = token('line', name);
        final ink = token('ink', name);
        final muted = token('ink-muted', name);

        expect(scheme.surface, ground);
        expect(theme.scaffoldBackgroundColor, ground);
        expect(theme.appBarTheme.backgroundColor, ground);

        expect(scheme.surfaceContainerLow, surface1);
        expect(theme.cardTheme.color, surface1);
        expect(theme.dialogTheme.backgroundColor, surface1);
        expect(theme.popupMenuTheme.color, surface1);

        expect(scheme.surfaceContainerHighest, surface2);
        expect(scheme.secondaryContainer, surface2);
        expect(
          WidgetStateProperty.resolveAs(
            theme.inputDecorationTheme.fillColor,
            <WidgetState>{},
          ),
          surface2,
        );

        expect(scheme.outlineVariant, line);
        expect(theme.dividerTheme.color, line);
        expect(theme.dividerColor, line);

        expect(scheme.onSurface, ink);
        // The one filled button of a view: ink, with the page's colour on it.
        expect(scheme.primary, ink);
        expect(scheme.onPrimary, ground);

        expect(scheme.onSurfaceVariant, muted);
        expect(scheme.outline, muted);

        expect(scheme.error, token('danger', name));
        expect(scheme.onError, token('on-danger', name));
      });

      test('its text is legible on every surface', () {
        for (final (what, text) in [
          ('ink', scheme.onSurface),
          ('ink-muted', scheme.onSurfaceVariant),
        ]) {
          for (final (where, surface) in [
            ('ground', scheme.surface),
            ('surface-1', scheme.surfaceContainerLow),
            ('surface-2', scheme.surfaceContainerHighest),
          ]) {
            expect(
              contrast(text, surface),
              greaterThanOrEqualTo(4.5),
              reason: '$what on $where',
            );
          }
        }
      });

      test('a caution and an error band are legible too', () {
        for (final surface in [
          scheme.surface,
          scheme.surfaceContainerLow,
          scheme.surfaceContainerHighest,
        ]) {
          expect(contrast(scheme.tertiary, surface), greaterThanOrEqualTo(4.5));
          expect(contrast(scheme.error, surface), greaterThanOrEqualTo(4.5));
        }
        for (final text in [
          scheme.onErrorContainer,
          scheme.onSurface,
          scheme.onSurfaceVariant,
        ]) {
          expect(
            contrast(text, scheme.errorContainer),
            greaterThanOrEqualTo(4.5),
          );
        }
      });

      test('every text style is Inter', () {
        final styles = [
          for (final text in [theme.textTheme, theme.primaryTextTheme]) ...[
            text.displayLarge,
            text.displayMedium,
            text.displaySmall,
            text.headlineLarge,
            text.headlineMedium,
            text.headlineSmall,
            text.titleLarge,
            text.titleMedium,
            text.titleSmall,
            text.bodyLarge,
            text.bodyMedium,
            text.bodySmall,
            text.labelLarge,
            text.labelMedium,
            text.labelSmall,
          ],
        ];
        for (final style in styles) {
          expect(style?.fontFamily, 'Inter');
        }
      });

      test('the type scale is the design system\'s', () {
        final steps = {
          for (final group in (tokens['type'] as Map)['groups'] as List)
            for (final style
                in ((group as Map)['styles'] as List)
                    .cast<Map<String, dynamic>>())
              style['name'] as String: style,
        };
        final text = theme.textTheme;
        for (final (step, style) in [
          ('display', text.displayLarge),
          ('h1', text.displaySmall),
          ('h2', text.headlineMedium),
          ('h3', text.headlineSmall),
          ('h3', text.titleLarge),
          ('body', text.bodyLarge),
          ('small', text.bodyMedium),
          ('data', text.labelLarge),
          ('label', text.labelSmall),
        ]) {
          final token = steps[step]!;
          expect(style!.fontSize, pixels(token['fontSize']), reason: step);
          expect(
            style.fontSize! * style.height!,
            closeTo(pixels(token['lineHeight']), 0.01),
            reason: step,
          );
          expect(
            style.fontWeight!.value,
            int.parse('${token['fontWeight']}'),
            reason: step,
          );
        }
        // What tables, forms and charts are set in lines its digits up.
        for (final style in [
          text.bodyLarge,
          text.bodyMedium,
          text.bodySmall,
          text.labelLarge,
          text.titleSmall,
        ]) {
          expect(
            style!.fontFeatures,
            contains(const FontFeature.tabularFigures()),
          );
        }
      });

      test('controls have 2 px corners, cards and dialogs 6', () {
        final radii = {
          for (final radius
              in ((tokens['radius'] as Map)['tokens'] as List)
                  .cast<Map<String, dynamic>>())
            radius['name'] as String: pixels(radius['value']),
        };
        expect(radii['radius-sm'], 2);
        expect(radii['radius-md'], 6);
        final control = BorderRadius.circular(2);
        final card = BorderRadius.circular(6);

        BorderRadiusGeometry corners(ShapeBorder? shape) =>
            (shape! as RoundedRectangleBorder).borderRadius;

        for (final style in [
          theme.filledButtonTheme.style,
          theme.outlinedButtonTheme.style,
          theme.textButtonTheme.style,
          theme.iconButtonTheme.style,
          theme.segmentedButtonTheme.style,
        ]) {
          expect(corners(style!.shape!.resolve({})), control);
        }
        expect(corners(theme.chipTheme.shape), control);
        for (final states in [
          <WidgetState>{},
          {WidgetState.focused},
          {WidgetState.error},
          {WidgetState.disabled},
        ]) {
          final border = WidgetStateProperty.resolveAs(
            theme.inputDecorationTheme.border,
            states,
          );
          expect((border! as OutlineInputBorder).borderRadius, control);
        }

        expect(corners(theme.cardTheme.shape), card);
        expect(corners(theme.dialogTheme.shape), card);
        expect(corners(theme.datePickerTheme.shape), card);
      });

      test('cards, dialogs and menus cast no shadow and take no tint', () {
        final menu = theme.menuTheme.style!;
        for (final (what, elevation, shadow, tint) in [
          (
            'card',
            theme.cardTheme.elevation,
            theme.cardTheme.shadowColor,
            theme.cardTheme.surfaceTintColor,
          ),
          (
            'dialog',
            theme.dialogTheme.elevation,
            theme.dialogTheme.shadowColor,
            theme.dialogTheme.surfaceTintColor,
          ),
          (
            'date picker',
            theme.datePickerTheme.elevation,
            theme.datePickerTheme.shadowColor,
            theme.datePickerTheme.surfaceTintColor,
          ),
          (
            'popup menu',
            theme.popupMenuTheme.elevation,
            theme.popupMenuTheme.shadowColor,
            theme.popupMenuTheme.surfaceTintColor,
          ),
          (
            'menu',
            menu.elevation!.resolve({}),
            menu.shadowColor!.resolve({}),
            menu.surfaceTintColor!.resolve({}),
          ),
        ]) {
          expect(elevation, 0, reason: what);
          expect(shadow, Colors.transparent, reason: what);
          expect(tint, Colors.transparent, reason: what);
        }
      });

      testWidgets('a field in it is drawn that way', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Column(
                children: [
                  TextField(),
                  TextField(
                    decoration: InputDecoration(border: InputBorder.none),
                  ),
                ],
              ),
            ),
          ),
        );
        InputBorder? drawn(int index) {
          final container = tester.widget(
            find
                .byWidgetPredicate(
                  (w) => w.runtimeType.toString() == '_BorderContainer',
                )
                .at(index),
          );
          return (container as dynamic).border as InputBorder?;
        }

        expect(
          drawn(0),
          OutlineInputBorder(
            borderRadius: BorderRadius.circular(2),
            borderSide: BorderSide(color: token('line', name)),
          ),
        );
        // A theme that set `enabledBorder` would put a box round this one.
        expect(drawn(1), InputBorder.none);
      });

      testWidgets('a focused button is ringed 2 px clear of its edge', (
        tester,
      ) async {
        final focus = FocusNode();
        addTearDown(focus.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(
              child: FilledButton(
                focusNode: focus,
                onPressed: () {},
                child: const Text('Simulate'),
              ),
            ),
          ),
        );
        BorderSide side() =>
            (tester
                        .widget<Material>(
                          find.descendant(
                            of: find.byType(FilledButton),
                            matching: find.byType(Material),
                          ),
                        )
                        .shape!
                    as OutlinedBorder)
                .side;
        expect(side(), BorderSide.none);

        focus.requestFocus();
        await tester.pumpAndSettle();

        expect(side().color, token('focus', name));
        // Its inner edge is 2 px outside the button, its outer edge 4.
        expect(side().strokeInset, -2);
        expect(side().strokeOutset, 4);
      });

      // `material_ui` lightened the default barrier behind a dialog to 32 %
      // black when Material left the Flutter SDK (#62). The theme keeps the
      // 54 % every FlowMap dialog has had, in both brightnesses.
      testWidgets('a dialog dims the page behind it as it always has', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(theme: theme, home: const Scaffold()),
        );
        showDialog<void>(
          context: tester.element(find.byType(Scaffold)),
          builder: (context) => const AlertDialog(title: Text('Delete')),
        );
        await tester.pumpAndSettle();

        final barrier = tester.widget<ModalBarrier>(
          find.byType(ModalBarrier).last,
        );
        expect(barrier.color, const Color(0x8A000000));
      });
    });
  }

  /// Neither can be told by a theme, so each call site has to say it.
  test('no menu brings Material\'s own shadow or pace back', () {
    final missing = <String>[];
    var seen = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final (widget, wanted) in [
        (r'DropdownButton(?:FormField)?', 'elevation: 0,'),
        ('PopupMenuButton', 'popUpAnimationStyle: Motion.menu,'),
      ]) {
        for (final call in RegExp(
          '\\b$widget<[^\\n]*>\\(\\s*([^\\n]*)',
        ).allMatches(source)) {
          seen++;
          if (call[1] != wanted) missing.add('${file.path}: ${call[0]}');
        }
      }
    }
    expect(seen, greaterThan(20));
    expect(missing, isEmpty);
  });

  test('motion stays between 120 and 200 ms', () {
    for (final duration in [
      Motion.fast,
      Motion.base,
      Motion.slow,
      Motion.menu.duration!,
      FlowMapTheme.light()
          .pageTransitionsTheme
          .builders[TargetPlatform.windows]!
          .transitionDuration,
    ]) {
      expect(duration.inMilliseconds, inInclusiveRange(120, 200));
    }
  });

  testWidgets('Inter and its licence ship inside the app', (tester) async {
    await tester.runAsync(() async {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      final inter = manifest.cast<Map<String, dynamic>>().singleWhere(
        (family) => family['family'] == appFontFamily,
      );
      final asset = ((inter['fonts'] as List).single as Map)['asset'] as String;
      final font = await rootBundle.load(asset);
      expect(
        font.buffer.asUint8List(font.offsetInBytes, font.lengthInBytes),
        File('assets/fonts/InterVariable.ttf').readAsBytesSync(),
      );
      expect(
        await rootBundle.loadString('assets/fonts/LICENSE-Inter.txt'),
        contains('SIL Open Font License'),
      );
    });
  });
}
