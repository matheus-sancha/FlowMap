import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v4 to v5.
extension StepTo5 on AppDatabase {
  Future<void> upgradeTo5(Migrator m) async {
    // A step may state the flow equivalent's process time itself.
    await ensureColumn(m, flowNodes, flowNodes.equivalentValue);
    await ensureColumn(m, flowNodes, flowNodes.equivalentUnit);
  }
}
