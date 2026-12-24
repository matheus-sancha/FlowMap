import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v28 to v29.
extension StepTo29 on AppDatabase {
  Future<void> upgradeTo29(Migrator m) async {
    // **Where the Occupation grid turns amber and red** (#9), per project.
    //
    // v26's shape exactly, one section down the same settings card: two
    // columns with defaults on a table that predates them, no rebuild.
    // Every existing project gets 85 and 100 — a threshold for *reading* a
    // figure rather than a record of what the plant was, so a default is
    // the right answer rather than an invented one (§10.2).
    //
    // **No stored run is invalidated, and none changes.** The 3 runs that
    // can draw this view already carry everything the grid reads, and the
    // 144 that cannot could not draw the chart it replaces either.
    await ensureColumn(m, projects, projects.occupationAmberPct);
    await ensureColumn(m, projects, projects.occupationRedPct);
  }
}
