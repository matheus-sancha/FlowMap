import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v24 to v25.
extension StepTo25 on AppDatabase {
  Future<void> upgradeTo25(Migrator m) async {
    // **What a run must carry to be graphed over time** (§10.2). Three
    // copy-ins, and every one of them is a figure the plant would answer
    // differently tomorrow — which is the whole of §7.10's rule that a
    // finished run is never joined back to a plant that may have been
    // retuned since.
    //
    // **No rebuild.** Two nullable columns on tables that predate them and
    // one new table, which is §16.19's safe shape and what every migration
    // since v15 but v23 has been able to say.
    //
    // **Nothing is backfilled, and that is the point.** A run made before
    // v25 cannot say what its rework cost or what a month of it was worth,
    // because the figures were never fused into anything recoverable —
    // `process_seconds` is `work × (1 + r)` with `r` gone. Inventing them
    // from today's schedules would draw a capacity line for 2025 out of a
    // plant retuned in 2026, and a wrong line is worse than no graph.
    // §10.3 offers no graph on a pre-v25 run, the way pre-v18 runs group
    // nothing.
    await ensureColumn(
      m,
      simulationRunSteps,
      simulationRunSteps.processSecondsBeforeRework,
    );
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.typeId,
    );
    await ensureColumn(
      m,
      simulationRunWorkcenters,
      simulationRunWorkcenters.typeName,
    );
    await ensureTable(m, simulationRunWorkcenterMonths);
  }
}
