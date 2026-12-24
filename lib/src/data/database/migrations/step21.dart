import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v20 to v21.
extension StepTo21 on AppDatabase {
  Future<void> upgradeTo21(Migrator m) async {
    // What the work at a step actually cost, so §7.4's balance can be read
    // off a run at all. The step rows bracket the work on the calendar and
    // nothing recorded the work itself, so a workcenter given a bigger share
    // and a workcenter that merely crossed a weekend looked the same on the
    // Gantt. One nullable column on a table that predates it — no rebuild,
    // the shape §16.19 called for.
    //
    // **Not backfilled**, for §16.21's reason one more time: deriving it
    // would need the batch, availability and rework as they stood, and a
    // run joins to nothing (§7.10). Pre-v21 runs say nothing and the card
    // omits the line rather than inventing a figure.
    await ensureColumn(
      m,
      simulationRunSteps,
      simulationRunSteps.processSeconds,
    );
  }
}
