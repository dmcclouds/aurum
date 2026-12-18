import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/quick_entry.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:aurum/domain/remedy_names.dart';
import 'package:aurum/domain/text_normalize.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veralume_domain/domain/observation/name_catalog.dart';

void main() {
  group('remedy catalog', () {
    test('contains every VeraLume remedy with the same spelling', () {
      // VeraLume matches an owned remedy by name later; a respelling here
      // would make the two apps disagree about the same remedy.
      expect(remedyCatalog, containsAll(remedyNameCatalog));
    });

    test('every abbreviation resolves to a name in the catalog', () {
      for (final entry in remedyAbbreviations.entries) {
        expect(remedyCatalog, contains(entry.value), reason: entry.key);
        expect(entry.key, matches(RegExp(r'^[a-z0-9]+$')), reason: entry.key);
      }
    });

    test('is a full dispensary list, not just the common remedies', () {
      expect(remedyCatalog.length, greaterThan(400));
      expect(remedyCatalog.length, remedyCatalog.toSet().length);
    });

    test("each family's commonest remedy is in that family", () {
      for (final entry in commonestInFamily.entries) {
        expect(remedyCatalog, contains(entry.value), reason: entry.key);
        expect(wordsOf(entry.value).first, entry.key);
      }
    });

    test('every other name resolves to a name in the catalog', () {
      for (final entry in remedyOtherNames.entries) {
        expect(remedyCatalog, contains(entry.value), reason: entry.key);
      }
    });

    test('no short form or other name points at a different remedy than '
        'a full name spelled the same', () {
      final byKey = {for (final name in remedyCatalog) compactKey(name): name};
      for (final entry in {
        ...remedyAbbreviations,
        ...remedyOtherNames,
      }.entries) {
        final same = byKey[entry.key];
        if (same != null) expect(entry.value, same, reason: entry.key);
      }
    });
  });

  group('searchRemedyNames', () {
    test('an abbreviation comes first', () {
      expect(searchRemedyNames('arn').first, 'Arnica montana');
      expect(searchRemedyNames('nux-v').first, 'Nux vomica');
      expect(searchRemedyNames('Nat m.').first, 'Natrum muriaticum');
    });

    test('single remedies before combination products, even the user\'s '
        'own: "arni" offers Arnica montana before Arnicare', () {
      final results = searchRemedyNames(
        'arni',
        extraNames: const ['Arnicare Arthritis', 'Arnica Rub Blend'],
        preferred: const {'Arnicare Arthritis', 'Arnica Rub Blend'},
        combinations: const {'Arnica Rub Blend'},
      );
      expect(results.first, 'Arnica montana');
      final singles = results.takeWhile(
        (n) => n != 'Arnicare Arthritis' && n != 'Arnica Rub Blend',
      );
      expect(results.skip(singles.length), {
        'Arnicare Arthritis',
        'Arnica Rub Blend',
      });
      // Quick entry reads the single remedy.
      expect(
        parseQuickEntry(
          'arni 30',
          ownedNames: const ['Arnica Rub Blend'],
          combinationNames: const {'Arnica Rub Blend'},
        ).name,
        'Arnica montana',
      );
    });

    test('matches the start of each word in order', () {
      expect(searchRemedyNames('rhus tox'), contains('Rhus toxicodendron'));
      expect(searchRemedyNames('kali bi').first, 'Kali bichromicum');
    });

    test('finds a remedy by another name it is sold under', () {
      expect(searchRemedyNames('Natrium chloratum').first, 'Natrum muriaticum');
      expect(searchRemedyNames('silica').first, 'Silicea');
      expect(searchRemedyNames('Actaea racemosa').first, 'Cimicifuga racemosa');
    });

    test('offers the user\'s own names, ahead of catalog ties', () {
      final results = searchRemedyNames(
        'Bach',
        extraNames: ['Bach Rescue Remedy'],
        preferred: {'Bach Rescue Remedy'},
      );
      expect(results.first, 'Bach Rescue Remedy');
    });
  });

  group('parseQuickEntry', () {
    test('reads remedy, potency and maker from one line', () {
      final draft = parseQuickEntry('arn 200 boi');
      expect(draft.name, 'Arnica montana');
      expect(draft.potency, const Potency(PotencyScale.centesimal, 200));
      expect(draft.maker, 'Boiron');
    });

    test('a maker word after the name, not a word of the name', () {
      expect(parseQuickEntry('sepia 30 bjain').maker, 'Bjain');
      final draft = parseQuickEntry('hepar sulph 6c hev');
      expect(draft.name, 'Hepar sulphuris calcareum');
      expect(draft.maker, 'Hevert');
    });

    test('reads explicit scales and multi-word abbreviations', () {
      final draft = parseQuickEntry('nux v 6x');
      expect(draft.name, 'Nux vomica');
      expect(draft.potency?.label, '6X');
      expect(draft.maker, isNull);
    });

    test('keeps an unknown name as typed, never discarding it', () {
      final draft = parseQuickEntry('zzyzx 30c');
      expect(draft.name, 'Zzyzx');
      expect(draft.potency?.label, '30C');
    });
  });
}
