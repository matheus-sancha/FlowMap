import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'flowmap_document.dart';

/// A row whose [column] refers to a row of [parent] that is not there, and what
/// the schema does with it when such a row is deleted.
typedef Dangling = ({
  String table,
  int rowid,
  String parent,
  String column,
  String onDelete,
});

/// Loads a `.flowmap` into the working database, and writes it back out.
///
/// **The working database holds exactly one document at a time** (#37). Opening
/// empties every plant and project table and inserts the document whole, so
/// what is in the database *is* what is in the file — which is the only way
/// collisions stay impossible. `workcenter_types.name` and
/// `shift_patterns.name` are unique and `seedReferenceData` installs built-ins
/// on every machine and re-seeds on every upgrade, so a merge would collide by
/// name every single time.
///
/// **Runs are not touched by any of this.** They belong to a document id rather
/// than a project row (v32), which is the whole reason that migration exists:
/// this class deletes from `projects`, and before v32 that cascade would have
/// taken every stored run with it.
class DocumentStore {
  const DocumentStore(this._db);

  final GeneratedDatabase _db;

  /// The tables the working database holds on behalf of the open document,
  /// **in dependency order** — parents first.
  static List<String> get workingTables => [
    ...FlowmapDocument.plantTables,
    ...FlowmapDocument.projectTables,
  ];

  /// Replaces everything in the working database with [document], **or
  /// nothing**: whatever goes wrong, the tables are as they were.
  ///
  /// One transaction, with foreign keys left on and judged at its end. Row by
  /// row a swap cannot satisfy them, because no single ordering suits every
  /// row; as a whole it must, so what refers to something [document] does not
  /// carry is settled before then. Returns whether anything did.
  ///
  /// Sent to the database as one batch, so a document of 765 rows is not 765
  /// round trips to its isolate.
  Future<bool> load(FlowmapDocument document) async {
    final inserts = [
      for (final table in workingTables)
        ..._insertsInto(
          table,
          document.plant[table] ?? document.project[table] ?? const [],
        ),
    ];
    return _db.transaction(() async {
      // `foreign_keys` cannot be changed inside a transaction. This can, and
      // SQLite turns it off again by itself at the end of one.
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      await _db.batch((batch) {
        // Children first, so that no delete has rows elsewhere to take with it.
        for (final table in workingTables.reversed) {
          batch.customStatement('DELETE FROM "$table"');
        }
        for (final (sql, values) in inserts) {
          batch.customStatement(sql, values);
        }
      });
      return _settleDangling();
    });
  }

  /// [load] for a document that still has to be unpacked.
  ///
  /// **The tables are claimed before [unpack] runs**, which takes a moment on
  /// another isolate: a document opened meanwhile then loads after this one, and
  /// is not overwritten by it.
  Future<void> loadUnpacked(Future<FlowmapDocument> Function() unpack) =>
      _db.transaction(() async => load(await unpack()));

  /// Tells every stream reading a working table that its rows were replaced.
  ///
  /// **A load raises no table update of its own** (see [load]), so without this
  /// every list already on screen went on showing the previous document — which
  /// is what Resources did on 2026-09-13.
  ///
  /// Drift delivers these synchronously to the listeners present at that moment.
  void announceLoad() => _db.notifyUpdates({
    for (final info in _working) TableUpdate.onTable(info),
  });

  /// An event for each edit to a table the document owns, and to nothing else.
  Stream<void> edits() =>
      _db.tableUpdates(TableUpdateQuery.onAllTables(_working));

  /// Done once the database has answered everything it was asked before this.
  ///
  /// A plain read on purpose: a transaction starts ahead of a single statement
  /// sent before it.
  Future<void> answered() => _db.customSelect('SELECT 1').get();

  List<TableInfo<Table, Object?>> get _working => [
    for (final info in _db.allTables)
      if (workingTables.contains(info.actualTableName)) info,
  ];

  /// Leaves every reference to a missing row as deleting that row would have,
  /// and returns whether there was one.
  ///
  /// **Never a refusal**: FlowMap up to 2.2.0 could write such a file itself,
  /// and always opened one (#75). The schema already says, column by column,
  /// what becomes of a reference when its target goes: it is cleared, or its
  /// row goes too, with everything below it.
  ///
  /// **Except for the project, its studies and the lines and cells they are
  /// in.** One missing cell would take every study in it, so where any of these
  /// names a plant, a pattern, a cell or a line that is not there, one is put
  /// there.
  Future<bool> _settleDangling() async {
    final found = await checkIntegrity();
    if (found.isEmpty) return false;
    // First, because all that is in a missing plant refers to it as well, and
    // would go with it.
    for (final it in found) {
      if (_kept.contains(it.table) && it.parent != 'projects') {
        await _putStandIn(it);
      }
    }
    for (final it in await checkIntegrity()) {
      await _db.customStatement(
        it.onDelete == 'SET NULL'
            ? 'UPDATE "${it.table}" SET "${it.column}" = NULL WHERE rowid = ?'
            : 'DELETE FROM "${it.table}" WHERE rowid = ?',
        [it.rowid],
      );
    }
    return true;
  }

  static const _kept = {
    'projects',
    'studies',
    'production_lines',
    'production_cells',
  };

  /// Inserts the row [it] refers to, holding nothing but what its table insists
  /// on, unless an earlier one has.
  ///
  /// It is called `?`, its name having gone with it, and by its id as well when
  /// there is a `?` already: names are unique. A pattern gets no working day,
  /// so that no hours are made up.
  Future<void> _putStandIn(Dangling it) async {
    final id = '"${it.table}"."${it.column}"';
    final columns = {
      'id': id,
      'name':
          'CASE WHEN EXISTS (SELECT 1 FROM "${it.parent}" WHERE name = \'?\') '
          "THEN '? ' || $id ELSE '?' END",
      'created_at': '0',
      'updated_at': '0',
      ...switch (it.parent) {
        'shift_patterns' => const {
          'cycle_type': "'fixedWeekly'",
          'working_weekdays': '0',
        },
        'production_cells' => const {
          'plant_id': '(SELECT plant_id FROM projects)',
        },
        'production_lines' => const {'cell_id': 'production_cell_id'},
        _ => const <String, String>{},
      },
    };
    await _db.customStatement(
      'INSERT INTO "${it.parent}" (${columns.keys.join(', ')}) '
      'SELECT ${columns.values.join(', ')} FROM "${it.table}" '
      'WHERE rowid = ? '
      // Without a project there is no work to keep.
      'AND EXISTS (SELECT 1 FROM projects) '
      'AND NOT EXISTS (SELECT 1 FROM "${it.parent}" WHERE id = $id)',
      [it.rowid],
    );
  }

  /// One insert for each of [rows], by the columns it actually has.
  ///
  /// **Never a column list written by hand**, which is the rule the whole
  /// document format is built on (#30): the row says which columns it carries
  /// and they go in as they are. A document written by a build with a column
  /// this one lacks is refused here rather than silently dropping it.
  Iterable<(String, List<Object?>)> _insertsInto(
    String table,
    List<Map<String, Object?>> rows,
  ) sync* {
    final known = _columnsOf(table);
    for (final row in rows) {
      final unknown = row.keys.where((c) => !known.contains(c)).toList();
      if (unknown.isNotEmpty) {
        throw DocumentFormatException(
          'This document has data this version of FlowMap does not understand '
          '($table.${unknown.join(', ')}). Open it with a newer FlowMap.',
        );
      }

      // **The batch names no table it updates, deliberately.** Drift notifies
      // table listeners only for the tables a custom statement declares, and a
      // load must not look like an edit: a document just read from disk already
      // matches its file, so telling the session it changed would write the
      // whole thing straight back out.
      //
      // This is also why nothing else in the app may write a working table with
      // raw SQL. A repository that did would be invisible to the autosave —
      // edited in the database, never reaching the file. Every repository goes
      // through Drift's typed API today, and that is load-bearing rather than
      // stylistic.
      final placeholders = List.filled(row.length, '?').join(', ');
      final quoted = row.keys.map((c) => '"$c"').join(', ');
      yield (
        'INSERT INTO "$table" ($quoted) VALUES ($placeholders)',
        row.values.toList(),
      );
    }
  }

  Set<String> _columnsOf(String table) {
    for (final info in _db.allTables) {
      if (info.actualTableName == table) {
        return {for (final column in info.$columns) column.name};
      }
    }
    return const {};
  }

  /// Every reference in the working tables to a row that is not there.
  ///
  /// **The document's tables only**: the stored runs are hundreds of thousands
  /// of rows, and none of them is the document's to answer for.
  Future<List<Dangling>> checkIntegrity() async {
    final rows = await _db.customSelect([
      for (final table in workingTables)
        'SELECT bad."table", bad."rowid", bad."parent", '
            'fk."from", fk."on_delete" '
            "FROM pragma_foreign_key_check('$table') bad "
            "JOIN pragma_foreign_key_list('$table') fk ON fk.id = bad.fkid",
    ].join(' UNION ALL ')).get();
    return [
      for (final row in rows)
        (
          table: row.read('table'),
          rowid: row.read('rowid'),
          parent: row.read('parent'),
          column: row.read('from'),
          onDelete: row.read('on_delete'),
        ),
    ];
  }

  /// Reads the open document out of the working database.
  Future<FlowmapDocument> capture({
    required String projectId,
    required String projectName,
  }) => FlowmapDocument.fromDatabase(
    _db,
    projectId: projectId,
    projectName: projectName,
  );

  /// Writes [bytes] to [file] **whole, or not at all**.
  ///
  /// A temporary sibling is written and flushed, then renamed over the target.
  /// Rename is atomic on the same volume, so a reader — or a sync client —
  /// observes either the old document or the new one and never half of either.
  ///
  /// That is not a detail: #37 put documents on OneDrive and network shares by
  /// design, and `app_directory.dart` records what a sync client does to a file
  /// it catches mid-write. A zipped document is only safe there because of this
  /// method.
  ///
  /// [onlyIf] is asked at the last moment, once the slow part is over and again
  /// after every wait. When it says no, [file] is left alone and the answer is
  /// false.
  ///
  /// **A file somebody has open is tried again for under a second.** Windows
  /// refuses to replace one, and a virus scanner or a sync client opens every
  /// file just after it is written.
  static Future<bool> writeAtomically(
    File file,
    Uint8List bytes, {
    Future<bool> Function()? onlyIf,
  }) async {
    final temp = File(_temporaryFor(file.path));
    var moved = false;
    try {
      final handle = await temp.open(mode: FileMode.write);
      try {
        await handle.writeFrom(bytes);
        await handle.flush();
      } finally {
        await handle.close();
      }
      for (var tries = 0; ; tries++) {
        try {
          if (onlyIf != null && !await onlyIf()) return false;
          await temp.rename(file.path);
          return moved = true;
        } on FileSystemException catch (e) {
          if (tries == _waits.length || !_isInUse(e)) rethrow;
        }
        await Future<void>.delayed(_waits[tries]);
      }
    } finally {
      // Its name is never used again, so a save that keeps failing would leave
      // one more behind each time.
      if (!moved) await _discard(temp);
    }
  }

  /// How long to wait before each further try at a file in use: 0.75 s in all,
  /// against the eight the window waits before it closes regardless.
  static const _waits = [
    Duration(milliseconds: 50),
    Duration(milliseconds: 100),
    Duration(milliseconds: 200),
    Duration(milliseconds: 400),
  ];

  /// Whether [e] is Windows saying that another program has the file: access
  /// denied, which is what replacing an open file is answered with, a sharing
  /// violation or a lock violation.
  static bool _isInUse(FileSystemException e) =>
      const {5, 32, 33}.contains(e.osError?.errorCode);

  /// A name beside [path] that no other save has, on this computer or another.
  /// One name for everybody let two of them write into the same file.
  static String _temporaryFor(String path) =>
      '$path.${const Uuid().v4().substring(0, 8)}.saving';

  /// How old a temporary file must be before it is nobody's.
  ///
  /// **A day, although a save takes seconds**: it is only litter, while one
  /// taken from under a colleague fails their save. A day is also more than any
  /// time zone a drive may keep its times in.
  static const abandonedAfter = Duration(days: 1);

  /// Deletes what saves of [document] that never ended left beside it, those of
  /// 2.2.0 and earlier included, which were all called `<document>.saving`.
  ///
  /// Age is judged by the folder's clock as well as this computer's, and the
  /// younger answer counts: the one on a share is its server's. [justWritten]
  /// tells it, as any file there written a moment ago would.
  ///
  /// Never throws: a folder that does not allow it still opens.
  static Future<void> removeAbandoned(
    File document, {
    required String justWritten,
  }) async {
    try {
      final here = DateTime.now();
      final there = (await FileStat.stat(justWritten)).modified;
      final before = (there.isBefore(here) ? there : here).subtract(
        abandonedAfter,
      );
      final temporary = RegExp(
        '^${RegExp.escape(p.basename(document.path))}(\\.[0-9a-f]{8})?\\.saving\$',
        caseSensitive: false,
      );
      await for (final found in document.parent.list()) {
        if (found is! File || !temporary.hasMatch(p.basename(found.path))) {
          continue;
        }
        if ((await found.stat()).modified.isBefore(before)) {
          await _discard(found);
        }
      }
    } catch (_) {
      // Tried again at the next opening.
    }
  }

  static Future<void> _discard(File temp) async {
    try {
      await temp.delete();
    } catch (_) {
      // Never made, or somebody has it open. [removeAbandoned] gets it later.
    }
  }
}
