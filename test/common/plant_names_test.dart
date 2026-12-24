import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when a name in the real plant's format is added to `docs/`, `lib/` or
/// `test/` (#79). This repo is public, so a name comes from the sample plant,
/// `tool/drop/example.flowmap`, or is made up in its style.
///
/// **It knows the format and not the names**, so it can be public too. That is
/// also why it misses some, and why reading a diff still matters:
///
/// - a name spelled as a plain word or in full, a person's or a customer's
///   among them, and a code shortened to its letters;
/// - a code in lower or mixed case, or with a hyphen before its number: the
///   sample plant's own are written both ways;
/// - a name split over two lines, or inside a picture.
///
/// **It also stops some ordinary words**, because they look the same: a number
/// type with its size, a month with its day, a range of cells. Add the word and
/// its number to [allowed], as the line spells them. A real name never goes there.
void main() {
  test('no name in docs, lib or test is spelled like the real plant\'s', () {
    final found = [
      for (final folder in ['docs', 'lib', 'test'])
        for (final file in Directory(
          folder,
        ).listSync(recursive: true).whereType<File>())
          ...inFile(file.path, file.readAsBytesSync()),
    ];

    // The place and not the name: a CI log is public as well.
    expect(
      found,
      isEmpty,
      reason:
          'Use a sample name instead. See CLAUDE.md, "Real plant data". '
          'If it is an ordinary word, such as a number type or a month, '
          'add it to `allowed` in plant_names_test.dart.',
    );
  });

  // Made up, and with the number put in, so that this file passes the test above.
  const n = 42;

  test('every spelling the format has is caught', () {
    for (final name in [
      'XYZ$n',
      'VWXYZ$n',
      'XYZ $n',
      "'XYZ$n'",
      'FIFO XYZ$n-max',
      'Line ${n}B',
      '${n}B/C',
      'Cell $n',
      'CELL $n',
      'Cell-$n.flowmap',
      'célula $n',
      'CÉLULA-$n',
      'Línea $n',
      'LÍNEA-$n',
      // Inside an identifier.
      'atXYZ$n',
      'XYZ${n}Id',
      '_XYZ_$n',
      'study${n}B',
      'onLine$n',
      'cells$n',
      'line_$n',
      // The same to a reader: a space or a hyphen that doesn't break the line,
      // and an accent stored beside its letter.
      'XYZ\u00A0$n',
      'Cell\u2011$n',
      'ce\u0301lula $n',
    ]) {
      expect(inFile('a.md', utf8.encode('one\n$name\n')), [
        'a.md:2',
      ], reason: name);
    }
  });

  test('a name in any part of a path is caught, and never printed', () {
    expect(inFile('docs/Cell $n/a.md', const []), ['docs/***/a.md: its path']);
    expect(inFile('docs/XYZ$n.md', utf8.encode('Cell $n')), [
      'docs/***: its path',
      'docs/***:1',
    ]);
    expect(inFile('docs\\XYZ$n\\a.md', const []), ['docs/***/a.md: its path']);
  });

  test('a name inside a document or a workbook is caught', () {
    final zip = Archive()
      ..addFile(ArchiveFile.bytes('plant.json', utf8.encode('"XYZ$n"')))
      ..addFile(ArchiveFile.bytes('XYZ$n/a.json', utf8.encode('Cell $n')));

    expect(inFile('Cell $n.flowmap', ZipEncoder().encode(zip)), [
      '***: its path',
      '***/plant.json:1',
      '***/***/a.json: its path',
      '***/***/a.json:1',
    ]);
  });

  test(
    'the sample plant\'s own spellings pass, and so do numbers and colours',
    () {
      for (final name in [
        'HBM-04',
        'Cell 2',
        'Cell 2B',
        'Line 2C',
        'Cladding pool · Cell 2B/2C',
        'PN-1043-1',
        'PN-${n}B',
        'PN404',
        'SHA256',
        'UTF-16',
        '0.00E+00',
        '06:00:${n}Z',
        '#XYZ$n',
        '0xXYZ$n',
        'XYZ${n}B2',
        '<a:srgbClr val="XYZ$n"/>',
        'cld01',
        'line2B',
        'main.dart, line $n',
        'baseline$n',
        'BASELINE $n',
        ...allowed,
      ]) {
        expect(inFile('a.md', utf8.encode(name)), isEmpty, reason: name);
      }
    },
  );
}

/// Text in the format that isn't a real plant's name.
///
/// The first two are sample codes written with a space on purpose: a typed queue
/// name the v27 migration drops, and a spreadsheet heading that still finds its
/// column.
const allowed = ['HBM 02', 'CLD 01'];

/// Read against a line that [_plain] has been through.
final _formats = [
  // A workcenter: three to five capitals, then two digits with no hyphen. Not a
  // colour, in HTML, in Dart or in a workbook's theme, nor a hardware id.
  RegExp(r'(?<![A-Z0-9#]|0x|val=")[A-Z]{3,5}[ _]?\d{2}(?![0-9]|[A-Z][0-9])'),
  // A line, or the study on it: two digits and a capital. Not the end of a
  // time in UTC.
  RegExp(r'(?<![A-Z0-9.\-]|\d:)\d{2}[A-Z](?![A-Za-z0-9_])'),
  // A cell or a line by its number. The sample plant's have one digit.
  RegExp(r'(?:[Cc]ell|[Cc]elula|Line|Linea|Linha)s?[ \-]\d{2}(?!\d)'),
  RegExp(r'(?<![A-Z])(?:CELL|CELULA|LINE|LINEA|LINHA)S?[ \-_]?\d{2}(?!\d)'),
  // The same inside an identifier, where a small letter starts a word only when
  // no letter comes before it.
  RegExp(
    r'(?:Cell|Celula|Line|Linea|Linha|'
    r'(?<![A-Za-z])(?:cell|celula|line|linea|linha))s?_?\d{2}(?!\d)',
  ),
];

/// [line] with every kind of space and hyphen made the ordinary one, and the
/// accents a cell or a line is written with taken off.
String _plain(String line) => line
    .replaceAll(RegExp(r'\s'), ' ')
    .replaceAll(RegExp('[\u2010-\u2015]'), '-')
    .replaceAll(RegExp('[\u0300-\u036F]'), '')
    .replaceAll('é', 'e')
    .replaceAll('É', 'E')
    .replaceAll('í', 'i')
    .replaceAll('Í', 'I');

bool _isRealFormat(String text) {
  final plain = _plain(text);
  return _formats.any(
    (format) =>
        format.allMatches(plain).any((match) => !allowed.contains(match[0])),
  );
}

/// Where in the file at [path] such a name is: in the path, or on which line,
/// what a zip holds included. A part of a path that is itself such a name is
/// starred out, so that no place spells one.
///
/// [inside] is the place of the zip that holds the file, ready to print.
List<String> inFile(String path, List<int> bytes, {String inside = ''}) {
  final parts = path.split(RegExp(r'[/\\]'));
  final place =
      inside +
      [for (final part in parts) _isRealFormat(part) ? '***' : part].join('/');
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4b;
  return [
    if (parts.any(_isRealFormat)) '$place: its path',
    if (isZip)
      for (final entry in ZipDecoder().decodeBytes(bytes))
        ...inFile(entry.name, entry.content, inside: '$place/')
    else if (!path.endsWith('.png'))
      for (final (i, line)
          in const LineSplitter()
              .convert(utf8.decode(bytes, allowMalformed: true))
              .indexed)
        if (_isRealFormat(line)) '$place:${i + 1}',
  ];
}
