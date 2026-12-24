import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'lock_pc.dart';

/// The lock's easy case is *"Alice has this open"*. Its hard case is a lock
/// left by a crash, a power cut or a dropped VPN — on a drive where nobody can
/// check whether that app is still running.
///
/// So most of what is asserted here is about the stale path, because that is
/// the one a person would otherwise have to reason about.
void main() {
  late Directory dir;
  late String doc;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('flowmap_lock');
    doc = p.join(dir.path, 'Plan.flowmap');
    File(doc).writeAsBytesSync([0]);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('the lock sits beside the document, not inside it', () async {
    final lock = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    addTearDown(() => lock!.release());

    expect(lock, isNotNull);
    expect(p.basename(lock!.file.path), 'Plan.flowmap.lock');
    expect(lock.file.parent.path, p.dirname(doc));
    // The document itself is untouched: it has to stay a single file that can
    // be copied, mailed and renamed without carrying a session around with it.
    expect(File(doc).lengthSync(), 1);
  });

  test('every lock is one length on disk, whatever letters the name has', () async {
    for (final user in ['bob', 'Àlice', 'アリス']) {
      final lock = await DocumentLock.acquire(doc, user: user, machine: 'PC-1');
      expect(lock!.file.lengthSync(), 1024, reason: user);
      expect(DocumentLock.holderOf(doc)!.user, user);
      await lock.release();
    }
  });

  test('a second person is told who holds it, and is refused', () async {
    final first = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    addTearDown(() => first!.release());

    final second = await DocumentLock.acquire(doc, user: 'bob', machine: 'PC-2');
    expect(second, isNull);

    final holder = DocumentLock.holderOf(doc);
    expect(holder, isNotNull);
    expect(holder!.describe(), 'alice (PC-1)');
  });

  test('a lock nobody has refreshed goes stale on its own', () async {
    final now = DateTime(2026, 9, 12, 14, 0);
    await DocumentLock.acquire(
      doc,
      user: 'alice',
      machine: 'PC-1',
      now: now,
    );

    // Just inside the window: still theirs.
    expect(
      DocumentLock.holderOf(doc, now: now.add(const Duration(minutes: 4))),
      isNotNull,
    );

    // Past it: the file is simply available. Nobody is asked to break anything,
    // which is the whole point — a crash heals itself in minutes rather than
    // leaving a document nobody dares open.
    expect(
      DocumentLock.holderOf(doc, now: now.add(const Duration(minutes: 6))),
      isNull,
    );
    final taken = await DocumentLock.acquire(
      doc,
      user: 'bob',
      machine: 'PC-2',
      now: now.add(const Duration(minutes: 6)),
    );
    addTearDown(() => taken!.release());
    expect(taken, isNotNull);
    expect(
      DocumentLock.holderOf(doc, now: now.add(const Duration(minutes: 6)))!
          .describe(),
      'bob (PC-2)',
    );
  });

  test('the stale window is several heartbeats, not one', () {
    // One missed refresh is a slow disk or a laptop lid. The window has to
    // tolerate that and still free a dead process quickly.
    expect(
      DocumentLock.staleAfter.inMinutes,
      greaterThanOrEqualTo(DocumentLock.heartbeat.inMinutes * 3),
    );
  });

  test('touching it keeps it', () async {
    final start = DateTime(2026, 9, 12, 14, 0);
    final lock = await DocumentLock.acquire(
      doc,
      user: 'alice',
      machine: 'PC-1',
      now: start,
    );
    addTearDown(() => lock!.release());

    final later = start.add(const Duration(minutes: 4));
    await lock!.touch(now: later);

    // Six minutes after the *original* stamp, but two after the refresh.
    expect(
      DocumentLock.holderOf(doc, now: start.add(const Duration(minutes: 6))),
      isNotNull,
    );
  });

  test('releasing frees it immediately', () async {
    final lock = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    await lock!.release();

    expect(lock.file.existsSync(), isFalse);
    expect(DocumentLock.holderOf(doc), isNull);
    final next = await DocumentLock.acquire(doc, user: 'bob', machine: 'PC-2');
    addTearDown(() => next!.release());
    expect(next, isNotNull);
  });

  test('releasing twice, or with the file already gone, is harmless', () async {
    final lock = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    await lock!.release();
    lock.file.parent.createSync(recursive: true);
    await expectLater(lock.release(), completes);
  });

  test('a lock that cannot be read counts as absent', () async {
    // A corrupt or truncated lock must never be the thing that stops someone
    // opening their own work.
    File(DocumentLock.lockPathFor(doc)).writeAsStringSync('}{ not json');
    expect(DocumentLock.holderOf(doc), isNull);

    final lock = await DocumentLock.acquire(doc, user: 'bob', machine: 'PC-2');
    addTearDown(() => lock!.release());
    expect(lock, isNotNull);
  });

  test('a lock missing its fields still names someone', () {
    File(DocumentLock.lockPathFor(doc)).writeAsStringSync(
      jsonEncode({'touched': DateTime.now().toIso8601String()}),
    );
    final holder = DocumentLock.holderOf(doc);
    expect(holder, isNotNull);
    // Vague, and still a sentence a person can act on — better than a blank.
    expect(holder!.describe(), 'someone (another machine)');
  });

  test('a lock with no timestamp at all is stale, not eternal', () {
    File(DocumentLock.lockPathFor(doc)).writeAsStringSync(
      jsonEncode({'user': 'alice', 'machine': 'PC-1'}),
    );
    // The dangerous failure would be the other way: a lock that can never
    // expire is a document nobody can ever open again.
    expect(DocumentLock.holderOf(doc), isNull);
  });

  test('touching a lock on a drive that has gone away does not throw', () async {
    final lock = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    addTearDown(() => lock!.release());
    await lock!.file.delete();
    dir.deleteSync(recursive: true);

    // The app must not die mid-edit because a share dropped. The lock stops
    // being refreshed and goes stale by itself, which is the same outcome as
    // the process dying and the right one.
    await expectLater(lock.touch(), completes);
    dir.createSync(recursive: true);
  });

  group('two at once', () {
    late LockPc one;
    late LockPc two;
    late File file;

    setUp(() {
      one = LockPc();
      two = LockPc();
      file = File(DocumentLock.lockPathFor(doc));
    });

    Future<DocumentLock?> alice({DateTime? now}) => one.run(
      () => DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1', now: now),
    );
    Future<DocumentLock?> bob({DateTime? now}) => two.run(
      () => DocumentLock.acquire(doc, user: 'bob', machine: 'PC-2', now: now),
    );

    /// Checks that of the two answers only [holds] is a lock, that the file
    /// still says so, and that it goes with it.
    Future<void> onlyOne({
      required DocumentLock? holds,
      required DocumentLock? told,
      DateTime? now,
    }) async {
      expect(told, isNull, reason: 'both have it');
      expect(holds, isNotNull, reason: 'neither has it');
      expect(
        LockHolder.decode(file.readAsStringSync()).session,
        holds!.holder.session,
      );
      await holds.release(now: now);
      expect(file.existsSync(), isFalse);
    }

    test('both finding it free, the first to create it has it', () async {
      final a = one.hold('create');
      final b = two.hold('create');
      final alices = alice();
      final bobs = bob();
      await (a.reached, b.reached).wait;
      a.go.complete();
      await one.waiting;
      b.go.complete();

      final told = await bobs;
      await one.settles();
      await onlyOne(holds: await alices, told: told);
    });

    for (final (first, last) in [('alice', 'bob'), ('bob', 'alice')]) {
      test('on a share that lets both create it, $last writing last has it',
          () async {
        one = LockPc(createsExclusively: false);
        two = LockPc(createsExclusively: false);
        final a = one.hold('write');
        final b = two.hold('write');
        final answers = {'alice': alice(), 'bob': bob()};
        final pcs = {'alice': (one, a), 'bob': (two, b)};
        await (a.reached, b.reached).wait;
        for (final who in [first, last]) {
          pcs[who]!.$2.go.complete();
          await pcs[who]!.$1.waiting;
        }

        await pcs[first]!.$1.settles();
        final told = await answers[first]!;
        await pcs[last]!.$1.settles();
        await onlyOne(holds: await answers[last]!, told: told);
      });
    }

    test('one that finds it empty waits for the name to be written', () async {
      final a = one.hold('write');
      final alices = alice();
      await a.reached;
      expect(file.readAsStringSync(), isEmpty);
      final bobs = bob();
      await two.waiting;
      a.go.complete();
      await one.waiting;

      await two.settles();
      final told = await bobs;
      await one.settles();
      await onlyOne(holds: await alices, told: told);
    });

    test('one that takes an empty lock gives it up to a name written late',
        () async {
      final a = one.hold('write');
      final alices = alice();
      await a.reached;
      final bobs = bob();
      // Bob has waited for a name, there is none, and he writes his own.
      await two.settles();
      await two.waiting;
      a.go.complete();
      await one.waiting;

      await two.settles();
      final told = await bobs;
      await one.settles();
      await onlyOne(holds: await alices, told: told);
    });

    test('one that reads it back half written looks again', () async {
      final alices = alice();
      await one.waiting;
      final written = file.readAsStringSync();
      file.writeAsStringSync(written.substring(0, 20));
      await one.settles();
      await one.waiting;
      file.writeAsStringSync(written);
      await one.settles();
      await onlyOne(holds: await alices, told: null);
    });

    test('both taking over a stale lock, the last to write has it', () async {
      final left = DateTime(2026, 9, 12, 14, 0);
      final now = left.add(const Duration(minutes: 6));
      file.writeAsStringSync(
        jsonEncode({
          'user': 'carol',
          'machine': 'PC-3',
          'touched': left.toIso8601String(),
        }),
      );
      final a = one.hold('write');
      final b = two.hold('write');
      final alices = alice(now: now);
      final bobs = bob(now: now);
      await (a.reached, b.reached).wait;
      a.go.complete();
      await one.waiting;
      b.go.complete();
      await two.waiting;

      await one.settles();
      final told = await alices;
      await two.settles();
      await onlyOne(holds: await bobs, told: told, now: now);
    });

    // Emptying the file and filling it are two steps, so both can empty it
    // before either fills it. Then the second name lands on top of the first,
    // which is longer when it is Alice's and Bob writes last.
    for (final before in ['stale', 'empty', 'created twice']) {
      for (final (first, last) in [('alice', 'bob'), ('bob', 'alice')]) {
        test('both writing over each other ($before), $last last has it',
            () async {
          final left = DateTime(2026, 9, 12, 14, 0);
          final now = left.add(const Duration(minutes: 6));
          switch (before) {
            case 'stale':
              file.writeAsStringSync(
                jsonEncode({
                  // Longer than both, so an unemptied file would keep its tail.
                  'user': 'carol-on-nights',
                  'machine': 'PC-3',
                  'touched': left.toIso8601String(),
                }),
              );
            case 'empty':
              file.createSync();
            default:
              one = LockPc(createsExclusively: false);
              two = LockPc(createsExclusively: false);
          }
          final a = one.hold('fill');
          final b = two.hold('fill');
          final creating = [
            if (before == 'created twice') ...[
              one.hold('create'),
              two.hold('create'),
            ],
          ];
          final answers = {'alice': alice(now: now), 'bob': bob(now: now)};
          final pcs = {'alice': (one, a), 'bob': (two, b)};
          await Future.wait([for (final create in creating) create.reached]);
          for (final create in creating) {
            create.go.complete();
          }
          if (before == 'empty') {
            // Each has looked, and looks again for a name.
            await one.settles();
            await two.settles();
          }
          await (a.reached, b.reached).wait;
          expect(file.readAsStringSync(), isEmpty);
          for (final who in [first, last]) {
            pcs[who]!.$2.go.complete();
            await pcs[who]!.$1.waiting;
          }

          final told = await pcs[first]!.$1.answers(answers[first]!);
          final holds = await pcs[last]!.$1.answers(answers[last]!);
          await onlyOne(holds: holds, told: told, now: now);
        });
      }
    }

    test('a refresh that lands during a takeover keeps the lock', () async {
      // Alice's laptop wakes, and finds the lock still hers just before Bob
      // takes it over.
      final start = DateTime(2026, 9, 12, 14, 0);
      final now = start.add(const Duration(minutes: 6));
      final alices = alice(now: start);
      await one.settles();
      final hers = await alices;
      final a = one.hold('write');
      final touched = one.run(() => hers!.touch(now: now));
      await a.reached;
      final bobs = bob(now: now);
      await two.waiting;
      a.go.complete();
      await touched;

      await two.settles();
      await onlyOne(holds: hers, told: await bobs, now: now);
    });

    test('what runs while it settles does not wait for it', () async {
      final loaded = Completer<void>();
      final alices = one.run(
        () => DocumentLock.acquire(
          doc,
          user: 'alice',
          machine: 'PC-1',
          meanwhile: () async => loaded.complete(),
        ),
      );
      await loaded.future;
      // And while it runs the lock is refreshed, however long it takes.
      expect(one.beats.single.isActive, isTrue);
      await one.settles();
      await onlyOne(holds: await alices, told: null);
    });

    test('what fails while it settles lets the lock go', () async {
      await expectLater(
        one.run(
          () => DocumentLock.acquire(
            doc,
            user: 'alice',
            machine: 'PC-1',
            meanwhile: () async => throw const FormatException('no project'),
          ),
        ),
        throwsFormatException,
      );
      expect(file.existsSync(), isFalse);
      expect(one.beats.single.isActive, isFalse);
    });

    test('one that is told no stops refreshing', () async {
      final alices = alice();
      await one.waiting;
      final bobsLock = jsonEncode({
        'user': 'bob',
        'machine': 'PC-2',
        'touched': DateTime.now().toIso8601String(),
      });
      file.writeAsStringSync(bobsLock);
      await one.settles();
      expect(await alices, isNull);
      expect(one.beats.single.isActive, isFalse);
      expect(file.readAsStringSync(), bobsLock);
    });
  });

  group('a lock taken over after going stale', () {
    final start = DateTime(2026, 9, 12, 14, 0);
    final later = start.add(const Duration(minutes: 6));
    late LockPc pc;
    late DocumentLock old;
    late File file;

    setUp(() async {
      pc = LockPc();
      file = File(DocumentLock.lockPathFor(doc));
      final taking = pc.run(
        () => DocumentLock.acquire(
          doc,
          user: 'alice',
          machine: 'PC-1',
          now: start,
        ),
      );
      await pc.settles();
      old = (await taking)!;
    });

    test('is left alone by the old holder, who stops refreshing', () async {
      final taken = await DocumentLock.acquire(
        doc,
        user: 'bob',
        machine: 'PC-2',
        now: later,
      );
      addTearDown(taken!.release);
      final theirs = file.readAsStringSync();

      expect(pc.beats.single.isActive, isTrue);
      pc.beat();
      await pc.run(old.touch);
      expect(file.readAsStringSync(), theirs);
      expect(pc.beats.single.isActive, isFalse);

      await pc.run(() => old.release(now: later));
      expect(file.readAsStringSync(), theirs);
      expect(DocumentLock.holderOf(doc, now: later)!.describe(), 'bob (PC-2)');
    });

    test('is left alone when the same person took it on the same computer',
        () async {
      final taken = await DocumentLock.acquire(
        doc,
        user: 'alice',
        machine: 'PC-1',
        now: later,
      );
      addTearDown(taken!.release);
      final theirs = file.readAsStringSync();

      await pc.run(old.touch);
      await pc.run(() => old.release(now: later));
      expect(file.readAsStringSync(), theirs);
    });

    test('is not deleted by the old holder, for somebody may be taking it over',
        () async {
      final own = file.readAsStringSync();
      final bobs = LockPc();
      final hold = bobs.hold('write');
      final taking = bobs.run(
        () => DocumentLock.acquire(
          doc,
          user: 'bob',
          machine: 'PC-2',
          now: later,
        ),
      );
      await hold.reached;
      // Bob has seen it is stale and is about to write his name.
      final held = pc.hold('delete');
      final released = pc.run(() => old.release(now: later));
      await pumpEventQueue();
      expect(pc.deletes, 0);
      expect(file.readAsStringSync(), own);
      hold.go.complete();
      held.go.complete();
      await released;
      await bobs.settles();

      final taken = await taking;
      expect(taken, isNotNull);
      expect(DocumentLock.holderOf(doc, now: later)!.describe(), 'bob (PC-2)');
      await taken!.release(now: later);
      expect(file.existsSync(), isFalse);
    });

    test('is left alone when 2.2.0 took it', () async {
      const theirs =
          '{"user":"bob","machine":"PC-2","touched":"2026-09-12T14:06:00.000"}';
      file.writeAsStringSync(theirs);

      await pc.run(old.touch);
      expect(pc.beats.single.isActive, isFalse);
      await pc.run(() => old.release(now: later));
      expect(file.readAsStringSync(), theirs);
    });
  });

  group('letting go', () {
    late LockPc pc;
    late DocumentLock lock;
    setUp(() async {
      pc = LockPc();
      final taking = pc.run(
        () => DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1'),
      );
      await pc.settles();
      lock = (await taking)!;
    });

    test('waits for a refresh under way, which cannot write it back', () async {
      final held = pc.hold('write');
      pc.beat();
      await held.reached;
      // A second one asked for meanwhile is the same one.
      final again = pc.run(lock.touch);
      final released = pc.run(lock.release);
      await pumpEventQueue();
      expect(pc.deletes, 0, reason: 'it did not wait');
      held.go.complete();
      await released;
      await again;
      expect(lock.file.existsSync(), isFalse);
    });

    test('is the end of it: a later refresh writes nothing', () async {
      await pc.run(lock.release);
      expect(pc.beats.single.isActive, isFalse);
      await pc.run(lock.touch);
      expect(lock.file.existsSync(), isFalse);
    });

    test('is over even when the drive has gone, and leaves the lock to go stale',
        () async {
      final held = pc.hold('delete');
      final released = pc.run(lock.release);
      await held.reached;
      held.go.completeError(const FileSystemException('the drive has gone'));
      await expectLater(released, completes);
      expect(pc.beats.single.isActive, isFalse);
      expect(DocumentLock.holderOf(doc), isNotNull);
    });

    test('happens once, so it cannot take what somebody took since', () async {
      final held = pc.hold('delete');
      final first = pc.run(lock.release);
      await held.reached;
      final second = pc.run(lock.release);
      await pumpEventQueue();
      held.go.complete();
      await (first, second).wait;
      expect(pc.deletes, 1);
    });
  });

  test('a lock somebody deleted, or spoilt, is written afresh', () async {
    final lock = await DocumentLock.acquire(doc, user: 'alice', machine: 'PC-1');
    addTearDown(lock!.release);
    for (final spoil in [
      () => lock.file.deleteSync(),
      () => lock.file.writeAsStringSync(''),
    ]) {
      spoil();
      expect(DocumentLock.holderOf(doc), isNull);
      await lock.touch();
      expect(DocumentLock.holderOf(doc)!.describe(), 'alice (PC-1)');
    }
  });

  test('a folder that cannot be written to is an error, not a colleague',
      () async {
    await expectLater(
      DocumentLock.acquire(
        p.join(dir.path, 'gone', 'Plan.flowmap'),
        user: 'alice',
        machine: 'PC-1',
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  group('with 2.2.0 beside it', () {
    test('its lock is read, held until it is stale, then taken', () async {
      // As 2.2.0 writes it: local time with no offset, and no session.
      const theirs =
          '{"user":"bob","machine":"PC-2","touched":"2026-09-12T14:00:00.000"}';
      File(DocumentLock.lockPathFor(doc)).writeAsStringSync(theirs);
      final four = DateTime(2026, 9, 12, 14, 4);
      final six = DateTime(2026, 9, 12, 14, 6);

      expect(DocumentLock.holderOf(doc, now: four)!.describe(), 'bob (PC-2)');
      expect(
        await DocumentLock.acquire(
          doc,
          user: 'alice',
          machine: 'PC-1',
          now: four,
        ),
        isNull,
      );
      expect(File(DocumentLock.lockPathFor(doc)).readAsStringSync(), theirs);

      expect(DocumentLock.holderOf(doc, now: six), isNull);
      final lock = await DocumentLock.acquire(
        doc,
        user: 'alice',
        machine: 'PC-1',
        now: six,
      );
      addTearDown(lock!.release);
      expect(DocumentLock.holderOf(doc, now: six)!.describe(), 'alice (PC-1)');
    });

    test('ours says when in UTC, taken and refreshed, and 2.2.0 reads it',
        () async {
      final at = DateTime.utc(2026, 9, 12, 14, 0);
      final lock = await DocumentLock.acquire(
        doc,
        user: 'alice',
        machine: 'PC-1',
        now: at.toLocal(),
      );
      addTearDown(lock!.release);
      Map<String, dynamic> written() =>
          jsonDecode(lock.file.readAsStringSync()) as Map<String, dynamic>;

      final session = written()['session'];
      expect(written(), {
        'user': 'alice',
        'machine': 'PC-1',
        'touched': '2026-09-12T14:00:00.000Z',
        'session': isNotEmpty,
      });
      await lock.touch(now: at.add(const Duration(minutes: 1)).toLocal());
      expect(written()['touched'], '2026-09-12T14:01:00.000Z');
      expect(written()['session'], session);

      // What 2.2.0 does with them.
      expect(written()['user'] as String?, 'alice');
      expect(written()['machine'] as String?, 'PC-1');
      expect(
        at
            .add(const Duration(minutes: 5))
            .toLocal()
            .difference(DateTime.tryParse(written()['touched'] as String)!),
        const Duration(minutes: 4),
      );
    });
  });
}
