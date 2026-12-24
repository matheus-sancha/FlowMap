import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/data/document_store.dart';
import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'busy_file.dart';

/// Opening a document replaces everything, so the claims here are about what
/// survives and what must not.
void main() {
  late AppDatabase db;
  late DocumentStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DocumentStore(db);
  });
  tearDown(() => db.close());

  Future<void> seedPlant({
    String plant = 'plant-1',
    String workcenter = 'CLAD07',
    String project = 'proj-1',
    String projectName = 'Plan Q1',
  }) async {
    await db.customStatement('PRAGMA foreign_keys = OFF');
    Future<void> run(String sql) => db.customStatement(sql);
    await run("INSERT INTO plants (id,name,created_at,updated_at) "
        "VALUES ('$plant','Planta',0,0)");
    await run("INSERT INTO workcenter_types (id,name,is_built_in,created_at) "
        "VALUES ('type-$plant','Type $plant',0,0)");
    await run("INSERT INTO workcenters (id,plant_id,type_id,name,parallel_capacity,"
        "created_at,updated_at) "
        "VALUES ('wc-$plant','$plant','type-$plant','$workcenter',1,0,0)");
    await run("INSERT INTO shift_patterns (id,name,cycle_type,working_weekdays,"
        "created_at,updated_at) VALUES ('sp-$plant','Pattern $plant','fixedWeekly',62,0,0)");
    await run("INSERT INTO projects (id,name,plant_id,shift_pattern_id,float_red_days,"
        "float_green_days,occupation_amber_pct,occupation_red_pct,created_at,updated_at) "
        "VALUES ('$project','$projectName','$plant','sp-$plant',0,30,85,100,0,0)");
    await db.customStatement('PRAGMA foreign_keys = ON');
  }

  test('loading a document replaces the plant rather than merging it', () async {
    // The reason the working database holds one document at a time:
    // `workcenter_types.name` and `shift_patterns.name` are unique, and
    // `seedReferenceData` installs built-ins on every machine. A merge would
    // collide by name on every open.
    await seedPlant();
    final incoming = await store.capture(
      projectId: 'proj-1',
      projectName: 'Plan Q1',
    );

    // A different plant is now in the database — the state a second document
    // would find.
    await db.customStatement('DELETE FROM projects');
    await db.customStatement('DELETE FROM workcenters');
    await db.customStatement('DELETE FROM plants');
    await seedPlant(
      plant: 'plant-2',
      workcenter: 'BAN10',
      project: 'proj-2',
      projectName: 'Other',
    );

    await store.load(incoming);

    final workcenters = await db.select(db.workcenters).get();
    expect(workcenters, hasLength(1));
    expect(workcenters.single.name, 'CLAD07');
    final projects = await db.select(db.projects).get();
    expect(projects, hasLength(1));
    expect(projects.single.id, 'proj-1');
    // What is in the database is what is in the file, and nothing else — down
    // to the workcenter types. The document carries the built-ins too, because
    // it carries the whole plant; what it must not do is leave plant-2's type
    // behind beside them.
    final types = await db.select(db.workcenterTypes).get();
    expect(
      types.map((t) => t.name).toSet(),
      {for (final row in incoming.plant['workcenter_types']!) row['name']},
    );
    expect(types.map((t) => t.name), isNot(contains('Type plant-2')));
  });

  test('a loaded document leaves nothing dangling', () async {
    await seedPlant();
    final doc = await store.capture(projectId: 'proj-1', projectName: 'X');
    await store.load(doc);
    expect(await store.checkIntegrity(), isEmpty);
  });

  test('stored runs survive the swap', () async {
    // The whole reason v32 exists. Before it, `simulation_runs` cascaded from
    // `projects`, and this delete would have taken every run.
    await seedPlant();
    await db.customStatement(
      "INSERT INTO simulation_runs (id,document_id,dispatch,run_start,run_end,"
      "guard,created_at) VALUES ('run-1','proj-1','',0,0,0,0)",
    );
    await db.customStatement(
      "INSERT INTO simulation_run_steps (run_id,study_id,order_id,node_id,"
      "workcenter_id,queue_start,process_start,process_end) "
      "VALUES ('run-1','s','o','n','wc',0,0,0)",
    );
    final doc = await store.capture(projectId: 'proj-1', projectName: 'X');

    await store.load(doc);

    expect(await db.select(db.simulationRuns).get(), hasLength(1));
    expect(await db.select(db.simulationRunSteps).get(), hasLength(1));
  });

  test('a round trip through the database changes nothing', () async {
    await seedPlant();
    final before = await store.capture(projectId: 'proj-1', projectName: 'X');
    await store.load(before);
    final after = await store.capture(projectId: 'proj-1', projectName: 'X');

    expect(after.rowCount, before.rowCount);
    expect(after.plant['workcenters'], before.plant['workcenters']);
    expect(after.project['projects'], before.project['projects']);
  });

  test('a document carrying an unknown column is refused, not truncated',
      () async {
    await seedPlant();
    final doc = await store.capture(projectId: 'proj-1', projectName: 'X');
    doc.plant['workcenters']!.first['invented_by_a_later_build'] = 'x';

    await expectLater(
      store.load(doc),
      throwsA(
        isA<DocumentFormatException>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('invented_by_a_later_build'),
            contains('newer FlowMap'),
          ),
        ),
      ),
    );
  });

  // --- a load that fails (#75) --------------------------------------------

  /// Every row of the tables a document fills.
  Future<Map<String, List<Map<String, Object?>>>> rows() async => {
    for (final table in DocumentStore.workingTables)
      table: [
        for (final row in await db.customSelect('SELECT * FROM "$table"').get())
          row.data,
      ],
  };

  /// Captures what [seedPlant] made as a document to load, then puts another
  /// project in its place, which is what every failure must leave alone.
  Future<FlowmapDocument> documentOverAnother() async {
    await seedPlant();
    final doc = await store.capture(projectId: 'proj-1', projectName: 'X');
    for (final table in DocumentStore.workingTables.reversed) {
      await db.customStatement('DELETE FROM "$table"');
    }
    await seedPlant(
      plant: 'plant-2',
      workcenter: 'LATHE-2',
      project: 'proj-2',
      projectName: 'Other',
    );
    return doc;
  }

  test('a row refused half-way through a load leaves what was there', () async {
    final doc = await documentOverAnother();
    // The project comes after the whole plant, so the old rows are gone and
    // the new plant is in when this one is refused.
    final good = doc.project['projects']!.single;
    doc.project['projects'] = [{...good, 'name': null}];
    final before = await rows();

    await expectLater(store.load(doc), throwsA(anything));

    expect(await rows(), before);
    // And the database is free for the next one.
    doc.project['projects'] = [good];
    await store.load(doc);
    expect((await rows())['projects'], [good]);
  });

  test('a document that refers to what it does not carry is refused in words',
      () async {
    final doc = await documentOverAnother();
    doc.plant['workcenters']!.single['type_id'] = 'not carried';
    final before = await rows();

    await expectLater(
      store.load(doc),
      throwsA(
        isA<DocumentFormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('workcenters'), contains('missing workcenter_types')),
        ),
      ),
    );

    expect(await rows(), before);
  });

  test('a disk that fills during a load leaves what was there', () async {
    final doc = await documentOverAnother();
    final good = doc.plant['workcenters']!.single;
    doc.plant['workcenters'] = [
      for (var i = 0; i < 2000; i++) {...good, 'id': 'wc-$i', 'name': 'CNC$i'},
    ];
    final before = await rows();
    final pages = (await db.customSelect('PRAGMA page_count').getSingle())
        .data
        .values
        .single;
    await db.customStatement('PRAGMA max_page_count = $pages');

    await expectLater(
      store.load(doc),
      throwsA(predicate((e) => '$e'.contains('full'))),
    );

    expect(await rows(), before);
    await db.customStatement('PRAGMA max_page_count = 1000000');
    await store.load(doc);
    expect((await rows())['workcenters'], hasLength(2000));
  });

  test('a stored run with something missing does not stop a document loading',
      () async {
    final doc = await documentOverAnother();
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await db.customStatement(
      "INSERT INTO simulation_run_steps (run_id,study_id,order_id,node_id,"
      "workcenter_id,queue_start,process_start,process_end) "
      "VALUES ('gone','s','o','n','wc',0,0,0)",
    );
    await db.customStatement('PRAGMA foreign_keys = ON');

    await store.load(doc);

    expect((await rows())['projects']!.single['id'], 'proj-1');
  });

  test('foreign keys are enforced again after a load', () async {
    await seedPlant();
    final doc = await store.capture(projectId: 'proj-1', projectName: 'X');
    await store.load(doc);

    // Off during the swap, on afterwards — otherwise every later write would
    // run unguarded and the guarantee would quietly be gone.
    final pragma = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(pragma.data.values.first, 1);
  });

  group('writeAtomically', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('flowmap_doc'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('writes the bytes and leaves no temporary behind', () async {
      final file = File(p.join(dir.path, 'doc.flowmap'));
      await DocumentStore.writeAtomically(
        file,
        Uint8List.fromList([1, 2, 3, 4]),
      );

      expect(file.readAsBytesSync(), [1, 2, 3, 4]);
      expect(
        dir.listSync().map((e) => p.basename(e.path)),
        ['doc.flowmap'],
        reason: 'a leftover .saving file is a half-written document to anyone '
            'reading the folder',
      );
    });

    test('a rewrite replaces the whole file, never appends', () async {
      final file = File(p.join(dir.path, 'doc.flowmap'));
      await DocumentStore.writeAtomically(
        file,
        Uint8List.fromList(List.filled(64, 9)),
      );
      await DocumentStore.writeAtomically(file, Uint8List.fromList([7]));

      // The short write must not leave the tail of the long one behind, which
      // is exactly what an in-place write would do.
      expect(file.readAsBytesSync(), [7]);
    });

    // --- somebody else has the file, or the folder (#75) ------------------

    late File file;
    setUp(() {
      file = File(p.join(dir.path, 'doc.flowmap'))..writeAsBytesSync([1]);
    });
    final next = Uint8List.fromList([2, 2]);
    List<String> names() => [
      for (final found in dir.listSync()) p.basename(found.path),
    ];

    test('two saves at once never share a temporary file', () async {
      final temps = <String>[];
      final gate = Completer<void>();
      await renaming(
        () => Future.wait([
          DocumentStore.writeAtomically(file, Uint8List.fromList([2])),
          DocumentStore.writeAtomically(file, Uint8List.fromList([3, 3])),
        ]),
        onRename: (temp) async {
          temps.add(temp);
          // Until both have written theirs.
          if (temps.length == 2) gate.complete();
          await gate.future;
          return true;
        },
      );

      expect(temps.toSet(), hasLength(2));
      expect(temps.map(p.dirname).toSet(), {dir.path}, reason: 'same volume');
      expect(names(), ['doc.flowmap']);
    });

    for (final code in [5, 32, 33]) {
      test('a file in use for a moment is tried again (Windows error $code)',
          () async {
        var tries = 0;
        await waitsOf(
          () => renaming(
            () => DocumentStore.writeAtomically(file, next),
            onRename: (_) => ++tries == 3,
            code: code,
          ),
        );

        expect(tries, 3);
        expect(file.readAsBytesSync(), next);
        expect(names(), ['doc.flowmap']);
      });
    }

    test('a file that stays in use fails the save soon, and is left whole',
        () async {
      final waits = await waitsOf(
        () => expectLater(
          renaming(
            () => DocumentStore.writeAtomically(file, next),
            onRename: (_) => false,
          ),
          throwsA(isA<FileSystemException>()),
        ),
      );

      expect(waits, isNotEmpty);
      final waited = waits.fold(Duration.zero, (sum, wait) => sum + wait);
      expect(waited, lessThan(const Duration(seconds: 1)));
      expect(file.readAsBytesSync(), [1]);
      // One more left behind by every save that failed would fill the folder.
      expect(names(), ['doc.flowmap']);
    });

    test('a failure that will not pass is not waited for', () async {
      final waits = await waitsOf(
        () => expectLater(
          renaming(
            () => DocumentStore.writeAtomically(file, next),
            onRename: (_) => false,
            code: 112, // the disk is full
          ),
          throwsA(isA<FileSystemException>()),
        ),
      );

      expect(waits, isEmpty);
      expect(file.readAsBytesSync(), [1]);
    });

    test('whether to replace the file is asked again after a wait', () async {
      // Whoever had it open may have been putting their own version there.
      var asked = 0;
      late final bool written;
      await waitsOf(
        () async => written = await renaming(
          () => DocumentStore.writeAtomically(
            file,
            next,
            onlyIf: () async => ++asked == 1,
          ),
          onRename: (_) => false,
        ),
      );

      expect(written, isFalse);
      expect(asked, 2);
      expect(file.readAsBytesSync(), [1]);
      expect(names(), ['doc.flowmap']);
    });

    test('a file too busy to be looked at is tried again too', () async {
      var asked = 0;
      await waitsOf(
        () => DocumentStore.writeAtomically(
          file,
          next,
          onlyIf: () async => ++asked > 1
              ? true
              : throw FileSystemException('', '', const OSError('in use', 32)),
        ),
      );

      expect(file.readAsBytesSync(), next);
    });

    test('whether to replace the file is asked once the slow part is over',
        () async {
      late List<String> then;
      await DocumentStore.writeAtomically(
        file,
        next,
        onlyIf: () async {
          then = names();
          return true;
        },
      );

      final temp = then.singleWhere((name) => name.endsWith('.saving'));
      expect(temp, isNot('doc.flowmap.saving'), reason: 'that is 2.2.0\'s');
    });
  });

  group('removeAbandoned', () {
    late Directory dir;
    late File document;
    late File lock;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('flowmap_abandoned');
      document = File(p.join(dir.path, 'Plan (v1).flowmap'))
        ..writeAsBytesSync([1]);
      lock = File('${document.path}.lock')..writeAsBytesSync([1]);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    const tooOld = Duration(days: 1, minutes: 5);

    /// Puts a file called [name] there, last written [ago].
    File leftBehind(String name, {Duration ago = tooOld}) =>
        File(p.join(dir.path, name))
          ..writeAsBytesSync([1])
          ..setLastModifiedSync(DateTime.now().subtract(ago));

    Future<void> clean() =>
        DocumentStore.removeAbandoned(document, justWritten: lock.path);

    test('what saves of this document left behind goes', () async {
      final ours = [
        leftBehind('Plan (v1).flowmap.0a1b2c3d.saving'),
        leftBehind('Plan (v1).flowmap.ffffffff.saving'),
        // 2.2.0 and earlier, and a path typed in another case.
        leftBehind('Plan (v1).flowmap.saving'),
        leftBehind('PLAN (V1).flowmap.12345678.saving'),
      ];

      await clean();

      expect(ours.where((file) => file.existsSync()), isEmpty);
      expect(document.existsSync(), isTrue);
      expect(lock.existsSync(), isTrue);
    });

    test('nothing else goes, however old', () async {
      document.setLastModifiedSync(DateTime.utc(2020));
      final others = [
        leftBehind('Plan (v1).flowmap.copy.saving'),
        leftBehind('Plan (v1).flowmap.0a1b2c3d.saving.txt'),
        leftBehind('My Plan (v1).flowmap.0a1b2c3d.saving'),
        leftBehind('Plan (v2).flowmap.0a1b2c3d.saving'),
        leftBehind('Plan (v1).flowmap.0a1b2c3dxsaving'),
        leftBehind('Plan (v1) (conflict 2026-01-01 0900).flowmap'),
      ];

      await clean();

      expect(others.where((file) => !file.existsSync()), isEmpty);
      expect(document.existsSync(), isTrue);
    });

    test('a save in progress is left alone, whatever the clocks say', () async {
      final live = leftBehind(
        'Plan (v1).flowmap.0a1b2c3d.saving',
        ago: const Duration(minutes: 1),
      );
      await clean();
      expect(live.existsSync(), isTrue, reason: 'written a minute ago');

      // The server's clock is days ahead of this computer's.
      lock.setLastModifiedSync(DateTime.now().add(const Duration(days: 3)));
      await clean();
      expect(live.existsSync(), isTrue, reason: 'the folder is ahead');

      // And days behind it, so a file it stamped a minute ago looks old here.
      final there = DateTime.now().subtract(const Duration(days: 3));
      lock.setLastModifiedSync(there);
      live.setLastModifiedSync(there.subtract(const Duration(minutes: 1)));
      await clean();
      expect(live.existsSync(), isTrue, reason: 'the folder is behind');
    });

    test('a folder that cannot be read is no reason to fail', () async {
      await DocumentStore.removeAbandoned(
        File(p.join(dir.path, 'gone', 'Plan.flowmap')),
        justWritten: lock.path,
      );
    });
  });
}
