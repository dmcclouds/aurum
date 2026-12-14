import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);

Location _place(String id, String name, {String? parent, int? slots}) =>
    Location(
      id: id,
      name: name,
      parentId: parent,
      slotCount: slots,
      createdAt: _t,
      updatedAt: _t,
    );

void main() {
  group('contentsAfterMoving', () {
    test('moves products and the places inside, not the place itself', () {
      final a = _place('a', 'Container A');
      final b = _place('b', 'Container B');
      final shelf = _place('s', 'Shelf', parent: 'a');
      final moved = contentsAfterMoving(
        a,
        b,
        [a, b, shelf],
        [
          testProduct('1', 'Arnica montana', locationId: 'a'),
          testProduct('2', 'Sepia', locationId: 's'),
          testProduct('3', 'Sulphur', locationId: 'b'),
        ],
        _t,
      );
      expect(moved.products.map((p) => p.id), ['1']);
      expect(moved.products.single.locationId, 'b');
      expect(moved.locations.single.id, 's');
      expect(moved.locations.single.parentId, 'b');
    });

    test('into a case, slots are kept when free and cleared when not', () {
      final a = _place('a', 'Old case', slots: 10);
      final b = _place('b', 'New case', slots: 4);
      final moved = contentsAfterMoving(
        a,
        b,
        [a, b],
        [
          testProduct('1', 'Arnica montana', locationId: 'a', slot: 1),
          testProduct('2', 'Belladonna', locationId: 'a', slot: 2),
          testProduct('3', 'Calendula', locationId: 'a', slot: 9),
          testProduct('x', 'Sulphur', locationId: 'b', slot: 2),
        ],
        _t,
      );
      final slots = {for (final p in moved.products) p.id: p.slot};
      expect(slots, {'1': 1, '2': null, '3': null});
    });

    test('out of a case into a plain place, slots are cleared', () {
      final a = _place('a', 'Case', slots: 4);
      final b = _place('b', 'Drawer');
      final moved = contentsAfterMoving(
        a,
        b,
        [a, b],
        [testProduct('1', 'Arnica montana', locationId: 'a', slot: 3)],
        _t,
      );
      expect(moved.products.single.slot, isNull);
    });
  });

  testWidgets('Move contents empties a place into another, then offers to '
      'delete it', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('a', 'Container A'));
    await app.repo.saveLocation(_place('b', 'Container B'));
    await app.repo.saveProducts([
      testProduct('1', 'Arnica montana', potency: '30C', locationId: 'a'),
      testProduct('2', 'Sepia', potency: '200C', locationId: 'a'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Container A'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Move contents'));
    expect(find.text('Move contents to'), findsOneWidget);
    await tapAndSettle(tester, find.text('Container B').last);

    expect(
      (await app.repo.products()).every((p) => p.locationId == 'b'),
      isTrue,
    );
    expect(find.text('Delete Container A?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Delete').last);

    expect((await app.repo.locations()).map((l) => l.id), ['b']);
    expect(find.text('Moved 2 products to Container B'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('keeping the emptied place is one tap', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('a', 'Container A'));
    await app.repo.saveLocation(_place('b', 'Container B'));
    await app.repo.saveProduct(
      testProduct('1', 'Arnica montana', potency: '30C', locationId: 'a'),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Container A'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Move contents'));
    await tapAndSettle(tester, find.text('Container B').last);
    await tapAndSettle(tester, find.text('Cancel').last);

    expect((await app.repo.locations()).length, 2);
    expect((await app.repo.product('1'))!.locationId, 'b');
    await app.close(tester);
  }, variant: ios);
}
