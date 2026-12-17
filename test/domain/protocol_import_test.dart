import 'dart:io';

import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_import.dart';
import 'package:aurum/domain/remedy_finder.dart';
import 'package:flutter_test/flutter_test.dart';

SheetTable sheet(String name) =>
    SheetTable.parse(File('test/fixtures/protocols/$name').readAsStringSync());

ProtocolImportPreview readFile(
  String name, {
  PotencyScale? numbersAs = PotencyScale.centesimal,
  Map<int, ProtocolField>? columns,
}) {
  final table = sheet(name);
  var n = 0;
  return readProtocols(
    table,
    columns: columns ?? guessColumns(table.header),
    newId: () => 'p${n++}',
    now: DateTime(2026),
    numbersAs: numbersAs,
  );
}

List<String> labels(Protocol p) => [for (final r in p.remedies) r.label];

void main() {
  final fixtures = Directory(
    'test/fixtures/protocols',
  ).listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toList();

  group('every sheet imports, and every cell is kept exactly as written', () {
    for (final name in fixtures) {
      test(name, () {
        final table = sheet(name);
        final all = readFile(name).protocols.map(protocolText).join('\n');
        for (final cell in cellTexts(table)) {
          expect(all, contains(cell), reason: name);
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
      expect(preview.remedyCount, 0);
    }
  });

  test('columns are guessed from their usual names; the rest kept as text', () {
    expect(
      guessColumns(['Condition', 'Remedy 1', 'Remedy 2', 'Freq', 'Whatever']),
      {
        0: ProtocolField.condition,
        1: ProtocolField.remedies,
        2: ProtocolField.remedies,
        3: ProtocolField.text,
        4: ProtocolField.text,
      },
    );
  });

  test('a Banerji-style sheet: rows continue the protocol above, and each '
      'row is its text with the remedies found', () {
    final preview = readFile('banerji_style.csv');
    final byFor = {for (final p in preview.protocols) p.conditions.first: p};
    expect(byFor.keys, ['Sprains', 'Cough', 'Fever']);
    final sprains = byFor['Sprains']!;
    expect(labels(sprains), ['Arnica montana 200C', 'Rhus toxicodendron 30C']);
    final first = sprains.lines.single.steps.first;
    expect(first.asWritten, isTrue);
    expect(first.text, 'Arnica 200\nFrequency: 2D');
    expect(
      sprains.notes,
      'Start at once',
      reason: 'a Notes column fills Notes',
    );
    expect(first.frequency, isNull, reason: 'never split into fields');
    expect(labels(byFor['Cough']!), ['Bryonia alba 30C', 'Phosphorus 30C']);
    expect(preview.numbersOnly, 2);
    expect(
      preview.names.map((n) => n.written),
      ['Brionia'],
      reason: 'a misspelling is asked about, not corrected',
    );
  });

  test('with 1st Line, 2nd Line columns each row is its own protocol: two '
      'rows for Boils from two books are two protocols; a row with no '
      'condition continues the one above', () {
    final table = SheetTable.parse(
      'Condition,1st Line,2nd Line,Source\n'
      'Boils,Hepar sulph 200,Silicea 30,Book A\n'
      'Boils,Arnica 200,,Book B\n'
      ',Belladonna 30,,\n',
    );
    var n = 0;
    final ps = readProtocols(
      table,
      columns: guessColumns(table.header),
      newId: () => 'p${n++}',
      now: DateTime(2026),
    ).protocols;
    // One Source: with no Name column it is what tells them apart.
    expect(ps.map((p) => p.name), ['Book A', 'Book B']);
    expect(ps.map((p) => p.source), [null, null]);
    expect(ps[1].lines.single.steps, hasLength(2));
  });

  test('columns empty all the way down, title and all, are dropped, so the '
      'columns are clear', () {
    final table = SheetTable.parse(
      'Condition,1st Line,Notes,,,\nFever,Belladonna 30,,,,\n',
    );
    expect(table.header, ['Condition', '1st Line', 'Notes']);
    expect(columnsAreClear(table.header, guessColumns(table.header)), isTrue);
  });

  test('a name to confirm is asked once whatever its case, and the choice '
      'settles every spelling', () {
    final table = SheetTable.parse(
      'Condition,1st Line\nA,Arsenicum 30\nB,arsenicum 200\nC,ARSENICUM 6\n',
    );
    var n = 0;
    final preview = readProtocols(
      table,
      columns: guessColumns(table.header),
      newId: () => 'p${n++}',
      now: DateTime(2026),
    );
    expect(preview.names.map((x) => (x.written, x.rows)), [('Arsenicum', 3)]);
    final settled = applyNameChoices(preview.protocols, {
      'Arsenicum': 'Arsenicum album',
    });
    expect(
      settled.expand((p) => p.remedies).map((r) => r.isSettled),
      everyElement(isTrue),
    );
  });

  test('numbers alone: read as C, as X, or each left to choose', () {
    expect(
      labels(
        readFile(
          'banerji_style.csv',
          numbersAs: PotencyScale.decimal,
        ).protocols.first,
      ),
      ['Arnica montana 200X', 'Rhus toxicodendron 30X'],
    );
    final ask = readFile('banerji_style.csv', numbersAs: null);
    final arnica = ask.protocols.first.remedies.first;
    expect(arnica.potencyToConfirm, isTrue);
    expect(arnica.potencyChoices.map((p) => p.label), ['200C', '200X']);
    expect(ask.potenciesToConfirm, 2);
  });

  test('lines, numbered remedy columns, text rows', () {
    final flu = readFile('remedy_columns.csv').protocols.single;
    expect(flu.lines.length, 3);
    expect(flu.lineHeading(0), '1st line');
    final first = flu.lines.first.steps.single;
    expect(
      first.text,
      'Gelsemium 30C\nBryonia 30C\nHow often: alternately every 2 hours\n'
      'Extra: from a friend',
    );
    expect(labels(flu), contains('Gelsemium sempervirens 30C'));
    expect(
      flu.lines[1].remedies.single.isSettled,
      isFalse,
      reason: 'Arsenicum could be several',
    );
    expect(flu.lines[2].label, 'Note');
    expect(flu.lines[2].steps.single.remedies, isEmpty);
    expect(flu.lines[2].steps.single.text, 'Rest and fluids');
  });

  test('a whole protocol in one cell: its text whole, its remedies found', () {
    final preview = readFile(
      'one_per_cell.csv',
      columns: {0: ProtocolField.condition, 1: ProtocolField.remedies},
    );
    final hay = preview.protocols.firstWhere(
      (p) => p.conditions.single == 'Hay fever',
    );
    expect(labels(hay), ['Allium cepa 30C', 'Euphrasia officinalis 30C']);
    expect(
      hay.lines.single.steps.single.text,
      'Allium cepa 30C, Euphrasia 30C\nTwice a day; stop when better',
    );
    final bruises = preview.protocols.firstWhere(
      (p) => p.conditions.single == 'Bruises',
    );
    expect(bruises.remedies.single.potencyToConfirm, isFalse);
    expect(bruises.remedies.single.eitherPotency, isTrue);
    expect(labels(bruises), ['Arnica montana 30C or 200C']);
  });

  test(
    'sentences are text; a remedy in a sentence is found by its potency',
    () {
      final preview = readFile('messy.csv');
      final headache = preview.protocols.first;
      expect(headache.conditions, ['Headache']);
      expect(headache.lines.single.steps.first.remedies, hasLength(2));
      expect(preview.rowsAsText, greaterThanOrEqualTo(1));
      expect(
        findRemedies(
          'Rest and fluids. Belladonna 30C SOS if pain. Call Dr L if '
          'fever > 3 days.',
        ).map((r) => r.label),
        ['Belladonna 30C'],
      );
      for (final text in [
        'Frequency: 2D',
        'Dose: 2 pellets in water',
        'Take 3 times a day for 5 days',
        'Repeat every 15 minutes up to 6 doses',
      ]) {
        expect(findRemedies(text), isEmpty, reason: text);
      }
    },
  );

  test('choices made once settle every remedy written so', () {
    final settled = applyNameChoices(readFile('banerji_style.csv').protocols, {
      'Brionia': 'Bryonia alba',
    });
    expect(
      settled.expand((p) => p.remedies).where((r) => !r.isSettled),
      isEmpty,
    );
  });

  test(
    'a written step reads in a version that does not know it, as a note',
    () {
      const step = ProtocolStep.written('Arnica 200 2D');
      final json = step.toJson();
      expect(json['note'], 'Arnica 200 2D');
      expect(ProtocolStep.fromJson(json).asWritten, isTrue);
      final older = Map.of(json)..remove('asWritten');
      expect(ProtocolStep.fromJson(older).note, 'Arnica 200 2D');
    },
  );

  test('a sheet with a column per line (1st Line, 2nd Line, 3rd Line)', () {
    final table = sheet('line_columns.csv');
    expect(guessColumns(table.header), {
      0: ProtocolField.condition,
      1: ProtocolField.lineText,
      2: ProtocolField.lineText,
      3: ProtocolField.lineText,
      4: ProtocolField.notes,
      5: ProtocolField.text,
      6: ProtocolField.text,
    });
    // As the user would set it: the last two columns not used.
    final preview = readFile(
      'line_columns.csv',
      columns: {
        ...guessColumns(table.header),
        5: ProtocolField.ignore,
        6: ProtocolField.ignore,
      },
    );
    final byFor = {for (final p in preview.protocols) p.condition: p};
    expect(byFor.keys, ['Sprains', 'Hay fever', 'Flu']);

    final sprains = byFor['Sprains']!;
    expect(sprains.lines, hasLength(2));
    expect(sprains.lineHeading(0), '1st line');
    expect(sprains.lineHeading(1), '2nd line');
    expect(sprains.lines[0].steps.single.text, 'Arnica 200 2D');
    expect(sprains.lines[0].remedies.map((r) => r.label), [
      'Arnica montana 200C',
    ]);
    expect(sprains.lines[1].remedies.map((r) => r.label), [
      'Ruta graveolens 6C / 6X',
      'Rhus toxicodendron 30C',
    ]);
    expect(sprains.notes, 'Ice first');

    final hay = byFor['Hay fever']!;
    expect(hay.lines, hasLength(1));
    expect(hay.lineHeading(0), isNull, reason: 'one line: no "1st line"');
    expect(hay.remedies.map((r) => r.label), [
      'Allium cepa 30C',
      'Euphrasia officinalis 30C',
    ]);

    final flu = byFor['Flu']!;
    expect(flu.lines, hasLength(3));
    expect(flu.lines[2].steps.single.text, 'Oscillococcinum 200K');
    expect(flu.notes, 'Rest and fluids');

    // Left as text, the other columns go with the protocol's Notes.
    final kept = readFile('line_columns.csv').protocols.first;
    expect(kept.notes, 'Ice first\nSource page: p. 12\nRating: 5');
  });
}
