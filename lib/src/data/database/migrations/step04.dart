import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v3 to v4.
extension StepTo4 on AppDatabase {
  Future<void> upgradeTo4(Migrator m) async {
    // A fixed inventory wait remembers the unit it was typed in. Additive
    // and nullable — rows written before this read as hours, the unit the
    // editor offered at the time.
    //
    // A v1 database already has this column: the v2 step builds
    // `flow_nodes` from the *current* Dart definition, which carries it.
    // `ensureColumn` is what makes that a fact to check rather than a
    // version to remember (DATA.md).
    await ensureColumn(m, flowNodes, flowNodes.inventoryUnit);
  }
}
