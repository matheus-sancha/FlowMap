/// Reading the cells out of an `.xlsx` someone else's program wrote.
///
/// Excel, LibreOffice and Google Sheets spell the same sheet differently, and
/// other writers leave out what the format calls optional. So a part is found
/// by its relationship rather than by its usual name, an element by its local
/// name, and a cell by its position when it does not say where it is.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import 'xlsx.dart';

enum XlsxProblem {
  /// Not this format at all: an old `.xls`, a password, a renamed text file.
  notAWorkbook,

  /// A workbook, but one that does not read to the end.
  damaged,

  /// More than [readXlsx] is willing to hold in memory.
  tooLarge,
}

class XlsxException implements Exception {
  const XlsxException(this.problem, this.detail);

  final XlsxProblem problem;

  /// For the log. What the user is told comes from [problem].
  final String detail;

  @override
  String toString() => 'XlsxException(${problem.name}): $detail';
}

/// How much a workbook may unpack to. A zip can hold a thousand times its own
/// size, so this is checked before anything is unpacked. A sheet of 100,000
/// rows by 15 columns is about 70 MB and takes some eight seconds to read.
const xlsxMaxUnpackedBytes = 100 * 1024 * 1024;

/// How many cells a workbook may have, counting the blanks to the left of a
/// filled one: the rows are lists, so a lone cell in column XFD costs 16,384.
const xlsxMaxCells = 5000000;

/// Excel's own limits. A reference past them is not a cell.
const _maxRows = 1048576;
const _maxColumns = 16384;

/// Reads every worksheet, in tab order, hidden ones included.
///
/// Throws [XlsxException] and nothing else.
List<XlsxSheet> readXlsx(
  Uint8List bytes, {
  int maxUnpackedBytes = xlsxMaxUnpackedBytes,
  int maxCells = xlsxMaxCells,
}) {
  // `PK`, which every zip starts with.
  if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
    throw const XlsxException(XlsxProblem.notAWorkbook, 'not a zip');
  }
  try {
    return _Workbook(bytes, maxUnpackedBytes, maxCells).read();
  } on XlsxException {
    rethrow;
  } on Object catch (error) {
    // The zip and XML packages throw what they like on bad input, and all of
    // it means the same thing here.
    throw XlsxException(XlsxProblem.damaged, '$error');
  }
}

class _Workbook {
  _Workbook(Uint8List bytes, this._bytesLeft, this._cellsLeft)
    // Verified, so that a flipped bit is an error and not a different number.
    : _parts = {
        for (final file in ZipDecoder().decodeBytes(bytes, verify: true))
          file.name.toLowerCase(): file,
      };

  final Map<String, ArchiveFile> _parts;
  int _bytesLeft;
  int _cellsLeft;

  late final List<String> _strings;
  late final List<_Format> _formats;
  late final DateTime _epoch;

  List<XlsxSheet> read() {
    final workbookName =
        _relationships('').values
            .where((r) => r.type == 'officeDocument')
            .map((r) => r.target)
            .firstOrNull ??
        'xl/workbook.xml';
    final workbookText = _text(workbookName);
    if (workbookText == null) {
      throw const XlsxException(XlsxProblem.notAWorkbook, 'no workbook part');
    }
    final workbook = XmlDocument.parse(workbookText);
    final relationships = _relationships(workbookName);
    String? part(String type) => relationships.values
        .where((r) => r.type == type)
        .map((r) => _text(r.target))
        .firstOrNull;

    final settings = workbook.descendantElements
        .where((e) => e.localName == 'workbookPr')
        .firstOrNull;
    _epoch = _isTrue(settings?.getAttribute('date1904'))
        ? DateTime.utc(1904)
        : xlsxEpoch;
    _strings = _readStrings(part('sharedStrings'));
    _formats = _readFormats(part('styles'));

    final sheets = <XlsxSheet>[];
    for (final tab in workbook.descendantElements) {
      if (tab.localName != 'sheet') continue;
      final relationship =
          relationships[tab.getAttribute('id', namespaceUri: '*')];
      // A chart can have a tab of its own, with no cells in it.
      if (relationship != null && relationship.type != 'worksheet') continue;
      final text = relationship == null ? null : _text(relationship.target);
      final name = tab.getAttribute('name') ?? '';
      if (text == null) {
        throw XlsxException(XlsxProblem.damaged, 'sheet "$name" is missing');
      }
      sheets.add(XlsxSheet(name, _readSheet(text)));
    }
    return sheets;
  }

  /// The part called [name], or null when the package has none.
  String? _text(String name) {
    final file = _parts[name.toLowerCase()];
    if (file == null) return null;
    // The size the zip declares, which it is then held to while unpacking.
    _bytesLeft -= file.size;
    if (_bytesLeft < 0) {
      throw XlsxException(XlsxProblem.tooLarge, '$name is ${file.size} bytes');
    }
    return utf8.decode(file.content);
  }

  /// What [part] points at, by id. The package itself is the part called ''.
  Map<String, ({String type, String target})> _relationships(String part) {
    final slash = part.lastIndexOf('/') + 1;
    final folder = part.substring(0, slash);
    final text = _text('${folder}_rels/${part.substring(slash)}.rels');
    if (text == null) return const {};
    return {
      for (final each in XmlDocument.parse(text).descendantElements)
        if (each.localName == 'Relationship')
          each.getAttribute('Id') ?? '': (
            // The last word of it: the rest is a namespace, and the strict
            // variant of the format has another one.
            type: (each.getAttribute('Type') ?? '').split('/').last,
            target: _partName(folder, each.getAttribute('Target') ?? ''),
          ),
    };
  }

  /// A target is relative to the part's folder, or from the root with a slash.
  /// `..` stops at the root, so it names a part of this package or nothing.
  static String _partName(String folder, String target) {
    final path = target.startsWith('/')
        ? target.substring(1)
        : '$folder$target';
    final steps = <String>[];
    for (final step in path.split('/')) {
      if (step == '..') {
        if (steps.isNotEmpty) steps.removeLast();
      } else if (step != '.') {
        steps.add(step);
      }
    }
    return steps.join('/');
  }

  static List<String> _readStrings(String? xml) {
    final strings = <String>[];
    if (xml == null) return strings;
    final text = _TextRuns();
    for (final event in parseEvents(xml, validateNesting: true)) {
      text.add(event);
      if (_closes(event, 'si')) strings.add(text.take());
    }
    return strings;
  }

  /// The number format of each cell style, by its index.
  static List<_Format> _readFormats(String? xml) {
    if (xml == null) return const [];
    final styles = XmlDocument.parse(xml);
    final codes = {
      for (final MapEntry(:key, :value) in _standardFormats.entries)
        key: _Format.of(value),
      for (final each in styles.descendantElements)
        if (each.localName == 'numFmt')
          each.getAttribute('numFmtId'): _Format.of(
            each.getAttribute('formatCode') ?? '',
          ),
    };
    return [
      for (final list in styles.descendantElements)
        if (list.localName == 'cellXfs')
          for (final style in list.childElements)
            codes[style.getAttribute('numFmtId')] ?? _general,
    ];
  }

  List<List<XlsxValue?>> _readSheet(String xml) {
    final rows = <int, List<XlsxValue?>>{};
    var rowIndex = -1;
    var columnIndex = -1;
    XmlStartElementEvent? cell;
    final text = _TextRuns();
    var value = '';
    var formula = '';

    for (final event in parseEvents(xml, validateNesting: true)) {
      text.add(event);
      if (event is XmlStartElementEvent) {
        switch (event.localName) {
          case 'row':
            rowIndex = _rowOf(event.getAttribute('r')) ?? rowIndex + 1;
            columnIndex = -1;
          case 'c':
            columnIndex = _columnOf(event.getAttribute('r')) ?? columnIndex + 1;
            cell = event;
            value = formula = '';
          case 'mergeCell':
            _clearMerged(rows, event.getAttribute('ref') ?? '');
        }
      }
      if (_closes(event, 'v')) value = text.take();
      if (_closes(event, 'f')) formula = text.take();
      if (_closes(event, 'is')) value = text.take();
      if (!_closes(event, 'c') || cell == null) continue;

      final read = _valueOf(cell, value, formula);
      if (read == null) continue;
      if (rowIndex >= _maxRows || columnIndex >= _maxColumns) {
        throw const XlsxException(XlsxProblem.damaged, 'a cell off the sheet');
      }
      final row = rows[rowIndex] ??= [];
      while (row.length <= columnIndex) {
        if (--_cellsLeft < 0) {
          throw const XlsxException(XlsxProblem.tooLarge, 'too many cells');
        }
        row.add(null);
      }
      row[columnIndex] = read;
    }

    final last = rows.keys.fold(-1, (a, b) => a > b ? a : b);
    return [for (var i = 0; i <= last; i++) rows[i] ?? const []];
  }

  XlsxValue? _valueOf(XmlStartElementEvent cell, String value, String formula) {
    final style = int.tryParse(cell.getAttribute('s') ?? '') ?? 0;
    final shownIn = style >= 0 && style < _formats.length
        ? _formats[style]
        : _general;
    final format = shownIn.code;
    switch (cell.getAttribute('t')) {
      case 's':
        final index = int.parse(value);
        return XlsxText(_strings[index], format: format);
      case 'inlineStr' || 'str':
        return XlsxText(value, format: format);
      case 'b':
        return XlsxBool(_isTrue(value), format: format);
      case 'd':
        final date = DateTime.tryParse(value);
        return date == null
            ? XlsxText(value, format: format)
            : XlsxDate(date, format: format);
    }
    // A formula nothing has calculated yet. Its text is not a number, so it
    // is seen; a blank would pass for a value somebody left out.
    if (value.isEmpty) {
      return formula.isEmpty ? null : XlsxText(formula, format: format);
    }
    // An error is not a number either, and is read as its text: `#N/A`.
    final number = num.tryParse(value);
    if (number == null) return XlsxText(value, format: format);
    return _dateOrDuration(number, shownIn) ??
        XlsxNumber(number, format: format);
  }

  /// [days] as what [format] shows it as, or null when that is a number.
  XlsxValue? _dateOrDuration(num days, _Format format) {
    // Past the year 9999 a spreadsheet shows `####`, and so does a date before
    // its first day.
    if (!format.isDate || days < 0 || days >= 2958466) return null;
    final time = Duration(
      milliseconds: (days * Duration.millisecondsPerDay).round(),
    );
    return days < 1 || format.isElapsed
        ? XlsxDuration(time, format: format.code)
        : XlsxDate(_epoch.add(time), format: format.code);
  }

  /// A merged range shows its first cell. What is left under the others is not
  /// on the screen of whoever sent the file.
  static void _clearMerged(Map<int, List<XlsxValue?>> rows, String range) {
    final corners = range.split(':');
    final top = _rowOf(corners.first);
    final left = _columnOf(corners.first);
    final bottom = _rowOf(corners.last);
    final right = _columnOf(corners.last);
    if (top == null || left == null || bottom == null || right == null) return;
    for (var y = top; y <= bottom && y < _maxRows; y++) {
      final row = rows[y] ?? const [];
      for (var x = left; x <= right && x < row.length; x++) {
        if (y != top || x != left) row[x] = null;
      }
    }
  }
}

/// A number format, and which kind of number it is for.
class _Format {
  const _Format(this.code, {this.isDate = false, this.isElapsed = false});

  factory _Format.of(String code) {
    final elapsed = RegExp(r'\[(h+|m+|s+)\]', caseSensitive: false);
    // What is quoted, escaped, padded or in brackets is not a part of a date,
    // so `[Red]` is not one for its `d`. Only `[h]` is.
    final bare = code
        .replaceAll(elapsed, 'h')
        .replaceAll(RegExp(r'"[^"]*"|\\.|[_*].|\[[^\]]*\]'), '');
    return _Format(
      code,
      isDate: bare.contains(RegExp('[ymdhs]', caseSensitive: false)),
      isElapsed: code.contains(elapsed),
    );
  }

  final String code;

  /// Shows a number of days as a date, a time or a duration.
  final bool isDate;

  /// Counts hours past 24, as `[h]:mm` does and `h:mm` does not.
  final bool isElapsed;
}

const _general = _Format('General');

/// The text inside `v`, `f` and `t`, whichever way it is cut up: rich text is
/// one `t` per run, and a run can be split again by a CDATA section.
class _TextRuns {
  final _buffer = StringBuffer();
  var _inText = false;
  var _inPhonetic = false;

  void add(XmlEvent event) {
    switch (event) {
      case XmlStartElementEvent(isSelfClosing: false):
        switch (event.localName) {
          case 'v' || 'f' || 't':
            _inText = true;
          // How to pronounce the text beside it, in a Japanese workbook.
          case 'rPh':
            _inPhonetic = true;
        }
      case XmlEndElementEvent():
        switch (event.localName) {
          case 'v' || 'f' || 't':
            _inText = false;
          case 'rPh':
            _inPhonetic = false;
        }
      case XmlTextEvent(:final value) || XmlCDATAEvent(:final value):
        if (_inText && !_inPhonetic) _buffer.write(value);
    }
  }

  String take() {
    // `_x000D_` is how a spreadsheet writes a character XML has no room for.
    final text = _buffer.toString().replaceAllMapped(
      RegExp('_x([0-9A-Fa-f]{4})_'),
      (match) => String.fromCharCode(int.parse(match[1]!, radix: 16)),
    );
    _buffer.clear();
    return text.replaceAll('\r\n', '\n');
  }
}

/// An empty element closes where it opens.
bool _closes(XmlEvent event, String name) => switch (event) {
  XmlEndElementEvent(:final localName) => localName == name,
  XmlStartElementEvent(:final localName, isSelfClosing: true) =>
    localName == name,
  _ => false,
};

bool _isTrue(String? value) => value == '1' || value == 'true';

/// The zero-based row of `B12`, or of a row's own `12`.
int? _rowOf(String? reference) {
  final digits = RegExp(r'\d+$').stringMatch(reference ?? '');
  final row = int.tryParse(digits ?? '');
  return row == null || row < 1 ? null : row - 1;
}

/// The zero-based column of `B12`.
int? _columnOf(String? reference) {
  final letters = RegExp('^[A-Z]+').stringMatch(reference ?? '');
  if (letters == null) return null;
  return letters.codeUnits.fold(0, (sum, c) => sum * 26 + c - 64) - 1;
}

/// The formats a style can name without spelling out: the ones [writeXlsx]
/// uses, and the ones that are dates. The rest are numbers, which is what a
/// format that is not found is taken for.
const _standardFormats = {
  '0': 'General',
  '1': '0',
  '2': '0.00',
  '14': 'mm-dd-yy',
  '15': 'd-mmm-yy',
  '16': 'd-mmm',
  '17': 'mmm-yy',
  '18': 'h:mm AM/PM',
  '19': 'h:mm:ss AM/PM',
  '20': 'h:mm',
  '21': 'h:mm:ss',
  '22': 'm/d/yy h:mm',
  '45': 'mm:ss',
  '46': '[h]:mm:ss',
  '47': 'mmss.0',
};
