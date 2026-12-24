import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart'
    show ApplyInterceptor, TableUpdate, TableUpdateQuery, Value;
import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/documents/data/known_contents.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'busy_file.dart';
import 'counted_file.dart';
import 'held_writes.dart';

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
  late HeldWrites writes;

  /// How many are listening for edits, which is what a session does until it is
  /// closed.
  late int listeners;

  setUp(() async {
    clock = _HandClock();
    writes = HeldWrites();
    listeners = 0;
    db = _Listened(
      NativeDatabase.memory().interceptWith(writes),
      (change) => listeners += change,
    );
    dir = Directory.systemTemp.createTempSync('flowmap_session');
    path = p.join(dir.path, 'Cell-2.flowmap');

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
        "VALUES ('wc-1','plant-1','type-1','CLD-05',1,0,0)");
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
    writes.begun = 0;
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
        user: 'alice',
        machine: 'PC-1',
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
      user: 'bob',
      machine: 'PC-2',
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

  final port = RawReceivePort();
  tearDownAll(port.close);
  for (final (how, name) in [
    ('cannot start', port),
    ('fails', _Failing()),
    ('ends without a word', _Ending()),
  ]) {
    test('a save whose isolate $how has failed, and the next one saves',
        () async {
      final session = await open();
      final before = File(path).readAsBytesSync();
      await rename('First');
      writes.projectName = name;

      await session.save();
      expect(session.state, SaveState.failed);
      expect(File(path).readAsBytesSync(), before);

      writes.projectName = null;
      await session.save();
      expect(session.state, SaveState.saved);

      // And when it is the last one, the document still closes, and the state
      // says that the file is behind.
      await rename('Second');
      writes.projectName = name;
      await session.close();
      expect(session.state, SaveState.failed);
      expect(DocumentLock.holderOf(path), isNull);
      final kept = FlowmapDocument.read(File(path).readAsBytesSync());
      expect(kept.project['projects']!.single['name'], 'First');
    });
  }

  test('closing waits for a save that is still being packed', () async {
    final session = await open();
    await rename('First');
    final held = writes.projectName = HeldPacking(dir);
    final saved = session.save();
    await held.reached;
    writes.projectName = null;

    var closed = false;
    final closing = session.close().then((_) => closed = true);
    await pumpEventQueue();
    expect(closed, isFalse);
    expect(DocumentLock.holderOf(path), isNotNull);

    held.release();
    await saved;
    await closing;
    final kept = FlowmapDocument.read(File(path).readAsBytesSync());
    expect(kept.project['projects']!.single['name'], 'First');
    expect(DocumentLock.holderOf(path), isNull);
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
      DocumentSession.open(path, db: db, user: 'alice', machine: 'PC-1'),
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

  test('a file replaced while a save is being packed is not saved over',
      () async {
    final session = await open();
    closeAtEnd(session);
    await rename('Edited in the app');
    final held = writes.projectName = HeldPacking(dir);
    final saved = session.save();
    await held.reached;
    writes.projectName = null;

    await replaceOnDisk('Restored from elsewhere');
    held.release();
    await saved;

    expect(session.state, SaveState.conflict);
    expect(nameOnDisk(), 'Restored from elsewhere');
  });

  test('a file replaced by one of the same length and time is seen', () async {
    final session = await open();
    closeAtEnd(session);
    final ours = File(path).readAsBytesSync();
    final modified = File(path).statSync().modified;

    // Whatever keeps the time: a restored backup, a sync client, a drive that
    // counts it in steps of two seconds.
    final theirs = Uint8List.fromList(ours)..[ours.length ~/ 2] ^= 1;
    File('$path.other')
      ..writeAsBytesSync(theirs)
      ..renameSync(path);
    File(path).setLastModifiedSync(modified);
    await rename('Edited in the app');
    await debounceRunsOut(session);

    expect(session.state, SaveState.conflict);
    expect(File(path).readAsBytesSync(), theirs);
  });

  test('its own saves are not mistaken for a replacement', () async {
    final session = await open();
    closeAtEnd(session);
    for (final name in ['First', 'Second', 'Third']) {
      await rename(name);
      await debounceRunsOut(session);
      expect(session.state, SaveState.saved);
      expect(nameOnDisk(), name);
    }
  });

  test('a large document it has just saved is not read back whole', () async {
    final random = Random(1);
    for (var i = 0; i < 4000; i++) {
      final id = [for (var n = 0; n < 4; n++) random.nextInt(1 << 32)].join();
      await db.customStatement(
        'INSERT INTO workcenters (id,plant_id,type_id,name,parallel_capacity,'
        "created_at,updated_at) VALUES ('$id','plant-1','type-1','$id',1,0,0)",
      );
    }
    final large = await DocumentStore(
      db,
    ).capture(projectId: 'proj-1', projectName: 'Plan Q1');
    await DocumentStore.writeAtomically(File(path), large.write());
    CountedFile? counted;
    final session = await IOOverrides.runZoned(
      open,
      createFile: (name) {
        final file = Zone.root.run(() => File(name));
        // The session's own is the first; a rename makes another.
        if (name != path || counted != null) return file;
        return counted = CountedFile(file);
      },
    );
    closeAtEnd(session);
    await rename('Edited in the app');
    await debounceRunsOut(session);
    expect(session.state, SaveState.saved);
    expect(File(path).lengthSync(), greaterThan(KnownContents.tailLength));
    counted!.read = 0;

    expect(await session.fileIsStillOurs(), isTrue);

    expect(counted!.read, KnownContents.tailLength);
  });

  test('a file replaced while a save waits for it is not saved over', () async {
    // Whoever has it open may be a sync client, bringing somebody's version.
    final session = await open();
    await rename('Edited in the app');
    var tries = 0;

    await waitsOf(
      () => renaming(
        session.save,
        onRename: (_) async {
          if (++tries == 1) {
            await Zone.root.run(() => replaceOnDisk('Synced in'));
          }
          return tries > 1;
        },
      ),
    );

    expect(tries, 1);
    expect(session.state, SaveState.conflict);
    expect(nameOnDisk(), 'Synced in');
    // And the work is kept beside it.
    await session.close();
    final copy = FlowmapDocument.read(session.conflictCopy!.readAsBytesSync());
    expect(copy.project['projects']!.single['name'], 'Edited in the app');
  });

  test('closing over a file that stays in use lets go of the lock, soon',
      () async {
    final session = await open();
    await rename('Edited in the app');
    final before = File(path).readAsBytesSync();

    final waits = await waitsOf(
      () => renaming(session.close, onRename: (_) => false),
    );

    // The window goes after eight seconds regardless; see `CloseGuard`.
    expect(
      waits.fold(Duration.zero, (sum, wait) => sum + wait),
      lessThan(const Duration(seconds: 2)),
    );
    expect(DocumentLock.holderOf(path), isNull);
    expect(session.state, SaveState.failed);
    expect(File(path).readAsBytesSync(), before);
    expect(dir.listSync().map((e) => p.basename(e.path)), [p.basename(path)]);
  });

  test('opening removes what a save that never ended left behind', () async {
    final old = File('$path.0a1b2c3d.saving')
      ..writeAsBytesSync([1])
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 3)));
    final live = File('$path.4e5f6a7b.saving')..writeAsBytesSync([1]);

    closeAtEnd(await open());

    expect(old.existsSync(), isFalse);
    expect(live.existsSync(), isTrue, reason: 'it may be a save in progress');
  });

  /// [DocumentSession.resume], keeping the time of [clock] as [open] does.
  Future<void> resume(DocumentSession session, {bool reload = false}) =>
      clock.run(() => session.resume(reload: reload));

  // --- a file with something missing (#75) ---------------------------------

  /// Takes the plant out of the file, which the project and its workcenter
  /// name, and returns the file's bytes.
  Uint8List leaveOutThePlant({String? projectName}) {
    final doc = FlowmapDocument.read(File(path).readAsBytesSync());
    doc.plant['plants']!.clear();
    if (projectName != null) {
      doc.project['projects']!.single['name'] = projectName;
    }
    final bytes = doc.write();
    File(path).writeAsBytesSync(bytes);
    return bytes;
  }

  List<File> originals() => [
    for (final entity in dir.listSync())
      if (entity is File && p.basename(entity.path).contains('(original'))
        entity,
  ];

  /// Runs [body] where a copy of the original cannot be written while [isSo].
  /// Anything else can, so that only the session keeps the file from it.
  Future<T> withoutRoom<T>(Future<T> Function() body, {bool Function()? isSo}) =>
      renaming(
        body,
        onRename: (temp) =>
            !((isSo?.call() ?? true) && temp.contains('(original')),
        code: 112, // the disk is full
      );

  test('a file with something missing, opened and closed, is kept as it was',
      () async {
    final original = leaveOutThePlant();

    final session = await open();

    expect(session.originalCopy!.path, originals().single.path);
    expect(File(path).readAsBytesSync(), original, reason: 'not touched yet');
    await session.close();
    expect(originals().single.readAsBytesSync(), original);
    expect(
      p.basename(originals().single.path),
      matches(
        '^${RegExp.escape(p.basenameWithoutExtension(path))} '
        r'\(original \d{4}-\d\d-\d\d \d{4}\)\.flowmap$',
      ),
    );
    // What was saved over it is whole, so the next opening keeps nothing.
    final again = await open();
    closeAtEnd(again);
    expect(again.somethingMissing, isFalse);
    expect(again.originalCopy, isNull);
    expect(originals(), hasLength(1));
  });

  test('a file with nothing missing is not kept', () async {
    final session = await open();
    closeAtEnd(session);

    expect(session.originalCopy, isNull);
    expect(originals(), isEmpty);
  });

  test('opening the same file again, untouched, keeps it once', () async {
    final original = leaveOutThePlant();
    await (await open()).close();
    // As a crash, or a computer going off, leaves it: opened, never saved.
    File(path).writeAsBytesSync(original);
    // Windows opens one file by any case, and the copy is named after that.
    final copy = originals().single;
    copy.renameSync(copy.path.replaceFirst('.flowmap', '.FLOWMAP'));

    final session = await open();
    closeAtEnd(session);

    expect(session.originalCopy!.path, originals().single.path);
  });

  test('a file in a folder that cannot be listed is kept all the same',
      () async {
    final original = leaveOutThePlant();

    final session = await IOOverrides.runZoned(
      open,
      createDirectory: (_) => _Unlisted(),
    );
    closeAtEnd(session);

    expect(session.originalCopy!.readAsBytesSync(), original);
  });

  test('another file with something missing is kept beside the first',
      () async {
    final first = leaveOutThePlant();
    await (await open()).close();
    final second = leaveOutThePlant(projectName: 'Plan Q2');
    expect(second, isNot(first));

    await (await open()).close();

    expect(
      originals().map((file) => file.readAsBytesSync()),
      unorderedEquals([first, second]),
    );
  });

  test('a kept file as long as this one, but not the same, is not taken for it',
      () async {
    // Documents a digit apart are often equally long: only what is in them
    // tells them apart.
    final original = leaveOutThePlant();
    final other = Uint8List.fromList(original);
    other[other.length ~/ 2] ^= 1;
    File(
      path.replaceFirst('.flowmap', ' (original 2026-09-13 2031).flowmap'),
    ).writeAsBytesSync(other);

    await (await open()).close();

    expect(
      originals().map((file) => file.readAsBytesSync()),
      unorderedEquals([other, original]),
    );
  });

  for (final (what, stem) in [
    // 239 characters with its ending, the longest name that can be saved.
    ('letters', 'a' * 231),
    // Four bytes each and two halves in memory, which a cut must not part.
    ('symbols', 'a${'\u{1F527}' * 57}'),
  ]) {
    test('a file whose name is as long as can be, in $what, is kept too',
        () async {
      final original = leaveOutThePlant();
      path = File(path).renameSync(p.join(dir.path, '$stem.flowmap')).path;

      await (await open()).close();
      final copy = originals().single;
      expect(copy.readAsBytesSync(), original);
      expect(File(path).readAsBytesSync(), isNot(original), reason: 'saved');
      final kept = p.basename(copy.path).split(' (original ').first;
      expect(stem, startsWith(kept));
      expect(kept.length, greaterThan(90));

      // And it is known again under the shorter name.
      File(path).writeAsBytesSync(original);
      closeAtEnd(await open());
      expect(originals(), hasLength(1));
    });
  }

  test('a file that took the name meanwhile is not written over', () async {
    final original = leaveOutThePlant();
    late File taken;
    var tries = 0;
    late final DocumentSession session;

    await waitsOf(
      () async => session = (await renaming(
        () => DocumentSession.open(
          path,
          db: db,
          user: 'alice',
          machine: 'PC-1',
        ),
        onRename: (temp) {
          if (++tries > 1) return true;
          taken = File(
            temp.replaceFirst(RegExp(r'\.[0-9a-f]{8}\.saving$'), ''),
          )..writeAsBytesSync([1]);
          return false;
        },
      ))!,
    );
    closeAtEnd(session);

    expect(taken.readAsBytesSync(), [1]);
    expect(session.originalCopy!.path, isNot(taken.path));
    expect(session.originalCopy!.readAsBytesSync(), original);
  });

  test('a file that cannot be kept is not saved over until it can be',
      () async {
    final original = leaveOutThePlant();
    var full = true;
    final session = await withoutRoom(open, isSo: () => full);
    closeAtEnd(session);
    expect(session.somethingMissing, isTrue);
    expect(session.originalCopy, isNull);

    await rename('Edited');
    await debounceRunsOut(session);
    expect(session.state, SaveState.failed);
    expect(
      await withoutRoom(session.detach),
      isFalse,
      reason: 'the edit is in no file',
    );
    await resume(session);
    expect(File(path).readAsBytesSync(), original);

    full = false;
    await debounceRunsOut(session);
    expect(session.state, SaveState.saved);
    expect(nameOnDisk(), 'Edited');
    expect(session.originalCopy!.readAsBytesSync(), original);
    expect(originals(), hasLength(1));
  });

  test('a file that cannot be kept is left alone when nothing was changed',
      () async {
    final original = leaveOutThePlant();
    final session = await withoutRoom(open);

    expect(
      await withoutRoom(session.detach),
      isTrue,
      reason: 'nothing is owed to it',
    );
    await session.close();

    expect(File(path).readAsBytesSync(), original);
    expect(dir.listSync().map((e) => p.basename(e.path)), [p.basename(path)]);
  });

  test('a file that could not be kept, deleted meanwhile, is written again',
      () async {
    final original = leaveOutThePlant();
    final session = await withoutRoom(open);
    File(path).deleteSync();

    await session.close();

    expect(nameOnDisk(), 'Plan Q1');
    expect(originals().single.readAsBytesSync(), original);
  });

  test('a file that cannot be replaced is kept once and stays as it was',
      () async {
    // A read-only file, on Windows. One in a read-only folder does not open:
    // there is no room for its lock either.
    final original = leaveOutThePlant();
    for (var times = 0; times < 2; times++) {
      Future<T> readOnly<T>(Future<T> Function() body) => renaming(
        body,
        onRename: (temp) => temp.contains('(original'),
        code: 1,
      );
      final session = await readOnly(open);
      await rename('Edited');
      await readOnly(session.close);
      expect(session.state, SaveState.failed);
      expect(File(path).readAsBytesSync(), original);
    }

    expect(originals().single.readAsBytesSync(), original);
  });

  test('a file somebody else has open is not kept', () async {
    leaveOutThePlant();
    await DocumentLock.acquire(path, user: 'alice', machine: 'PC-2');

    final session = await DocumentSession.open(
      path,
      db: db,
      user: 'bob',
      machine: 'PC-1',
    );

    expect(session, isNull);
    expect(originals(), isEmpty);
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

  // --- an edit made while a save is being written (#93) -------------------

  /// Edits, runs the debounce out, and returns with the save it starts held
  /// half way: it has read the project and not touched the file. Completing
  /// the result lets it go on.
  Future<Completer<void>> beginSlowSave(DocumentSession session) async {
    final (:reached, :release) = writes.holdNext();
    await rename('First');
    await heard();
    clock.elapse(debounce);
    await reached;
    return release;
  }

  /// Edits during a slow save, for longer than the debounce waits.
  Future<void> renameAndOutlastDebounce(String name) async {
    await rename(name);
    await heard();
    expect(clock.isRunning, isTrue, reason: 'the edit was not heard');
    clock.elapse(debounce);
  }

  List<SaveState> statesOf(DocumentSession session) {
    final seen = <SaveState>[];
    final sub = session.states.listen(seen.add);
    addTearDown(sub.cancel);
    return seen;
  }

  test('an edit made during a slow save is in the file once it says saved',
      () async {
    final session = await open();
    closeAtEnd(session);
    final seen = statesOf(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    release.complete();
    await session.states.firstWhere((s) => s == SaveState.saved);

    expect(nameOnDisk(), 'Second');
    await expectQuiet(session);
    // Not `saved` in between, when the file held only the first edit.
    expect(seen, [SaveState.saving, SaveState.saved]);
  });

  test('several edits during a slow save are one more write', () async {
    final session = await open();
    closeAtEnd(session);

    final release = await beginSlowSave(session);
    for (final name in ['Second', 'Third', 'Fourth']) {
      await renameAndOutlastDebounce(name);
    }
    expect(writes.begun, 1, reason: 'two writes at once');
    release.complete();
    await session.states.firstWhere((s) => s == SaveState.saved);

    expect(nameOnDisk(), 'Fourth');
    await expectQuiet(session);
    expect(writes.begun, 2);
  });

  test('an edit made during the save after a slow one is written too', () async {
    // On a slow folder every save is slow, the one that catches up included.
    final session = await open();
    closeAtEnd(session);
    final seen = statesOf(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    final catchingUp = writes.holdNext();
    release.complete();
    await catchingUp.reached;
    await renameAndOutlastDebounce('Third');
    catchingUp.release.complete();
    await session.states.firstWhere((s) => s == SaveState.saved);

    expect(nameOnDisk(), 'Third');
    await expectQuiet(session);
    expect(seen, [SaveState.saving, SaveState.saved]);
    expect(writes.begun, 3);
  });

  test('a slow save followed by a fresh edit waits for its debounce', () async {
    final session = await open();
    closeAtEnd(session);
    final seen = statesOf(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    // Still being typed when the slow save ends.
    await rename('Third');
    await heard();
    final before = session.savedAt;
    release.complete();
    while (session.savedAt == before) {
      await heard();
    }
    await heard();

    expect(nameOnDisk(), 'First');
    expect(session.state, SaveState.saving, reason: 'the file is behind');
    expect(writes.begun, 1, reason: 'it did not wait for the debounce');

    await debounceRunsOut(session);
    expect(nameOnDisk(), 'Third');
    expect(seen, [SaveState.saving, SaveState.saved]);
    expect(writes.begun, 2);
  });

  test('saving by hand during a slow save shares the write already due',
      () async {
    final session = await open();
    closeAtEnd(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    final saved = session.save();
    release.complete();
    await saved;

    expect(nameOnDisk(), 'Second');
    expect(session.state, SaveState.saved);
    await expectQuiet(session);
    expect(writes.begun, 2);
  });

  test('a slow save that fails is tried once more for the edit behind it',
      () async {
    final session = await open();
    closeAtEnd(session);
    addTearDown(() => dir.createSync(recursive: true));
    final seen = statesOf(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    dir.deleteSync(recursive: true);
    final failedTwice = session.states
        .where((s) => s == SaveState.failed)
        .take(2)
        .last;
    release.complete();
    await failedTwice;

    // Once, and not again and again while the share is away.
    await expectQuiet(session);
    expect(writes.begun, 2);
    expect(seen, isNot(contains(SaveState.saved)));

    dir.createSync(recursive: true);
    await session.save();
    expect(nameOnDisk(), 'Second');
    expect(session.state, SaveState.saved);
  });

  test('a slow save that meets a replaced file writes nothing after it',
      () async {
    final session = await open();
    final seen = statesOf(session);

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    await replaceOnDisk('Restored from elsewhere');
    release.complete();
    await session.states.firstWhere((s) => s != SaveState.saving);

    await expectQuiet(session);
    expect(seen, [SaveState.saving, SaveState.conflict]);
    expect(writes.begun, 1);
    expect(nameOnDisk(), 'Restored from elsewhere');

    // The edit is not lost: leaving keeps it beside the file.
    await session.close();
    final copy = FlowmapDocument.read(session.conflictCopy!.readAsBytesSync());
    expect(copy.project['projects']!.single['name'], 'Second');
  });

  test('closing during a slow save, with another due, writes only its last',
      () async {
    final session = await open();

    final release = await beginSlowSave(session);
    await renameAndOutlastDebounce('Second');
    final closed = session.close();
    await heard();
    expect(DocumentLock.holderOf(path), isNotNull, reason: 'let go too soon');
    release.complete();
    await closed;
    await heard();

    expect(nameOnDisk(), 'Second');
    expect(DocumentLock.holderOf(path), isNull);
    // The slow save and the close's own. The one that was due is left out:
    // the tables may hold another document by the time it ran.
    expect(writes.begun, 2);
  });

  // --- leaving while the last write is slow (#99) -------------------------

  /// Edits, detaches as opening another document does, and returns with the
  /// last write held half way: it has read `First` and not touched the file.
  Future<({Future<bool> detached, Completer<void> release})> beginSlowDetach(
    DocumentSession session,
  ) async {
    final (:reached, :release) = writes.holdNext();
    await rename('First');
    await heard();
    final detached = session.detach();
    await reached;
    return (detached: detached, release: release);
  }

  /// Opens the document with its lock file watched: `releases` gets what the
  /// document held each time the lock was let go.
  Future<(DocumentSession, List<String> releases)> openWatched() async {
    final releases = <String>[];
    final session = await watchingLocks(
      open,
      onRelease: () => releases.add(nameOnDisk()),
    );
    return (session, releases);
  }

  test('closing during a detach waits for its write, then lets go once',
      () async {
    final (session, releases) = await openWatched();

    final (:detached, :release) = await beginSlowDetach(session);
    var closes = 0;
    final closed = Future.wait([
      // Twice, as a click on Close and then on the window's own button does.
      session.close().then((_) => closes++),
      session.close().then((_) => closes++),
    ]);
    await pumpEventQueue();
    expect(closes, 0, reason: 'closed in the middle of the write');
    expect(DocumentLock.holderOf(path), isNotNull, reason: 'let go too soon');
    expect(nameOnDisk(), 'Plan Q1');

    release.complete();
    await closed;

    expect(await detached, isTrue);
    expect(nameOnDisk(), 'First');
    expect(DocumentLock.holderOf(path), isNull);
    expect(releases, ['First'], reason: 'once, and after the write');
    expect(writes.begun, 1);
  });

  test('closing again leaves a lock somebody else has taken since', () async {
    final session = await open();
    await session.close();
    final other = await DocumentLock.acquire(
      path,
      user: 'bob',
      machine: 'PC-2',
    );
    addTearDown(other!.release);

    await session.close();

    expect(DocumentLock.holderOf(path)?.user, 'bob');
  });

  test('an edit made during the last write is in the file', () async {
    final session = await open();
    closeAtEnd(session);
    final seen = statesOf(session);

    final (:detached, :release) = await beginSlowDetach(session);
    await rename('Second');
    // And one more, while the write for that one is slow as well.
    final again = writes.holdNext();
    release.complete();
    await again.reached;
    await rename('Third');
    again.release.complete();

    expect(await detached, isTrue);
    expect(nameOnDisk(), 'Third');
    expect(writes.begun, 3);
    // Not `saved` in between, when the file was behind.
    expect(seen, [SaveState.saving, SaveState.saved]);
    await expectQuiet(session);
  });

  test('an edit made while closing writes its last is in the file', () async {
    final session = await open();

    final (:reached, :release) = writes.holdNext();
    final closed = session.close();
    await reached;
    await rename('Typed while closing');
    release.complete();
    await closed;

    expect(nameOnDisk(), 'Typed while closing');
    expect(DocumentLock.holderOf(path), isNull);
    await expectQuiet(session);
  });

  /// Detaches [session], calling [act] once its write has read everything and
  /// is about to touch the disk.
  Future<bool> detachAndDuringWrite(
    DocumentSession session,
    void Function() act,
  ) {
    var acted = false;
    return IOOverrides.runZoned(
      session.detach,
      createFile: (path) {
        if (path.endsWith('.saving') && !acted) {
          acted = true;
          act();
        }
        return Zone.root.run(() => File(path));
      },
    );
  }

  for (final (where, inBackground) in [
    ('in this isolate', false),
    ('in the background, as the app has it', true),
  ]) {
    test('an edit begun during the last write and committed after it is in the '
        'file, with the database $where', () async {
      if (inBackground) {
        await db.close();
        db = AppDatabase(
          NativeDatabase.createInBackground(File(p.join(dir.path, 'w.sqlite'))),
        );
      }
      final session = await open();
      closeAtEnd(session);
      await rename('First');
      final commit = Completer<void>();
      late final Future<void> edit;

      // Heard rather than looked for in the file: Windows lets nobody open it
      // while it is being renamed into place, nor replaces it while it is open.
      final written = session.states.firstWhere((s) => s != SaveState.saving);
      final detached = detachAndDuringWrite(session, () {
        edit = db.transaction(() async {
          await rename('Second');
          await commit.future;
        });
      });
      expect(await written, SaveState.saved);
      expect(nameOnDisk(), 'First');
      // Long enough for a detach that does not wait for the edit to be over.
      await pumpEventQueue();
      commit.complete();
      await edit;

      expect(await detached, isTrue);
      expect(nameOnDisk(), 'Second');
    });
  }

  test('a database that stops answering after the last write still closes',
      () async {
    final session = await open();
    await rename('First');

    final detached = detachAndDuringWrite(
      session,
      () => writes.failing = true,
    );
    final closed = session.close();

    expect(await detached, isTrue, reason: 'the work is in the file');
    await closed;
    expect(nameOnDisk(), 'First');
    expect(DocumentLock.holderOf(path), isNull);
  });

  test('a last write that fails still closes, and saves nothing after',
      () async {
    final session = await open();
    addTearDown(() => dir.createSync(recursive: true));

    final (:detached, :release) = await beginSlowDetach(session);
    // What opening another document does when this one could not be saved.
    final opening = detached.then((ok) async {
      if (!ok) await resume(session);
    });
    final closed = session.close();
    dir.deleteSync(recursive: true);
    release.complete();
    await closed;
    await opening;

    expect(await detached, isFalse);
    expect(session.state, SaveState.failed);
    final row = await db.customSelect('SELECT name FROM projects').getSingle();
    expect(row.data['name'], 'First', reason: 'the database has the work');
    // The lock is gone, so the session must not come back to life and save.
    dir.createSync(recursive: true);
    await rename('Later');
    await expectQuiet(session);
    await session.save();
    expect(File(path).existsSync(), isFalse);
    expect(writes.begun, 1);
  });

  test('a last write that fails is tried again for an edit made meanwhile',
      () async {
    final session = await open();
    closeAtEnd(session);

    final (:detached, :release) = await beginSlowDetach(session);
    await rename('Second');
    final again = writes.holdNext();
    dir.deleteSync(recursive: true);
    release.complete();
    await again.reached;
    dir.createSync(recursive: true);
    again.release.complete();

    expect(await detached, isTrue);
    expect(nameOnDisk(), 'Second');
  });

  test('a last write that meets a replaced file still closes, with one copy',
      () async {
    final session = await open();

    final (:detached, :release) = await beginSlowDetach(session);
    final closed = session.close();
    await replaceOnDisk('Restored from elsewhere');
    // Made while the copy is being written, so the copy is written again.
    await rename('Second');
    release.complete();
    await closed;

    expect(await detached, isTrue);
    expect(nameOnDisk(), 'Restored from elsewhere');
    expect(conflictCopies(), hasLength(1));
    expect(session.conflictCopy?.path, conflictCopies().single.path);
    final copy = FlowmapDocument.read(session.conflictCopy!.readAsBytesSync());
    expect(copy.project['projects']!.single['name'], 'Second');
    expect(DocumentLock.holderOf(path), isNull);
    expect(writes.begun, 2);
  });

  test('leaving again keeps the copy an earlier leaving made', () async {
    final session = await open();
    await replaceOnDisk('Restored from elsewhere');
    await rename('First');
    expect(await session.detach(), isTrue);
    final earlier = session.conflictCopy!;
    final held = earlier.readAsBytesSync();
    // The other document could not be opened, so this one goes on.
    await resume(session, reload: true);
    await rename('Second');

    await session.close();

    expect(conflictCopies(), hasLength(2));
    expect(earlier.readAsBytesSync(), held);
    expect(session.conflictCopy!.path, isNot(earlier.path));
  });

  test('an edit made while it was put away for nothing is saved after all',
      () async {
    final session = await open();
    closeAtEnd(session);
    expect(await session.detach(), isTrue);
    await rename('While nobody listened');
    await heard();

    await resume(session);
    await debounceRunsOut(session);

    expect(nameOnDisk(), 'While nobody listened');
  });

  test('a document put back does not land on one opened after it', () async {
    final session = await open();
    closeAtEnd(session);
    expect(await session.detach(), isTrue);
    await replaceOnDisk('Another');
    final another = FlowmapDocument.read(File(path).readAsBytesSync());

    // Unpacking takes a moment on another isolate, and this must not get ahead.
    final back = resume(session, reload: true);
    final opened = DocumentStore(db).load(another);
    await back;
    await opened;

    final row = await db.customSelect('SELECT name FROM projects').getSingle();
    expect(row.data['name'], 'Another');
  });

  /// What the project is called in the working tables.
  Future<String> nameInTables() async =>
      (await db.select(db.projects).getSingle()).name;

  test('a document is put back even when no isolate can start to unpack it',
      () async {
    final session = await open();
    closeAtEnd(session);
    await rename('First');
    expect(await session.detach(), isTrue);
    await rename('Lost with the tables it was in');
    final start = FlowmapDocument.unpackOn;
    addTearDown(() => FlowmapDocument.unpackOn = start);
    var asked = 0;
    FlowmapDocument.unpackOn = (_, _) async {
      asked++;
      throw StateError('no isolate');
    };

    await resume(session, reload: true);

    expect(asked, 1);
    expect(await nameInTables(), 'First');
    await expectQuiet(session);
    await rename('Second');
    await debounceRunsOut(session);
    expect(nameOnDisk(), 'Second');
  });

  test('a document that cannot be put back says so, and saves nothing',
      () async {
    final session = await open();
    closeAtEnd(session);
    await rename('First');
    expect(await session.detach(), isTrue);
    expect(session.state, SaveState.saved);
    writes.failing = true;

    await expectLater(
      resume(session, reload: true),
      throwsA(isA<StateError>()),
    );

    expect(session.state, SaveState.failed);
    // The tables may be another's.
    writes.failing = false;
    await rename('In some other document');
    await expectQuiet(session);
    await session.save();
    expect(nameOnDisk(), 'First');

    // Nothing is lost by trying again.
    await resume(session, reload: true);
    expect(await nameInTables(), 'First');
    await debounceRunsOut(session);
    expect(session.state, SaveState.saved);
  });

  /// Puts [session] away, and away again while it is being put back, for a
  /// copy of it whose project is called `Another`. That one is in the tables at
  /// the end, unless it [fails] to load.
  Future<void> overtakePuttingBack(
    DocumentSession session, {
    bool fails = false,
  }) async {
    expect(await session.detach(), isTrue);
    final another = FlowmapDocument.read(File(path).readAsBytesSync());
    another.project['projects']!.single['name'] = 'Another';

    final back = resume(session, reload: true);
    expect(await session.detach(), isTrue, reason: 'its file has it all');
    if (!fails) await DocumentStore(db).load(another);
    await back;
    if (!fails) DocumentStore(db).announceLoad();
  }

  test('a document put away again while it is put back never saves the next '
      'one over itself', () async {
    final session = await open();
    await rename('First');

    await overtakePuttingBack(session);
    await rename('Edited in the other');
    await expectQuiet(session);
    await session.close();

    expect(nameOnDisk(), 'First');
    expect(DocumentLock.holderOf(path), isNull);
  });

  test('a document put away again while it is put back still tells of its copy',
      () async {
    final session = await open();
    await rename('First');
    await heard();
    await replaceOnDisk('Restored from elsewhere');

    expect(await session.detach(), isTrue);
    final copy = session.conflictCopy!;
    final back = resume(session, reload: true);
    expect(await session.detach(), isTrue);
    await back;
    await session.close();

    expect(session.conflictCopy?.path, copy.path);
    expect(conflictCopies(), hasLength(1));
  });

  test('a document put away again while it is put back goes on if the next one '
      'fails to load', () async {
    final session = await open();
    closeAtEnd(session);
    await rename('First');

    await overtakePuttingBack(session, fails: true);
    await rename('Typed in between');
    await expectQuiet(session);
    await resume(session);

    await debounceRunsOut(session);
    expect(nameOnDisk(), 'Typed in between');

    // And the time after that, when nothing comes in between.
    expect(await session.detach(), isTrue);
    await resume(session, reload: true);
    await rename('Later');
    await debounceRunsOut(session);
    expect(nameOnDisk(), 'Later');
  });

  test('what is on screen is read again when a document is put back', () async {
    final session = await open();
    closeAtEnd(session);
    await rename('First');
    expect(await session.detach(), isTrue);
    await rename('In the tables of another');
    final shown = <String>[];
    final watching = db
        .select(db.projects)
        .watchSingle()
        .listen((project) => shown.add(project.name));
    addTearDown(watching.cancel);
    await pumpEventQueue();

    await resume(session, reload: true);
    await pumpEventQueue();

    expect(shown, ['In the tables of another', 'First']);
  });

  for (final reload in [false, true]) {
    test('a document put back ${reload ? 'from its file ' : ''}is saved again '
        'when it is edited, not before', () async {
      final session = await open();
      closeAtEnd(session);
      await rename('First');
      await debounceRunsOut(session);
      expect(await session.detach(), isTrue);

      await resume(session, reload: reload);
      await expectQuiet(session);

      await rename('Second');
      await debounceRunsOut(session);
      expect(nameOnDisk(), 'Second');
    });
  }

  test('a document put back over one that had lost its project saves again',
      () async {
    final session = await open();
    closeAtEnd(session);
    await (db.delete(db.projects)..where((r) => r.id.equals('proj-1'))).go();
    expect(await session.detach(), isTrue, reason: 'nothing there to keep');
    expect(session.state, SaveState.failed);

    await resume(session, reload: true);
    await debounceRunsOut(session);

    expect(session.state, SaveState.saved);
    expect(nameOnDisk(), 'Plan Q1');
  });

  test('a second detach during the first is told no, and disturbs nothing',
      () async {
    final session = await open();
    closeAtEnd(session);
    // Once round already, so that a yes from last time would show.
    expect(await session.detach(), isTrue);
    await resume(session);
    writes.begun = 0;

    final (:detached, :release) = await beginSlowDetach(session);
    expect(await session.detach(), isFalse, reason: 'it is not in a file yet');
    await resume(session);
    await rename('Second');
    await heard();
    expect(clock.isRunning, isFalse, reason: 'it follows again too soon');
    release.complete();

    expect(await detached, isTrue);
    expect(nameOnDisk(), 'Second');
    expect(writes.begun, 2);
    // And once it is over, it can be followed again.
    await resume(session);
    await rename('Third');
    await debounceRunsOut(session);
    expect(nameOnDisk(), 'Third');
  });

  test('closing while the document is being put back does not follow it',
      () async {
    // Another document could not be opened, and the window goes before this
    // one's tables are refilled.
    final session = await open();
    expect(await session.detach(), isTrue);
    writes.begun = 0;
    expect(listeners, 1);
    final back = resume(session, reload: true);
    await session.close();
    await back;

    await rename('Later');
    await expectQuiet(session);
    // Nor on asking: the lock is gone.
    await session.save();
    expect(writes.begun, 0);
    expect(listeners, 0);
    expect(DocumentLock.holderOf(path), isNull);
  });

  test('a last write that never ends keeps the lock, and closing waits',
      () async {
    // `CloseGuard` is what bounds the wait; see close_guard_test.dart.
    final session = await open();
    final (detached: _, :release) = await beginSlowDetach(session);
    addTearDown(() async {
      release.complete();
      await session.close();
    });

    await expectLater(
      session.close().timeout(const Duration(milliseconds: 50)),
      throwsA(isA<TimeoutException>()),
    );
    expect(DocumentLock.holderOf(path), isNotNull);
  });
}

/// The database, saying when somebody begins to listen for edits and stops.
class _Listened extends AppDatabase {
  _Listened(super.executor, this._changed);

  final void Function(int change) _changed;

  @override
  Stream<Set<TableUpdate>> tableUpdates([
    TableUpdateQuery query = const TableUpdateQuery.any(),
  ]) {
    final updates = super.tableUpdates(query);
    return Stream.multi((listener) {
      _changed(1);
      final heard = updates.listen(listener.addSync);
      listener.onCancel = () {
        _changed(-1);
        return heard.cancel();
      };
    });
  }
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
  /// periodic ones are the lock's heartbeat, so both stay real. The wait for the
  /// lock to settle is skipped: nobody here is after the same document.
  T run<T>(T Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) {
        if (duration == Duration.zero) {
          return parent.createTimer(zone, duration, callback);
        }
        if (duration == DocumentLock.settle) {
          return parent.createTimer(zone, Duration.zero, callback);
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

class _Unlisted implements Directory {
  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => throw const FileSystemException('Directory listing failed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

/// A name the isolate that packs the document cannot write.
class _Failing {
  String toJson() => throw StateError('no');
}

/// A name that takes that isolate down before it can answer or complain.
class _Ending {
  Never toJson() => Isolate.exit();
}
