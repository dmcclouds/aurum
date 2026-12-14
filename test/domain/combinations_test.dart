import 'package:aurum/domain/combination_directory.dart';
import 'package:aurum/domain/fda_names.dart';
import 'package:aurum/domain/known_combinations.dart';
import 'package:aurum/domain/label_reader.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FDA substance names', () {
    test('become the names a homeopath uses', () {
      const cases = {
        'ONION': 'Allium cepa',
        'STRYCHNOS NUX-VOMICA SEED': 'Nux vomica',
        'ARNICA MONTANA FLOWER': 'Arnica montana',
        'ARNICA MONTANA': 'Arnica montana',
        'POTASSIUM DICHROMATE': 'Kali bichromicum',
        'DICHROMATE ION': 'Kali bichromicum',
        'MAGNESIUM PHOSPHATE, DIBASIC TRIHYDRATE': 'Magnesia phosphorica',
        'SPONGIA OFFICINALIS SKELETON, ROASTED': 'Spongia tosta',
        'HAMAMELIS VIRGINIANA ROOT BARK/STEM BARK': 'Hamamelis virginiana',
        'LACHESIS MUTA VENOM': 'Lachesis mutus',
        'ATROPA BELLADONNA': 'Belladonna',
        'SODIUM CHLORIDE': 'Natrum muriaticum',
        'APIS MELLIFERA (WHOLE)': 'Apis mellifica',
      };
      for (final MapEntry(key: fda, value: remedy) in cases.entries) {
        expect(remedyNameFromFda(fda), remedy, reason: fda);
      }
    });

    test('an unknown substance is kept, tidied, never dropped', () {
      expect(remedyNameFromFda('UNOBTAINIUM ROOT'), 'Unobtainium');
      expect(remedyNameFromFda(''), '');
    });

    test('every mapped name is in the remedy list', () {
      for (final name in fdaSubstanceNames.values) {
        expect(remedyCatalog, contains(name));
      }
    });
  });

  group('known combinations', () {
    test('each has a unique name, a maker and at least two remedies, all '
        'spelled as Aurum spells them, with potencies that read', () {
      expect(knownCombinations.length, greaterThanOrEqualTo(40));
      final names = knownCombinations.map((c) => c.name.toLowerCase());
      expect(names.toSet(), hasLength(knownCombinations.length));
      for (final c in knownCombinations) {
        expect(c.maker, isNotEmpty, reason: c.name);
        expect(c.ingredients.length, greaterThanOrEqualTo(2), reason: c.name);
        for (final (remedy, potency) in c.ingredients) {
          expect(remedyCatalog, contains(remedy), reason: '${c.name}: $remedy');
          expect(Potency.tryParse(potency), isNotNull, reason: c.name);
        }
      }
    });

    test('found by name, ignoring case, spaces and accents', () {
      expect(knownCombinationNamed('coldcalm')?.name, 'ColdCalm');
      expect(knownCombinationNamed('Cold Calm')?.name, 'ColdCalm');
      expect(knownCombinationNamed('calms forte')?.name, 'Calms Forté');
      expect(knownCombinationNamed('Arnica'), isNull);
    });

    test('suggested while typing, from 3 letters', () {
      expect(
        searchKnownCombinations('cold').map((c) => c.name),
        contains('ColdCalm'),
      );
      expect(
        searchKnownCombinations('traum').map((c) => c.name),
        contains('Traumeel'),
      );
      expect(searchKnownCombinations('co'), isEmpty);
    });

    test('ColdCalm holds what Boiron lists, A to Z', () {
      final coldCalm = knownCombinationNamed('ColdCalm')!;
      expect(coldCalm.maker, 'Boiron');
      expect(coldCalm.ingredients.first, ('Allium cepa', '3C'));
      expect(
        coldCalm.ingredients.map((i) => i.$1),
        contains('Kali bichromicum'),
      );
      final draft = coldCalm.draft;
      expect(draft.kind, ProductKind.combination);
      expect(draft.ingredients, hasLength(coldCalm.ingredients.length));
    });

    test('a label naming one is read as that combination, the longest '
        'name winning', () {
      final draft = readLabel('BOIRON\nColdCalm\nCold relief\n60 tablets');
      expect(draft.kind, ProductKind.combination);
      expect(draft.name, 'ColdCalm');
      expect(draft.ingredients, isNotEmpty);

      final kids = knownCombinationOnLabel(['Chestal Kids', 'Cold and Cough']);
      expect(kids?.name, 'Chestal Kids Cold and Cough');
    });
  });

  test('several potencies can be written together for one remedy', () {
    String labels(String text) =>
        Potency.tryParseList(text)!.map((p) => p.label).join(' ');
    expect(labels('4X, 10X, 30X'), '4X 10X 30X');
    expect(labels('4X 30X'), '4X 30X');
    expect(labels('6C/30C'), '6C 30C');
    expect(labels('LM 1'), 'LM1');
    expect(Potency.tryParseList(''), isEmpty);
    expect(Potency.tryParseList('4X, lots'), isNull);
  });
}
