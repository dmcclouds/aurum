import 'dart:io';

import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_import.dart';
import 'package:flutter_test/flutter_test.dart';

ProtocolImportPreview readFile(
  String name, {
  PotencyScale numbersAs = PotencyScale.centesimal,
  Map<int, ProtocolField>? columns,
}) {
  final table = SheetTable.parse(
    File('test/fixtures/protocols/$name').readAsStringSync(),
  );
  var n = 0;
  return readProtocols(
    table,
    columns: columns ?? guessColumns(table.header),
    newId: () => 'p${n++}',
    now: DateTime(2026),
    numbersAs: numbersAs,
  );
}

List<String> labels(Protocol p) => [
  for (final line in p.lines)
    for (final step in line.steps)
      for (final r in step.remedies) r.label,
];

void main() {
  final fixtures = Directory(
    'test/fixtures/protocols',
  ).listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toList();

  group('every sheet imports, and nothing written is lost', () {
    for (final name in fixtures) {
      test(name, () {
        final table = SheetTable.parse(
          File('test/fixtures/protocols/$name').readAsStringSync(),
        );
        final preview = readFile(name);
        final all = preview.protocols.map(protocolText).join('\n');
        for (final cell in cellTexts(table)) {
          for (final word in cell.split(RegExp(r'[\s,;+]+'))) {
            if (word.isEmpty) continue;
            expect(all, contains(word), reason: '"$word" from "$cell"');
          }
        }
      });
    }
  });

  test('an empty or broken file gives nothing, without failing', () {
    for (final text in ['', '\n\n', '"unclosed,quote', ',,,\n,,,']) {
      final table = SheetTable.parse(text);
      final preview = readProtocols(
        table,
        columns: guessColumns(table.header),
        newId: () => 'x',
        now: DateTime(2026),
      );
      expect(preview.protocols.where((p) => p.remedies.isNotEmpty), isEmpty);
    }
  });

  test('columns are guessed from their usual names, numbered ones too', () {
    expect(
      guessColumns(['Condition', 'Remedy 1', 'Remedy 2', 'Freq', 'Whatever']),
      {
        0: ProtocolField.condition,
        1: ProtocolField.remedies,
        2: ProtocolField.remedies,
        3: ProtocolField.frequency,
      },
    );
  });

  test('a Banerji-style sheet: rows continue the protocol above', () {
    final preview = readFile('banerji_style.csv');
    final byFor = {for (final p in preview.protocols) p.conditions.first: p};
    expect(byFor.keys, ['Sprains', 'Cough', 'Fever']);
    expect(labels(byFor['Sprains']!), [
      'Arnica montana 200C',
      'Rhus toxicodendron 30C',
    ]);
    expect(
      byFor['Sprains']!.lines.single.steps.first.frequency,
      '2D',
      reason: 'shorthand is kept exactly as written',
    );
    final cough = byFor['Cough']!.lines.single.steps.single;
    expect(cough.taken, Taken.together, reason: 'written with +');
    expect(labels(byFor['Cough']!), ['Bryonia alba 30C', 'Phosphorus 30C']);
    expect(preview.numbersOnly, 2);
    expect(
      preview.names.map((n) => n.written),
      ['Brionia'],
      reason: 'a misspelling is asked about, not corrected',
    );
    expect(preview.columnsAsNotes, isEmpty);
  });

  test('numbers alone read on the scale the user chose', () {
    final preview = readFile(
      'banerji_style.csv',
      numbersAs: PotencyScale.decimal,
    );
    expect(labels(preview.protocols.first), [
      'Arnica montana 200X',
      'Rhus toxicodendron 30X',
    ]);
  });

  test('lines, numbered remedy columns, unknown columns and text rows', () {
    final flu = readFile('remedy_columns.csv').protocols.single;
    expect(flu.lines.length, 3);
    expect(flu.lineHeading(0), '1st line');
    final first = flu.lines.first.steps.single;
    expect(first.taken, Taken.alternately);
    expect(first.note, 'Extra: from a friend');
    final second = flu.lines[1].steps.single.remedies.single;
    expect(second.isSettled, isFalse, reason: 'Arsenicum could be several');
    expect(flu.lines[2].label, 'Note');
    expect(flu.lines[2].steps.single.remedies, isEmpty);
    expect(flu.lines[2].steps.single.note, 'Rest and fluids');
  });

  test('a whole protocol in one cell is split into remedies, text kept', () {
    // As the user would map it: the first column is what it is for.
    final preview = readFile(
      'one_per_cell.csv',
      columns: {0: ProtocolField.condition, 1: ProtocolField.remedies},
    );
    final hay = preview.protocols.firstWhere(
      (p) => p.conditions.single == 'Hay fever',
    );
    expect(hay.remedies.map((r) => r.label), [
      'Allium cepa 30C',
      'Euphrasia officinalis 30C',
    ]);
    expect(protocolText(hay), contains('stop when better'));
    final bruises = preview.protocols.firstWhere(
      (p) => p.conditions.single == 'Bruises',
    );
    expect(bruises.remedies.single.potencyToConfirm, isTrue);
    expect(preview.potenciesToConfirm, 1);
  });

  test('unmatched commas, unknown remedies and sentences are kept', () {
    final preview = readFile('messy.csv');
    final headache = preview.protocols.first;
    expect(headache.conditions, ['Headache']);
    expect(headache.lines.single.steps.first.remedies.length, 2);
    expect(
      headache.lines.single.steps.first.taken,
      Taken.unstated,
      reason: 'separated by ; without saying how: not guessed',
    );
    expect(preview.rowsAsText, greaterThanOrEqualTo(1));
  });

  test('choices made once settle every remedy written so', () {
    final preview = readFile('banerji_style.csv');
    final settled = applyNameChoices(preview.protocols, {
      'Brionia': 'Bryonia alba',
    });
    expect(
      settled.expand((p) => p.remedies).where((r) => !r.isSettled),
      isEmpty,
    );
  });
}
