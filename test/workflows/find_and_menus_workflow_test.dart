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
  await app.repo.saveLocation(
    Location(
      id: 'kit',
      name: 'Kit',
      slotCount: 2,
      createdAt: _t,
      updatedAt: _t,
    ),
  );
}

Product _arnica({int count = 1}) => testProduct(
  'a',
  'Arnica montana',
  potency: '30C',
  locationId: 'k',
  count: count,
  barcode: _code,
).copyWith(maker: () => 'Boiron');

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

  testWidgets('Find shows how many and where, with − and + in the sheet, and '
      'opens the product', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica(count: 2));
    await app.launch(tester);

    await _scan(tester);
    expect(find.text('2 in inventory'), findsOneWidget);
    expect(find.text('Boiron'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-0')));
    expect((await _stored(app)).isOut, isTrue);
    expect(
      find.text('Arnica montana 30C: out · Removed from Kitchen'),
      findsOneWidget,
      reason: 'told in the sheet',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('sheet-To Buy')));
    expect((await _stored(app)).reorder, ReorderState.needed);

    await tapAndSettle(tester, find.byKey(const ValueKey('found-open')));
    expect(find.byKey(const ValueKey('detail-out')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Find: Add to To Buy, with Undo in the sheet', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await _scan(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('list-a')));
    expect((await _stored(app)).reorder, ReorderState.needed);
    expect(find.text('Take off To Buy'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('sheet-undo')));
    expect((await _stored(app)).reorder, ReorderState.none);
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold a product: its places, Move and Open, and no '
      'Delete', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Arnica montana').first);
    await tester.longPress(find.byKey(const ValueKey('product-a')));
    await settle(tester);
    expect(find.text('Delete'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-plus-0')));
    expect((await _stored(app)).quantity, 2);

    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('how-many-ok')));
    await tapAndSettle(tester, find.text('Car').last);
    expect((await _stored(app)).places, const [
      Stock(locationId: 'c', count: 2),
    ]);
    expect(find.text('Moved to Car'), findsOneWidget, reason: 'in the sheet');

    await tapAndSettle(tester, find.byKey(const ValueKey('menu-open')));
    expect(headerStat('2', 'in all'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Delete product on its page asks first, with Undo', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));

    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    expect(find.text('Delete Arnica montana 30C?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.product('a'), isNull);
    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.product('a'), isNotNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select: Move checks first: into a case without a free slot for '
      'every bottle nothing moves; Choose another; then it moves, asking '
      'first', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(count: 2),
      testProduct('b', 'Belladonna', potency: '30C', locationId: 'c', count: 2),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('select')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-b')));
    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-move')));
    await tapAndSettle(tester, find.text('Kit  ·  2 slots').last);
    expect(find.text('Not enough room in Kit'), findsOneWidget);
    expect(
      find.text(
        'These 2 products need 4 slots. Kit has 2 free. Nothing was '
        'moved.',
      ),
      findsOneWidget,
    );
    expect((await _stored(app)).places, const [
      Stock(locationId: 'k', count: 2),
    ]);
    expect((await app.repo.product('b'))!.places, const [
      Stock(locationId: 'c', count: 2),
    ]);

    await tapAndSettle(tester, find.byKey(const ValueKey('choose-another')));
    expect(find.text('Move to'), findsOneWidget);
    await tapAndSettle(tester, find.text('Car').last);
    expect(find.text('Move 2 products to Car?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Move').last);
    expect((await _stored(app)).places, const [
      Stock(locationId: 'c', count: 2),
    ]);
    expect(find.text('Moved to Car'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect((await _stored(app)).places, const [
      Stock(locationId: 'k', count: 2),
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select: Move into a case with room gives each bottle a free '
      'slot', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica(count: 2));
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('select')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-move')));
    await tapAndSettle(tester, find.text('Kit  ·  2 slots').last);
    expect(find.text('Not enough room in Kit'), findsNothing);
    await tapAndSettle(tester, find.text('Move').last);
    expect((await _stored(app)).places, const [
      Stock(locationId: 'kit', slot: 1),
      Stock(locationId: 'kit', slot: 2),
    ]);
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
    expect(find.byKey(const ValueKey('bulk-level')), findsNothing);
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
  testWidgets('Select all, then none; delete them all, and Undo puts them '
      'all back on the list', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(),
      testProduct('b', 'Belladonna', potency: '30C', locationId: 'k'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('select')));
    await tapAndSettle(tester, find.byKey(const ValueKey('select-all')));
    expect(find.text('2 selected'), findsOneWidget);
    // All selected: the same place now selects none.
    expect(find.byKey(const ValueKey('select-all')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('select-none')));
    expect(find.text('0 selected'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('select-all')));

    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-delete')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.products(), isEmpty);
    await tapAndSettle(tester, find.text('Undo'));

    expect(await app.repo.products(), hasLength(2));
    expect(find.byKey(const ValueKey('product-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-b')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
