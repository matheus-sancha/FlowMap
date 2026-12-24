import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show ApplyInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/documents/data/new_document.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'busy_file.dart';
import 'held_writes.dart';
import 'lock_pc.dart';

/// Going from one document to another (field report, 2026-09-13).
///
/// **What happened:** opening B loaded B into the working tables and only then
/// closed A — and closing always writes. A's session captured a database that
/// now held B, found no row for A's project, and wrote B's plant and an empty
/// project over A's file. Every switch that day handed the loaded plant on to
/// the next file, and `Plan Q1.flowmap` ended as 1.8 KB of empty plants.
///
/// The rule these tests hold: **a session stops following, and writes for the
/// last time, before anything replaces the tables under it.**
void main() {
  late AppDatabase db;
  late HeldWrites writes;
  late Directory dir;
  late ProviderContainer container;
  late String pathA;
  late String pathB;

  const user = 'alice';
  const machine = 'Desktop';

  setUp(() async {
    writes = HeldWrites();
    db = AppDatabase(NativeDatabase.memory().interceptWith(writes));
    dir = Directory.systemTemp.createTempSync('flowmap_switch');
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    pathA = p.join(dir.path, 'a', 'Plan Q1.flowmap');
    pathB = p.join(dir.path, 'b', 'Plan Q2.flowmap');
    await NewDocument(
      db,
    ).create(pathA, projectName: 'Plan Q1', plantName: 'Plant 1');
    await NewDocument(
      db,
    ).create(pathB, projectName: 'Plan Q2', plantName: 'Plant 2');
  });

  tearDown(() async {
    await container.read(openDocumentProvider.notifier).close();
    container.dispose();
    await db.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  OpenDocument notifier() => container.read(openDocumentProvider.notifier);

  FlowmapDocument onDisk(String path) =>
      FlowmapDocument.read(File(path).readAsBytesSync());

  /// Through Drift's typed API, as every repository writes.
  Future<void> renameProject(String name) async {
    final id = container.read(openDocumentProvider)!.projectId;
    await (db.update(db.projects)..where((r) => r.id.equals(id))).write(
      ProjectsCompanion(name: Value(name)),
    );
  }

  /// Takes B's plant, which its project names, out of its file, and returns the
  /// file's bytes.
  Uint8List leaveOutThePlantOfB() {
    final b = onDisk(pathB);
    b.plant['plants']!.clear();
    final bytes = b.write();
    File(pathB).writeAsBytesSync(bytes);
    return bytes;
  }

  Future<List<String>> projectNames() async => [
    for (final row in await db.select(db.projects).get()) row.name,
  ];

  test('opening B leaves A\'s file holding A', () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Plan Q1 edited');

    await notifier().open(pathB, user: user, machine: machine);

    final a = onDisk(pathA);
    expect(a.project['projects']!.map((r) => r['name']), [
      'Plan Q1 edited',
    ], reason: 'the edit made before switching reached A');
    expect(a.plant['plants']!.map((r) => r['name']), ['Plant 1']);
    // And B is what is open, whole.
    expect(await projectNames(), ['Plan Q2']);
    expect(DocumentLock.holderOf(pathA), isNull);
    expect(DocumentLock.holderOf(pathB), isNotNull);
  });

  test('switching back and forth changes neither file', () async {
    await notifier().open(pathA, user: user, machine: machine);
    await notifier().open(pathB, user: user, machine: machine);
    await notifier().open(pathA, user: user, machine: machine);
    await notifier().open(pathB, user: user, machine: machine);

    expect(onDisk(pathA).plant['plants']!.map((r) => r['name']), ['Plant 1']);
    expect(onDisk(pathA).project['projects'], hasLength(1));
    expect(onDisk(pathB).plant['plants']!.map((r) => r['name']), ['Plant 2']);
    expect(onDisk(pathB).project['projects'], hasLength(1));
  });

  test('creating a new document leaves the open one\'s file whole', () async {
    // `NewDocument` empties the working tables before it opens anything, so
    // the open session has to be out of the way before *that*, not just
    // before the load.
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Kept');

    await notifier().create(
      p.join(dir.path, 'c', 'New.flowmap'),
      projectName: 'New',
      plantName: '4003',
      user: user,
      machine: machine,
    );

    final a = onDisk(pathA);
    expect(a.project['projects']!.single['name'], 'Kept');
    expect(a.plant['plants']!.map((r) => r['name']), ['Plant 1']);
  });

  test('a document someone else holds leaves the open one open and following',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    final session = container.read(openDocumentProvider);
    await DocumentLock.acquire(pathB, user: 'bob', machine: 'Laptop');

    final outcome = await notifier().open(pathB, user: user, machine: machine);

    expect(outcome.taken, isTrue);
    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Plan Q1']);

    // Still following: an edit after the refusal reaches A's file.
    await renameProject('After the refusal');
    await session!.save();
    expect(onDisk(pathA).project['projects']!.single['name'],
        'After the refusal');
  });

  test('a document somebody takes at the same moment leaves the open one open',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Before the refusal');
    final session = container.read(openDocumentProvider);
    final pc = LockPc();
    final opening = pc.run(
      () => notifier().open(pathB, user: user, machine: machine),
    );
    await pc.waiting;
    // B is loaded over A's tables while its lock settles, and then the lock
    // turns out to be somebody else's.
    for (var i = 0; i < 100; i++) {
      if ((await projectNames()).contains('Plan Q2')) break;
      await pumpEventQueue();
    }
    expect(await projectNames(), ['Plan Q2']);
    final bobs = LockHolder(
      user: 'bob',
      machine: 'PC-2',
      touched: DateTime.now(),
      session: 'his',
    );
    File(
      DocumentLock.lockPathFor(pathB),
    ).writeAsStringSync(jsonEncode(bobs.toJson()));
    await pc.settles();

    expect((await opening).taken, isTrue);
    expect(DocumentLock.holderOf(pathB)!.session, 'his');
    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Before the refusal']);
    await renameProject('After the refusal');
    await session!.save();
    expect(onDisk(pathA).project['projects']!.single['name'],
        'After the refusal');
    expect(onDisk(pathB).project['projects']!.single['name'], 'Plan Q2');
  });

  test('a document with something missing that somebody takes at the same '
      'moment is not kept', () async {
    leaveOutThePlantOfB();
    final pc = LockPc();
    final opening = pc.run(
      () => notifier().open(pathB, user: user, machine: machine),
    );
    await pc.waiting;
    for (var i = 0; i < 100 && (await projectNames()).isEmpty; i++) {
      await pumpEventQueue();
    }
    expect(await projectNames(), ['Plan Q2'], reason: 'it was loaded');
    final bobs = LockHolder(
      user: 'bob',
      machine: 'PC-2',
      touched: DateTime.now(),
      session: 'his',
    );
    File(
      DocumentLock.lockPathFor(pathB),
    ).writeAsStringSync(jsonEncode(bobs.toJson()));
    await pc.settles();

    expect((await opening).taken, isTrue);
    expect(
      File(pathB).parent.listSync().map((e) => p.basename(e.path)),
      unorderedEquals(['Plan Q2.flowmap', 'Plan Q2.flowmap.lock']),
    );
  });

  test('a copy saved over its own file waits for that file to be kept',
      () async {
    final original = leaveOutThePlantOfB();
    var full = true;
    await renaming(
      () => notifier().open(pathB, user: user, machine: machine),
      onRename: (_) => !full,
      code: 112,
    );
    Future<OpenOutcome> saveAsItself() => renaming(
      () => notifier().saveAs(pathB, user: user, machine: machine),
      onRename: (temp) => !(full && temp.contains('(original')),
      code: 112,
    );

    expect((await saveAsItself()).unsaved, isTrue);
    expect(File(pathB).readAsBytesSync(), original);

    full = false;
    expect((await saveAsItself()).unsaved, isFalse);
    expect(
      [
        for (final found in File(pathB).parent.listSync().whereType<File>())
          if (found.path.contains('(original')) found.readAsBytesSync(),
      ],
      [original],
    );
  });

  test('a copy can be saved elsewhere while a file cannot be kept', () async {
    final original = leaveOutThePlantOfB();
    final elsewhere = p.join(dir.path, 'a', 'Copy.flowmap');

    await renaming(
      () async {
        await notifier().open(pathB, user: user, machine: machine);
        await notifier().saveAs(elsewhere, user: user, machine: machine);
      },
      onRename: (temp) => !temp.contains('(original'),
      code: 112,
    );

    expect(container.read(openDocumentProvider)!.file.path, elsewhere);
    expect(File(pathB).readAsBytesSync(), original);
  });

  test('a document that fails while loading puts the open one back', () async {
    // A column this build does not know is refused by the load.
    final b = onDisk(pathB);
    final bad = FlowmapDocument(
      manifest: b.manifest,
      plant: {
        ...b.plant,
        'plants': [
          for (final row in b.plant['plants']!) {...row, 'from_the_future': 1},
        ],
      },
      project: b.project,
    );
    await DocumentStore.writeAtomically(File(pathB), bad.write());

    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Before the failure');
    final session = container.read(openDocumentProvider);

    await expectLater(
      notifier().open(pathB, user: user, machine: machine),
      throwsA(isA<DocumentFormatException>()),
    );

    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Before the failure']);
    expect(
      DocumentLock.holderOf(pathB),
      isNull,
      reason: 'a document that could not be opened is not left locked',
    );

    await renameProject('After the failure');
    await session!.save();
    expect(onDisk(pathA).project['projects']!.single['name'],
        'After the failure');
  });

  test('a document with something missing opens, says so, and is whole once '
      'left', () async {
    final bytes = leaveOutThePlantOfB();

    expect(
      (await notifier().open(pathA, user: user, machine: machine))
          .somethingMissing,
      isFalse,
    );
    final outcome = await notifier().open(pathB, user: user, machine: machine);
    expect(outcome.somethingMissing, isTrue);
    expect(outcome.originalCopy!.readAsBytesSync(), bytes);
    expect(await projectNames(), ['Plan Q2']);
    expect(File(pathB).readAsBytesSync(), bytes);

    await notifier().close();
    expect(onDisk(pathB).plant['plants']!.map((r) => r['name']), ['?']);
    expect(
      (await notifier().open(pathB, user: user, machine: machine))
          .somethingMissing,
      isFalse,
    );
  });

  test('a document replaced while open by one with something missing says so',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    final bytes = leaveOutThePlantOfB();
    await DocumentStore.writeAtomically(File(pathA), bytes);

    final outcome = await notifier().open(pathA, user: user, machine: machine);

    expect(outcome.conflictCopy, isNotNull);
    expect(outcome.somethingMissing, isTrue);
    expect(outcome.originalCopy!.readAsBytesSync(), bytes);
    expect(await projectNames(), ['Plan Q2']);
  });

  /// Rewrites B so that its last table holds a row the database refuses, which
  /// it finds only after everything else of B is in.
  Future<void> breakB() async {
    final b = onDisk(pathB);
    b.project['projects']!.single['name'] = null;
    await DocumentStore.writeAtomically(File(pathB), b.write());
  }

  group('with a file that could not be kept as it was,', () {
    late Uint8List original;

    /// No copy can be made of B as it was; anything else can be written.
    Future<T> withoutRoom<T>(Future<T> Function() body) => renaming(
      body,
      onRename: (temp) => !temp.contains('(original'),
      code: 112, // the disk is full
    );

    setUp(() async {
      original = leaveOutThePlantOfB();
      final outcome = await withoutRoom(
        () => notifier().open(pathB, user: user, machine: machine),
      );
      expect(outcome.originalCopy, isNull);
    });

    Future<OpenOutcome> openA() => withoutRoom(
      () => notifier().open(pathA, user: user, machine: machine),
    );

    for (final saved in [true, false]) {
      test('a project nobody edited can be left after another fails to open'
          '${saved ? '' : ', and a save before it'}', () async {
        final session = container.read(openDocumentProvider)!;
        if (!saved) await withoutRoom(session.save);
        final damaged = p.join(dir.path, 'a', 'Damaged.flowmap');
        File(damaged).writeAsBytesSync([1]);
        await expectLater(
          notifier().open(damaged, user: user, machine: machine),
          throwsA(anything),
        );
        expect(
          session.state,
          saved ? SaveState.saved : SaveState.saving,
          reason: 'only a save that failed is tried again',
        );

        expect((await openA()).unsaved, isFalse);

        expect(await projectNames(), ['Plan Q1']);
        expect(File(pathB).readAsBytesSync(), original);
      });
    }

    test('a project nobody edited can be left after a new one fails to open',
        () async {
      final path = p.join(dir.path, 'c', 'New.flowmap');
      Directory(
        p.join(DocumentLock.lockPathFor(path), 'in the way'),
      ).createSync(recursive: true);
      await expectLater(
        notifier().create(
          path,
          projectName: 'New',
          plantName: 'Demo Plant',
          user: user,
          machine: machine,
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect((await openA()).unsaved, isFalse);
      expect(File(pathB).readAsBytesSync(), original);
    });

    test('an edit made while another fails to open is not left behind',
        () async {
      final broken = onDisk(pathA);
      broken.project['projects']!.single['name'] = null;
      final pathC = p.join(dir.path, 'a', 'Broken.flowmap');
      File(pathC).writeAsBytesSync(broken.write());
      final pc = LockPc();
      final (:reached, :go) = pc.hold('read');
      final opening = pc.run(
        () => notifier().open(pathC, user: user, machine: machine),
      );
      await reached;
      await renameProject('Typed in between');
      go.complete();
      await expectLater(opening, throwsA(anything));

      expect((await openA()).unsaved, isTrue);

      expect(await projectNames(), ['Typed in between']);
      expect(File(pathB).readAsBytesSync(), original);
    });
  });

  test('an edit made just before another fails to load is kept and saved',
      () async {
    await breakB();
    await notifier().open(pathA, user: user, machine: machine);
    final session = container.read(openDocumentProvider)!;
    final pc = LockPc();
    // A has been put away by the time B's lock is looked at.
    final (:reached, :go) = pc.hold('read');
    final opening = pc.run(
      () => notifier().open(pathB, user: user, machine: machine),
    );
    await reached;
    await renameProject('Typed in between');
    go.complete();
    await expectLater(opening, throwsA(anything));

    expect(await projectNames(), ['Typed in between']);
    expect(session.state, SaveState.saving, reason: 'it is owed to the file');
    await session.save();
    expect(
      onDisk(pathA).project['projects']!.single['name'],
      'Typed in between',
    );
  });

  test('a disk with no room for another document keeps the open one going',
      () async {
    // The example is larger than A by far. Nor is there room to load A again.
    File(p.join('tool', 'drop', 'example.flowmap')).copySync(pathB);
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Before the failure');
    final session = container.read(openDocumentProvider)!;
    await db.customStatement('PRAGMA max_page_count = 1');

    await expectLater(
      notifier().open(pathB, user: user, machine: machine),
      throwsA(predicate((e) => '$e'.contains('full'))),
    );

    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Before the failure']);
    expect(DocumentLock.holderOf(pathB), isNull);
    await renameProject('After the failure');
    await session.save();
    expect(
      onDisk(pathA).project['projects']!.single['name'],
      'After the failure',
    );
  });

  test('a new document that cannot be opened puts the open one back', () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Before the failure');
    final session = container.read(openDocumentProvider);
    final path = p.join(dir.path, 'c', 'New.flowmap');
    // Written, and then its lock cannot be: something else has that name.
    Directory(
      p.join(DocumentLock.lockPathFor(path), 'in the way'),
    ).createSync(recursive: true);

    await expectLater(
      notifier().create(
        path,
        projectName: 'New',
        plantName: 'Demo Plant',
        user: user,
        machine: machine,
      ),
      throwsA(isA<FileSystemException>()),
    );

    // The tables held the new one, so this one was read back from its file.
    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Before the failure']);
  });

  /// Has every read of the database fail from the first time something is
  /// written beside [path].
  Future<T> withNoDatabaseOnceWriting<T>(
    String path,
    Future<T> Function() body,
  ) => IOOverrides.runZoned(
    body,
    createFile: (asked) {
      if (asked.startsWith(path)) writes.failing = true;
      return Zone.root.run(() => File(asked));
    },
  );

  for (final (what, attempt) in <(String, Future<void> Function())>[
    (
      'refused only once it was loaded',
      () async {
        final pc = LockPc();
        final opening = pc.run(
          () => notifier().open(pathB, user: user, machine: machine),
        );
        await pc.waiting;
        while (!(await projectNames()).contains('Plan Q2')) {
          await pumpEventQueue();
        }
        final bobs = LockHolder(
          user: 'bob',
          machine: 'PC-2',
          touched: DateTime.now(),
        );
        File(
          DocumentLock.lockPathFor(pathB),
        ).writeAsStringSync(jsonEncode(bobs.toJson()));
        writes.failing = true;
        await pc.settles();
        expect((await opening).taken, isTrue);
      },
    ),
    (
      'new and could not be written',
      () async {
        final path = p.join(dir.path, 'c', 'New.flowmap');
        Directory(path).createSync(recursive: true);
        await expectLater(
          withNoDatabaseOnceWriting(
            '$path.',
            () => notifier().create(
              path,
              projectName: 'New',
              plantName: 'Demo Plant',
              user: user,
              machine: machine,
            ),
          ),
          throwsA(isA<FileSystemException>()),
        );
      },
    ),
    (
      'new and could not be opened',
      () async {
        final path = p.join(dir.path, 'c', 'New.flowmap');
        final lock = DocumentLock.lockPathFor(path);
        Directory(p.join(lock, 'in the way')).createSync(recursive: true);
        await expectLater(
          withNoDatabaseOnceWriting(
            lock,
            () => notifier().create(
              path,
              projectName: 'New',
              plantName: 'Demo Plant',
              user: user,
              machine: machine,
            ),
          ),
          throwsA(isA<FileSystemException>()),
        );
      },
    ),
  ]) {
    test('a project that cannot be put back over one $what is closed, with its '
        'work in its file', () async {
      await notifier().open(pathA, user: user, machine: machine);
      await renameProject('The last edit');
      final session = container.read(openDocumentProvider)!;

      await attempt();
      writes.failing = false;

      // Shown as open, it would be over the tables of the other one.
      expect(container.read(openDocumentProvider), isNull);
      expect(await projectNames(), isNot(contains('The last edit')));
      expect(session.state, SaveState.failed);
      expect(
        onDisk(pathA).project['projects']!.single['name'],
        'The last edit',
      );
      expect(DocumentLock.holderOf(pathA), isNull);

      // And it opens again, as it was left.
      await notifier().open(pathA, user: user, machine: machine);
      expect(await projectNames(), ['The last edit']);
    });
  }

  test('a project closed for want of its tables tells of its copy once',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('The last edit');
    final session = container.read(openDocumentProvider)!;
    await DocumentStore.writeAtomically(
      File(pathA),
      File(pathB).readAsBytesSync(),
    );
    final path = p.join(dir.path, 'c', 'New.flowmap');
    Directory(path).createSync(recursive: true);

    await expectLater(
      withNoDatabaseOnceWriting(
        '$path.',
        () => notifier().create(
          path,
          projectName: 'New',
          plantName: 'Demo Plant',
          user: user,
          machine: machine,
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );

    expect(
      onDisk(session.conflictCopy!.path).project['projects']!.single['name'],
      'The last edit',
    );
    expect(await notifier().close(), isNull, reason: 'nothing is open');
  });

  // --- one after another --------------------------------------------------

  final pathC = p.join('c', 'Another.flowmap');
  for (final (what, act, plant) in <(
    String,
    Future<OpenOutcome> Function(String path),
    String,
  )>[
    (
      'a copy of the first',
      (path) async => notifier().open(path, user: user, machine: machine),
      'Plant 1',
    ),
    (
      'a new one',
      (path) => notifier().create(
        path,
        projectName: 'New',
        plantName: 'Demo Plant',
        user: user,
        machine: machine,
      ),
      'Demo Plant',
    ),
    (
      'a copy to be saved',
      (path) => notifier().saveAs(path, user: user, machine: machine),
      'Plant 2',
    ),
  ]) {
    test('$what, asked for while another is being opened, waits for that',
        () async {
      final path = p.join(dir.path, pathC);
      File(path).createSync(recursive: true);
      File(pathA).copySync(path);
      await notifier().open(pathA, user: user, machine: machine);
      final pc = LockPc();
      final opening = pc.run(
        () => notifier().open(pathB, user: user, machine: machine),
      );
      await pc.waiting;

      final next = act(path);
      await pumpEventQueue();
      await pc.settles();
      await opening;
      await next;

      // One is open, over its own tables, and nothing has been lost or mixed.
      expect(container.read(openDocumentProvider)!.file.path, path);
      expect((await db.select(db.plants).getSingle()).name, plant);
      for (final (path, plant) in [
        (pathA, 'Plant 1'),
        (pathB, 'Plant 2'),
        (path, plant),
      ]) {
        final document = onDisk(path);
        expect(document.plant['plants']!.single['name'], plant);
        expect(document.project['projects'], hasLength(1));
      }
      expect(DocumentLock.holderOf(pathA), isNull);
      expect(DocumentLock.holderOf(pathB), isNull, reason: 'it is not open');
      expect(DocumentLock.holderOf(path), isNotNull);
    });
  }

  test('closing the window calls off what was still waiting to be opened',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    final pc = LockPc();
    final opening = pc.run(
      () => notifier().open(pathB, user: user, machine: machine),
    );
    await pc.waiting;
    final next = notifier().create(
      p.join(dir.path, pathC),
      projectName: 'New',
      plantName: 'Demo Plant',
      user: user,
      machine: machine,
    );
    final closed = notifier().close();
    await pc.settles();
    await closed;
    await opening;

    final outcome = await next;
    expect(outcome.taken || outcome.unsaved, isFalse);
    expect(container.read(openDocumentProvider), isNull);
    expect(File(p.join(dir.path, pathC)).existsSync(), isFalse);
    expect(DocumentLock.holderOf(pathB), isNull);
  });

  test('reopening one that was replaced does not call off the next', () async {
    await notifier().open(pathA, user: user, machine: machine);
    final restored = onDisk(pathA);
    restored.project['projects']!.single['name'] = 'Restored';
    await DocumentStore.writeAtomically(File(pathA), restored.write());

    final reopening = notifier().open(pathA, user: user, machine: machine);
    await notifier().open(pathB, user: user, machine: machine);

    expect((await reopening).conflictCopy, isNotNull);
    expect(container.read(openDocumentProvider)!.file.path, pathB);
    expect(onDisk(pathA).project['projects']!.single['name'], 'Restored');
  });

  test('one that fails to open does not hold up the next', () async {
    await breakB();
    await notifier().open(pathA, user: user, machine: machine);
    final failing = expectLater(
      notifier().open(pathB, user: user, machine: machine),
      throwsA(anything),
    );
    final path = p.join(dir.path, pathC);
    File(path).createSync(recursive: true);
    File(pathA).copySync(path);

    await notifier().open(path, user: user, machine: machine);

    await failing;
    expect(container.read(openDocumentProvider)!.file.path, path);
  });

  test('an open document that cannot be saved is not replaced', () async {
    await notifier().open(pathA, user: user, machine: machine);
    final session = container.read(openDocumentProvider);

    // A's share goes away, then an edit lands that only the database has.
    Directory(p.dirname(pathA)).deleteSync(recursive: true);
    await renameProject('Only in the database');

    final outcome = await notifier().open(pathB, user: user, machine: machine);

    expect(outcome.unsaved, isTrue);
    expect(container.read(openDocumentProvider), same(session));
    expect(await projectNames(), ['Only in the database']);
    expect(DocumentLock.holderOf(pathB), isNull);

    // The share comes back, and the next save reaches it.
    Directory(p.dirname(pathA)).createSync(recursive: true);
    await session!.save();
    expect(onDisk(pathA).project['projects']!.single['name'],
        'Only in the database');
  });

  test('a list already on screen shows the document just opened', () async {
    // The other half of the same report: Resources kept showing the previous
    // document's plant, because a load raised no table update and no stream
    // ever re-read.
    await notifier().open(pathA, user: user, machine: machine);

    final seen = <List<String>>[];
    final sub = db
        .select(db.plants)
        .watch()
        .map((rows) => [for (final r in rows) r.name])
        .listen(seen.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(seen.last, ['Plant 1']);

    await notifier().open(pathB, user: user, machine: machine);
    await pumpEventQueue();

    expect(seen.last, ['Plant 2']);
    // And the announcement did not read as an edit to the session now open.
    expect(container.read(openDocumentProvider)!.state, SaveState.saved);
  });

  test('reopening a file that was replaced on disk loads what is there now',
      () async {
    // The second loss, the same evening: the damaged Q1 was open, the files
    // were renamed so the restored copy took its name, and a click on the
    // recent entry counted as "already open" — showing the damaged tables and
    // poised to save them over the restored file.
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('Damaged, still open');

    await DocumentStore.writeAtomically(
      File(pathA),
      File(pathB).readAsBytesSync(),
    );
    final outcome = await notifier().open(pathA, user: user, machine: machine);

    expect(outcome.taken, isFalse);
    expect(outcome.unsaved, isFalse);
    expect(await projectNames(), ['Plan Q2'], reason: 'what is on disk');
    expect(onDisk(pathA).project['projects']!.single['name'], 'Plan Q2');
    expect(outcome.conflictCopy, isNotNull);
    expect(
      onDisk(outcome.conflictCopy!.path).project['projects']!.single['name'],
      'Damaged, still open',
    );
    expect(DocumentLock.holderOf(pathA), isNotNull);
  });

  test('the damaged document, replaced by the restored one, opens the restored one',
      () async {
    // Exactly the second loss: what was open held no project at all, the
    // restored file took its name, and the recent entry was clicked again.
    await notifier().open(pathA, user: user, machine: machine);
    final id = container.read(openDocumentProvider)!.projectId;
    await (db.delete(db.projects)..where((r) => r.id.equals(id))).go();
    final restored = File(pathB).readAsBytesSync();
    await DocumentStore.writeAtomically(File(pathA), restored);

    final outcome = await notifier().open(pathA, user: user, machine: machine);

    expect(outcome.unsaved, isFalse, reason: 'nothing there to keep');
    expect(outcome.conflictCopy, isNull, reason: 'and nothing written for it');
    expect(await projectNames(), ['Plan Q2']);
    expect(File(pathA).readAsBytesSync(), restored);

    // Leaving it again does not touch the restored file either, beyond saving
    // what is really open.
    await notifier().close();
    expect(onDisk(pathA).project['projects']!.single['name'], 'Plan Q2');
  });

  // --- closing while the open document is still being put away (#99) ------

  final newPath = p.join('c', 'New.flowmap');
  for (final (what, act) in <(String, Future<OpenOutcome> Function())>[
    (
      'opening another',
      () => notifier().open(pathB, user: user, machine: machine),
    ),
    (
      'creating another',
      () => notifier().create(
        p.join(dir.path, newPath),
        projectName: 'New',
        plantName: 'Demo Plant',
        user: user,
        machine: machine,
      ),
    ),
    (
      'reopening it once replaced',
      () async {
        await DocumentStore.writeAtomically(
          File(pathA),
          File(pathB).readAsBytesSync(),
        );
        return notifier().open(pathA, user: user, machine: machine);
      },
    ),
  ]) {
    test('closing while $what waits for the last write, and opens nothing',
        () async {
      await notifier().open(pathA, user: user, machine: machine);
      final session = container.read(openDocumentProvider)!;
      await renameProject('The last edit');
      final (:reached, :release) = writes.holdNext();
      final acting = act();
      await reached;

      var over = false;
      final closed = notifier().close().whenComplete(() => over = true);
      await pumpEventQueue();
      expect(over, isFalse, reason: 'the write is not over');
      expect(DocumentLock.holderOf(pathA), isNotNull);
      release.complete();
      await closed;
      final outcome = await acting;

      final kept = session.conflictCopy?.path ?? pathA;
      expect(
        onDisk(kept).project['projects']!.single['name'],
        'The last edit',
      );
      expect(outcome.unsaved, isFalse);
      expect(container.read(openDocumentProvider), isNull);
      // Nothing to load for a window that is gone, and no lock left standing.
      expect(await projectNames(), ['The last edit']);
      expect(File(p.join(dir.path, newPath)).existsSync(), isFalse);
      expect(DocumentLock.holderOf(pathA), isNull);
      expect(DocumentLock.holderOf(pathB), isNull);
      expect(await notifier().close(), isNull, reason: 'nothing is open');
    });
  }

  for (final before in [null, 'another']) {
    test('closing while a document loads over ${before ?? 'nothing'} leaves no '
        'lock', () async {
      if (before != null) {
        await notifier().open(pathA, user: user, machine: machine);
      }
      final pc = LockPc();
      final opening = pc.run(
        () => notifier().open(pathB, user: user, machine: machine),
      );
      await pc.waiting;
      expect(DocumentLock.holderOf(pathB), isNotNull);

      var over = false;
      final closed = notifier().close().whenComplete(() => over = true);
      await pumpEventQueue();
      expect(over, isFalse, reason: 'its lock is still there');
      await pc.settles();
      await closed;

      expect(DocumentLock.holderOf(pathA), isNull);
      expect(DocumentLock.holderOf(pathB), isNull);
      final outcome = await opening;
      expect(outcome.taken || outcome.unsaved, isFalse);
      expect(container.read(openDocumentProvider), isNull);
    });
  }

  test('closing while a document loads that turns out taken has nothing to say',
      () async {
    final pc = LockPc();
    final opening = pc.run(
      () => notifier().open(pathB, user: user, machine: machine),
    );
    await pc.waiting;
    final closed = notifier().close();
    File(DocumentLock.lockPathFor(pathB)).writeAsStringSync(
      jsonEncode(
        LockHolder(
          user: 'bob',
          machine: 'PC-2',
          touched: DateTime.now(),
        ).toJson(),
      ),
    );
    await pc.settles();
    await closed;

    expect((await opening).taken, isFalse);
    expect(DocumentLock.holderOf(pathB)!.user, 'bob');
  });

  test('closing while a load that failed lets its lock go waits for that',
      () async {
    final b = onDisk(pathB);
    final bad = FlowmapDocument(
      manifest: b.manifest,
      plant: {
        'plants': [
          for (final row in b.plant['plants']!) {...row, 'from_the_future': 1},
        ],
      },
      project: b.project,
    );
    await DocumentStore.writeAtomically(File(pathB), bad.write());
    final pc = LockPc();
    final held = pc.hold('delete');
    final refused = expectLater(
      pc.run(() => notifier().open(pathB, user: user, machine: machine)),
      throwsA(isA<DocumentFormatException>()),
    );
    await held.reached;

    var over = false;
    final closed = notifier().close().whenComplete(() => over = true);
    await pumpEventQueue();
    expect(over, isFalse, reason: 'its lock is still there');
    held.go.complete();
    await closed;
    expect(DocumentLock.holderOf(pathB), isNull);
    await refused;
  });

  test('closing the window waits for a close already under way', () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('The last edit');
    final (:reached, :release) = writes.holdNext();
    final fromTheMenu = notifier().close();
    expect(container.read(openDocumentProvider), isNull);
    await reached;

    var over = false;
    final fromTheWindow = notifier().close().whenComplete(() => over = true);
    await pumpEventQueue();
    expect(over, isFalse, reason: 'the write is not over');
    release.complete();
    await fromTheWindow;
    await fromTheMenu;

    expect(onDisk(pathA).project['projects']!.single['name'], 'The last edit');
    expect(DocumentLock.holderOf(pathA), isNull);
  });

  test('opening another waits for the one still closing', () async {
    // Its last write is still to come, and it is read out of the tables the
    // other document would be loaded into.
    await notifier().open(pathA, user: user, machine: machine);
    final session = container.read(openDocumentProvider)!;
    final (:reached, :release) = writes.holdNext();
    final saving = session.save();
    await reached;
    await renameProject('The last edit');
    final closed = notifier().close();
    final opening = notifier().open(pathB, user: user, machine: machine);
    await pumpEventQueue();
    expect(DocumentLock.holderOf(pathB), isNull, reason: 'it did not wait');
    release.complete();
    await saving;
    await closed;
    await opening;

    expect(onDisk(pathA).project['projects']!.single['name'], 'The last edit');
    expect(container.read(openDocumentProvider)?.file.path, pathB);
    expect(await projectNames(), ['Plan Q2']);
    // And it is held, so that closing now closes it.
    await notifier().close();
    expect(DocumentLock.holderOf(pathB), isNull);
  });

  test('closing the window after opening another during a close opens nothing',
      () async {
    await notifier().open(pathA, user: user, machine: machine);
    await renameProject('The last edit');
    final (:reached, :release) = writes.holdNext();
    final fromTheMenu = notifier().close();
    await reached;
    final opening = notifier().open(pathB, user: user, machine: machine);
    final fromTheWindow = notifier().close();
    release.complete();
    await (fromTheMenu, fromTheWindow).wait;
    final outcome = await opening;

    expect(outcome.taken || outcome.unsaved, isFalse);
    expect(onDisk(pathA).project['projects']!.single['name'], 'The last edit');
    expect(container.read(openDocumentProvider), isNull);
    expect(await projectNames(), ['The last edit'], reason: 'B was loaded');
    expect(DocumentLock.holderOf(pathA), isNull);
    expect(DocumentLock.holderOf(pathB), isNull);
  });

  test('a document opened while the one before it closes can be closed',
      () async {
    final closes = <Future<File?>>[];
    await watchingLocks(
      () => notifier().open(pathA, user: user, machine: machine),
      // B is loaded, and A is letting go of its lock to make room for it.
      onRelease: () => closes.add(notifier().close()),
    );
    await notifier().open(pathB, user: user, machine: machine);
    await closes.single;
    expect(container.read(openDocumentProvider)?.file.path, pathB);
    await renameProject('Typed in B');

    await notifier().close();

    expect(onDisk(pathB).project['projects']!.single['name'], 'Typed in B');
    expect(DocumentLock.holderOf(pathB), isNull);
  });
}
