/// An `.xlsx` workbook as typed cells, and the writer for one (DESIGN.md §13.1).
///
/// In the repo because the need is small: the app writes one kind of sheet and
/// reads the text out of others ([readXlsx]). No feature code knows what is
/// inside the package; it hands over cells and gets cells back.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;

/// One sheet. Rows are ragged: a short row is short, and null is a blank cell.
class XlsxSheet {
  const XlsxSheet(this.name, this.rows);

  final String name;
  final List<List<XlsxValue?>> rows;
}

/// What a cell holds, and the number format it is shown in.
sealed class XlsxValue {
  const XlsxValue(this.format);

  /// As a spreadsheet spells it: `dd/mm/yyyy`, `0.00`.
  final String format;
}

final class XlsxText extends XlsxValue {
  const XlsxText(this.text, {String format = 'General'}) : super(format);
  final String text;
}

final class XlsxNumber extends XlsxValue {
  const XlsxNumber(this.value, {String format = 'General'}) : super(format);
  final num value;
}

final class XlsxBool extends XlsxValue {
  const XlsxBool(this.value, {String format = 'General'}) : super(format);
  final bool value;
}

/// A moment. A spreadsheet has no time zone, so only the clock reading of
/// [value] counts, never its offset.
final class XlsxDate extends XlsxValue {
  const XlsxDate(this.value, {required String format}) : super(format);
  final DateTime value;
}

/// A time of day or a duration: a spreadsheet cannot tell them apart either.
final class XlsxDuration extends XlsxValue {
  const XlsxDuration(this.value, {required String format}) : super(format);
  final Duration value;
}

/// Day 0 of the 1900 date system. A spreadsheet date is days after this.
final xlsxEpoch = DateTime.utc(1899, 12, 30);

const _header = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _relationships =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _packageRelationships =
    'http://schemas.openxmlformats.org/package/2006/relationships';
const _contentTypes =
    'http://schemas.openxmlformats.org/package/2006/content-types';
const _spreadsheetType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml';

/// The number formats that have an id of their own. Any other is written out
/// in the styles part, where ids start at 164.
const _standardFormatIds = {'General': 0, '0': 1, '0.00': 2};

/// Packs [sheets] into the bytes of an `.xlsx`, in the order given, on a
/// background isolate.
///
/// Sheet names have to be ones a spreadsheet accepts and unique; the caller
/// knows what to shorten them to, and this does not.
Future<Uint8List> writeXlsxInBackground(List<XlsxSheet> sheets) =>
    compute(writeXlsx, sheets);

/// [writeXlsxInBackground] on the isolate that calls it. The app never does.
@visibleForTesting
Uint8List writeXlsx(List<XlsxSheet> sheets) {
  // Text goes in once and is pointed at, which is how every spreadsheet writes
  // it and what the least capable reader on the other side expects.
  final strings = <String, int>{};
  var stringCount = 0;
  final formats = <String>[];

  String cell(XlsxValue value, String reference) {
    var style = formats.indexOf(value.format);
    if (style < 0) {
      style = formats.length;
      formats.add(value.format);
    }
    // Style 0 is the empty sheet's own.
    final start = '<c r="$reference" s="${style + 1}"';
    switch (value) {
      case XlsxText(:final text):
        stringCount++;
        final index = strings.putIfAbsent(text, () => strings.length);
        return '$start t="s"><v>$index</v></c>';
      case XlsxNumber(:final value):
        return '$start><v>$value</v></c>';
      case XlsxBool(:final value):
        return '$start t="b"><v>${value ? 1 : 0}</v></c>';
      case XlsxDate(:final value):
        final days = _days(_clockReading(value).difference(xlsxEpoch));
        return '$start><v>$days</v></c>';
      case XlsxDuration(:final value):
        return '$start><v>${_days(value)}</v></c>';
    }
  }

  String sheet(XlsxSheet sheet) {
    final xml = StringBuffer(
      '$_header<worksheet xmlns="$_main">'
      '<sheetViews><sheetView workbookViewId="0"/></sheetViews><sheetData>',
    );
    for (final (rowIndex, row) in sheet.rows.indexed) {
      xml.write('<row r="${rowIndex + 1}">');
      for (final (columnIndex, value) in row.indexed) {
        if (value == null) continue;
        xml.write(cell(value, '${_columnName(columnIndex)}${rowIndex + 1}'));
      }
      xml.write('</row>');
    }
    xml.write(
      '</sheetData><pageMargins left="0.7" right="0.7" top="0.75" '
      'bottom="0.75" header="0.3" footer="0.3"/></worksheet>',
    );
    return '$xml';
  }

  final sheetParts = [for (final each in sheets) sheet(each)];

  final archive = Archive();
  void add(String name, String content) =>
      archive.addFile(ArchiveFile.string(name, content));

  add('[Content_Types].xml', _contentTypesPart(sheets.length));
  add(
    '_rels/.rels',
    '$_header<Relationships xmlns="$_packageRelationships">'
        '<Relationship Id="rId1" Type="$_relationships/officeDocument" '
        'Target="xl/workbook.xml"/></Relationships>',
  );
  add('xl/workbook.xml', _workbookPart(sheets));
  add('xl/_rels/workbook.xml.rels', _workbookRelationships(sheets.length));
  add('xl/styles.xml', _stylesPart(formats));
  final items = [
    for (final text in strings.keys)
      '<si><t xml:space="preserve">${_escape(text)}</t></si>',
  ];
  add(
    'xl/sharedStrings.xml',
    '$_header<sst xmlns="$_main" count="$stringCount" '
        'uniqueCount="${strings.length}">${items.join()}</sst>',
  );
  for (final (index, part) in sheetParts.indexed) {
    add('xl/worksheets/sheet${index + 1}.xml', part);
  }
  return ZipEncoder().encodeBytes(archive);
}

String _contentTypesPart(int sheetCount) {
  String override(String part, String type) =>
      '<Override PartName="/xl/$part.xml" '
      'ContentType="$_spreadsheetType.$type+xml"/>';
  final sheets = [
    for (var i = 1; i <= sheetCount; i++)
      override('worksheets/sheet$i', 'worksheet'),
  ];
  return '$_header<Types xmlns="$_contentTypes">'
      '<Default Extension="rels" ContentType='
      '"application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '${override('workbook', 'sheet.main')}'
      '${override('styles', 'styles')}'
      '${override('sharedStrings', 'sharedStrings')}'
      '${sheets.join()}</Types>';
}

String _workbookPart(List<XlsxSheet> sheets) {
  final tabs = [
    for (final (i, sheet) in sheets.indexed)
      '<sheet name="${_escape(sheet.name)}" sheetId="${i + 1}" '
          'r:id="rId${i + 1}"/>',
  ];
  return '$_header<workbook xmlns="$_main" xmlns:r="$_relationships">'
      '<sheets>${tabs.join()}</sheets></workbook>';
}

String _workbookRelationships(int sheetCount) {
  String relationship(int id, String type, String target) =>
      '<Relationship Id="rId$id" Type="$_relationships/$type" '
      'Target="$target.xml"/>';
  final sheets = [
    for (var i = 1; i <= sheetCount; i++)
      relationship(i, 'worksheet', 'worksheets/sheet$i'),
  ];
  return '$_header<Relationships xmlns="$_packageRelationships">'
      '${sheets.join()}'
      '${relationship(sheetCount + 1, 'styles', 'styles')}'
      '${relationship(sheetCount + 2, 'sharedStrings', 'sharedStrings')}'
      '</Relationships>';
}

/// Style 0, then one style per format in use.
///
/// Font 0 is the sheet's, and what the default column width is measured in.
/// Cells use font 1, which names nothing and so takes the spreadsheet's own.
String _stylesPart(List<String> formats) {
  final custom = [
    for (final format in formats)
      if (!_standardFormatIds.containsKey(format)) format,
  ];
  int idOf(String format) =>
      _standardFormatIds[format] ?? 164 + custom.indexOf(format);
  final numberFormats = [
    for (final format in custom)
      '<numFmt numFmtId="${idOf(format)}" formatCode="${_escape(format)}"/>',
  ];
  final styles = [
    for (final format in formats)
      '<xf numFmtId="${idOf(format)}" fontId="1" fillId="0" borderId="0" '
          'xfId="0"/>',
  ];

  return '$_header<styleSheet xmlns="$_main">'
      // An empty list is not allowed, so without a custom format it is absent.
      '${custom.isEmpty ? '' : '<numFmts count="${custom.length}">'
                '${numberFormats.join()}</numFmts>'}'
      '<fonts count="2"><font><sz val="10"/><color rgb="FF000000"/>'
      '<name val="Arial"/></font><font/></fonts>'
      '<fills count="2"><fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill></fills>'
      '<borders count="1"><border/></borders>'
      '<cellStyleXfs count="1">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="${formats.length + 1}">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '${styles.join()}</cellXfs><cellStyles count="1">'
      '<cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';
}

DateTime _clockReading(DateTime value) => DateTime.utc(
  value.year,
  value.month,
  value.day,
  value.hour,
  value.minute,
  value.second,
  value.millisecond,
);

double _days(Duration value) =>
    value.inMilliseconds / Duration.millisecondsPerDay;

/// `A`, `Z`, `AA`: the letters of a zero-based column.
String _columnName(int index) => index < 26
    ? String.fromCharCode(65 + index)
    : '${_columnName(index ~/ 26 - 1)}${_columnName(index % 26)}';

/// A control character is illegal in XML however it is written, so a
/// spreadsheet spells it `_x0001_`. The same spelling typed by a person has its
/// underscore escaped, or it would come back as the character it names.
String _escape(
  String text,
) => const HtmlEscape(HtmlEscapeMode.attribute).convert(
  text.replaceAllMapped(
    RegExp(r'_(?=x[0-9A-Fa-f]{4}_)|[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'),
    (match) =>
        '_x${match[0]!.codeUnitAt(0).toRadixString(16).toUpperCase().padLeft(4, '0')}_',
  ),
);
