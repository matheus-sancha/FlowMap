import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v15 to v16.
extension StepTo16 on AppDatabase {
  Future<void> upgradeTo16(Migrator m) async {
    // §11.1's tail warning had nowhere to live. A run whose orders finish
    // past the last defined schedule period carries that period forward,
    // which is right — refusing would make an overloaded plant
    // unsimulatable exactly when the simulation is most informative — but
    // nothing said so. One nullable column, and no table is rebuilt.
    await ensureColumn(m, simulationRuns, simulationRuns.scheduleHorizon);
  }
}
