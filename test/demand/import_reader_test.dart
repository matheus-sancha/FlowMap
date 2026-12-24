import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flowmap/src/features/demand/data/import_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../common/xlsx_support.dart';

/// Reading a file into rows of text (DESIGN.md §9).
void main() {
  group('parseDelimited', () {
    test('reads a plain comma file', () {
      expect(parseDelimited('Part,CLD-01\nPN1,55:00:00\n'), [
        ['Part', 'CLD-01'],
        ['PN1', '55:00:00'],
      ]);
    });

    test('sniffs the semicolon a European Excel writes', () {
      // Asking the user which of their own punctuation marks they use is a
      // question the file already answers.
      expect(parseDelimited('Part;CLD-01\nPN1;55:00:00'), [
        ['Part', 'CLD-01'],
        ['PN1', '55:00:00'],
      ]);
    });

    test('keeps a comma inside a quoted field', () {
      expect(parseDelimited('Part,Description\nPN1,"Housing, upper"'), [
        ['Part', 'Description'],
        ['PN1', 'Housing, upper'],
      ]);
    });

    test('reads a doubled quote as one literal quote', () {
      expect(parseDelimited('a\n"say ""hi"""'), [
        ['a'],
        ['say "hi"'],
      ]);
    });

    test('keeps empty cells, which are how a skipped step arrives', () {
      expect(parseDelimited('a,b,c\nPN1,,8'), [
        ['a', 'b', 'c'],
        ['PN1', '', '8'],
      ]);
    });

    test('drops trailing blank lines', () {
      expect(parseDelimited('a,b\n1,2\n\n\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('a file of nothing is no rows at all', () {
      expect(parseDelimited(''), isEmpty);
      expect(parseDelimited('   \n  \n'), isEmpty);
    });
  });

  group('readImportFile', () {
    test('strips the BOM Excel writes on "CSV UTF-8"', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('Part,Desc\nPN1,Housing'),
      ]);
      final sheet = readImportFile('demand.csv', bytes).single;
      // Without this the first heading is `﻿Part` and matches nothing.
      expect(sheet.rows.first.first, 'Part');
    });

    test('falls back to Latin-1 rather than throwing on cp1252', () {
      // A CSV out of a German or Brazilian ERP is often still cp1252, and a
      // hard UTF-8 decode turns a row the user could fix into an exception.
      final bytes = Uint8List.fromList([
        ...utf8.encode('Part,Desc\nPN1,Geh'),
        0xE4, // 'ä' in cp1252, invalid on its own in UTF-8
        ...utf8.encode('use'),
      ]);
      final sheet = readImportFile('demand.csv', bytes).single;
      expect(sheet.rows.last.last, 'Gehäuse');
    });

    test('refuses a file type it cannot read', () {
      expect(
        () => readImportFile('demand.pdf', Uint8List(0)),
        throwsA(isA<ImportReadException>()),
      );
    });

    test('reads an xlsx, with dates as ISO and numbers as typed', () {
      // Part, Need date, Batch; then PN1, 3 August 2026, 4. Written by the
      // `excel` package while the app still used it (#63).
      final read = readImportFile(
        'demand.xlsx',
        File('test/demand/fixtures/excel_package.xlsx').readAsBytesSync(),
      ).firstWhere((s) => s.rows.length >= 2);

      // ISO, deliberately: a spreadsheet date has no locale of its own, and
      // guessing one is how 03/08 becomes the wrong day.
      expect(read.rows[1][1], '2026-08-03');
      expect(read.rows[1][2], '4');
    });

    test('reads an xlsx LibreOffice saved', () {
      // Rich text, a date, durations either side of a day, a formula, a tick
      // box, a blank row, and a second sheet.
      final sheets = readImportFile(
        'demand.xlsx',
        File('test/demand/fixtures/libreoffice.xlsx').readAsBytesSync(),
      );
      expect([for (final sheet in sheets) sheet.name], ['Demand', 'Notes']);
      expect(sheets.first.rows, [
        [
          'Part number',
          'Need date',
          'Batch',
          'Turning',
          'Milling',
          'Total',
          'Rush',
        ],
        ['EX-100-1', '2026-08-03', '4', '55:00:00', '07:30:00', '8', 'true'],
        <String>[],
        ['EX-200-1', '', '2.5'],
      ]);
      expect(sheets.last.rows, [
        ['x'],
      ]);
    });

    test('writes a number as somebody would type it', () {
      final sheet = readImportFile(
        'demand.xlsx',
        rawXlsx(
          styles: '<cellXfs><xf numFmtId="0"/><xf numFmtId="21"/></cellXfs>',
          cells:
              '<row>${[for (final v in ['4.0', '4.5', '1.2E3', '123456789012345678', '0']) '<c><v>$v</v></c>'].join()}'
              // One second past midnight, and the clock reading before noon.
              '<c s="1"><v>1.1574074074074073E-5</v></c>'
              '<c s="1"><v>0.4999884259259259</v></c>'
              '<c t="b"><v>0</v></c></row>',
        ),
      ).single;
      expect(sheet.rows.single, [
        '4',
        '4.5',
        '1200',
        '123456789012345678',
        '0',
        '00:00:01',
        '11:59:59',
        'false',
      ]);
    });

    test('a column with no heading has a blank one', () {
      // The mapping step offers a source per heading, so without this the
      // values under a heading nobody wrote could not be picked.
      final sheet = readImportFile(
        'demand.xlsx',
        rawXlsx(
          cells:
              '<row r="1">${inline('A1', 'Part')}</row>'
              '<row r="2">${inline('A2', 'PN1')}${inline('C2', 'x')}</row>',
        ),
      ).single;
      expect(sheet.rows, [
        ['Part', '', ''],
        ['PN1', '', 'x'],
      ]);
    });

    test('says which way a file is unreadable', () {
      Matcher fails(ImportReadProblem problem) => throwsA(
        isA<ImportReadException>().having((e) => e.problem, 'problem', problem),
      );
      final huge = rawXlsx(
        cells:
            '<row>${'<c r="XFD1"><v>1</v></c></row><row>' * 400}</row>',
      );

      expect(
        () => readImportFile('demand.ods', Uint8List(0)),
        fails(ImportReadProblem.unsupportedType),
      );
      expect(
        () => readImportFile('demand.xlsx', utf8.encode('Part;Qty')),
        fails(ImportReadProblem.notAWorkbook),
      );
      expect(
        () => readImportFile('demand.xlsx', rawXlsx(cells: '<row>')),
        fails(ImportReadProblem.damaged),
      );
      expect(
        () => readImportFile('demand.xlsx', huge),
        fails(ImportReadProblem.tooLarge),
      );
      // The message shown depends on it, so it has to survive the isolate.
      expect(
        () => readImportFileInBackground('demand.xlsx', huge),
        fails(ImportReadProblem.tooLarge),
      );
    });

    test('in the background, a file reads the same', () async {
      for (final name in ['libreoffice.xlsx', 'excel_package.xlsx']) {
        final bytes = File('test/demand/fixtures/$name').readAsBytesSync();
        List<Object> plain(List<ImportSheet> sheets) => [
          for (final sheet in sheets) [sheet.name, sheet.rows],
        ];
        // An event, so it only comes if what follows waits for another isolate.
        var turned = false;
        Timer.run(() => turned = true);
        final read = await readImportFileInBackground(name, bytes);
        expect(turned, isTrue, reason: 'it was read on this isolate');
        expect(plain(read), plain(readImportFile(name, bytes)));
      }
    });
  });
}
