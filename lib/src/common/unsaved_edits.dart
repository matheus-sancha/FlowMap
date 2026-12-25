import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Something typed and not saved yet, and the question asked before it is lost
/// (DESIGN.md §12.2).
///
/// Almost everything in the app is written as it is typed. What is saved by a
/// button instead is held here while it is on screen, so that whatever would take
/// the reader away from it (another place, another document, closing the window)
/// can ask without knowing what it is asking about. So does whatever is made from
/// what is stored, a run or a printed map, which would be older than the screen.
class UnsavedEdits {
  FutureOr<bool> Function()? _ask;
  Future<bool>? _asking;

  /// Has [ask] answer whether what is on screen may be left. It answers at once
  /// when there is nothing to lose.
  void hold(FutureOr<bool> Function() ask) => _ask = ask;

  /// Takes [ask] back, unless something else has taken its place.
  void release(FutureOr<bool> Function() ask) {
    if (_ask == ask) _ask = null;
  }

  /// Whether to go on. Two that ask at once get one question.
  FutureOr<bool> mayLeave() {
    if (_asking case final asking?) return asking;
    final answer = _ask?.call() ?? true;
    if (answer is bool) return answer;
    return _asking = answer.whenComplete(() => _asking = null);
  }
}

final unsavedEditsProvider = Provider((ref) => UnsavedEdits());
