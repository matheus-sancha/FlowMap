import 'dart:async';

import 'package:flowmap/src/common/unsaved_edits.dart';
import 'package:flutter_test/flutter_test.dart';

/// The question asked before something typed is lost (DESIGN.md §12.2). What the
/// app asks it about is in `test/flow/step_panel_flow_test.dart`.
void main() {
  test('two that ask at once get one question, and its answer', () async {
    final asked = <Completer<bool>>[];
    final unsaved = UnsavedEdits()
      ..hold(() {
        asked.add(Completer());
        return asked.last.future;
      });

    // The window closed while a link is still waiting to be followed.
    final both = [
      Future.value(unsaved.mayLeave()),
      Future.value(unsaved.mayLeave()),
    ];
    expect(asked, hasLength(1));
    asked.single.complete(false);
    expect(await Future.wait(both), [false, false]);

    // Answered, so the next one is a question of its own.
    final next = Future.value(unsaved.mayLeave());
    expect(asked, hasLength(2));
    asked.last.complete(true);
    expect(await next, isTrue);
  });
}
