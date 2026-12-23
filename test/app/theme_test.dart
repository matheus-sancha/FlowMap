import 'package:flowmap/src/app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// `material_ui` lightened the default barrier behind a dialog to 32 % black
/// when Material left the Flutter SDK (#62). The theme keeps the 54 % every
/// FlowMap dialog has had, in both brightnesses.
void main() {
  for (final theme in [FlowMapTheme.light(), FlowMapTheme.dark()]) {
    testWidgets('a ${theme.brightness.name} dialog dims the page behind it '
        'as it always has', (tester) async {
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
  }
}
