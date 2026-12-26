import 'package:flowmap/src/common/cut_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const name = 'Cladding with a third shift';

  Future<void> pump(WidgetTester tester, double width) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: const CutText(name, tooltip: 'Cell 2'),
          ),
        ),
      ),
    ),
  );

  testWidgets('a line with no room says all of itself on hover', (
    tester,
  ) async {
    await pump(tester, 60);
    expect(
      tester.widget<Tooltip>(find.byType(Tooltip)).message,
      '$name\nCell 2',
    );
    await pump(tester, 700);
    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets('a screen reader hears the line once, cut off or not', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final width in [60.0, 700.0]) {
      await pump(tester, width);
      expect(
        tester.getSemantics(find.text(name)),
        isSemantics(label: name, tooltip: ''),
      );
    }
    semantics.dispose();
  });
}
