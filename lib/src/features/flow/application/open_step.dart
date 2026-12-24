import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../common/unsaved_edits.dart';

part 'open_step.g.dart';

/// What the panel under the map is open on (DESIGN.md §12.2).
///
/// A step of the flow, or one still to be added. That one is named by the step it
/// goes in front of, null at the end of the flow, and not by a position, which
/// another step dragged past it would change.
typedef PanelTarget = ({bool isNew, String? nodeId});

/// The step the panel under a study's map is open on, or null while it is closed.
///
/// **One, so there is one form and one marked box.** Held outside the map because
/// a box, a link and *Add step* in the row over it all open the same panel.
@riverpod
class OpenStep extends _$OpenStep {
  @override
  PanelTarget? build(String studyId) => null;

  Future<void> edit(String nodeId) => _turnTo((isNew: false, nodeId: nodeId));

  /// A new step, in front of [before] or at the end.
  Future<void> add({String? before}) => _turnTo((isNew: true, nodeId: before));

  /// Closes the panel, once nothing typed in it is lost by it.
  Future<void> close() => _turnTo(null);

  /// Closes the panel as it stands. What was typed is gone.
  void cancel() => state = null;

  Future<void> _turnTo(PanelTarget? target) async {
    if (target == state) return;
    final may = await ref.read(unsavedEditsProvider).mayLeave();
    if (may && ref.mounted) state = target;
  }
}
