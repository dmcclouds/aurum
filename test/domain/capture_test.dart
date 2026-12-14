import 'package:aurum/domain/label_reader.dart';
import 'package:aurum/domain/ndc_lookup.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('readLabel', () {
    test('reads a single-remedy tube', () {
      final draft = readLabel('''
BOIRON
Arnica montana
30C
HPUS
80 pellets approx.
LOT 2B123 EXP 12/27
''');
      expect(draft.kind, ProductKind.single);
      expect(draft.name, 'Arnica montana');
      expect(draft.potency?.label, '30C');
      expect(draft.maker, 'Boiron');
      expect(draft.form, 'Pellets');
      expect(draft.sizeAmount, 80);
      expect(draft.sizeUnit, 'count');
    });

    test('ignores lot and expiry lines that look like potencies', () {
      final draft = readLabel('Nux vomica\nLOT C200\nEXP 10C 2027');
      expect(draft.name, 'Nux vomica');
      expect(draft.potency, isNull);
    });

    test('reads label shorthand such as "Rhus tox"', () {
      final draft = readLabel('Rhus tox 200C\n4 g');
      expect(draft.name, 'Rhus toxicodendron');
      expect(draft.potency?.label, '200C');
      expect(draft.sizeAmount, 4);
      expect(draft.sizeUnit, 'g');
    });

    test('reads several remedies as a combination with their potencies', () {
      final draft = readLabel('''
Active ingredients:
Arnica montana 6X
Bellis perennis 6X
Hypericum perforatum 12X
Tablets
''');
      expect(draft.kind, ProductKind.combination);
      expect(draft.ingredients.map((i) => i.label), [
        'Arnica montana 6X',
        'Bellis perennis 6X',
        'Hypericum perforatum 12X',
      ]);
      expect(draft.form, 'Tablets');
    });

    test('offers choices when the name could be several remedies', () {
      final draft = readLabel('BOIRON\nCalcarea\n30C\n80 pellets');
      expect(draft.name, '');
      expect(draft.nameRead, 'Calcarea');
      expect(draft.nameChoices, contains('Calcarea carbonica'));
      expect(draft.potency?.label, '30C');
      expect(draft.maker, 'Boiron');
    });

    test('a clear name elsewhere on the label wins over an unclear line', () {
      final draft = readLabel('Calcarea\nCalcarea fluorica 6X');
      expect(draft.name, 'Calcarea fluorica');
      expect(draft.nameChoices, isEmpty);
    });

    test('corrects letters read in place of digits in a potency', () {
      expect(readLabel('Arnica montana\n3OC').potency?.label, '30C');
      expect(readLabel('Sepia 2OOC').potency?.label, '200C');
      expect(readLabel('Sulphur 1OM').potency?.label, '10M');
      expect(readLabel('Bryonia alba 3O CH').potency?.label, '30C');
    });

    test('leaves words and sizes alone when correcting potencies', () {
      expect(fixPotencyMisreads('10 ml'), '10 ml');
      expect(fixPotencyMisreads('1 oz'), '1 oz');
      expect(fixPotencyMisreads('Cocculus'), 'Cocculus');
    });

    test('reads European and abbreviated names', () {
      expect(readLabel('Natrium chloratum D12').name, 'Natrum muriaticum');
      expect(readLabel('Nat-m. 30C').name, 'Natrum muriaticum');
    });

    test('leaves the name blank rather than guessing', () {
      final draft = readLabel('Organic\n100% natural');
      expect(draft.name, '');
    });
  });

  group('barcode to NDC', () {
    test('takes the ten middle digits of a UPC-A drug code', () {
      expect(ndcDigitsFromBarcode('306960105120'), '0696010512');
      expect(ndcDigitsFromBarcode('0306960105120'), '0696010512');
    });

    test('rejects codes that are not drug barcodes', () {
      expect(ndcDigitsFromBarcode('012345678905'), isNull);
      expect(ndcDigitsFromBarcode('1234'), isNull);
    });

    test('offers all three NDC splits', () {
      expect(packageNdcCandidates('0696010512'), [
        '0696-0105-12',
        '06960-105-12',
        '06960-1051-2',
      ]);
    });
  });

  group('openFDA results', () {
    test('read a single remedy with its homeopathic strength', () {
      final draft = draftFromOpenFdaResult(
        {
          'brand_name': 'Arnica montana',
          'labeler_name': 'Boiron',
          'dosage_form': 'PELLET',
          'active_ingredients': [
            {'name': 'ARNICA MONTANA', 'strength': '30 [hp_C]/1'},
          ],
          'packaging': [
            {
              'package_ndc': '0220-9280-41',
              'description': '80 PELLET in 1 TUBE',
            },
          ],
        },
        barcode: '302209280418',
        packageNdc: '0220-9280-41',
      )!;
      expect(draft.name, 'Arnica montana');
      expect(draft.potency?.label, '30C');
      expect(draft.maker, 'Boiron');
      expect(draft.form, 'Pellets');
      expect(draft.sizeAmount, 80);
      expect(draft.sizeUnit, 'count');
    });

    test('read a combination with each ingredient', () {
      final draft = draftFromOpenFdaResult(
        {
          'brand_name': 'COLDCALM',
          'labeler_name': 'Boiron',
          'active_ingredients': [
            {'name': 'ALLIUM CEPA', 'strength': '3 [hp_C]/1'},
            {'name': 'BELLADONNA', 'strength': '3 [hp_C]/1'},
          ],
        },
        barcode: '1',
        packageNdc: 'x',
      )!;
      expect(draft.kind, ProductKind.combination);
      expect(draft.name, 'Coldcalm');
      expect(draft.ingredients.map((i) => i.label), [
        'Allium cepa 3C',
        'Belladonna 3C',
      ]);
    });

    test('converts every homeopathic unit', () {
      expect(potencyFromFdaStrength('6 [hp_X]/1')?.label, '6X');
      expect(potencyFromFdaStrength('1 [hp_M]/1')?.label, '1M');
      expect(potencyFromFdaStrength('1 [hp_Q]/1')?.label, 'LM1');
      expect(potencyFromFdaStrength('10 mg/1'), isNull);
    });
  });
}
