import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/quick_entry.dart';
import 'package:aurum/domain/remedy_catalog.dart';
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
  });

  group('searchRemedyNames', () {
    test('an abbreviation comes first', () {
      expect(searchRemedyNames('arn').first, 'Arnica montana');
      expect(searchRemedyNames('nux-v').first, 'Nux vomica');
      expect(searchRemedyNames('Nat m.').first, 'Natrum muriaticum');
    });

    test('matches the start of each word in order', () {
      expect(searchRemedyNames('rhus tox'), contains('Rhus toxicodendron'));
      expect(searchRemedyNames('kali bi').first, 'Kali bichromicum');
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
