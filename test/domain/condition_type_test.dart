import 'package:aurum/domain/condition_type.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

Protocol _p(String id, List<String> conditions, {String? source}) => Protocol(
  id: id,
  conditions: conditions,
  source: source,
  lines: const [ProtocolLine(steps: [])],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  group('a condition and its type', () {
    test('split on › or >; none, or an empty type, is no type', () {
      expect(splitCondition('Cough › Gagging'), (
        condition: 'Cough',
        type: 'Gagging',
      ));
      expect(splitCondition('Cough>gagging'), (
        condition: 'Cough',
        type: 'gagging',
      ));
      expect(splitCondition('Cough'), (condition: 'Cough', type: null));
      expect(splitCondition('Cough ›'), (condition: 'Cough', type: null));
      // No condition before it: kept as written, never a type of nothing.
      expect(splitCondition('› Gagging'), (condition: '› Gagging', type: null));
    });

    test('tidied as Aurum keeps it; problems said, never guessed', () {
      expect(tidyCondition('Cough>Gagging'), 'Cough › Gagging');
      expect(tidyCondition(' Cough  ›  Gagging '), 'Cough › Gagging');
      expect(tidyCondition('Cough ›'), 'Cough');
      expect(tidyCondition('Fever'), 'Fever');
      expect(conditionProblem('Cough › Gagging'), isNull);
      expect(conditionProblem('Fever'), isNull);
      expect(conditionProblem('› Gagging'), contains('before ›'));
      expect(conditionProblem('Cough › Dry › Night'), contains('Only one ›'));
    });

    test('rename keeps each type; a name met twice is kept once', () {
      expect(
        renameCondition(
          ['Cough › Dry', 'cough', 'Colds', 'Cough › Wet'],
          'Cough',
          'Chest cough',
        ),
        ['Chest cough › Dry', 'Chest cough', 'Colds', 'Chest cough › Wet'],
      );
      expect(renameCondition(['Cold', 'Colds'], 'Cold', 'Colds'), ['Colds']);
    });

    test('move under: only the condition itself, never one of its types', () {
      expect(moveUnder(['Colds', 'Fever'], 'Colds', 'Colds and Flu'), [
        'Colds and Flu › Colds',
        'Fever',
      ]);
      expect(moveUnder(['Colds › Early'], 'Colds', 'Colds and Flu'), [
        'Colds › Early',
      ]);
    });
  });

  test('grouped: A to Z; no type first, then by type, then by source', () {
    final groups = groupConditions([
      _p('a', ['Cough › Phlegm'], source: 'Banerji'),
      _p('b', ['Cough › Gagging'], source: 'Lee'),
      _p('c', ['Cough'], source: 'My notes'),
      _p('d', ['cough › gagging'], source: 'Banerji'),
      _p('f', ['Colds', 'Cough › Dry'], source: 'Lee'),
    ], (p) => p.source ?? '');
    expect(groups.map((g) => g.name), ['Colds', 'Cough']);
    final cough = groups.last;
    expect(
      [for (final e in cough.entries) e.protocol.id],
      ['c', 'f', 'd', 'b', 'a'],
    );
    expect(cough.types, ['Dry', 'gagging', 'Phlegm']);
    expect(cough.hasTypes, isTrue);
    expect(groups.first.hasTypes, isFalse);
    expect(
      typesOf('cough', [
        for (final g in groups) ...g.entries.map((e) => e.protocol),
      ]),
      ['Dry', 'gagging', 'Phlegm'],
    );
  });
}
