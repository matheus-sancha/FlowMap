import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v7 to v8.
extension StepTo8 on AppDatabase {
  Future<void> upgradeTo8(Migrator m) async {
    // A workcenter type carries an icon. Additive and nullable, so a type
    // created before this simply draws the default.
    await ensureColumn(m, workcenterTypes, workcenterTypes.icon);
  }
}
