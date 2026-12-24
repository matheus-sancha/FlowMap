/// Reading a `.xlsx` or `.csv` into rows of text (DESIGN.md §9).
///
/// In `data/` rather than `application/` because it is the boundary with the
/// outside world: everything above it works on `List<List<String>>` and never
/// learns what a workbook is.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, visibleForTesting;

import '../../../common/xlsx.dart';
import '../../../common/xlsx_reader.dart';

/// One sheet of a file, as text.
class ImportSheet {
  const ImportSheet({required this.name, required this.rows});

  final String name;

  /// Rows of cells, ragged: a short row is short, not padded. Callers read by
  /// index and treat a missing cell as blank.
  final List<List<String>> rows;

  bool get isEmpty => rows.isEmpty;
}

/// Thrown when a file cannot be read at all — as opposed to a row that cannot
/// be validated, which is the preview's business.
class ImportReadException implements Exception {
  const ImportReadException(this.problem, [this.detail = '']);
  final ImportReadProblem problem;

  /// For the log. What the user is told comes from [problem].
  final String detail;

  @override
  String toString() => 'ImportReadException(${problem.name}): $detail';
}

enum ImportReadProblem { unsupportedType, notAWorkbook, damaged, tooLarge }

/// Reads [bytes] according to [fileName]'s extension, on a background isolate:
/// a large workbook takes seconds (DESIGN.md §9.1).
///
/// An [ImportReadException] arrives as one, so the caller can say which way the
/// file was wrong.
Future<List<ImportSheet>> readImportFileInBackground(
  String fileName,
  Uint8List bytes,
) => compute(_readImportFile, (fileName, bytes));

List<ImportSheet> _readImportFile((String, Uint8List) file) =>
    readImportFile(file.$1, file.$2);

/// [readImportFileInBackground] on the isolate that calls it. The app never
/// does.
@visibleForTesting
List<ImportSheet> readImportFile(String fileName, Uint8List bytes) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.csv') || lower.endsWith('.txt')) {
    return [ImportSheet(name: fileName, rows: parseDelimited(_decode(bytes)))];
  }
  if (lower.endsWith('.xlsx')) return _readWorkbook(bytes);
  throw const ImportReadException(ImportReadProblem.unsupportedType);
}

/// Decodes bytes as UTF-8, falling back to Latin-1.
///
/// A CSV exported from a German or Brazilian ERP is often still cp1252, and a
/// hard UTF-8 decode turns `Gehäuse` into an exception rather than a row the
/// user can see and fix.
String _decode(Uint8List bytes) {
  // A BOM, which Excel writes on "CSV UTF-8", is not part of the first field.
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

List<ImportSheet> _readWorkbook(Uint8List bytes) {
  try {
    return [
      for (final sheet in readXlsx(bytes))
        ImportSheet(
          name: sheet.name,
          rows: _headerPadded([
            for (final row in sheet.rows) [for (final cell in row) _cellText(cell)],
          ]),
        ),
    ];
  } on XlsxException catch (error) {
    throw ImportReadException(switch (error.problem) {
      XlsxProblem.notAWorkbook => ImportReadProblem.notAWorkbook,
      XlsxProblem.damaged => ImportReadProblem.damaged,
      XlsxProblem.tooLarge => ImportReadProblem.tooLarge,
    }, error.detail);
  }
}

/// [rows] with the first as wide as the widest.
///
/// The mapping step offers one source per heading, so a column nobody headed
/// has to have a blank one or it could not be picked.
List<List<String>> _headerPadded(List<List<String>> rows) {
  if (rows.isEmpty) return rows;
  final width = rows.fold(0, (w, row) => row.length > w ? row.length : w);
  rows.first.addAll(List.filled(width - rows.first.length, ''));
  return rows;
}

/// A cell as the text the user would have typed.
///
/// **Dates come back as dates, and are rendered ISO**, which `parseDateInput`
/// reads in every locale — a spreadsheet date has no locale of its own, and
/// guessing one is how `03/08` becomes the wrong day.
String _cellText(XlsxValue? cell) => switch (cell) {
  null => '',
  XlsxText(:final text) => text,
  XlsxNumber(:final value) => _trimZeros(value),
  XlsxBool(:final value) => value ? 'true' : 'false',
  XlsxDate(:final value) =>
    '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}',
  // `07:30:00` — which is what a process time typed into Excel as a duration
  // arrives as, and exactly what `parseDurationInput` reads. Hours run past 24:
  // `[h]:mm:ss` is how a spreadsheet holds a process time of `55:00:00`.
  XlsxDuration(:final value) =>
    '${value.inHours.toString().padLeft(2, '0')}:'
        '${(value.inMinutes % 60).toString().padLeft(2, '0')}:'
        '${(value.inSeconds % 60).toString().padLeft(2, '0')}',
};

String _trimZeros(num value) =>
    value is double && value == value.truncateToDouble()
    ? value.toStringAsFixed(0)
    : '$value';

/// Parses delimited text — CSV proper, with quoted fields.
///
/// The delimiter is **sniffed** from the header line: a European Excel writes
/// `;` where an American one writes `,`, and asking the user which of their own
/// punctuation marks they use is a question the file already answers.
List<List<String>> parseDelimited(String text) {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (normalized.trim().isEmpty) return const [];

  final delimiter = _sniffDelimiter(normalized.split('\n').first);

  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;

  for (var i = 0; i < normalized.length; i++) {
    final char = normalized[i];

    if (quoted) {
      if (char == '"') {
        // A doubled quote inside a quoted field is one literal quote.
        if (i + 1 < normalized.length && normalized[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(char);
      }
      continue;
    }

    if (char == '"' && field.isEmpty) {
      quoted = true;
    } else if (char == delimiter) {
      row.add(field.toString());
      field.clear();
    } else if (char == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(char);
    }
  }

  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }

  // A trailing newline leaves one empty row; a file of nothing but blank lines
  // leaves several.
  while (rows.isNotEmpty &&
      rows.last.every((cell) => cell.trim().isEmpty)) {
    rows.removeLast();
  }
  return rows;
}

String _sniffDelimiter(String headerLine) {
  var best = ',';
  var bestCount = 0;
  for (final candidate in [',', ';', '\t', '|']) {
    final count = candidate.allMatches(headerLine).length;
    if (count > bestCount) {
      best = candidate;
      bestCount = count;
    }
  }
  return best;
}
