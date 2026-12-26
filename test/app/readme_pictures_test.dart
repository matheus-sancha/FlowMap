@Tags(['tool'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart' show getCrc32;
import 'package:flowmap/src/features/flow/application/flow_providers.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'shell_app.dart';

/// Writes the pictures of the app that README.md shows, into `docs/images/`.
///
/// Not part of the suite, because it writes files into the repo. Run by hand when
/// a screen in them changes, as README.md says under *The pictures in this file*:
///
/// ```
/// FLOWMAP_README_PICTURES=1 flutter test test/app/readme_pictures_test.dart
/// ```
///
/// **Only the shipped example is in them**, which is a sample plant, and no path:
/// [ShellSession] has a file name without a folder. The one thing that differs
/// between two runs of this is the date of the run on the results pages.
void main() {
  testWidgets('writes the pictures of the README', (tester) async {
    if (Platform.environment['FLOWMAP_README_PICTURES'] == null) {
      markTestSkipped('set FLOWMAP_README_PICTURES to write docs/images/');
      return;
    }

    await tester.runAsync(loadRealFont);
    final app = (await tester.runAsync(ShellApp.open))!;
    addTearDown(app.close);
    final project = '/projects/${app.projectId}';

    // The example holds no run, because a document never does (DESIGN.md §2).
    await app.storeRun();

    // A test draws a shadow as a black outline unless it is told not to, and
    // fails if it is still told so when it ends.
    debugDisableShadows = false;
    try {
      // The lowest window the app allows, for a map that is wide and low.
      final study = app.studies.first.id;
      final flow = '$project/studies/$study/flow';
      await app.pump(tester, location: flow, window: const Size(1440, 700));
      await _showSeptember(tester, app, study);
      await _write(tester, 'flow-map');

      await app.pump(tester, location: flow);
      await _showSeptember(tester, app, study);
      await app.openPanel(tester);
      await _write(tester, 'step-panel');

      // Each of the rest ends where the next thing on the page would be cut in
      // two: a table, a row, the legend.
      await app.pump(
        tester,
        location: '$project/simulation/occupation',
        window: const Size(1440, 797),
      );
      await _write(tester, 'occupation');

      await app.pump(tester, location: '$project/simulation/overview');
      await _write(tester, 'results', height: 552);

      // One study, so that every row of it fits.
      await app.pump(
        tester,
        location: '$project/simulation/gantt?study=${app.studies.last.id}',
        theme: ThemeMode.dark,
      );
      await _write(tester, 'gantt-dark', height: 738);
    } finally {
      debugDisableShadows = true;
    }
  });
}

/// The month the map is of. It opens on today's, and the example's orders end in
/// November 2026.
Future<void> _showSeptember(
  WidgetTester tester,
  ShellApp app,
  String study,
) async {
  final period = app.container.read(viewedPeriodProvider(study).notifier);
  while (app.container
      .read(viewedPeriodProvider(study))
      .anchor
      .isAfter(DateTime(2026, 9))) {
    period.previous();
  }
  await app.settle(tester);
}

/// The window as it stands, from its top down to [height], at twice its size.
Future<void> _write(WidgetTester tester, String name, {double? height}) async {
  final window = tester.view.physicalSize;
  final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
  final file = File(p.join('docs', 'images', '$name.png'));
  await tester.runAsync(() async {
    final image = await layer.toImage(
      Offset.zero & Size(window.width, height ?? window.height),
      pixelRatio: 2,
    );
    file
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(await _png(image));
    image.dispose();
  });

  final bytes = file.lengthSync();
  // ignore: avoid_print
  print('wrote ${file.path}, ${(bytes / 1000).round()} KB');
  expect(bytes, lessThan(400 * 1000), reason: 'too heavy for a README');
}

/// [image] as a PNG, a third smaller than the engine's own, which is packed for
/// speed and keeps an alpha channel that a whole window has no use for.
///
/// The rows go in as they are: a filter pays on a photograph, and makes flat
/// colour with text on it larger.
Future<Uint8List> _png(ui.Image image) async {
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  final rgba = data!.buffer.asUint8List();
  final rows = BytesBuilder(copy: false);
  for (var y = 0; y < image.height; y++) {
    final row = Uint8List(1 + image.width * 3);
    for (var x = 0; x < image.width; x++) {
      final from = (y * image.width + x) * 4;
      row.setRange(1 + x * 3, 4 + x * 3, rgba, from);
    }
    rows.add(row);
  }

  final header = ByteData(13)
    ..setUint32(0, image.width)
    ..setUint32(4, image.height)
    ..setUint8(8, 8) // bits per channel
    ..setUint8(9, 2); // RGB; the last three stay 0, the only or usual choice
  return (BytesBuilder()
        ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', ZLibCodec(level: 9).encode(rows.takeBytes())))
        ..add(_chunk('IEND', const [])))
      .takeBytes();
}

List<int> _chunk(String type, List<int> data) {
  final body = [...ascii.encode(type), ...data];
  return [..._u32(data.length), ...body, ..._u32(getCrc32(body))];
}

List<int> _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
