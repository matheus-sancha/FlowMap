import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// There is no Save button, so every claim here is about the file keeping up
/// with the database on its own — and about the two ways that could go wrong:
/// writing too often, and not writing at all.
void main() {
  late AppDatabase db;
  late Directory dir;
  late String path;

  // The debounce the app runs with. No test waits for it: [clock] is wound by
  // hand, so how fast the machine is decides nothing here.
  const debounce = DocumentSession.defaultDebounce;
  late _HandClock clock;

  setUp(() async {
    clock = _HandClock();
    db = AppDatabase(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('flowmap_session');
    path = p.join(dir.path, 'Celula-11.flowmap');

    await db.customStatement('PRAGMA foreign_keys = OFF');
    Future<void> run(String sql) => db.customStatement(sql);
    await run("INSERT INTO plants (id,name,created_at,updated_at) "
        "VALUES ('plant-1','Planta',0,0)");
    await run("INSERT INTO shift_patterns (id,name,cycle_type,working_weekdays,"
        "created_at,updated_at) VALUES ('sp-1','Fixture','fixedWeekly',62,0,0)");
    await run("INSERT INTO workcenter_types (id,name,is_built_in,created_at) "
        "VALUES ('type-1','Fixture Type',0,0)");
    await run("INSERT INTO workcenters (id,plant_id,type_id,name,"
        "parallel_capacity,created_at,updated_at) "
        "VALUES ('wc-1','plant-1','type-1','CLAD07',1,0,0)");
    await run("INSERT INTO projects (id,name,plant_id,shift_pattern_id,"
        "float_red_days,float_green_days,occupation_amber_pct,"
        "occupation_red_pct,created_at,updated_at) "
        "VALUES ('proj-1','Plan Q1','plant-1','sp-1',0,30,85,100,0,0)");
    await db.customStatement('PRAGMA foreign_keys = ON');

    final doc = await DocumentStore(db).capture(
      projectId: 'proj-1',
      projectName: 'Plan Q1',
    );
    await DocumentStore.writeAtomically(File(path), doc.write());
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<DocumentSession> open({Duration d = debounce}) async {
    final session = await clock.run(
      () => DocumentSession.open(
        path,
        db: db,
        user: 'matheus',
        machine: 'ENG-04',
        debounce: d,
      ),
    );
    return session!;
  }

  /// Closes [session] when the test ends. A close waits for the write in
  /// flight, and no test timeout reaches a teardown, so without a limit of its
  /// own a write that never finishes would hold up the whole run.
  void closeAtEnd(DocumentSession session) =>
      addTearDown(() => session.close().timeout(const Duration(seconds: 20)));

  /// Lets the session hear every table update raised so far. Drift hands them
  /// over in microtasks, and all of those run before the next event does.
  Future<void> heard() => pumpEventQueue(times: 1);

  /// Checks that no save is waiting to happen, and none is happening.
  Future<void> expectQuiet(DocumentSession session) async {
    await heard();
    expect(clock.isRunning, isFalse, reason: 'the save scheduled another');
    expect(
      session.state,
      isNot(SaveState.saving),
      reason: 'the save began another',
    );
  }

  /// Runs the debounce out, then waits for the save it starts to finish,
  /// however long the disk takes, and checks that it did not begin another. A
  /// save that never finishes is the test timeout's to catch.
  Future<void> debounceRunsOut(DocumentSession session) async {
    await heard();
    expect(clock.isRunning, isTrue, reason: 'no save was waiting to happen');
    clock.elapse(debounce);
    if (session.state == SaveState.saving) {
      await session.states.firstWhere((s) => s != SaveState.saving);
    }
    await expectQuiet(session);
  }

  /// Checks that a save leads to no other, even late. `saved` is said before
  /// the write has returned, so this saves once more: that waits for the first
  /// write to be wholly over, and is then waited for itself.
  Future<void> noSaveFollows(DocumentSession session) async {
    await session.save();
    await expectQuiet(session);
  }

  /// Through Drift's typed API, as every repository does — `customStatement`
  /// deliberately raises no table update, so a raw write would be invisible to
  /// the session. That is why the simulation test names the tables it writes.
  Future<void> rename(String name) =>
      (db.update(db.projects)..where((p) => p.id.equals('proj-1'))).write(
        ProjectsCompanion(name: Value(name)),
      );

  test('an edit reaches the file with nobody pressing anything', () async {
    final session = await open();
    closeAtEnd(session);

    await rename('Renamed');
    await debounceRunsOut(session);

    final written = FlowmapDocument.read(File(path).readAsBytesSync());
    expect(written.project['projects']!.single['name'], 'Renamed');
    expect(session.state, SaveState.saved);
    expect(session.savedAt, isNotNull);
    await noSaveFollows(session);
  });

  test('a burst of edits is one write, not one per edit', () async {
    final session = await open();
    closeAtEnd(session);

    final saves = <SaveState>[];
    final sub = session.states.listen(saves.add);
    addTearDown(sub.cancel);

    for (var i = 0; i < 8; i++) {
      await rename('Name $i');
      await heard();
      // Each edit lands before the last one's debounce is up, and between them
      // they outlast it four times over.
      clock.elapse(debounce ~/ 2);
    }
    expect(clock.ranOut, 0, reason: 'a save began in the middle of the burst');
    await debounceRunsOut(session);

    final written = FlowmapDocument.read(File(path).readAsBytesSync());
    // Only the last one needs to be on disk: the debounce exists so typing a
    // name is one write over a network share rather than twelve.
    expect(written.project['projects']!.single['name'], 'Name 7');
    // And the proof that it *was* one write rather than eight — a write each
    // time would cycle the state eight times over. File timestamps cannot say
    // this: the writes land inside one filesystem tick.
    expect(
      saves.where((s) => s == SaveState.saved),
      hasLength(1),
      reason: 'the debounce did not coalesce: $saves',
    );
    await noSaveFollows(session);
  });

  test('a simulation does not rewrite the document', () async {
    // **The claim that pays for watching only the working tables.** Runs belong
    // to the machine, not the file (#37), and one press of Simulate writes
    // hundreds of thousands of rows — every one of which would otherwise push
    // the whole document over the network again.
    final session = await open();
    closeAtEnd(session);
    final before = File(path).readAsBytesSync();
    final seen = <SaveState>[];
    final sub = session.states.listen(seen.add);
    addTearDown(sub.cancel);

    // `customInsert` with its table named, so Drift raises the update a real
    // run raises. A `customStatement` raises none, and the session would stay
    // quiet however many tables it watched.
    await db.customInsert(
      "INSERT INTO simulation_runs (id,document_id,dispatch,run_start,run_end,"
      "guard,created_at) VALUES ('run-1','proj-1','',0,0,0,0)",
      updates: {db.simulationRuns},
    );
    await db.customInsert(
      "INSERT INTO simulation_run_steps (run_id,study_id,order_id,node_id,"
      "workcenter_id,queue_start,process_start,process_end) "
      "VALUES ('run-1','s','o','n','wc',0,0,0)",
      updates: {db.simulationRunSteps},
    );
    await heard();

    expect(clock.isRunning, isFalse, reason: 'the run scheduled a save');
    expect(seen, isEmpty);
    expect(session.state, SaveState.saved);
    expect(File(path).readAsBytesSync(), before);
  });

  test('opening does not count as an edit', () async {
    // A document just read from disk already matches its file. If the load
    // looked like a change, every open would immediately write the whole
    // document straight back out — over the network, for nothing.
    final session = await open();
    closeAtEnd(session);

    final seen = <SaveState>[];
    final sub = session.states.listen(seen.add);
    addTearDown(sub.cancel);
    await heard();

    expect(clock.isRunning, isFalse, reason: 'opening scheduled a save');
    expect(seen, isEmpty);
    expect(session.state, SaveState.saved);
  });

  test('closing flushes work the debounce had not written yet', () async {
    final session = await open(d: const Duration(seconds: 30));

    await rename('Typed just before closing');
    // Nowhere near the debounce — without the flush this edit would be lost.
    await session.close();

    final written = FlowmapDocument.read(File(path).readAsBytesSync());
    expect(
      written.project['projects']!.single['name'],
      'Typed just before closing',
    );
  });

  test('closing releases the lock, and only after the write', () async {
    final session = await open(d: const Duration(seconds: 30));
    expect(DocumentLock.holderOf(path), isNotNull);

    await rename('Last word');
    await session.close();

    expect(DocumentLock.holderOf(path), isNull);
    final written = FlowmapDocument.read(File(path).readAsBytesSync());
    expect(written.project['projects']!.single['name'], 'Last word');
  });

  test('a second session is refused while the first holds the lock', () async {
    final first = await open();
    closeAtEnd(first);

    final second = await DocumentSession.open(
      path,
      db: db,
      user: 'ana',
      machine: 'ENG-09',
    );
    expect(second, isNull);
  });

  test('a failed write is reported, and never thrown at the app', () async {
    final session = await open();
    closeAtEnd(session);
    addTearDown(() => dir.createSync(recursive: true));

    // The share goes away mid-edit.
    dir.deleteSync(recursive: true);
    await rename('Into the void');

    await expectLater(session.save(), completes);
    expect(session.state, SaveState.failed);
    // And the work is still in the database, which is the point: an edit must
    // not fail because saving did.
    final row = await db.customSelect(
      "SELECT name FROM projects WHERE id = 'proj-1'",
    ).getSingle();
    expect(row.data['name'], 'Into the void');
  });

  test('the state says saving before it says saved', () async {
    final session = await open();
    closeAtEnd(session);

    final seen = <SaveState>[];
    final sub = session.states.listen(seen.add);
    addTearDown(sub.cancel);

    await rename('Watched');
    await debounceRunsOut(session);

    expect(seen, [SaveState.saving, SaveState.saved]);
    await noSaveFollows(session);
  });

  test('opening a document from a newer format refuses by name', () async {
    final session = await open();
    await session.close();

    // Hand-edit the manifest to claim a format this build cannot know.
    final doc = FlowmapDocument.read(File(path).readAsBytesSync());
    final ahead = FlowmapDocument(
      manifest: DocumentManifest(
        format: DocumentManifest.currentFormat + 1,
        appVersion: 'later',
        schemaVersion: 99,
        projectId: 'proj-1',
        projectName: 'From the future',
        written: DateTime.now(),
        counts: const {},
      ),
      plant: doc.plant,
      project: doc.project,
    );
    await DocumentStore.writeAtomically(File(path), ahead.write());

    await expectLater(
      DocumentSession.open(path, db: db, user: 'm', machine: 'ENG-04'),
      throwsA(
        isA<DocumentFormatException>().having(
          (e) => e.message,
          'message',
          contains('newer version of FlowMap'),
        ),
      ),
    );
    // And it did not take the lock on a document it could not open.
    expect(DocumentLock.holderOf(path), isNull);
  });

  // --- the file changed under the session (2026-09-13, second loss) --------

  /// Puts a different document at [path], as a rename, a restore or a sync
  /// client does while the app has the old one open.
  Future<void> replaceOnDisk(String projectName) async {
    final doc = FlowmapDocument.read(File(path).readAsBytesSync());
    final other = FlowmapDocument(
      manifest: DocumentManifest(
        format: doc.manifest.format,
        appVersion: doc.manifest.appVersion,
        schemaVersion: doc.manifest.schemaVersion,
        projectId: 'proj-other',
        projectName: projectName,
        written: DateTime.now(),
        counts: const {},
      ),
      plant: doc.plant,
      project: {
        ...doc.project,
        'projects': [
          for (final row in doc.project['projects']!)
            {...row, 'id': 'proj-other', 'name': projectName},
        ],
      },
    );
    await DocumentStore.writeAtomically(File(path), other.write());
  }

  String nameOnDisk() => FlowmapDocument.read(
    File(path).readAsBytesSync(),
  ).project['projects']!.single['name']! as String;

  List<File> conflictCopies() => [
    for (final entity in Directory(p.dirname(path)).listSync())
      if (entity is File && p.basename(entity.path).contains('(conflict'))
        entity,
  ];

  test('a file replaced on disk is never saved over', () async {
    final session = await open();
    closeAtEnd(session);

    await replaceOnDisk('Restored from elsewhere');
    await rename('Edited in the app');
    await debounceRunsOut(session);
    expect(session.state, SaveState.conflict);
    // The conflict is said before that write has returned. This one waits for
    // it, and finds the same conflict.
    await session.save();

    expect(nameOnDisk(), 'Restored from elsewhere');
    expect(session.state, SaveState.conflict);
  });

  test('closing over a replaced file keeps both, side by side', () async {
    final session = await open();

    await replaceOnDisk('Restored from elsewhere');
    await rename('Edited in the app');
    await session.close();

    expect(nameOnDisk(), 'Restored from elsewhere');
    final copies = conflictCopies();
    expect(copies, hasLength(1));
    expect(session.conflictCopy?.path, copies.single.path);
    expect(
      FlowmapDocument.read(copies.single.readAsBytesSync())
          .project['projects']!
          .single['name'],
      'Edited in the app',
    );
  });

  test('a document with no project in it is never written', () async {
    // What the first loss wrote: a capture of tables that no longer held this
    // session's project. Whatever the cause, such a file is never the work.
    final session = await open();
    closeAtEnd(session);

    await (db.delete(db.projects)..where((r) => r.id.equals('proj-1'))).go();
    await debounceRunsOut(session);
    await session.save();

    expect(nameOnDisk(), 'Plan Q1');
    expect(session.state, SaveState.failed);
  });
}

/// A clock for the session's timers that moves only when a test winds it.
///
/// A zone rather than `fakeAsync`, which would hold the real file writes these
/// tests are about as well.
class _HandClock {
  Duration _now = Duration.zero;
  final _timers = <_HandTimer>[];

  /// How many timers have run out, which is how many saves they began.
  int ranOut = 0;

  bool get isRunning => _timers.any((t) => t.isActive);

  /// Runs [body] so that it, and everything it subscribes to, keeps time by
  /// this clock. Zero-length timers are only turns of the event loop, and
  /// periodic ones are the lock's heartbeat, so both stay real.
  T run<T>(T Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) {
        if (duration == Duration.zero) {
          return parent.createTimer(zone, duration, callback);
        }
        final timer = _HandTimer(_now + duration, callback);
        _timers.add(timer);
        return timer;
      },
    ),
  );

  void elapse(Duration by) {
    _now += by;
    for (final timer in [..._timers]) {
      if (!timer.isActive || timer.due > _now) continue;
      ranOut++;
      timer.fire();
    }
    _timers.removeWhere((t) => !t.isActive);
  }
}

class _HandTimer implements Timer {
  _HandTimer(this.due, this._callback);

  final Duration due;
  final void Function() _callback;

  @override
  bool isActive = true;

  @override
  int get tick => isActive ? 0 : 1;

  @override
  void cancel() => isActive = false;

  void fire() {
    isActive = false;
    _callback();
  }
}
