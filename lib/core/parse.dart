import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';

/// A USB scanner "types" key presses. With the Windows keyboard on the Russian
/// layout, "AB-0001" arrives as "ФИ-0001" and "JT55…" as "ОЕ55…". This maps
/// those Cyrillic letters back to the Latin key on the same position.
const _ruToLatin = {
  'Й': 'Q', 'Ц': 'W', 'У': 'E', 'К': 'R', 'Е': 'T', 'Н': 'Y', 'Г': 'U', 'Ш': 'I', 'Щ': 'O', 'З': 'P',
  'Ф': 'A', 'Ы': 'S', 'В': 'D', 'А': 'F', 'П': 'G', 'Р': 'H', 'О': 'J', 'Л': 'K', 'Д': 'L',
  'Я': 'Z', 'Ч': 'X', 'С': 'C', 'М': 'V', 'И': 'B', 'Т': 'N', 'Ь': 'M',
};

String fixKeyboardLayout(String s) {
  final up = s.toUpperCase();
  // Only convert when the text has no other letters mixed in (real Cyrillic words stay as they are).
  if (!RegExp(r'[А-ЯЁ]').hasMatch(up) || RegExp(r'[A-Z]').hasMatch(up)) return up;
  return up.split('').map((c) => _ruToLatin[c] ?? c).join();
}

/// Normalizes a scanned or typed track code: trims, removes spaces, uppercases,
/// and repairs Russian-layout scans.
String normalizeTrack(String raw) => fixKeyboardLayout(raw.replaceAll(RegExp(r'\s+'), ''));

/// A track code is 8–30 latin letters/digits (e.g. JT5546927168258, 9840923749860).
bool isValidTrack(String code) => RegExp(r'^[A-Z0-9]{8,30}$').hasMatch(code);

/// Batch codes look like K55-1114.
bool _looksLikeBatchCode(String s) => RegExp(r'^[A-Z]{1,4}\d*-\d+$').hasMatch(s);

class ParsedBatch {
  String code;

  /// track code → number of times it appears (pieces / boxes).
  final Map<String, int> pieces;
  final List<String> invalid;

  ParsedBatch(this.code, this.pieces, this.invalid);

  int get uniqueCount => pieces.length;
  int get totalLines => pieces.values.fold(0, (a, b) => a + b);
  int get repeatedCount => pieces.values.where((v) => v > 1).length;
}

/// Parses a list of lines (from .txt/.csv/.xlsx). The batch code is taken from the
/// first line if it looks like one (K55-1114), otherwise from the file name.
ParsedBatch parseLines(List<String> lines, {String fileName = ''}) {
  var code = '';
  final pieces = <String, int>{};
  final invalid = <String>[];
  for (final raw in lines) {
    // CSV: take the first non-empty cell.
    final cell = raw.split(RegExp(r'[;,\t]')).map((c) => c.trim()).firstWhere(
          (c) => c.isNotEmpty,
          orElse: () => '',
        );
    final v = normalizeTrack(cell.isEmpty ? raw : cell);
    if (v.isEmpty) continue;
    if (code.isEmpty && pieces.isEmpty && _looksLikeBatchCode(v)) {
      code = v;
      continue;
    }
    if (isValidTrack(v)) {
      pieces[v] = (pieces[v] ?? 0) + 1;
    } else {
      invalid.add(raw.trim());
    }
  }
  if (code.isEmpty) {
    final base = fileName.split(RegExp(r'[\\/]')).last;
    code = base.contains('.') ? base.substring(0, base.lastIndexOf('.')) : base;
    code = code.toUpperCase();
  }
  return ParsedBatch(code, pieces, invalid);
}

/// Reads a .txt, .csv or .xlsx file into lines.
List<String> fileToLines(Uint8List bytes, String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.xlsx')) {
    final book = Excel.decodeBytes(bytes);
    final out = <String>[];
    for (final sheet in book.tables.values) {
      for (final row in sheet.rows) {
        final cells = row.map((c) => c?.value?.toString().trim() ?? '').where((s) => s.isNotEmpty);
        if (cells.isNotEmpty) out.add(cells.first);
      }
    }
    return out;
  }
  // Try UTF-8 and fall back to latin1 for odd encodings.
  String text;
  try {
    text = utf8.decode(bytes);
  } catch (_) {
    text = latin1.decode(bytes);
  }
  return const LineSplitter().convert(text);
}
