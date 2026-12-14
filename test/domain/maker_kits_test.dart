import 'package:aurum/domain/maker_kits.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

MakerKit _kit(String id) => makerKits.singleWhere((k) => k.id == id);

void main() {
  test('each kit holds as many bottles as its maker says', () {
    const counts = {
      'helios-basic-18': 18,
      'helios-basic-36': 36,
      'helios-travel-36': 36,
      'helios-childbirth-18': 18,
      'helios-accident-emergency-18': 18,
      'washington-30c-50': 50,
      'washington-200c-50': 50,
      'boiron-homeofamily': 32,
      'boiron-homeotravel': 16,
      'boiron-practical-homeopathy-home': 48,
    };
    expect(makerKits.map((k) => k.id).toSet(), counts.keys.toSet());
    for (final entry in counts.entries) {
      expect(
        _kit(entry.key).remedies,
        hasLength(entry.value),
        reason: entry.key,
      );
    }
  });

  test(
    'every remedy is spelled as Aurum spells it and every potency reads',
    () {
      for (final kit in makerKits) {
        for (final (name, potency) in kit.remedies) {
          expect(remedyCatalog, contains(name), reason: '${kit.id}: $name');
          expect(
            Potency.tryParse(potency),
            isNotNull,
            reason: '${kit.id}: $potency',
          );
        }
      }
    },
  );

  test('a kit without repeats lists each remedy once', () {
    for (final kit in makerKits.where((k) => k.id != 'boiron-homeofamily')) {
      final names = kit.remedies.map((r) => r.$1).toList();
      expect(names.toSet(), hasLength(names.length), reason: kit.id);
    }
  });

  test('as a template, a kit fills slots 1 to N with its maker and form', () {
    final template = _kit('helios-basic-36').template;
    expect(template.slotCount, 36);
    expect(template.slots.map((s) => s.slot), List.generate(36, (i) => i + 1));
    expect(template.slots.first.title, 'Aconitum napellus 30C');
    expect(template.slots.every((s) => s.maker == 'Helios'), isTrue);
    expect(template.slots.every((s) => s.form == 'Pellets'), isTrue);
    expect(
      _kit('boiron-practical-homeopathy-home').potencies,
      '200CK, 30C, 6C, 12X, 6X',
    );
  });
}
