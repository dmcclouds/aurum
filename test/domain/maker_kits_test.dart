import 'package:aurum/domain/maker_kits.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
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

  test('a kit fills slots 1 to N of its case with its maker and form', () {
    var n = 0;
    final products = _kit('helios-basic-36').products(
      caseLocationId: 'case',
      newId: () => 'p${n++}',
      now: DateTime.utc(2026),
    );
    expect(products, hasLength(36));
    expect(products.map((p) => p.places.single), [
      for (var i = 1; i <= 36; i++) Stock(locationId: 'case', slot: i),
    ]);
    expect(products.first.title, 'Aconitum napellus 30C');
    expect(products.every((p) => p.maker == 'Helios'), isTrue);
    expect(products.every((p) => p.form == 'Pellets'), isTrue);
    expect(
      _kit('boiron-practical-homeopathy-home').potencies,
      '200CK, 30C, 6C, 12X, 6X',
    );
  });
}
