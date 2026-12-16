import 'dart:convert';

import 'package:archive/archive.dart';

/// A minimal Excel workbook with [rows] on its first sheet, as Excel saves
/// one: text in the shared strings, numbers as numbers.
List<int> buildXlsx(List<List<Object>> rows) {
  final shared = <String>[];
  String col(int i) => String.fromCharCode(65 + i);
  final sheetRows = StringBuffer();
  for (final (r, row) in rows.indexed) {
    sheetRows.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      final ref = '${col(c)}${r + 1}';
      if (value is num) {
        sheetRows.write('<c r="$ref"><v>$value</v></c>');
      } else if ('$value'.isNotEmpty) {
        shared.add('$value');
        sheetRows.write('<c r="$ref" t="s"><v>${shared.length - 1}</v></c>');
      }
    }
    sheetRows.write('</row>');
  }
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);
  final files = {
    'xl/workbook.xml':
        '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Protocols" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
    'xl/sharedStrings.xml':
        '<sst>${shared.map((s) => '<si><t xml:space="preserve">${esc(s)}</t></si>').join()}</sst>',
    'xl/worksheets/sheet1.xml':
        '<worksheet><sheetData>$sheetRows</sheetData></worksheet>',
  };
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile.bytes(e.key, utf8.encode(e.value)));
  }
  return ZipEncoder().encode(archive);
}
