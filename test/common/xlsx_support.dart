import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// An `.xlsx` spelled out part by part, for what no writer at hand produces.
///
/// [sheets] is each tab's name against the inside of its `worksheet`; [cells]
/// is the usual one-tab case. [parts] replaces a part, or removes it with null.
Uint8List rawXlsx({
  String cells = '',
  Map<String, String>? sheets,
  String? strings,
  String styles = '',
  String workbookSettings = '',
  Map<String, String?> parts = const {},
}) {
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const package =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  final tabs = sheets ?? {'S': '<sheetData>$cells</sheetData>'};
  final all = <String, String?>{
    '_rels/.rels':
        '<Relationships xmlns="$package"><Relationship Id="rId1" '
        'Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml':
        '<workbook xmlns="$main" xmlns:r="$rel">$workbookSettings<sheets>'
        '${[for (final (i, name) in tabs.keys.indexed) '<sheet name="$name" sheetId="${i + 1}" r:id="tab${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships xmlns="$package">'
        '<Relationship Id="s" Type="$rel/styles" Target="styles.xml"/>'
        '<Relationship Id="t" Type="$rel/sharedStrings" '
        'Target="sharedStrings.xml"/>'
        '${[for (var i = 1; i <= tabs.length; i++) '<Relationship Id="tab$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '</Relationships>',
    'xl/styles.xml': '<styleSheet xmlns="$main">$styles</styleSheet>',
    if (strings != null)
      'xl/sharedStrings.xml': '<sst xmlns="$main">$strings</sst>',
    for (final (i, body) in tabs.values.indexed)
      'xl/worksheets/sheet${i + 1}.xml':
          '<worksheet xmlns="$main">$body</worksheet>',
    ...parts,
  };
  final archive = Archive();
  for (final MapEntry(key: name, value: content) in all.entries) {
    if (content != null) archive.addFile(ArchiveFile.string(name, content));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// The text of one part of [bytes].
String xlsxPart(Uint8List bytes, String name) =>
    utf8.decode(ZipDecoder().decodeBytes(bytes).findFile(name)!.content);

/// A text cell the way Google Sheets and small writers put it: in place.
String inline(String reference, String text) =>
    '<c r="$reference" t="inlineStr"><is><t>$text</t></is></c>';
