import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// Records exactly as earlier versions stored them (and synced them through
/// iCloud). Every later change must still read them, show them and save
/// them back without losing or changing anything the user entered.
final _olderRecords = <Map<String, Object?>>[
  {
    // A form since dropped from the built-in list, and Korsakovian written
    // the old way, "200K".
    'id': 'p1',
    'kind': 'single',
    'name': 'Sepia',
    'potency': '200K',
    'form': 'Dilution',
    'quantity': 2,
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    'id': 'p2',
    'kind': 'single',
    'name': 'Calendula officinalis',
    'potency': 'MT',
    'form': 'Mother tincture',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    // A combination from a barcode lookup before FDA names were mapped:
    // its ingredient names stay as the user saved them.
    'id': 'p3',
    'kind': 'combination',
    'name': 'Coldcalm',
    'ingredients': [
      {'name': 'Onion', 'potency': '3C'},
      {'name': 'Atropa belladonna', 'potency': '6C'},
    ],
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    // Before places (2026-12): one location, a slot, a quantity, and the
    // per-bottle details since removed.
    'id': 'p4',
    'kind': 'single',
    'name': 'Nux vomica',
    'potency': '30C',
    'locationId': 'caseB',
    'slot': 4,
    'quantity': 3,
    'level': 'low',
    'expiresOn': '2027-03-01',
    'lot': 'L22',
    'price': 7.5,
    'vendor': 'Shop',
    'reorder': 'ordered',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
];

void main() {
  test('records stored by earlier versions read back with every value', () {
    final products = _olderRecords.map(Product.fromJson).toList();

    expect(products[0].form, 'Dilution');
    expect(products[0].potency, const Potency(PotencyScale.korsakovian, 200));
    expect(products[0].potency!.label, '200CK');
    expect(products[0].quantity, 2);
    expect(products[1].form, 'Mother tincture');
    expect(products[1].potency, Potency.motherTincture);
    expect(products[2].ingredients.map((i) => i.label), [
      'Onion 3C',
      'Atropa belladonna 6C',
    ]);
    expect(products[3].places, const [
      Stock(locationId: 'caseB', slot: 4, count: 3),
    ]);
    expect(products[3].reorder, ReorderState.needed);

    // Written and read again, nothing changes.
    for (final product in products) {
      expect(Product.fromJson(product.toJson()), product);
    }
  });

  test('a potency the new version writes reads in the way the older one '
      'parsed it', () {
    // "200CK" is what this version now stores; older versions parsed it
    // with the same rule, so devices on either version agree.
    expect(Potency.tryParse('200CK'), Potency.tryParse('200K'));
  });

  testWidgets('editing an older product keeps a form no longer in the list', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(Product.fromJson(_olderRecords[0]));
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-p1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit')));
    final chip = find.widgetWithText(ChoiceChip, 'Dilution');
    await reveal(tester, chip);
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.product('p1'))!;
    expect(saved.form, 'Dilution');
    expect(saved.potency, const Potency(PotencyScale.korsakovian, 200));
    expect(saved.quantity, 2);
    await app.close(tester);
  }, variant: ios);
}
