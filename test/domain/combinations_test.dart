import 'package:aurum/domain/combination_directory.dart';
import 'package:aurum/domain/fda_names.dart';
import 'package:aurum/domain/known_combinations.dart';
import 'package:aurum/domain/label_reader.dart';
import 'package:aurum/domain/ndc_lookup.dart';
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
      expect(knownCombinations.length, greaterThanOrEqualTo(150));
      // One entry per formula, each with the NDCs it is listed under. A
      // form of a name is in two entries only when its NDCs tell them
      // apart (Newton's Nervousness - Anxiety liquid at 15X and at 20X).
      final byName = <String, List<String>>{};
      final ndcs = <String>{};
      for (final c in knownCombinations) {
        expect(c.forms, isNotEmpty, reason: c.name);
        expect(c.form, c.forms.first, reason: c.name);
        expect(c.ndcs, isNotEmpty, reason: c.name);
        for (final ndc in c.ndcs) {
          expect(ndcs.add(ndc), isTrue, reason: '$ndc in two formulas');
        }
        final forms = byName.putIfAbsent(c.name.toLowerCase(), () => []);
        for (final form in c.forms) {
          if (forms.contains(form)) {
            expect(knownCombinationTag(c), isNotNull, reason: c.name);
          }
          forms.add(form);
        }
      }
      // The FDA gives these species where the label prints the genus
      // alone; Aurum's list has another species under that name.
      const fdaSpecies = {
        'Drosera anglica',
        'Eucalyptus gum',
        'Grindelia hirsutula',
        'Sanicula europaea',
      };
      for (final c in knownCombinations) {
        expect(c.maker, isNotEmpty, reason: c.name);
        expect(c.ingredients.length, greaterThanOrEqualTo(2), reason: c.name);
        for (final (remedy, potency) in c.ingredients) {
          if (!fdaSpecies.contains(remedy)) {
            expect(
              remedyCatalog,
              contains(remedy),
              reason: '${c.name}: $remedy',
            );
          }
          expect(Potency.tryParse(potency), isNotNull, reason: c.name);
        }
      }
    });

    test('where forms hold different remedies, the form picks the '
        'formula; pellets or tablets when the form is unknown', () {
      final pellets = knownCombinationNamed('HemCalm')!;
      expect(pellets.form, anyOf('Pellets', 'Tablets'));
      expect(knownCombinationNamed('hemcalm', form: 'Tablets'), same(pellets));
      final ointment = knownCombinationNamed('HemCalm', form: 'ointment')!;
      expect(ointment.form, 'Ointment');
      expect(ointment.ingredients, isNot(pellets.ingredients));
      expect(knownCombinationNamed('HemCalm', form: 'Spray'), same(pellets));
      expect(knownCombinationFormulas('ColdCalm'), hasLength(2));
      expect(knownCombinationFormulas('Calms Forté'), hasLength(1));
    });

    test('forms match by their basic word, so custom forms still match', () {
      final coldCalm = knownCombinationNamed('ColdCalm')!;
      expect(coldCalm.comesAs('Tablets'), isTrue);
      expect(coldCalm.comesAs('tablet'), isTrue);
      expect(coldCalm.comesAs('Chewable tablets'), isTrue);
      expect(coldCalm.comesAs('Liquid'), isFalse);
      expect(coldCalm.comesAs(null), isFalse);
      expect(formWords('Suppositories'), {'suppositor'});
      expect(
        knownCombinationNamed('HemCalm', form: 'suppository')?.form,
        'Suppositories',
      );
    });

    test('a label naming the form picks that formula', () {
      expect(
        knownCombinationOnLabel(['BOIRON', 'HemCalm', 'Ointment'])?.form,
        'Ointment',
      );
      expect(
        knownCombinationOnLabel(['BOIRON', 'HemCalm', '96 tablets'])?.form,
        anyOf('Pellets', 'Tablets'),
      );
      expect(
        knownCombinationOnLabel(['HemCalm', 'Suppositories'])?.form,
        'Suppositories',
      );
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
        searchKnownCombinations('nervous').map((c) => c.name),
        contains('Nervousness - Anxiety'),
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

    test("Newton's Nervousness - Anxiety is as its label prints it, "
        'Valeriana at 6X and at 15X, though the FDA listing has 15X alone; '
        'its 20X liquid is another formula, told apart by NDC', () {
      final bottle = knownCombinationWithNdc('55714-2491-1')!;
      expect(bottle.name, 'Nervousness - Anxiety');
      expect(bottle.maker, 'Newton Homeopathics');
      expect(bottle.ndcs, containsAll(['55714-2491', '55714-2492']));
      expect(bottle.forms, containsAll(['Liquid', 'Pellets']));
      expect(bottle.ingredients, hasLength(22));
      expect(bottle.ingredients.where((i) => i.$1 == 'Valeriana officinalis'), [
        ('Valeriana officinalis', '6X'),
        ('Valeriana officinalis', '15X'),
      ]);
      expect(bottle.ingredients, contains(('Passiflora incarnata', '6X')));
      expect(bottle.ingredients, contains(('Kali phosphoricum', '15X')));
      expect(bottle.ingredients, contains(('Ambra grisea', '15X')));
      expect(knownCombinationPotencies(bottle), '15X, 6X');

      final stronger = knownCombinationWithNdc('55714-4783')!;
      expect(stronger.name, bottle.name);
      expect(stronger, isNot(same(bottle)));
      expect(knownCombinationPotencies(stronger), '20X, 11X');
      expect(knownCombinationTag(bottle), 'NDC 55714-2491, 55714-2492');
      expect(knownCombinationTag(stronger), 'NDC 55714-4783');
      // A brand whose forms differ needs no NDC to tell them apart.
      expect(knownCombinationTag(knownCombinationNamed('HemCalm')!), isNull);

      // On a label photo, the printed NDC picks the formula.
      expect(
        knownCombinationOnLabel([
          'NEWTON',
          'Nervousness - Anxiety',
          'NDC 55714-4783-1',
        ]),
        same(stronger),
      );
    });

    test("a scanned barcode of a checked formula gets the label's "
        "remedies, not the FDA's structured list", () {
      final draft = draftFromOpenFdaResult(
        {
          'product_ndc': '55714-2491',
          'brand_name': 'Nervousness - Anxiety',
          'labeler_name': 'Newton Laboratories, Inc.',
          'dosage_form': 'LIQUID',
          'active_ingredients': [
            {'name': 'VALERIAN', 'strength': '15 [hp_X]/mL'},
            {'name': 'ACONITUM NAPELLUS', 'strength': '15 [hp_X]/mL'},
          ],
          'packaging': [
            {'package_ndc': '55714-2491-1', 'description': '1 BOTTLE'},
          ],
        },
        barcode: '355714249113',
        packageNdc: '55714-2491-1',
      )!;
      expect(draft.kind, ProductKind.combination);
      expect(draft.name, 'Nervousness - Anxiety');
      expect(draft.form, 'Liquid');
      expect(draft.ingredients, hasLength(22));
      expect(
        draft.ingredients.map((i) => i.label),
        containsAll(['Valeriana officinalis 6X', 'Valeriana officinalis 15X']),
      );
    });

    test('where the label and the FDA listing disagree, the label is '
        'written', () {
      List<(String, String)> of(String ndc) =>
          knownCombinationWithNdc(ndc)!.ingredients;
      // Zeel: Symphytum officinale, which the FDA lists as coriander.
      expect(of('51885-9489'), contains(('Symphytum officinale', '8X')));
      expect(
        of('51885-9489').map((i) => i.$1),
        isNot(contains('Coriandrum sativum')),
      );
      // Traumeel ointment: mother tinctures; "Echinacea" is the one
      // species the FDA lists.
      expect(of('51885-9487'), contains(('Echinacea angustifolia', 'MT')));
      expect(of('51885-9487'), contains(('Calendula officinalis', 'MT')));
      // T-Relief tablets: Aconitum 3X, not the FDA's 3M.
      expect(of('62795-1034'), contains(('Aconitum napellus', '3X')));
      // Seasonal Allergy Relief: the six on the box; the FDA's "cucumber"
      // is Luffa, the sponge cucumber.
      expect(of('54973-3012'), hasLength(6));
      expect(of('54973-3012'), contains(('Luffa operculata', '12X')));
      // Newton Digestive Care: 20X, not the FDA's 20M.
      expect(of('55714-4860'), contains(('Nux vomica', '20X')));
      // A label that cannot be read whole is left out: Tummy Upset
      // prints no potencies.
      expect(knownCombinationWithNdc('55714-1531'), isNull);
    });

    test("every Boiron and Hyland's combination, read as its label "
        'prints it; single remedies are not combinations', () {
      List<(String, String)> of(String ndc) =>
          knownCombinationWithNdc(ndc)!.ingredients;
      // "Rumex crispus 6 HPUS": a number with no scale, still read.
      expect(of('0220-9065'), contains(('Rumex crispus', '6C')));
      expect(of('0220-9065'), contains(('Spongia tosta', '3C')));
      // A bracket left open does not hide the next remedy.
      expect(of('0220-9033'), contains(('Rumex crispus', '6C')));
      expect(
        knownCombinationWithNdc('54973-4126')!.name,
        'Leg Cramps With Arnica',
      );
      expect(of('54973-4126'), contains(('Magnesia phosphorica', '5X')));
      expect(knownCombinationWithNdc('0220-9049')!.name, 'Children ColdCalm');
      expect(
        knownCombinationNamed('Sinuscalm Allergy')!.name,
        'SinusCalm Allergy',
      );
      // Influenzinum lists its strains with the FDA, but is one remedy.
      expect(knownCombinationWritten('Influenzinum'), isNull);
      expect(knownCombinationWithNdc('0220-2727'), isNull);
    });

    test('FDA names that hid a different remedy now read right', () {
      // Roasted coffee is Coffea tosta, not Coffea cruda.
      expect(remedyNameFromFda('ARABICA COFFEE BEAN, ROASTED'), 'Coffea tosta');
      expect(remedyNameFromFda('AMERICAN GINSENG'), 'Ginseng quinquefolium');
      expect(remedyNameFromFda('SULFUR IODIDE'), 'Sulphur iodatum');
      expect(remedyNameFromFda('CENTAUREA BENEDICTA'), 'Carduus benedictus');
      expect(
        remedyNameFromFda('DIBASIC POTASSIUM PHOSPHATE'),
        'Kali phosphoricum',
      );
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
