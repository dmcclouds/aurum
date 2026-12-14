import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);

Future<void> _kitchen(TestApp app) => app.repo.saveLocation(
  Location(id: 'k', name: 'Kitchen', createdAt: _t, updatedAt: _t),
);

Product _arnica({int quantity = 1}) => testProduct(
  'a',
  'Arnica montana',
  potency: '30C',
  locationId: 'k',
).copyWith(maker: () => 'Boiron', quantity: quantity);

void main() {
  testWidgets('adding what you already have in the same place adds to it', (
    tester,
  ) async {
    final app = TestApp.create();
    await _kitchen(app);
    await app.repo.saveProduct(_arnica(quantity: 2));
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-like-this')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-plus')));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('quantity-value'))).data,
      '2',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    expect(find.text('You already have this'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-it')));

    final products = await app.repo.products();
    expect(products, hasLength(1), reason: 'no second entry');
    expect(products.single.quantity, 4);
    expect(find.text('Added to Arnica montana 30C. You have 4.'), findsOne);

    // Keeping it separate is still possible.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-like-this')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await tapAndSettle(tester, find.byKey(const ValueKey('keep-separate')));
    expect(await app.repo.products(), hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('the same remedy in another place is its own product', (
    tester,
  ) async {
    final app = TestApp.create();
    await _kitchen(app);
    await app.repo.saveLocation(
      Location(id: 'car', name: 'Car', createdAt: _t, updatedAt: _t),
    );
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, find.text('Arnica montana 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-like-this')));
    await tapAndSettle(tester, find.byKey(const ValueKey('location')));
    await tapAndSettle(tester, find.text('Car'));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    expect(find.text('You already have this'), findsNothing);
    final products = await app.repo.products();
    expect(products.map((p) => p.locationId), unorderedEquals(['k', 'car']));
    await app.close(tester);
  }, variant: ios);

  testWidgets('the product screen sets the quantity, and Empty opens the next '
      'one', (tester) async {
    final app = TestApp.create();
    await _kitchen(app);
    await app.repo.saveProduct(_arnica(quantity: 3));
    await app.launch(tester);
    await showProducts(tester);
    // Shown as "×3"; finders read the spoken label.
    expect(find.text('Arnica montana 30C, 3 of them'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus')));
    expect((await app.repo.product('a'))!.quantity, 2);

    await tapAndSettle(tester, find.byKey(const ValueKey('level-empty')));
    var product = (await app.repo.product('a'))!;
    expect(product.quantity, 1);
    expect(product.level, StockLevel.full);
    expect(product.reorder, ReorderState.none);
    expect(find.text('Opened the next one. 1 left.'), findsOneWidget);

    await tapAndSettle(tester, find.text('Undo'));
    product = (await app.repo.product('a'))!;
    expect(product.quantity, 2);

    // Minus stops at 1: deleting is how to have none.
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus')));
    expect((await app.repo.product('a'))!.quantity, 1);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the count includes every bottle', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C').copyWith(quantity: 5),
      testProduct('b', 'Belladonna', potency: '30C').copyWith(quantity: 5),
      testProduct('c', 'Sepia', potency: '200C').copyWith(quantity: 5),
    ]);
    await app.launch(tester);

    // Three products of five each.
    expect(find.text('15 products'), findsOneWidget);
    await showProducts(tester);
    expect(find.text('15 products'), findsOneWidget);

    await enter(tester, find.byType(EditableText).first, 'sepia');
    expect(find.text('5 of 15 products'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy card says what a product without a potency is', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('m', 'Calendula officinalis').copyWith(
        maker: () => 'Weleda',
        form: () => 'Mother tincture',
        sizeAmount: () => 30,
        sizeUnit: () => 'ml',
      ),
      Product(
        id: 'g',
        kind: ProductKind.combination,
        name: 'Arnicare',
        ingredients: [
          Ingredient(name: 'Arnica montana', potency: Potency.tryParse('1X')),
        ],
        createdAt: _t,
        updatedAt: _t,
      ),
    ]);
    await app.launch(tester);

    expect(find.text('Weleda · Mother tincture · 30 ml'), findsOneWidget);
    await showProducts(tester);
    expect(find.text('1 remedy'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
