import 'dart:async';

import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/product_draft.dart';
import 'package:aurum/features/capture/capture.dart';
import 'package:aurum/features/inventory/inventory_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);
const _code = '0306960123456';

Future<void> _places(TestApp app) async {
  await app.repo.saveLocation(
    Location(id: 'k', name: 'Kitchen', createdAt: _t, updatedAt: _t),
  );
  await app.repo.saveLocation(
    Location(id: 'c', name: 'Car', createdAt: _t, updatedAt: _t),
  );
}

Product _arnica({int quantity = 1}) => testProduct(
  'a',
  'Arnica montana',
  potency: '30C',
  locationId: 'k',
  barcode: _code,
).copyWith(maker: () => 'Boiron', quantity: quantity);

/// Opens the sheet a barcode scan shows, as if [_code] had been scanned.
Future<void> _scan(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(
    showFoundSheet(
      context,
      const DirectoryMatch(_code, ProductDraft(name: 'Arnica montana')),
    ),
  );
  await settle(tester);
}

Future<Product> _stored(TestApp app) async => (await app.repo.product('a'))!;

void main() {
  testWidgets('scanning something known but not owned says what it is, '
      'to add it', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(
      showFoundSheet(
        context,
        DirectoryMatch(
          '306969338049',
          ProductDraft(
            kind: ProductKind.combination,
            name: 'SinusCalm',
            maker: 'Boiron',
            form: 'Tablets',
          ),
        ),
      ),
    );
    await settle(tester);

    expect(find.text('Not in inventory'), findsOneWidget);
    expect(find.text('SinusCalm'), findsOneWidget);
    expect(find.text('Boiron · Tablets'), findsOneWidget);
    expect(find.text('Add it'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('scan, then Empty: the last one goes on the list in one tap', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await _scan(tester);
    expect(find.text('1 in inventory'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quick-empty-a')));

    final product = await _stored(app);
    expect(product.level, StockLevel.empty);
    expect(product.reorder, ReorderState.needed);
    expect(find.text('Empty · added to Reorder list'), findsOneWidget);
    expect(find.text('On Reorder list'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('with spares, Used one opens the next, and Undo puts it back', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica(quantity: 3));
    await app.launch(tester);

    await _scan(tester);
    expect(find.text('Used one'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quick-empty-a')));
    expect((await _stored(app)).quantity, 2);
    expect((await _stored(app)).reorder, ReorderState.none);
    expect(find.text('Next one opened · 2 left'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('found-undo')));
    expect((await _stored(app)).quantity, 3);
    await app.close(tester);
  }, variant: ios);

  testWidgets('scan, then Low or Add to list', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica(quantity: 2));
    await app.launch(tester);

    await _scan(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('quick-low-a')));
    // A spare is still on the shelf, so Low alone does not reorder.
    expect((await _stored(app)).level, StockLevel.low);
    expect((await _stored(app)).reorder, ReorderState.none);

    await tapAndSettle(tester, find.byKey(const ValueKey('quick-list-a')));
    expect((await _stored(app)).reorder, ReorderState.needed);
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold a scanned product for more: quantity and move', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await _scan(tester);
    await tester.longPress(find.byKey(const ValueKey('found-a')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-plus')));
    expect((await _stored(app)).quantity, 2);

    await tester.longPress(find.byKey(const ValueKey('found-a')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-move')));
    await tapAndSettle(tester, find.text('Car').last);
    expect((await _stored(app)).locationId, 'c');
    expect(find.text('Moved'), findsOneWidget, reason: 'told in the sheet');
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold on a remedy page sets the level without '
      'opening the product', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Arnica montana').first);
    final row = find.byKey(const ValueKey('product-a'));
    await tester.longPress(row);
    await settle(tester);
    await tapAndSettle(tester, find.text('Half').last);

    expect((await _stored(app)).level, StockLevel.half);
    expect(row, findsOneWidget, reason: 'still on the remedy page');
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold, then Delete, with Undo', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.repo.saveProduct(
      testProduct('b', 'Arnica montana', potency: '200C', locationId: 'k'),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Arnica montana').first);
    await tester.longPress(find.byKey(const ValueKey('product-a')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-delete')));
    expect(find.text('Delete Arnica montana 30C?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Delete').last);

    expect(await app.repo.product('a'), isNull);
    expect(find.text('Deleted Arnica montana 30C'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.product('a'), isNotNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select on Inventory: choose products and delete them', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(),
      testProduct('b', 'Belladonna', potency: '30C', locationId: 'k'),
      testProduct('c', 'Sepia', potency: '200C', locationId: 'c'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('select')));
    expect(find.text('0 selected'), findsOneWidget);
    // Nothing selected: Delete does nothing.
    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-delete')));
    expect(find.text('Delete 0 products?'), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-b')));
    expect(find.text('2 selected'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-delete')));
    await tapAndSettle(tester, find.text('Delete').last);

    expect((await app.repo.products()).map((p) => p.id), ['c']);
    await app.close(tester);
  }, variant: ios);
}
