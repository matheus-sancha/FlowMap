import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../features/diagnostics/application/diagnostics.dart';
import '../app_directory.dart';
import 'enums.dart';
import 'migration_backup.dart';
import 'migrations/schema_questions.dart';
import 'migrations/step02.dart';
import 'migrations/step03.dart';
import 'migrations/step04.dart';
import 'migrations/step05.dart';
import 'migrations/step06.dart';
import 'migrations/step07.dart';
import 'migrations/step08.dart';
import 'migrations/step09.dart';
import 'migrations/step11.dart';
import 'migrations/step12.dart';
import 'migrations/step13.dart';
import 'migrations/step14.dart';
import 'migrations/step15.dart';
import 'migrations/step16.dart';
import 'migrations/step17.dart';
import 'migrations/step18.dart';
import 'migrations/step19.dart';
import 'migrations/step20.dart';
import 'migrations/step21.dart';
import 'migrations/step22.dart';
import 'migrations/step23.dart';
import 'migrations/step24.dart';
import 'migrations/step25.dart';
import 'migrations/step26.dart';
import 'migrations/step27.dart';
import 'migrations/step28.dart';
import 'migrations/step29.dart';
import 'migrations/step30.dart';
import 'migrations/step31.dart';
import 'migrations/step32.dart';
import 'project_tables.dart';
import 'seed_data.dart';
import 'simulation_tables.dart';
import 'tables.dart';

part 'database.g.dart';

const _uuid = Uuid();

/// Settings key recording when reference data was last offered.
///
/// Paired with an "is the table empty" check rather than used alone: emptiness
/// on its own refills a table the user deliberately cleared, and this stamp on
/// its own never reaches someone who installed before a seed existed. The stamp
/// is written even in the branch that seeds nothing, so a later deletion does
/// not read as "never offered" (DATA.md).
const _seededAtKey = 'reference_data.seeded_at';

@DriftDatabase(
  tables: [
    ShiftPatterns,
    PatternShifts,
    Plants,
    ProductionCells,
    ProductionLines,
    WorkcenterTypes,
    Workcenters,
    WorkcenterLines,
    WorkcenterPools,
    WorkcenterPoolMembers,
    AppSettings,
    Projects,
    CalendarExceptions,
    TaktPeriods,
    WorkcenterSchedulePeriods,
    ProjectQueues,
    Studies,
    FlowNodes,
    FlowAnnotations,
    DemandParts,
    PartProcessTimes,
    DemandOrders,
    SimulationRuns,
    SimulationRunStudies,
    SimulationRunOrders,
    SimulationRunSteps,
    SimulationRunEmptySlots,
    SimulationRunWorkcenters,
    SimulationRunLanes,
    SimulationRunLaneVisits,
    SimulationRunWorkcenterMonths,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the on-device database. Pass an explicit [executor] (e.g.
  /// `NativeDatabase.memory()`) in tests to run against an in-memory database.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openOnDevice());

  static QueryExecutor _openOnDevice() => LazyDatabase(() async {
    final dir = await appDataDirectory();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'flowmap.sqlite'));

    // **Before anything opens it.** The backup exists for a migration that
    // fails halfway, and a copy taken after Drift has the file is a copy of a
    // database already being changed. `copyAside` is a no-op on a fresh install
    // and on a file already at this version, and it never throws — insurance
    // that could deny you the building is worse than none.
    final backup = await MigrationBackup.copyAside(
      file,
      schemaVersion: _schemaVersion,
      onError: (error) => Diag.event('db.backup', 'failed: $error'),
    );
    if (backup != null) {
      Diag.event('db.backup', 'wrote ${p.basename(backup.path)}');
    }

    return NativeDatabase.createInBackground(file);
  });

  /// The one place the number lives, so [_openOnDevice] can ask what a
  /// migration would be *to* before there is an instance to ask.
  static const int _schemaVersion = 32;

  @override
  int get schemaVersion => _schemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await seedReferenceData();
    },
    onUpgrade: (m, from, to) async {
      // **Every step in `migrations/` asks the database what it has rather than inferring
      // it from `from`.**
      //
      // A migration cannot run inside a transaction: `alterTable` needs
      // foreign keys off, and SQLite refuses to change that mid-transaction.
      // So a step that throws leaves the database *part* upgraded with its
      // version counter unchanged, and every later open replays from a number
      // that no longer describes the tables. A machine here reached exactly
      // that — `user_version` 6, `workcenters` already rebuilt by the v7 step,
      // `demand_parts` still in its v6 shape — and could not be opened again
      // at all, because the first thing this function did was read a column
      // the v7 step had already dropped.
      //
      // Version-based guards cannot express that state, and the `from >= 2` /
      // `from >= 6` guards this replaces were the same lesson learned one
      // column at a time (DATA.md). Asking is cheap, and it is the only thing
      // that is true on a database nobody can inspect.
      final homeLines = await hasColumn('workcenters', 'home_line_id')
          ? await customSelect(
              'SELECT id, home_line_id FROM workcenters '
              'WHERE home_line_id IS NOT NULL',
            ).get()
          : const <QueryRow>[];

      if (from < 2) await upgradeTo2(m);
      if (from < 3) await upgradeTo3(m);
      if (from < 4) await upgradeTo4(m);
      if (from < 5) await upgradeTo5(m);
      if (from < 6) await upgradeTo6(m);
      if (from < 7) await upgradeTo7(m, homeLines);
      if (from < 8) await upgradeTo8(m);
      if (from < 9) await upgradeTo9(m);

      // v10 rebuilt `demand_parts` to make `customer_project` non-null and put
      // it in the unique key, on the argument that project and number together
      // identify a part. v14 reversed that, and the step had to go rather than
      // be left alone: `TableMigration` copies from the **current** definition,
      // which no longer has the column, so replaying it would have destroyed
      // the very values v14 exists to move onto the orders. Nothing is lost by
      // dropping it — every upgrade that would have run it now runs v14, which
      // rebuilds the same table with the right shape and key, and a null
      // project is legal on an order (§16.15).

      if (from < 11) await upgradeTo11(m);
      if (from < 12) await upgradeTo12(m);
      if (from < 13) await upgradeTo13(m);
      if (from < 14) await upgradeTo14(m);
      if (from < 15) await upgradeTo15(m);
      if (from < 16) await upgradeTo16(m);
      if (from < 17) await upgradeTo17(m);
      if (from < 18) await upgradeTo18(m);
      if (from < 19) await upgradeTo19(m);
      if (from < 20) await upgradeTo20(m);
      if (from < 21) await upgradeTo21(m);
      if (from < 22) await upgradeTo22(m);
      if (from < 23) await upgradeTo23(m);
      if (from < 24) await upgradeTo24(m);
      if (from < 25) await upgradeTo25(m);
      if (from < 26) await upgradeTo26(m);
      if (from < 27) await upgradeTo27(m);
      if (from < 28) await upgradeTo28(m);
      if (from < 29) await upgradeTo29(m);
      if (from < 30) await upgradeTo30(m);
      if (from < 31) await upgradeTo31(m);
      if (from < 32) await upgradeTo32(m);

      // Reference-data seeding runs outside every version guard, on every
      // upgrade, so content added to a later build reaches the people
      // already running the app — who are exactly who it is for.
      await seedReferenceData();
    },
    beforeOpen: (details) async {
      // SQLite has foreign keys OFF by default, and they stay off during
      // migration — which is what makes a rename/copy/drop rebuild safe.
      await customStatement('PRAGMA foreign_keys = ON');
      // Logged here rather than in the session header: the database opens
      // lazily on first query, long after that header is written, and
      // "fresh install or upgrade?" resolves a surprising share of reports.
      Diag.event(
        'db.open',
        'schema ${details.versionNow} '
            '${details.wasCreated ? 'created' : 'from ${details.versionBefore}'}',
      );
    },
  );

  /// Gives an icon to any type that has none — the nine seeds on an install
  /// that predates icons, and anything the user named before them.
  ///
  /// Runs with the seeding below rather than in the v8 migration step, so it
  /// also reaches a type created between builds. Only ever fills a blank; a
  /// glyph the user picked is never overwritten.
  Future<void> _guessMissingTypeIcons() async {
    final blank = await (select(
      workcenterTypes,
    )..where((t) => t.icon.isNull())).get();

    for (final type in blank) {
      final guess = guessWorkcenterIcon(type.name);
      if (guess == null) continue;
      await (update(workcenterTypes)..where((t) => t.id.equals(type.id))).write(
        WorkcenterTypesCompanion(icon: Value(guess)),
      );
    }
  }

  /// Inserts starter workcenter types and shift patterns if they have never
  /// been offered, or if the tables are empty.
  ///
  /// Matches by **name, not id**: rows created on an earlier install carry
  /// generated uuids no constant here could know.
  Future<void> seedReferenceData() async {
    final stamp = await (select(
      appSettings,
    )..where((s) => s.key.equals(_seededAtKey))).getSingleOrNull();
    final typesEmpty = await select(
      workcenterTypes,
    ).get().then((r) => r.isEmpty);
    final patternsEmpty = await select(
      shiftPatterns,
    ).get().then((r) => r.isEmpty);

    final neverSeeded = stamp == null;
    if (neverSeeded || typesEmpty) await _seedWorkcenterTypes();
    if (neverSeeded || patternsEmpty) await _seedShiftPatterns();
    await _guessMissingTypeIcons();

    // Written even when nothing was seeded above: otherwise emptying a table
    // later would read as "never offered" and silently refill it.
    await into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(
        key: _seededAtKey,
        value: Value(DateTime.now().toIso8601String()),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _seedWorkcenterTypes() async {
    final existing = await select(workcenterTypes).get();
    final present = existing.map((t) => t.name.toLowerCase()).toSet();
    final now = DateTime.now();
    await batch((b) {
      for (final name in workcenterTypeSeeds) {
        if (present.contains(name.toLowerCase())) continue;
        b.insert(
          workcenterTypes,
          WorkcenterTypesCompanion.insert(
            id: _uuid.v4(),
            name: name,
            isBuiltIn: const Value(true),
            // The seeds are named in English, which is what the guesser reads,
            // so all nine arrive with the right glyph rather than a default.
            icon: Value(guessWorkcenterIcon(name)),
            createdAt: now,
          ),
        );
      }
    });
  }

  Future<void> _seedShiftPatterns() async {
    final existing = await select(shiftPatterns).get();
    final present = existing.map((p) => p.name.toLowerCase()).toSet();
    final now = DateTime.now();
    for (final seed in shiftPatternSeeds) {
      if (present.contains(seed.name.toLowerCase())) continue;
      final patternId = _uuid.v4();
      await into(shiftPatterns).insert(
        ShiftPatternsCompanion.insert(
          id: patternId,
          name: seed.name,
          cycleType: seed.cycleType,
          workingWeekdays: seed.workingWeekdays,
          notes: Value(seed.notes),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await batch((b) {
        for (var i = 0; i < seed.shifts.length; i++) {
          final shift = seed.shifts[i];
          b.insert(
            patternShifts,
            PatternShiftsCompanion.insert(
              id: _uuid.v4(),
              patternId: patternId,
              label: shift.label,
              position: i,
              startMinute: shift.startMinute,
              endMinute: shift.endMinute,
              breakSeconds: Value(shift.breakSeconds),
            ),
          );
        }
      });
    }
  }
}

/// Generates the ids every repository assigns. Kept here so there is one
/// answer to "where do ids come from" and one place to change it.
String newId() => _uuid.v4();
