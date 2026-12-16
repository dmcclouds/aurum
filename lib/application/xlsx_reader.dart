import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../domain/protocol_import.dart';

/// Reads the first sheet of an Excel workbook (.xlsx; Numbers exports
/// these too) as text, every cell as written. Null when the bytes are not
/// a workbook Aurum can read; never throws.
SheetTable? readXlsx(List<int> bytes) {
  try {
    final zip = ZipDecoder().decodeBytes(bytes);
    String? utf8Text(String path) {
      final file = zip.findFile(path);
      if (file == null) return null;
      return utf8.decode(file.content, allowMalformed: true);
    }

    final shared = <String>[];
    final strings = utf8Text('xl/sharedStrings.xml');
    if (strings != null) {
      for (final si in XmlDocument.parse(strings).findAllElements('si')) {
        shared.add(_textOf(si));
      }
    }
    final sheetPath = _firstSheetPath(utf8Text) ?? 'xl/worksheets/sheet1.xml';
    final sheet = utf8Text(sheetPath);
    if (sheet == null) return null;

    final rows = <List<String>>[];
    for (final row in XmlDocument.parse(sheet).findAllElements('row')) {
      final cells = <String>[];
      for (final c in row.findElements('c')) {
        final column = _columnIndex(c.getAttribute('r')) ?? cells.length;
        while (cells.length < column) {
          cells.add('');
        }
        final type = c.getAttribute('t');
        final value = c.getElement('v')?.innerText ?? '';
        final cell = switch (type) {
          's' => shared.elementAtOrNull(int.tryParse(value) ?? -1) ?? '',
          'inlineStr' =>
            c.getElement('is') == null ? '' : _textOf(c.getElement('is')!),
          'b' => value == '1' ? 'TRUE' : 'FALSE',
          _ => _number(value),
        };
        if (cells.length == column) {
          cells.add(cell.trim());
        } else {
          cells[column] = cell.trim();
        }
      }
      rows.add(cells);
    }
    while (rows.isNotEmpty && rows.first.every((c) => c.isEmpty)) {
      rows.removeAt(0);
    }
    if (rows.isEmpty) return const SheetTable([], []);
    return SheetTable(rows.first, rows.sublist(1)).withoutEmptyColumns();
  } on Object {
    return null;
  }
}

/// A shared or inline string: its text runs joined, line breaks kept.
String _textOf(XmlElement element) =>
    element.findAllElements('t').map((t) => t.innerText).join();

/// "30" stays "30"; "30.000000000000004" from a calculation is tidied.
String _number(String value) {
  final n = num.tryParse(value);
  if (n == null) return value;
  if (n == n.roundToDouble() && n.abs() < 1e15) return n.round().toString();
  return value;
}

/// "C12" → 2.
int? _columnIndex(String? reference) {
  final letters = RegExp('^[A-Z]+').stringMatch(reference ?? '');
  if (letters == null) return null;
  var index = 0;
  for (final unit in letters.codeUnits) {
    index = index * 26 + (unit - 64);
  }
  return index - 1;
}

/// The first sheet in the workbook's own order, through its relationships.
String? _firstSheetPath(String? Function(String) read) {
  final workbook = read('xl/workbook.xml');
  final rels = read('xl/_rels/workbook.xml.rels');
  if (workbook == null || rels == null) return null;
  final first = XmlDocument.parse(
    workbook,
  ).findAllElements('sheet').firstOrNull;
  final id = first?.attributes
      .where((a) => a.name.local == 'id')
      .firstOrNull
      ?.value;
  if (id == null) return null;
  for (final rel in XmlDocument.parse(rels).findAllElements('Relationship')) {
    if (rel.getAttribute('Id') == id) {
      final target = rel.getAttribute('Target') ?? '';
      return target.startsWith('/')
          ? target.substring(1)
          : 'xl/${target.replaceFirst(RegExp(r'^\./'), '')}';
    }
  }
  return null;
}
