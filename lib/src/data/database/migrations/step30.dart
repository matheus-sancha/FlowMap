import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v29 to v30.
extension StepTo30 on AppDatabase {
  Future<void> upgradeTo30(Migrator m) async {
    // **Whether a type's crew is its throughput** (§7.5, phase 10). One
    // defaulted column on a table that predates it, no rebuild — the same
    // shape as v26 and v29.
    //
    // **Every existing type defaults to machine-paced**, which is what the
    // model has assumed all along, so nothing moves until someone says
    // otherwise. That is deliberate: the flag changes what a run computes
    // at any workcenter carrying it, and a migration that silently repaced
    // half a plant would invalidate every stored figure for it without
    // anyone asking.
    //
    // **No stored run is touched.** The 150 keep what they have; a re-run
    // is what moves, and only at a type someone has marked.
    await ensureColumn(m, workcenterTypes, workcenterTypes.isLabourPaced);
  }
}
