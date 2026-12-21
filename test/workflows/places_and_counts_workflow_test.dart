import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);

Future<void> _places(TestApp app) async {
  await app.repo.saveLocation(
    Location(id: 'k', name: 'Kitchen', createdAt: _t, updatedAt: _t),
  );
  await app.repo.saveLocation(
    Location(id: 'car', name: 'Car', createdAt: _t, updatedAt: _t),
  );
}

Product _arnica({List<Stock> places = const [Stock(locationId: 'k')]}) =>
    testProduct(
      'a',
      'Arnica montana',
      potency: '30C',
    ).copyWith(maker: () => 'Boiron', places: places);

/// Adds Arnica montana 30C from Boiron in [place] through the Add screen,
/// stopping before Save.
Future<void> _addArnica(WidgetTester tester, String place) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('add')));
  await enter(tester, fieldIn(const ValueKey('name')), 'Arnica montana');
  await enter(tester, fieldIn(const ValueKey('potency')), '30C');
  await enter(tester, fieldIn(const ValueKey('maker')), 'Boiron');
  await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
  await tapAndSettle(tester, find.text(place).last);
}

void main() {
  testWidgets('adding what you already have adds to it, wherever it goes; '
      'Save as new product keeps it apart', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(
      _arnica(places: const [Stock(locationId: 'k', count: 2)]),
    );
    await app.launch(tester);

    await _addArnica(tester, 'Car');
    expect(find.text('You have this'), findsOneWidget);
    expect(find.text('Saving adds to it.'), findsOneWidget);
    // What it already has, then the new place.
    expect(find.text('Kitchen · 2'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-plus-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    var products = await app.repo.products();
    expect(products, hasLength(1), reason: 'no second entry');
    expect(products.single.places, const [
      Stock(locationId: 'k', count: 2),
      Stock(locationId: 'car', count: 2),
    ]);
    expect(find.text('Arnica montana 30C · 4 in all'), findsOneWidget);

    await _addArnica(tester, 'Kitchen');
    await tapAndSettle(tester, find.byKey(const ValueKey('save-as-new')));
    expect(find.text('You have this'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    products = await app.repo.products();
    expect(products, hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('another maker is not the same product', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Arnica montana');
    await enter(tester, fieldIn(const ValueKey('potency')), '30C');
    await enter(tester, fieldIn(const ValueKey('maker')), 'Helios');
    expect(find.text('You have this'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the product page: header card, To Buy last and quiet; on '
      'To Buy it says so, with Remove', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(
      _arnica(
        places: const [
          Stock(locationId: 'k', count: 2),
          Stock(locationId: 'car'),
        ],
      ),
    );
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    final header = find.byKey(const ValueKey('product-header'));
    expect(
      find.descendant(of: header, matching: find.text('Arnica montana')),
      findsOneWidget,
    );
    expect(headerStat('3', 'in all'), findsOneWidget);
    expect(headerStat('2', 'locations'), findsOneWidget);
    expect(find.widgetWithText(SectionLabel, 'Locations'), findsOneWidget);

    // After the places: below them on the page.
    final toBuy = find.byKey(const ValueKey('detail-list'));
    await reveal(tester, toBuy);
    expect(
      tester.getTopLeft(toBuy).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('add-place'))).dy,
      ),
    );
    await tapAndSettle(tester, toBuy);
    expect((await app.repo.product('a'))!.reorder, ReorderState.needed);
    expect(find.text('On To Buy'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('detail-list-remove')),
    );
    expect((await app.repo.product('a'))!.reorder, ReorderState.none);
    expect(find.text('Add to To Buy'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('on the page of a location the pill counts those kept there; '
      'elsewhere, every one', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(
        places: const [
          Stock(locationId: 'k', count: 3),
          Stock(locationId: 'car', count: 2),
        ],
      ),
    ]);
    await app.launch(tester);
    Finder pill(String text) => find.descendant(
      of: find.byKey(const ValueKey('product-a')),
      matching: find.text(text),
    );
    await showProducts(tester);
    expect(pill('×5'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kitchen').first);
    expect(pill('×3'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a product row shows its state as pills: how many, Out, To '
      'Buy; one location is headed Location', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(places: const [Stock(locationId: 'k', count: 2)]),
      testProduct(
        'b',
        'Belladonna',
        potency: '30C',
      ).copyWith(places: const [], reorder: ReorderState.needed),
    ]);
    await app.launch(tester);
    await showProducts(tester);
    Finder pill(String id, String text) => find.descendant(
      of: find.byKey(ValueKey('product-$id')),
      matching: find.text(text),
    );
    expect(pill('a', '×2'), findsOneWidget);
    expect(pill('b', 'Out'), findsOneWidget);
    expect(pill('b', 'To Buy'), findsOneWidget);
    expect(pill('b', '×1'), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    expect(find.widgetWithText(SectionLabel, 'Location'), findsOneWidget);
    expect(find.widgetWithText(SectionLabel, 'Locations'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('− and + change one place; the last one going says Out, with '
      'Undo and To Buy', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(
      _arnica(
        places: const [
          Stock(locationId: 'k', count: 2),
          Stock(locationId: 'car'),
        ],
      ),
    );
    await app.launch(tester);
    await showProducts(tester);
    expect(find.text('Kitchen 2 · +1 more'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    expect(headerStat('3', 'in all'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-plus-1')));
    expect((await app.repo.product('a'))!.places.last.count, 2);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-1')));
    expect((await app.repo.product('a'))!.places, const [
      Stock(locationId: 'k', count: 2),
    ]);

    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-0')));
    var product = (await app.repo.product('a'))!;
    expect(product.isOut, isTrue, reason: 'kept, with none left');
    expect(product.reorder, ReorderState.none, reason: 'offered, not done');
    expect(find.text('Arnica montana 30C: out · Kept in Kitchen'), findsOne);
    expect(find.byKey(const ValueKey('detail-out')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('message-To Buy')));
    product = (await app.repo.product('a'))!;
    expect(product.reorder, ReorderState.needed);
    expect(product.lastPlace, const Stock(locationId: 'k'));

    // Its place is kept, at 0: + restocks it there.
    expect(find.text('Out · kept for the next one'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-plus-0')));
    expect((await app.repo.product('a'))!.places, const [
      Stock(locationId: 'k'),
    ]);
    expect(find.text('Back in Kitchen'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('quantity-minus-0')));
    // Not being replaced: Remove from Kitchen lets the place go.
    await tapAndSettle(tester, find.byKey(const ValueKey('kept-remove-a')));
    product = (await app.repo.product('a'))!;
    expect((product.isOut, product.keptPlace), (true, null));
    expect(find.text('Out · kept for the next one'), findsNothing);
    await tapAndSettle(tester, find.text('Undo'));
    expect(
      (await app.repo.product('a'))!.keptPlace,
      const Stock(locationId: 'k'),
    );

    await goBack(tester);
    // On the list: Out, and where its place is kept.
    expect(find.text('Kitchen'), findsWidgets);
    expect(find.byKey(const ValueKey('out-label')), findsOneWidget);
    expect(find.byKey(const ValueKey('to-buy-label')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Move asks how many only when there is more than one', (
    tester,
  ) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(
      _arnica(places: const [Stock(locationId: 'k', count: 3)]),
    );
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));

    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
    expect(find.text('How many?'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('quantity-minus-how-many')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('how-many-ok')));
    await tapAndSettle(tester, find.text('Car').last);
    expect((await app.repo.product('a'))!.places, const [
      Stock(locationId: 'k'),
      Stock(locationId: 'car', count: 2),
    ]);
    expect(find.text('Moved to Car'), findsOneWidget);

    // One in the kitchen: straight to where.
    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
    expect(find.text('How many?'), findsNothing);
    await tapAndSettle(tester, find.text('Car').last);
    expect((await app.repo.product('a'))!.places, const [
      Stock(locationId: 'car', count: 3),
    ]);

    await tapAndSettle(tester, find.text('Undo'));
    expect((await app.repo.product('a'))!.places, hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Locations: each location in two lines, where it sits over '
      'what it is in, with − and + on every row', (tester) async {
    final app = TestApp.create();
    final service = app.services.inventory;
    final kitchen = await service.createLocation(name: 'Kitchen');
    final desk = await service.createLocation(
      name: 'Desk',
      parentId: kitchen.id,
    );
    final box = await service.createLocation(
      name: 'Container A',
      parentId: desk.id,
      slotCount: 20,
    );
    final basement = await service.createLocation(name: 'Basement');
    await app.repo.saveProduct(
      _arnica(
        places: [
          Stock(locationId: basement.id),
          Stock(locationId: box.id, slot: 14, count: 2),
          const Stock(),
        ],
      ),
    );
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));

    expect(find.text('Basement'), findsOneWidget);
    expect(find.byKey(const ValueKey('place-within-0')), findsNothing);
    expect(find.text('Container A · Slot 14'), findsOneWidget);
    expect(find.text('Kitchen › Desk'), findsOneWidget);
    expect(find.text('No location'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('quantity-plus-$i')), findsOneWidget);
    }
    // VoiceOver reads the whole path.
    final row = tester
        .getSemantics(find.byKey(const ValueKey('place-name-1')))
        .getSemanticsData();
    expect(row.label, contains('Kitchen › Desk › Container A · Slot 14'));
    expect(find.text('Add to another location'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Locations gives a location its whole name on one line, and '
      'tapping it moves', (tester) async {
    final app = TestApp.create();
    final basement = await app.services.inventory.createLocation(
      name: 'Basement',
    );
    final kitchen = await app.services.inventory.createLocation(
      name: 'Kitchen',
    );
    await app.repo.saveProduct(
      _arnica(
        places: [
          Stock(locationId: basement.id, count: 12),
          Stock(locationId: kitchen.id),
        ],
      ),
    );
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));

    // No Move… button: the name has the room, so it does not wrap.
    expect(find.text('Move…'), findsNothing);
    expect(
      tester.getSize(find.text('Basement')).height,
      tester.getSize(find.text('Kitchen')).height,
    );
    // VoiceOver: "Basement … Move".
    final name = tester
        .getSemantics(find.byKey(const ValueKey('place-name-0')))
        .getSemanticsData();
    expect(name.label, contains('Basement'));
    expect(name.hint, 'Move');
    expect(name.hasAction(SemanticsAction.tap), isTrue);

    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
    expect(find.text('How many?'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Add to another place keeps some somewhere else', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProduct(_arnica());
    await app.launch(tester);
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));

    await tapAndSettle(tester, find.byKey(const ValueKey('add-place')));
    await tapAndSettle(tester, find.text('Car').last);
    expect((await app.repo.product('a'))!.places, const [
      Stock(locationId: 'k'),
      Stock(locationId: 'car'),
    ]);
    expect(headerStat('2', 'in all'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Products counts every one; Remedies, each remedy once, then '
      'combinations and other products', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C', count: 5),
      testProduct('a2', 'Arnica montana', potency: '200C', count: 2),
      testProduct('b', 'Belladonna', potency: '30C', count: 5),
      testProduct('c', 'Sepia', potency: '200C', count: 3),
    ]);
    await app.launch(tester);

    expect(find.text('3 remedies'), findsOneWidget);
    await app.repo.saveProducts([
      testProduct('k', 'Dropper bottles').copyWith(kind: ProductKind.other),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('3 remedies · 1 other product'), findsOneWidget);
    await enter(tester, find.byType(EditableText).first, 'sepia');
    expect(find.text('1 of 3 remedies'), findsOneWidget);
    await enter(tester, find.byType(EditableText).first, '');
    await showProducts(tester);
    expect(find.text('16 products'), findsOneWidget);

    await enter(tester, find.byType(EditableText).first, 'sepia');
    expect(find.text('3 of 16 products'), findsOneWidget);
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

  testWidgets('two makers of one remedy and potency are separate products, '
      'told apart by maker and size', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('b', 'Arnica montana', potency: '200C').copyWith(
        maker: () => 'Boiron',
        form: () => 'Pellets',
        sizeAmount: () => 80,
        sizeUnit: () => 'count',
      ),
      testProduct('h', 'Arnica montana', potency: '200C', count: 2).copyWith(
        maker: () => 'Helios',
        form: () => 'Pellets',
        sizeAmount: () => 270,
        sizeUnit: () => 'count',
      ),
    ]);
    await app.launch(tester);
    expect(find.text('200C ×3'), findsOneWidget);

    await tapAndSettle(tester, find.text('Arnica montana'));
    expect(
      find.descendant(
        of: potencyHeading('200C'),
        matching: find.text('3 products'),
      ),
      findsOneWidget,
    );
    expect(find.text('Boiron · Pellets · 80 pieces'), findsOneWidget);
    // How many, in a pill on its row.
    final helios = find.ancestor(
      of: find.text('Helios · Pellets · 270 pieces'),
      matching: find.byType(ProductRow),
    );
    expect(
      find.descendant(of: helios, matching: find.text('×2')),
      findsOneWidget,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('a potency with none left is marked out on its card', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', potency: '30C', count: 0),
      testProduct('b', 'Sepia', potency: '200C'),
    ]);
    await app.launch(tester);
    expect(find.byKey(const ValueKey('pill-dot-out')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a potency all out says Out on its remedy page, with a '
      'combination count only when one holds it', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', potency: '30C', count: 0),
      testProduct('b', 'Sepia', potency: '200C'),
      testProduct('c', 'Sepia', potency: '6C', count: 0),
      testProduct('d', 'Calm Drops').copyWith(
        kind: ProductKind.combination,
        ingredients: [
          Ingredient(name: 'Sepia', potency: Potency.tryParse('6C')),
        ],
      ),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Sepia').first);
    final thirty = find.byKey(const ValueKey('potency-30C'));
    expect(
      find.descendant(of: thirty, matching: find.text('Out')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: thirty, matching: find.textContaining('combination')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: thirty,
        matching: find.byKey(const ValueKey('potency-out-dot')),
      ),
      findsOneWidget,
    );
    final six = find.byKey(const ValueKey('potency-6C'));
    await reveal(tester, six);
    expect(
      find.descendant(of: six, matching: find.text('Out · in a combination')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('potency-200C')),
        matching: find.text('1 product'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('in 0'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy page has a white tile, a product page the solid '
      'gold potency', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([testProduct('a', 'Sepia', potency: '30C')]);
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Sepia').first);
    final remedyTile = tester.widget<PageTile>(
      find.byKey(const ValueKey('remedy-tile')),
    );
    expect(remedyTile.tinted, isTrue);
    expect(remedyTile.text, isNull);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    final productTile = tester.widget<PageTile>(find.byType(PageTile));
    expect(productTile.tinted, isFalse);
    expect(productTile.text, '30C');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a location without slots takes a product from its page: one '
      'you have, or a new one, already placed there', (tester) async {
    final app = TestApp.create();
    await _places(app);
    await app.repo.saveProducts([
      _arnica(places: const [Stock(locationId: 'car')]),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kitchen'));
    expect(find.text('Nothing here yet.'), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('place-add-product')));
    expect(find.text('Kitchen'), findsWidgets);
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-a')));
    // Kept in the car too: moved from there, or another bottle?
    expect(find.text('Also in Car'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-new')));
    var arnica = (await app.repo.products()).single;
    expect(arnica.places.map((p) => (p.locationId, p.count)), [
      ('car', 1),
      ('k', 1),
    ]);

    await tapAndSettle(tester, find.byKey(const ValueKey('place-add-product')));
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-new-product')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    // Started from Kitchen: nothing asked.
    expect(find.text('Where is it?'), findsNothing);
    final sepia = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Sepia',
    );
    expect(sepia.locationId, 'k');
    arnica = (await app.repo.products()).firstWhere((p) => p.id == 'a');
    expect(arnica.quantity, 2);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a filled slot takes another product: Add to slot, and both '
      'share it', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(
      Location(
        id: 'kit',
        name: 'Kit',
        slotCount: 4,
        createdAt: _t,
        updatedAt: _t,
      ),
    );
    await app.repo.saveProducts([
      testProduct('s', 'Sepia', potency: '30C', locationId: 'kit', slot: 2),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-add')));
    expect(find.text('Kit · Slot 2'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-new-product')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Thuja');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final thuja = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Thuja',
    );
    expect((thuja.locationId, thuja.slot), ('kit', 2));
    final sepia = (await app.repo.products()).firstWhere((p) => p.id == 's');
    expect((sepia.locationId, sepia.slot), ('kit', 2));

    // Two in the slot now: press and hold asks which one, under a heading.
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    expect(find.text('Which product?'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.descendant(of: find.byType(ListTile), matching: find.text('Thuja')),
    );
    expect(find.byKey(const ValueKey('slot-remove')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
