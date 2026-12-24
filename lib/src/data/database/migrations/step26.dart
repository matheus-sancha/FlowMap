import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v25 to v26.
extension StepTo26 on AppDatabase {
  Future<void> upgradeTo26(Migrator m) async {
    // **Where the float matrix turns red and green** (§10.4), per project.
    //
    // Two nullable-shaped columns with defaults on a table that predates
    // them — §16.19's safe shape, no rebuild. Every existing project gets
    // `0` and `30`, which is not a backfill in §10.2's sense: these are
    // thresholds for *reading* a figure rather than a record of what the
    // plant was, so a default is the right answer rather than an invented
    // one. Nothing about any stored run changes.
    await ensureColumn(m, projects, projects.floatRedDays);
    await ensureColumn(m, projects, projects.floatGreenDays);
  }
}
