import 'package:aurum/application/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/xlsx_builder.dart';

void main() {
  test('reads the first sheet: text as written, line breaks, numbers, '
      'and gaps where cells are empty', () {
    final table = readXlsx(
      buildXlsx([
        ['Condition', '1st Line', '2nd Line', 'Notes'],
        ['Fever', 'Belladonna 30C 3D\nRest', '', 'From the book'],
        ['Cough', 'Bryonia', 200, ''],
      ]),
    )!;
    expect(table.header, ['Condition', '1st Line', '2nd Line', 'Notes']);
    expect(table.rows[0], [
      'Fever',
      'Belladonna 30C 3D\nRest',
      '',
      'From the book',
    ]);
    expect(table.rows[1].take(3), ['Cough', 'Bryonia', '200']);
  });

  test('not a workbook: null, never a crash', () {
    expect(readXlsx([1, 2, 3, 4]), isNull);
  });
}
