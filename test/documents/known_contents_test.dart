import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flowmap/src/features/documents/data/flowmap_document.dart';
import 'package:flowmap/src/features/documents/data/known_contents.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'counted_file.dart';

/// The check that keeps a save from going over somebody else's work. It may be
/// wrong in one direction only: it can look twice at a file that is still ours,
/// and must never call a replaced one ours.
void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('flowmap_known');
    file = File(p.join(dir.path, 'doc.flowmap'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// A document with [orders] rows, on a plant called [plant]. Every row is
  /// noise, so that it packs no smaller than a real one.
  Uint8List documentOf({required String plant, required int orders}) {
    final random = Random(1);
    return FlowmapDocument(
      manifest: DocumentManifest(
        format: DocumentManifest.currentFormat,
        appVersion: 'test',
        schemaVersion: 1,
        projectId: 'proj-1',
        projectName: 'Plan',
        written: DateTime.utc(2026),
        counts: const {},
      ),
      plant: {
        'plants': [
          {'id': 'plant-1', 'name': plant},
        ],
      },
      project: {
        'demand_orders': [
          for (var i = 0; i < orders; i++)
            {
              'id': [
                for (var n = 0; n < 4; n++) random.nextInt(1 << 32),
              ].join(),
            },
        ],
      },
    ).write();
  }

  /// Two documents of one length that differ only in the plant's name.
  (Uint8List, Uint8List) twins({required int orders}) {
    final one = documentOf(plant: 'Plant 10', orders: orders);
    for (var n = 11; n < 99; n++) {
      final other = documentOf(plant: 'Plant $n', orders: orders);
      if (other.length == one.length) return (one, other);
    }
    fail('no two documents of the same length');
  }

  /// Puts [bytes] in the file's place, as another program does.
  void replaceWith(Uint8List bytes, {required DateTime modified}) {
    final other = File('${file.path}.other')..writeAsBytesSync(bytes);
    other.renameSync(file.path);
    file.setLastModifiedSync(modified);
  }

  for (final (size, orders) in [('small', 3), ('large', 4000)]) {
    test('a $size document replaced by another of the same length and the same '
        'time is not ours', () async {
      final (ours, theirs) = twins(orders: orders);
      expect(ours.length > KnownContents.tailLength, orders > 1000);
      file.writeAsBytesSync(ours);
      final known = await KnownContents.read(file);
      final modified = file.statSync().modified;

      replaceWith(theirs, modified: modified);

      expect(file.statSync().modified, modified);
      expect(file.lengthSync(), ours.length);
      expect(await known.isStillIn(file), isFalse);
    });
  }

  test('the time noted after a write is not trusted on its own', () async {
    // Somebody can replace the file between the write and the look at its time,
    // and then the time noted is theirs.
    final (ours, theirs) = twins(orders: 4000);
    file.writeAsBytesSync(theirs);
    final known = KnownContents(ours);
    await known.noteTime(file);

    expect(await known.isStillIn(file), isFalse);
  });

  test('a file of another length is not ours', () async {
    file.writeAsBytesSync(Uint8List(100));
    final known = await KnownContents.read(file);
    final modified = file.statSync().modified;
    // The same bytes and one more, so only the length can tell.
    replaceWith(Uint8List(101), modified: modified);

    expect(await known.isStillIn(file), isFalse);
  });

  for (final (which, days) in [('later', 1), ('earlier', -1)]) {
    test(
      'with a $which time, a difference anywhere in the file is seen',
      () async {
        final (ours, _) = twins(orders: 4000);
        file.writeAsBytesSync(ours);
        final known = await KnownContents.read(file);
        final modified = file.statSync().modified;
        final changed = Uint8List.fromList(ours)..[200] ^= 1;

        replaceWith(changed, modified: modified.add(Duration(days: days)));

        expect(await known.isStillIn(file), isFalse);
      },
    );
  }

  test('a file that is gone is still ours', () async {
    file.writeAsBytesSync([1, 2, 3]);
    final known = await KnownContents.read(file);
    file.deleteSync();

    expect(await known.isStillIn(file), isTrue);
  });

  test('an untouched large file is not read back', () async {
    file.writeAsBytesSync(documentOf(plant: 'Plant 10', orders: 4000));
    final counted = CountedFile(file);
    final known = await KnownContents.read(file);

    expect(await known.isStillIn(counted), isTrue);

    expect(counted.read, KnownContents.tailLength);
  });

  test('a file that was only touched is read back once', () async {
    // What a sync client or a backup does to a file it has finished with.
    final ours = documentOf(plant: 'Plant 10', orders: 4000);
    file.writeAsBytesSync(ours);
    final known = await KnownContents.read(file);
    file.setLastModifiedSync(DateTime.utc(2026, 1, 2));
    final counted = CountedFile(file);

    expect(await known.isStillIn(counted), isTrue);
    expect(counted.read, ours.length);

    counted.read = 0;
    expect(await known.isStillIn(counted), isTrue);
    expect(counted.read, KnownContents.tailLength);
  });

  test('a file that is handed over in pieces is compared to its end', () async {
    final (ours, theirs) = twins(orders: 4000);
    file.writeAsBytesSync(ours);
    final known = await KnownContents.read(file);
    final modified = file.statSync().modified;
    expect(await known.isStillIn(CountedFile(file, atMost: 1000)), isTrue);

    replaceWith(theirs, modified: modified);
    expect(await known.isStillIn(CountedFile(file, atMost: 1000)), isFalse);
  });

  test('a file cut short while it is being read is not ours', () async {
    file.writeAsBytesSync(Uint8List(100));
    final known = await KnownContents.read(file);
    final cut = CountedFile(
      file,
      beforeOpen: () {
        file.openSync(mode: FileMode.append)
          ..truncateSync(50)
          ..closeSync();
      },
    );

    expect(await known.isStillIn(cut), isFalse);
  });
}
