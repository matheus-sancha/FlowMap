import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v5 to v6.
extension StepTo6 on AppDatabase {
  Future<void> upgradeTo6(Migrator m) async {
    // M3: the demand table. Three new tables and no change to an existing
    // one, so building them from the current definition is safe at any
    // starting version.
    await ensureTable(m, demandParts);
    await ensureTable(m, partProcessTimes);
    await ensureTable(m, demandOrders);
  }
}
