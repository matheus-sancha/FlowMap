import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v17 to v18.
extension StepTo18 on AppDatabase {
  Future<void> upgradeTo18(Migrator m) async {
    // Field feedback, 2026-08-15: a pool's members read as three loose
    // machines. §3.1 is right that a run's workcenters are real workcenters —
    // that is what lets a run say which one ran an order — but nothing
    // recorded which pool they came from, so nothing could group them.
    //
    // Two nullable columns on a table that already exists, so no table is
    // rebuilt for the fourth migration running (§16.11).
    //
    // **Backfilled from nothing.** Pool membership lives in the plant and
    // may have changed since; reading it here would make every stored run
    // claim a grouping it never observed, which is the drift §7.10's
    // copy-in rule exists to prevent. Pre-v18 runs group nothing, which is
    // §12.1's rule that a blank is not a wildcard.
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.poolId,
    );
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.poolName,
    );
  }
}
