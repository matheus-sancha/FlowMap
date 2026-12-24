import 'dart:io';

import 'package:drift/native.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/features/documents/data/templates_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Saving a template puts it on the shelf (field report, 2026-09-13).
///
/// Saving ran inside an auto-disposing provider, which was gone by the time
/// the file was written; refreshing the shelf through it threw, and the saved
/// template never appeared on the Templates screen. These are plain calls now.
void main() {
  late AppDatabase db;
  late Directory dir;
  late TemplatesRepository templates;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('flowmap_shelf');
    templates = TemplatesRepository(db, () async => dir);
    Future<void> run(String sql) => db.customStatement(sql);
    await run('PRAGMA foreign_keys = OFF');
    await run("INSERT INTO plants (id,name,created_at,updated_at) "
        "VALUES ('p1','Plant 1',0,0)");
    await run("INSERT INTO production_cells (id,plant_id,name,created_at,"
        "updated_at) VALUES ('c1','p1','Cell 2',0,0)");
    await run("INSERT INTO production_lines (id,cell_id,name,created_at,"
        "updated_at) VALUES ('l1','c1','Line 2B',0,0)");
    await run("INSERT INTO workcenters (id,plant_id,name,parallel_capacity,"
        "created_at,updated_at) VALUES ('w1','p1','CLD-05',1,0,0)");
    await run("INSERT INTO shift_patterns (id,name,cycle_type,working_weekdays,"
        "created_at,updated_at) VALUES ('sp1','P','fixedWeekly',62,0,0)");
    await run("INSERT INTO projects (id,name,plant_id,shift_pattern_id,"
        "float_red_days,float_green_days,occupation_amber_pct,"
        "occupation_red_pct,created_at,updated_at) "
        "VALUES ('prj1','Plan Q1','p1','sp1',0,30,85,100,0,0)");
    await run("INSERT INTO studies (id,project_id,production_cell_id,"
        "production_line_id,name,include_in_simulation,start_buffer_days,"
        "created_at,updated_at) "
        "VALUES ('s1','prj1','c1','l1','Cell 2B (março)',1,0,0,0)");
    await run("INSERT INTO flow_nodes (id,study_id,position,kind,workcenter_id,"
        "changeover_seconds,inventory_uses_working_time,created_at,updated_at) "
        "VALUES ('n1','s1',0,'step','w1',0,0,0,0)");
    await run('PRAGMA foreign_keys = ON');
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('a saved template is on the shelf', () async {
    final file = await templates.saveStudy(
      studyId: 's1',
      includeDemand: false,
    );

    final shelf = await templates.shelf();
    expect(shelf.map((t) => t.file.path), [file.path]);
    expect(shelf.single.manifest.studyName, 'Cell 2B (março)');
  });

  test('a folder nobody has saved into is an empty shelf', () async {
    dir.deleteSync(recursive: true);
    expect(await templates.shelf(), isEmpty);
    dir.createSync();
  });

  test('saving the same study twice keeps both, and neither is lost', () async {
    await templates.saveStudy(studyId: 's1', includeDemand: false);
    await templates.saveStudy(studyId: 's1', includeDemand: true);

    expect(await templates.shelf(), hasLength(2));
  });

  test('applying the same template twice applies it twice', () async {
    final file = await templates.saveStudy(
      studyId: 's1',
      includeDemand: false,
    );

    final first = await templates.apply(projectId: 'prj1', file: file);
    final second = await templates.apply(projectId: 'prj1', file: file);

    expect(first.studyId, isNot(second.studyId));
    expect(await db.select(db.studies).get(), hasLength(3));
  });

  test('a template lands on the plant of its project', () async {
    // A plant before the project's own: a document may hold several.
    await db.customStatement("INSERT INTO plants (id,name,created_at,"
        "updated_at) VALUES ('p0','Another plant',0,0)");
    final file = await templates.saveStudy(studyId: 's1', includeDemand: false);

    final applied = await templates.apply(projectId: 'prj1', file: file);

    expect(applied.created, isEmpty, reason: 'all of it is on that plant');
  });

  test('and is refused for a project that is not there', () async {
    final file = await templates.saveStudy(studyId: 's1', includeDemand: false);

    await expectLater(
      templates.apply(projectId: 'gone', file: file),
      throwsStateError,
    );
    expect(await db.select(db.studies).get(), hasLength(1));
  });
}
