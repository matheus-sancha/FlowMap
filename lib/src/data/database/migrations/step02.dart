import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v1 to v2.
extension StepTo2 on AppDatabase {
  Future<void> upgradeTo2(Migrator m) async {
    // M2: the project layer. Purely additive — every table below is
    // new, so `createTable` from the current definition is safe and no
    // existing row is touched.
    await ensureTable(m, projects);
    await ensureTable(m, calendarExceptions);
    await ensureTable(m, taktPeriods);
    await ensureTable(m, workcenterSchedulePeriods);
    await ensureTable(m, studies);
    await ensureTable(m, flowNodes);
    await ensureTable(m, flowAnnotations);
  }
}
