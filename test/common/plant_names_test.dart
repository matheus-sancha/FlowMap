import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when a name in the real plant's format is added to `docs/`, `lib/` or
/// `test/` (#79). This repo is public, so a name comes from the sample plant,
/// `tool/drop/example.flowmap`, or is made up in its style.
///
/// **It knows the format and not the names**, so it can be public too. It can't
/// see a name spelled as a plain word: a buffer, a person, a customer, a
/// workcenter with no number in it. It doesn't read pictures, and it lets
/// through a code in lower case or with a hyphen before its number, which is how
/// the sample plant spells its own.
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
      reason: 'Use a sample name instead. See CLAUDE.md, "Real plant data".',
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
      'Cell-$n.flowmap',
      'célula $n',
    ]) {
      expect(inFile('a.md', utf8.encode('one\n$name\n')), [
        'a.md:2',
      ], reason: name);
    }
    expect(inFile('Cell $n.md', const []), ['a file name in .']);
  });

  test('a name inside a document or a workbook is caught', () {
    final zip = Archive()
      ..addFile(ArchiveFile.bytes('plant.json', utf8.encode('"XYZ$n"')));

    expect(inFile('a.flowmap', ZipEncoder().encode(zip)), [
      'a.flowmap/plant.json:1',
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
        'PN404',
        'SHA256',
        'UTF-16',
        '0.00E+00',
        '06:00:${n}Z',
        '#XYZ$n',
        '<a:srgbClr val="XYZ$n"/>',
        ...spelledApart,
      ]) {
        expect(inFile('a.md', utf8.encode(name)), isEmpty, reason: name);
      }
    },
  );
}

/// Sample codes written with a space on purpose: a typed queue name the v27
/// migration drops, and a spreadsheet heading that still finds its column.
const spelledApart = ['HBM 02', 'CLD 01'];

final _formats = [
  // A workcenter: three to five capitals, then two digits with no hyphen. Not a
  // colour, in HTML or in a workbook's theme.
  RegExp(r'(?<![A-Za-z0-9_#]|val=")[A-Z]{3,5} ?\d{2}(?![A-Za-z0-9_])'),
  // A line, or the study on it: two digits and a capital. Not the end of a
  // time in UTC.
  RegExp(r'(?<![A-Za-z0-9_.\-]|\d:)\d{2}[A-Z](?![A-Za-z0-9_])'),
  // A cell or a line by its number. The sample plant's have one digit.
  RegExp(r'(?:[Cc]ell|[Cc][eé]lula|Line|L[ií]nea|Linha)s?[ \-]\d{2}(?!\d)'),
];

bool _isRealFormat(String line) => _formats.any(
  (format) =>
      format.allMatches(line).any((match) => !spelledApart.contains(match[0])),
);

/// Where in the file at [path] such a name is, its own name and what a zip
/// holds included.
List<String> inFile(String path, List<int> bytes) {
  final slash = path.lastIndexOf(RegExp(r'[/\\]'));
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4b;
  return [
    if (_isRealFormat(path.substring(slash + 1)))
      'a file name in ${slash < 0 ? '.' : path.substring(0, slash)}',
    if (isZip)
      for (final entry in ZipDecoder().decodeBytes(bytes))
        ...inFile('$path/${entry.name}', entry.content)
    else if (!path.endsWith('.png'))
      for (final (i, line)
          in const LineSplitter()
              .convert(utf8.decode(bytes, allowMalformed: true))
              .indexed)
        if (_isRealFormat(line)) '$path:${i + 1}',
  ];
}
