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

    test('reads makers from beyond the US and Europe', () {
      expect(readLabel('SBL\nArnica montana 30CH').maker, 'SBL');
      expect(readLabel("BAKSON'S\nNux vomica 200").maker, "Bakson's");
      expect(readLabel('Hevert\nSepia D12').maker, 'Hevert');
      expect(
        readLabel("Neal's Yard Remedies\nArnica 30c").maker,
        "Neal's Yard Remedies",
      );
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

    test('a store barcode is searched as the FDA writes UPCs', () {
      expect(upcForFdaSearch('788199550635'), '0788199550635');
      expect(upcForFdaSearch('0788199550635'), '0788199550635');
      expect(upcForFdaSearch('1234'), isNull);
    });

    test('rejects codes that are not drug barcodes', () {
      expect(ndcDigitsFromBarcode('012345678905'), isNull);
      expect(ndcDigitsFromBarcode('1234'), isNull);
    });

    test('offers all three NDC splits', () {
      expect(packageNdcCandidates('0123456789'), [
        '0123-4567-89',
        '01234-567-89',
        '01234-5678-9',
      ]);
    });

    test("a Boiron barcode is also tried under Boiron's FDA code", () {
      // SinusCalm 60 tablets: barcode 3 06969 33804 9, NDC 0220-9338-04.
      final candidates = packageNdcCandidates(
        ndcDigitsFromBarcode('306969338049')!,
      );
      expect(candidates.first, '0696-9338-04');
      expect(candidates.last, '0220-9338-04');
    });
  });

  test("every form in the FDA's homeopathic listings gets a name", () {
    // Each dosage form the FDA uses for homeopathic products (December
    // 2026), with how many listings use it, and Aurum's name for it.
    const expected = {
      'PELLET': 'Pellets', // 7565
      'LIQUID': 'Liquid', // 3304
      'SOLUTION': 'Liquid', // 424
      'SPRAY': 'Spray', // 387
      'GLOBULE': 'Globules', // 307
      'TABLET': 'Tablets', // 294
      'SOLUTION/ DROPS': 'Drops', // 271
      'CREAM': 'Cream', // 134
      'GEL': 'Gel', // 114
      'OINTMENT': 'Ointment', // 93
      'TABLET, CHEWABLE': 'Tablets', // 72
      'KIT': 'Kit', // 45
      'OIL': 'Oil', // 36
      'SYRUP': 'Syrup', // 32
      'SALVE': 'Salve', // 31
      'TABLET, ORALLY DISINTEGRATING': 'Tablets', // 29
      'PATCH': 'Patches', // 24
      'CAPSULE': 'Capsules', // 22
      'LOZENGE': 'Lozenges', // 22
      'SOAP': 'Soap', // 22
      'TABLET, SOLUBLE': 'Tablets', // 17
      'SUPPOSITORY': 'Suppositories', // 16
      'POWDER': 'Powder', // 15
      'LOTION': 'Lotion', // 14
      'RINSE': 'Rinse', // 12
      'TINCTURE': 'Tincture', // 11
      'AEROSOL, FOAM': 'Aerosol', // 6
      'SHAMPOO': 'Shampoo', // 6
      'SPRAY, METERED': 'Spray', // 5
      'BAR, CHEWABLE': 'Bars', // 3
      'CAPSULE, LIQUID FILLED': 'Capsules', // 2
      'LOTION/SHAMPOO': 'Lotion', // 2
      'AEROSOL, SPRAY': 'Spray', // 1
      'CREAM, AUGMENTED': 'Cream', // 1
      'GRANULE': 'Granules', // 1
      'INSERT': 'Inserts', // 1
      'PASTE': 'Paste', // 1
      'POWDER, DENTIFRICE': 'Powder', // 1
      'STICK': 'Sticks', // 1
      'TABLET, MULTILAYER': 'Tablets', // 1
    };
    for (final MapEntry(key: fda, value: aurum) in expected.entries) {
      expect(formFromFdaDosage(fda), aurum, reason: fda);
    }
    expect(formFromFdaDosage(null), isNull);
    expect(formFromFdaDosage('  '), isNull);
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
      // Boiron's own listings.
      expect(potencyFromFdaStrength('200 [kp_C]/200[kp_C]')?.label, '200CK');
      expect(potencyFromFdaStrength('200 [hp_X]/200[hp_X]')?.label, '200X');
      expect(potencyFromFdaStrength('10 [hp_M]/10[hp_M]')?.label, '10M');
      expect(potencyFromFdaStrength('10 mg/1'), isNull);
    });
  });
}
