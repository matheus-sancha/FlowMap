import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v16 to v17.
extension StepTo17 on AppDatabase {
  Future<void> upgradeTo17(Migrator m) async {
    // Field feedback: a changeover is two halves, not one. Setup rigs the
    // workcenter and teardown strips it, both are optional, and a repeat of the
    // same part pays a percentage of the pair rather than nothing (§7.6).
    // The run records what it charged, because a percentage cannot be read
    // back off a bool. And a stored run learns which cell and line each of
    // its studies belonged to, so §7.10's copy-in rule can answer a filter
    // that would otherwise need a join (§12.1).
    //
    // **No table is rebuilt**, for the third migration running: every column
    // here is nullable and lands on a table that already exists, so no step
    // can leave one half-copied on a database that has already survived an
    // interrupted upgrade (§16.11).
    await ensureColumn(m, flowNodes, flowNodes.setupValue);
    await ensureColumn(m, flowNodes, flowNodes.setupUnit);
    await ensureColumn(m, flowNodes, flowNodes.teardownValue);
    await ensureColumn(m, flowNodes, flowNodes.teardownUnit);
    await ensureColumn(m, flowNodes, flowNodes.samePartPercent);

    await ensureColumn(
      m,
      simulationRunSteps,
      simulationRunSteps.changeoverSeconds,
    );
    await ensureColumn(
      m,
      simulationRunStudies,
      simulationRunStudies.productionCellId,
    );
    await ensureColumn(
      m,
      simulationRunStudies,
      simulationRunStudies.productionCellName,
    );
    await ensureColumn(
      m,
      simulationRunStudies,
      simulationRunStudies.productionLineId,
    );
    await ensureColumn(
      m,
      simulationRunStudies,
      simulationRunStudies.productionLineName,
    );

    // Carry every stored changeover onto the setup it became.
    //
    // `changeover_seconds` was canonical seconds and `seconds` is a literal
    // TaktUnit that resolves identically at every workcenter (§6.1), so this
    // preserves the typed figure exactly. What it does not preserve is the
    // charge: v17 also stopped derating setup by availability, so a
    // 90-minute setup on a 74 % workcenter went from occupying 121.6 minutes to
    // 90, which is why every stored run was invalidated. #70 put the 121.6
    // back (§4.4), and this migration has no part in that.
    //
    // **A zero carries as null, not as zero.** They mean the same thing —
    // nothing charged — and null is what an untouched node reads as, so the
    // editor shows an empty field rather than a `0 s` nobody typed.
    await customStatement('''
          UPDATE flow_nodes
             SET setup_value = changeover_seconds,
                 setup_unit  = 'seconds'
           WHERE changeover_seconds IS NOT NULL
             AND changeover_seconds > 0
        ''');
  }
}
