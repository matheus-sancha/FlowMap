import 'package:drift/drift.dart';

import '../database.dart';
import 'schema_questions.dart';

/// The step that takes schema v6 to v7.
extension StepTo7 on AppDatabase {
  /// [homeLines] is each workcenter and its one line, read before any step ran:
  /// the v3 step rebuilds the table without the column they come from.
  Future<void> upgradeTo7(Migrator m, List<QueryRow> homeLines) async {
    // A workcenter is drawn under a *set* of lines, not one. The single
    // `workcenters.home_line_id` this replaces meant filing `CLD-01` under
    // a second line silently took it out of the first — the tree fought
    // the very arrangement the app exists to analyse (DESIGN.md §7.7).
    //
    // Rebuilt only if the column is still there: a v1 or v2 database has
    // already been rebuilt by the v3 step, from a definition that no
    // longer carries it, and so has a database whose upgrade died after
    // this point last time.
    // The v3 step's note about `parallel_capacity` applies here too: this
    // rebuild copies from the same current definition.
    if (await hasColumn('workcenters', 'home_line_id')) {
      await m.alterTable(
        TableMigration(
          workcenters,
          columnTransformer: {
            workcenters.parallelCapacity: const Constant<int>(1),
          },
        ),
      );
    }
    await ensureTable(m, workcenterLines);

    // The old home line becomes a set of one, so nobody's tree rearranges
    // itself under them on upgrade.
    final now = DateTime.now();
    await batch((b) {
      for (final row in homeLines) {
        b.insert(
          workcenterLines,
          WorkcenterLinesCompanion.insert(
            workcenterId: row.read<String>('id'),
            lineId: row.read<String>('home_line_id'),
            createdAt: now,
          ),
        );
      }
    });
  }
}
