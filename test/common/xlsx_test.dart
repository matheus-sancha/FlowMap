import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flowmap/src/common/xlsx.dart';
import 'package:flowmap/src/common/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'xlsx_support.dart';

/// The workbook format, both ways (DESIGN.md §13.1).
///
/// The writer is checked against the parts it writes and not only by reading
/// them back: a reader and a writer that share a mistake agree with each other.
void main() {
  /// What a cell holds, short enough to compare a whole sheet at once.
  Object? plain(XlsxValue? cell) => switch (cell) {
    null => null,
    XlsxText(:final text) => text,
    XlsxNumber(:final value) => value,
    XlsxBool(:final value) => value,
    XlsxDate(:final value) => value,
    XlsxDuration(:final value) => value,
  };

  List<List<Object?>> cellsOf(XlsxSheet sheet) => [
    for (final row in sheet.rows) [for (final cell in row) plain(cell)],
  ];

  group('writing', () {
    Uint8List write(List<List<XlsxValue?>> rows) =>
        writeXlsx([XlsxSheet('S', rows)]);
    String sheetOf(List<List<XlsxValue?>> rows) =>
        xlsxPart(write(rows), 'xl/worksheets/sheet1.xml');

    test('each value is the number and the style a spreadsheet expects', () {
      final sheet = sheetOf([
        [
          const XlsxText('a'),
          const XlsxNumber(4, format: '0'),
          null,
          const XlsxNumber(1.25, format: '0.00'),
          XlsxDate(DateTime(2026, 8, 3, 6), format: 'dd/mm/yyyy'),
        ],
        [],
        [
          const XlsxText('a'),
          const XlsxDuration(Duration(hours: 30), format: '[h]:mm'),
          const XlsxBool(true),
          const XlsxBool(false),
        ],
      ]);

      expect(
        RegExp('<sheetData>.*</sheetData>').stringMatch(sheet),
        '<sheetData><row r="1">'
        '<c r="A1" s="1" t="s"><v>0</v></c>'
        '<c r="B1" s="2"><v>4</v></c>'
        '<c r="D1" s="3"><v>1.25</v></c>'
        // 3 August 2026 is day 46237 to every spreadsheet, and 6:00 a quarter.
        '<c r="E1" s="4"><v>46237.25</v></c></row>'
        '<row r="2"></row>'
        '<row r="3"><c r="A3" s="1" t="s"><v>0</v></c>'
        '<c r="B3" s="5"><v>1.25</v></c>'
        '<c r="C3" s="1" t="b"><v>1</v></c>'
        '<c r="D3" s="1" t="b"><v>0</v></c></row></sheetData>',
      );
    });

    test('a format is written out unless it has an id of its own', () {
      final styles = xlsxPart(
        write([
          [
            const XlsxText('a'),
            const XlsxNumber(4, format: '0'),
            const XlsxNumber(4, format: '0.00'),
            XlsxDate(DateTime(2026), format: 'dd/mm/yyyy'),
            XlsxDate(DateTime(2026), format: 'dd/mm/yyyy hh:mm'),
          ],
        ]),
        'xl/styles.xml',
      );

      expect(
        styles,
        contains(
          '<numFmts count="2">'
          '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
          '<numFmt numFmtId="165" formatCode="dd/mm/yyyy hh:mm"/></numFmts>',
        ),
      );
      expect(styles, contains('<cellXfs count="6">'));
      expect(
        [
          for (final match in RegExp(
            '<xf numFmtId="([0-9]+)" fontId="1"',
          ).allMatches(styles))
            match[1],
        ],
        ['0', '1', '2', '164', '165'],
      );
    });

    test('no custom format leaves no empty list, which is not allowed', () {
      final styles = xlsxPart(write([]), 'xl/styles.xml');
      expect(styles, isNot(contains('numFmts')));
    });

    test('text is stored once and counted each time', () {
      final strings = xlsxPart(
        write([
          [const XlsxText('a'), const XlsxText('b'), const XlsxText('a')],
        ]),
        'xl/sharedStrings.xml',
      );
      expect(strings, contains('count="3" uniqueCount="2"'));
      expect(RegExp('<si>').allMatches(strings), hasLength(2));
    });

    // Whole parts against literals, because what surrounds the cells is what a
    // spreadsheet is strict about and [readXlsx] is not: a namespace or a
    // relationship type with one wrong letter reads back fine here, and there
    // it is an empty sheet or a file that does not open.
    test('the package around the cells, part by part', () {
      final bytes = writeXlsx([
        XlsxSheet('One', [
          [
            const XlsxText('a & b'),
            const XlsxNumber(4, format: '0'),
            XlsxDate(DateTime(2026, 8, 3), format: 'dd/mm/yyyy'),
          ],
          [
            const XlsxText('a & b'),
            const XlsxText('c'),
            const XlsxNumber(0.5, format: '0.0 "d"'),
          ],
        ]),
        const XlsxSheet('Two & "3"', []),
      ]);
      const declaration =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

      expect(
        [
          for (final file in ZipDecoder().decodeBytes(bytes))
            (file.name, xlsxPart(bytes, file.name)),
        ],
        // In this order: some programs look for the content types first.
        [
          (
            '[Content_Types].xml',
            '$declaration<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
                '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
                '<Default Extension="xml" ContentType="application/xml"/>'
                '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
                '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
                '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
                '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
                '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
                '</Types>',
          ),
          (
            '_rels/.rels',
            '$declaration<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
                '</Relationships>',
          ),
          (
            'xl/workbook.xml',
            '$declaration<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
                'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
                '<sheet name="One" sheetId="1" r:id="rId1"/>'
                '<sheet name="Two &amp; &quot;3&quot;" sheetId="2" r:id="rId2"/>'
                '</sheets></workbook>',
          ),
          (
            'xl/_rels/workbook.xml.rels',
            '$declaration<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
                '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
                '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
                '<Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>'
                '</Relationships>',
          ),
          (
            'xl/styles.xml',
            '$declaration<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                '<numFmts count="2"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
                '<numFmt numFmtId="165" formatCode="0.0 &quot;d&quot;"/></numFmts>'
                '<fonts count="2"><font><sz val="10"/><color rgb="FF000000"/><name val="Arial"/></font><font/></fonts>'
                '<fills count="2"><fill><patternFill patternType="none"/></fill>'
                '<fill><patternFill patternType="gray125"/></fill></fills>'
                '<borders count="1"><border/></borders>'
                '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
                '<cellXfs count="5"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
                '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0"/>'
                '<xf numFmtId="1" fontId="1" fillId="0" borderId="0" xfId="0"/>'
                '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0"/>'
                '<xf numFmtId="165" fontId="1" fillId="0" borderId="0" xfId="0"/></cellXfs>'
                '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>',
          ),
          (
            'xl/sharedStrings.xml',
            '$declaration<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="3" uniqueCount="2">'
                '<si><t xml:space="preserve">a &amp; b</t></si><si><t xml:space="preserve">c</t></si></sst>',
          ),
          (
            'xl/worksheets/sheet1.xml',
            '$declaration<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                '<sheetViews><sheetView workbookViewId="0"/></sheetViews><sheetData>'
                '<row r="1"><c r="A1" s="1" t="s"><v>0</v></c><c r="B1" s="2"><v>4</v></c><c r="C1" s="3"><v>46237.0</v></c></row>'
                '<row r="2"><c r="A2" s="1" t="s"><v>0</v></c><c r="B2" s="1" t="s"><v>1</v></c><c r="C2" s="4"><v>0.5</v></c></row>'
                '</sheetData><pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/></worksheet>',
          ),
          (
            'xl/worksheets/sheet2.xml',
            '$declaration<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                '<sheetViews><sheetView workbookViewId="0"/></sheetViews><sheetData>'
                '</sheetData><pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/></worksheet>',
          ),
        ],
      );
    });

    test('columns go on after Z', () {
      final sheet = sheetOf([
        [for (var i = 0; i < 703; i++) XlsxNumber(i)],
      ]);
      expect(sheet, contains('r="Z1" s="1"><v>25<'));
      expect(sheet, contains('r="AA1" s="1"><v>26<'));
      expect(sheet, contains('r="AZ1" s="1"><v>51<'));
      expect(sheet, contains('r="ZZ1" s="1"><v>701<'));
      expect(sheet, contains('r="AAA1" s="1"><v>702<'));
    });

    test('any text comes back as it went in', () {
      final texts = [
        '  spaced  ',
        'a & b < c > d "e" \'f\'',
        'two\nlines\tand a tab',
        'Gehäuse 漢字 😀 \u00A0',
        '',
        // Not allowed in XML at all; a pasted description can hold one, and
        // it is what makes a spreadsheet call the whole file corrupt.
        'bell \u0007 and \uFFFE',
        '\u0000\u0008\u000B\u000C\u000E\u001F\uFFFF',
        // What the escape for those looks like when somebody typed it.
        '_x0007_ and _x005F_',
        '=1+1',
      ];
      final bytes = write([
        [for (final text in texts) XlsxText(text)],
      ]);
      expect(cellsOf(readXlsx(bytes).single), [texts]);

      final strings = xlsxPart(bytes, 'xl/sharedStrings.xml');
      expect(strings, contains('<t xml:space="preserve">  spaced  </t>'));
      expect(strings, contains('bell _x0007_ and _xFFFE_'));
      expect(
        strings,
        contains('_x0000__x0008__x000B__x000C__x000E__x001F__xFFFF_'),
      );
      expect(strings, contains('_x005F_x0007_ and _x005F_x005F_'));
    });

    test('formats and kinds come back too', () {
      final sheet = readXlsx(
        write([
          [
            XlsxDate(
              DateTime.utc(2026, 3, 29, 2, 30, 15, 500),
              format: 'yyyy-mm-dd',
            ),
            const XlsxDuration(Duration(hours: 55), format: '[h]:mm:ss'),
            const XlsxNumber(0.5, format: '0.0 "<days>"'),
            const XlsxBool(true),
            const XlsxBool(false),
          ],
        ]),
      ).single;
      // 2:30 on the night the clocks change, which exists on a sheet whatever
      // the time zone of the machine writing it.
      expect(cellsOf(sheet).single, [
        DateTime.utc(2026, 3, 29, 2, 30, 15, 500),
        const Duration(hours: 55),
        0.5,
        true,
        false,
      ]);
      expect(
        [for (final cell in sheet.rows.single) cell!.format],
        ['yyyy-mm-dd', '[h]:mm:ss', '0.0 "<days>"', 'General', 'General'],
      );
    });
  });

  group('reading text', () {
    test('shared, whichever way the string is cut up', () {
      final sheet = readXlsx(
        rawXlsx(
          strings:
              '<si><t>same</t></si><si><t>same</t></si>'
              '<si><r><t>rich</t></r><r><rPr><b/></rPr>'
              '<t xml:space="preserve"> text</t></r></si>'
              '<si><t>東京</t><rPh sb="0" eb="2"><t>トウキョウ</t></rPh></si>'
              '<si><t/>\n</si><si/><si>\n  <t>last</t>\n</si>',
          cells:
              '<row r="1">${[for (final (i, c) in 'ABCDEFG'.split('').indexed) '<c r="${c}1" t="s"><v>$i</v></c>'].join()}</row>',
        ),
      ).single;
      // The repeated string keeps its place: counting it once would move
      // every text after it to the wrong cell.
      expect(cellsOf(sheet).single, [
        'same',
        'same',
        'rich text',
        '東京',
        '',
        '',
        'last',
      ]);
    });

    test('in place, rich or not', () {
      final sheet = readXlsx(
        rawXlsx(
          cells:
              '<row r="1">${inline('A1', 'PN &amp; 1')}'
              '<c r="B1" t="inlineStr"><is><r><t>PN</t></r><r><t>-1</t></r>'
              '</is></c>'
              '<c r="C1" t="inlineStr"><is><t><![CDATA[<raw>]]></t></is></c>'
              '<c r="D1" t="inlineStr"><is><t>a_x000D_\nb</t></is></c>'
              // A part number keeps its zeros: it was typed as text.
              '${inline('E1', '0050')}<c r="F1" t="str"><v>0051</v></c></row>',
        ),
      ).single;
      expect(cellsOf(sheet).single, [
        'PN & 1',
        'PN-1',
        '<raw>',
        'a\nb',
        '0050',
        '0051',
      ]);
    });
  });

  group('reading where a cell is', () {
    test('gaps are blank cells and blank rows', () {
      final sheet = readXlsx(
        rawXlsx(
          cells:
              '<row r="2">${inline('B2', 'x')}<c r="C2"/>${inline('D2', 'y')}'
              '</row><row r="4"><c r="A4"><v>1</v></c></row><row r="9"/>',
        ),
      ).single;
      expect(cellsOf(sheet), [
        <Object?>[],
        [null, 'x', null, 'y'],
        <Object?>[],
        [1],
      ]);
    });

    test('a cell that does not say is the next one', () {
      final sheet = readXlsx(
        rawXlsx(
          cells:
              '<row><c><v>1</v></c><c/><c><v>3</v></c></row>'
              '<row><c><v>4</v></c></row>'
              '<row r="5"><c r="C5"><v>5</v></c><c><v>6</v></c></row>'
              // Nor does one that says where no cell is.
              '<row r="0"><c r="?"><v>7</v></c></row>',
        ),
      ).single;
      expect(cellsOf(sheet), [
        [1, null, 3],
        [4],
        <Object?>[],
        <Object?>[],
        [null, null, 5, 6],
        [7],
      ]);
    });

    test('a column past Z', () {
      final sheet = readXlsx(
        rawXlsx(cells: '<row r="1"><c r="AB1"><v>1</v></c></row>'),
      ).single;
      expect(cellsOf(sheet).single, [...List<Object?>.filled(27, null), 1]);
    });

    test('a merged range holds its first cell only', () {
      final sheet = readXlsx(
        rawXlsx(
          sheets: {
            'S':
                '<sheetData>'
                '<row r="1">${inline('A1', 'before')}</row>'
                '<row r="2">${inline('A2', 'x')}${inline('B2', 'kept')}'
                '${inline('C2', 'under')}${inline('D2', 'after')}</row>'
                '<row r="3">${inline('B3', 'under')}</row>'
                '<row r="4">${inline('B4', 'below')}</row></sheetData>'
                '<mergeCells><mergeCell ref="B2:C3"/><mergeCell/></mergeCells>',
          },
        ),
      ).single;
      expect(cellsOf(sheet), [
        ['before'],
        ['x', 'kept', null, 'after'],
        [null, null],
        [null, 'below'],
      ]);
    });
  });

  group('reading a number', () {
    /// One cell per format code, holding [value].
    List<XlsxValue?> formatted(
      String value,
      List<String> codes, {
      String settings = '',
    }) => readXlsx(
      rawXlsx(
        workbookSettings: settings,
        styles:
            '<numFmts>${[for (final (i, code) in codes.indexed) '<numFmt numFmtId="${164 + i}" formatCode="$code"/>'].join()}'
            '</numFmts>'
            // Styles of styles, which are a list of their own.
            '<cellStyleXfs><xf numFmtId="14"/><xf numFmtId="14"/></cellStyleXfs>'
            '<cellXfs>${[for (final (i, _) in codes.indexed) '<xf numFmtId="${164 + i}"/>'].join()}</cellXfs>',
        cells:
            '<row r="1">${[for (final (i, _) in codes.indexed) '<c s="$i"><v>$value</v></c>'].join()}</row>',
      ),
    ).single.rows.single;

    test('is a date when its format shows one', () {
      final cells = formatted('46237.25', [
        'dd/mm/yyyy',
        // LibreOffice's capitals, and Excel's locale tag.
        'DD/MM/YYYY',
        '[\$-409]d\\-mmm\\-yy;@',
        'mmm',
        'yyyy',
        'h:mm',
        'ss',
      ]);
      for (final cell in cells) {
        expect(plain(cell), DateTime.utc(2026, 8, 3, 6), reason: cell!.format);
      }
    });

    test('is not a date for a letter the format quotes', () {
      final cells = formatted('46237.25', [
        '0.0 &quot;days&quot;',
        '0\\d',
        '[Red]0.00;[RED]-0.00',
        '[\$USD] 0.00',
        '_d0*s',
        '0.00E+00',
        'General',
      ]);
      for (final cell in cells) {
        expect(plain(cell), 46237.25, reason: cell!.format);
      }
    });

    test('is a duration under a day, or past one in hours', () {
      Object? shown(String value, String format) =>
          plain(formatted(value, [format]).single);
      expect(
        shown('0.3125', 'hh:mm:ss'),
        const Duration(hours: 7, minutes: 30),
      );
      expect(shown('0', 'dd/mm/yyyy'), Duration.zero);
      expect(shown('1', 'dd/mm/yyyy'), DateTime.utc(1899, 12, 31));
      // Fifteen digits, which is all a spreadsheet writes of 7:40 and 55:00.
      expect(
        shown('0.319444444444444', 'h:mm'),
        const Duration(hours: 7, minutes: 40),
      );
      for (final format in ['[h]:mm:ss', '[HH]:mm', '[mm]:ss', '[s]']) {
        expect(
          shown('2.29166666666667', format),
          const Duration(hours: 55),
          reason: format,
        );
      }
    });

    test('that no date can hold is still a number', () {
      Object? shown(String value) =>
          plain(formatted(value, ['dd/mm/yyyy']).single);
      expect(shown('-1'), -1);
      expect(shown('2958466'), 2958466);
      expect(shown('2958465'), DateTime.utc(9999, 12, 31));
      expect(shown('1E300'), 1e300);
    });

    test('counts from 1904 when the workbook says so', () {
      for (final spelled in ['1', 'true']) {
        final cells = formatted('44775', [
          'dd/mm/yyyy',
        ], settings: '<workbookPr date1904="$spelled"/>');
        expect(plain(cells.single), DateTime.utc(2026, 8, 3));
      }
      final not = formatted('46237', [
        'dd/mm/yyyy',
      ], settings: '<workbookPr date1904="0"/>');
      expect(plain(not.single), DateTime.utc(2026, 8, 3));
    });

    test('is shown by a format that has an id and no code', () {
      final ids = [14, 15, 16, 17, 18, 19, 20, 21, 22, 45, 47];
      final numbers = [0, 1, 2, 3, 9, 49];
      final sheet = readXlsx(
        rawXlsx(
          styles:
              '<cellXfs>${[
                for (final id in [...ids, ...numbers, 46]) '<xf numFmtId="$id"/>',
              ].join()}</cellXfs>',
          cells:
              '<row>${[for (var i = 0; i < 18; i++) '<c s="$i"><v>46237</v></c>'].join()}</row>',
        ),
      ).single;
      expect(cellsOf(sheet).single, [
        for (final _ in ids) DateTime.utc(2026, 8, 3),
        for (final _ in numbers) 46237,
        const Duration(days: 46237),
      ]);
    });

    test('has no format when its style is not there', () {
      final sheet = readXlsx(
        rawXlsx(
          parts: {'xl/styles.xml': null},
          cells: '<row><c s="7"><v>5</v></c><c s="-1"><v>6</v></c></row>',
        ),
      ).single;
      expect(cellsOf(sheet).single, [5, 6]);
    });

    test('spelled any way, or not one at all', () {
      final sheet = readXlsx(
        rawXlsx(
          cells:
              '<row>${[
                for (final v in ['3.0', '1.5E3', '-7', '12345678901234567890', 'abc']) '<c><v>$v</v></c>',
              ].join()}</row>',
        ),
      ).single;
      expect(cellsOf(sheet).single, [
        3.0,
        1500.0,
        -7,
        12345678901234567890.0,
        'abc',
      ]);
    });
  });

  test('a formula is what it last came to', () {
    final sheet = readXlsx(
      rawXlsx(
        styles: '<cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs>',
        cells:
            '<row><c><f>B1*2</f><v>8</v></c>'
            '<c s="1"><f>TODAY()</f><v>46237</v></c>'
            '<c t="str"><f>A1&amp;"x"</f><v>8x</v></c>'
            '<c t="str"><f>IF(1,"")</f><v></v></c>'
            '<c t="e"><f>1/0</f><v>#DIV/0!</v></c>'
            '<c t="b"><f>TRUE()</f><v>1</v></c>'
            // Never calculated, which is how a script leaves one.
            '<c><f>B1*3</f><v/></c><c><f>B1*4</f></c>'
            '<c><v>9</v></c></row>',
      ),
    ).single;
    expect(cellsOf(sheet).single, [
      8,
      DateTime.utc(2026, 8, 3),
      '8x',
      '',
      '#DIV/0!',
      true,
      'B1*3',
      'B1*4',
      9,
    ]);
  });

  test('booleans, and dates written out', () {
    final sheet = readXlsx(
      rawXlsx(
        cells:
            '<row><c t="b"><v>1</v></c><c t="b"><v>0</v></c>'
            '<c t="d"><v>2026-08-03T07:30:00</v></c>'
            '<c t="d"><v>soon</v></c></row>',
      ),
    ).single;
    expect(cellsOf(sheet).single, [
      true,
      false,
      DateTime(2026, 8, 3, 7, 30),
      'soon',
    ]);
  });

  group('finding the sheets', () {
    const rel =
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

    test('in tab order, whatever the files are called', () {
      final sheets = readXlsx(
        rawXlsx(
          sheets: {
            'Third': '<sheetData><row>${inline('A1', 'b')}</row></sheetData>',
            'First': '<sheetData><row>${inline('A1', 'a')}</row></sheetData>',
          },
          parts: {
            'xl/_rels/workbook.xml.rels':
                '<Relationships>'
                '<Relationship Id="tab1" Type="$rel/worksheet" '
                'Target="worksheets/sheet2.xml"/>'
                // From the root of the package, which is how openpyxl says it.
                '<Relationship Id="tab2" Type="$rel/worksheet" '
                'Target="/xl/worksheets/SHEET1.xml"/></Relationships>',
          },
        ),
      );
      expect([for (final sheet in sheets) sheet.name], ['Third', 'First']);
      expect(
        [for (final sheet in sheets) cellsOf(sheet).single.single],
        ['a', 'b'],
      );
    });

    group('by a path with dots in it', () {
      /// A workbook whose only sheet, or whose workbook part, is at [target].
      Uint8List pointing({
        String sheet = 'worksheets/sheet1.xml',
        String workbook = 'xl/workbook.xml',
        Map<String, String> parts = const {},
      }) => rawXlsx(
        cells: '<row>${inline('A1', 'found')}</row>',
        parts: {
          '_rels/.rels':
              '<Relationships><Relationship Id="a" Type="$rel/officeDocument" '
              'Target="$workbook"/></Relationships>',
          'xl/_rels/workbook.xml.rels':
              '<Relationships><Relationship Id="tab1" Type="$rel/worksheet" '
              'Target="$sheet"/></Relationships>',
          ...parts,
        },
      );

      test('from the folder of the part, or from the root', () {
        for (final target in [
          './worksheets/sheet1.xml',
          '../xl/worksheets/sheet1.xml',
          'worksheets/.././worksheets/sheet1.xml',
          '/xl/./worksheets/../worksheets/sheet1.xml',
        ]) {
          final sheet = readXlsx(pointing(sheet: target)).single;
          expect(cellsOf(sheet).single, ['found'], reason: target);
        }
        for (final target in [
          './xl/workbook.xml',
          'other/../xl/workbook.xml',
        ]) {
          final sheet = readXlsx(pointing(workbook: target)).single;
          expect(cellsOf(sheet).single, ['found'], reason: target);
        }
      });

      test('and never from above the root', () {
        // The root is as far up as it goes, as in any other URL.
        final sheet = readXlsx(
          pointing(sheet: '../../../xl/worksheets/sheet1.xml'),
        ).single;
        expect(cellsOf(sheet).single, ['found']);

        // So a part that claims to be up there is one nothing can point at.
        expect(
          () => readXlsx(
            pointing(
              sheet: '../../outside.xml',
              parts: {'../outside.xml': '<worksheet/>'},
            ),
          ),
          throwsA(
            isA<XlsxException>().having(
              (e) => e.problem,
              'problem',
              XlsxProblem.damaged,
            ),
          ),
        );
      });
    });

    test('a chart in a tab of its own is not one', () {
      final sheets = readXlsx(
        rawXlsx(
          sheets: {'Chart': '', 'S': '<sheetData/>'},
          parts: {
            'xl/_rels/workbook.xml.rels':
                '<Relationships><Relationship Id="tab1" '
                'Type="$rel/chartsheet" Target="chartsheets/sheet1.xml"/>'
                '<Relationship Id="tab2" Type="$rel/worksheet" '
                'Target="worksheets/sheet2.xml"/></Relationships>',
          },
        ),
      );
      expect(sheets.single.name, 'S');
      expect(sheets.single.rows, isEmpty);
    });

    test('with the workbook somewhere else, or nothing saying where', () {
      final moved = rawXlsx(
        parts: {
          '_rels/.rels':
              '<Relationships><Relationship Id="a" Type="$rel/officeDocument" '
              'Target="book.xml"/></Relationships>',
          'book.xml':
              '<workbook xmlns:r="$rel"><sheets>'
              '<sheet name="Moved" r:id="x"/></sheets></workbook>',
          '_rels/book.xml.rels':
              '<Relationships><Relationship Id="x" Type="$rel/worksheet" '
              'Target="xl/worksheets/sheet1.xml"/></Relationships>',
        },
      );
      expect(readXlsx(moved).single.name, 'Moved');
      expect(readXlsx(rawXlsx(parts: {'_rels/.rels': null})).single.name, 'S');
    });

    test('under any prefix', () {
      final sheet = readXlsx(
        rawXlsx(
          parts: {
            'xl/worksheets/sheet1.xml':
                '<x:worksheet xmlns:x="urn:x"><x:sheetData><x:row r="1">'
                '<x:c r="A1"><x:v>5</x:v></x:c></x:row></x:sheetData>'
                '</x:worksheet>',
          },
        ),
      ).single;
      expect(cellsOf(sheet).single, [5]);
    });
  });

  group('a file that cannot be read says why', () {
    Matcher fails(XlsxProblem problem) => throwsA(
      isA<XlsxException>().having((e) => e.problem, 'problem', problem),
    );

    test('not a workbook', () {
      for (final bytes in [
        <int>[],
        [0x50, 0x4B],
        'Part;Qty\nPN1;2'.codeUnits,
        'PQ not a zip'.codeUnits,
        // An old .xls, or an .xlsx with a password on it.
        [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1],
      ]) {
        expect(
          () => readXlsx(Uint8List.fromList(bytes)),
          fails(XlsxProblem.notAWorkbook),
        );
      }
      expect(
        () => readXlsx(rawXlsx(parts: {'xl/workbook.xml': null})),
        fails(XlsxProblem.notAWorkbook),
      );
    });

    test('damaged', () {
      final whole = rawXlsx(cells: '<row>${inline('A1', 'x' * 200)}</row>');
      expect(readXlsx(whole).single.rows, hasLength(1));
      expect(
        () => readXlsx(whole.sublist(0, whole.length ~/ 2)),
        fails(XlsxProblem.damaged),
      );

      for (final damaged in [
        rawXlsx(parts: {'xl/worksheets/sheet1.xml': null}),
        rawXlsx(cells: '<row><c><v>1</v>'),
        rawXlsx(cells: '<row><c t="s"><v>1</v></c></row>', strings: '<si/>'),
        rawXlsx(cells: '<row r="1048577"><c><v>1</v></c></row>'),
        rawXlsx(cells: '<row r="1"><c r="XFE1"><v>1</v></c></row>'),
        rawXlsx(parts: {'xl/_rels/workbook.xml.rels': '<Relationships/>'}),
      ]) {
        expect(() => readXlsx(damaged), fails(XlsxProblem.damaged));
      }
    });

    test('a flipped bit, not a different number', () {
      // Stored rather than packed, so the digit can be reached and the file
      // still unpacks: only the checksum knows.
      final archive = Archive();
      for (final file in ZipDecoder().decodeBytes(
        rawXlsx(cells: '<row><c><v>123456</v></c></row>'),
      )) {
        archive.addFile(
          ArchiveFile.noCompress(file.name, file.size, file.content),
        );
      }
      final bytes = ZipEncoder().encodeBytes(archive);
      expect(cellsOf(readXlsx(bytes).single).single, [123456]);

      final at = String.fromCharCodes(bytes).indexOf('123456');
      bytes[at] = '9'.codeUnitAt(0);
      expect(() => readXlsx(bytes), fails(XlsxProblem.damaged));
    });

    test('too large, before it is unpacked or padded', () {
      final spaces = rawXlsx(
        sheets: {'S': '<sheetData>${' ' * 100000}</sheetData>'},
      );
      expect(spaces.length, lessThan(5000));
      final unpacked = [
        for (final file in ZipDecoder().decodeBytes(spaces)) file.size,
      ].reduce((a, b) => a + b);
      expect(unpacked, greaterThan(100000));
      expect(
        () => readXlsx(spaces, maxUnpackedBytes: unpacked - 1),
        fails(XlsxProblem.tooLarge),
      );
      expect(readXlsx(spaces, maxUnpackedBytes: unpacked), hasLength(1));

      final wide = rawXlsx(
        cells:
            '<row r="1"><c r="E1"><v>1</v></c></row>'
            '<row r="2"><c r="E2"><v>1</v></c></row>',
      );
      expect(() => readXlsx(wide, maxCells: 9), fails(XlsxProblem.tooLarge));
      expect(readXlsx(wide, maxCells: 10), hasLength(1));
    });
  });

  test('a blank cell at the far corner costs nothing', () {
    final sheet = readXlsx(
      rawXlsx(
        cells:
            '<row r="1"><c r="A1"><v>1</v></c></row>'
            '<row r="1048576"><c r="XFD1048576" s="0"/></row>',
      ),
    ).single;
    expect(sheet.rows, hasLength(1));
  });
}
