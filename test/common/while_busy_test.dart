import 'dart:async';

import 'package:flowmap/src/common/while_busy.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// An export or an import leaves the app awake, so something has to stop the
/// second click and say that the first one landed.
void main() {
  late Completer<String> work;
  late Future<String> result;
  var presses = 0;

  Future<void> start(WidgetTester tester, {String language = 'en'}) async {
    work = Completer();
    presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // As the app has it: the screen has a navigator of its own, and what is
        // beside it has to be covered as well.
        home: Column(
          children: [
            TextButton(onPressed: () => presses++, child: const Text('Beside')),
            Expanded(
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (context) => TextButton(
                    onPressed: () {
                      presses++;
                      result = whileBusy(context, () => work.future);
                    },
                    child: const Text('Export'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Export'));
    await tester.pump();
  }

  Future<void> pressAgain(WidgetTester tester) async {
    await tester.tap(find.text('Export'), warnIfMissed: false);
    await tester.tap(find.text('Beside'), warnIfMissed: false);
    await tester.pump();
  }

  testWidgets('nothing can be pressed or left until the work is done', (
    tester,
  ) async {
    await start(tester);
    await pressAgain(tester);
    expect(presses, 1);
    // Back, and a click beside the bar, are ways out of a dialog.
    await tester.binding.handlePopRoute();
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Not greyed, and not announced as something a click takes away.
    final cover = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(cover.color, isNull);
    expect(cover.dismissible, isFalse);

    work.complete('done');
    await tester.pump();
    await tester.pump();
    expect(await result, 'done');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await pressAgain(tester);
    expect(presses, greaterThan(1));
  });

  testWidgets('a bar shows after a moment, not at once', (tester) async {
    double opacity() => tester
        .widget<Opacity>(
          find.ancestor(
            of: find.byType(LinearProgressIndicator),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;

    await start(tester);
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 1);
    work.complete('done');
    await tester.pump();
  });

  for (final (language, words) in [
    ('en', 'Working on the file…'),
    ('es', 'Trabajando en el archivo…'),
    ('pt', 'Trabalhando no arquivo…'),
  ]) {
    testWidgets('the bar has words, for a screen reader too, in $language', (
      tester,
    ) async {
      await start(tester, language: language);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(words), findsOneWidget);
      expect(find.semantics.byLabel(words), findsOne);
      work.complete('done');
      await tester.pump();
    });
  }

  testWidgets('work that fails uncovers the window too', (tester) async {
    await start(tester);
    final failed = expectLater(result, throwsStateError);
    work.completeError(StateError('no'));
    await tester.pump();
    await tester.pump();
    await failed;
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a window that has gone meanwhile is left alone', (tester) async {
    await start(tester);
    await tester.pumpWidget(const SizedBox());
    work.complete('done');
    await tester.pump();
    expect(await result, 'done');
  });
}
