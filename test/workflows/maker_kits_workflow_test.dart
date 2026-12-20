import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

Future<void> _addHeliosBasic36(WidgetTester tester) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
  await tapAndSettle(tester, find.byKey(const ValueKey('add-kit')));
  await reveal(tester, find.byKey(const ValueKey('kit-helios-basic-36')));
  await tapAndSettle(tester, find.byKey(const ValueKey('kit-helios-basic-36')));
  expect(find.text('Add kit'), findsOneWidget);
  expect(find.text('Nowhere (top level)'), findsOneWidget);
  await tapAndSettle(tester, find.text('Add'));
}

void main() {
  testWidgets("add a maker's kit: one case, every remedy in its slot", (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    await app.launch(tester);

    await _addHeliosBasic36(tester);

    final locations = await app.repo.locations();
    final kit = locations.single;
    expect(kit.name, 'Helios Basic 36 Kit');
    expect(kit.slotCount, 36);

    final products = await app.repo.products();
    expect(products, hasLength(36));
    expect(products.every((p) => p.locationId == kit.id), isTrue);
    expect(products.every((p) => p.maker == 'Helios'), isTrue);
    final first = products.singleWhere((p) => p.slot == 1);
    expect(first.title, 'Aconitum napellus 30C');
    expect(products.singleWhere((p) => p.slot == 36).name, 'Sulphur');
    // Opens the new case.
    expect(find.text('Helios Basic 36 Kit'), findsWidgets);
    await app.close(tester);
  }, variant: ios);

  testWidgets("Add's Add kit tile: the kit's case opens in Add's place, "
      'inside the location Add was opened from', (tester) async {
    final app = TestApp.create(pro: true);
    final home = await app.services.inventory.createLocation(name: 'Home');
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(ValueKey('place-name-${home.id}')));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-add-product')));
    await tapAndSettle(tester, find.text('New product'));

    await tapAndSettle(tester, find.byKey(const ValueKey('add-kit-tile')));
    await reveal(tester, find.byKey(const ValueKey('kit-helios-basic-36')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('kit-helios-basic-36')),
    );
    expect(find.text('Home'), findsWidgets, reason: 'located in Home');
    await tapAndSettle(tester, find.text('Add'));

    final kit = (await app.repo.locations()).singleWhere((l) => l.isCase);
    expect(kit.parentId, home.id);
    expect(await app.repo.productCount(), 36);
    expect(find.byKey(const ValueKey('save')), findsNothing, reason: 'closed');
    expect(find.byKey(const ValueKey('place-header')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Add kit with something typed on Add keeps Add open, as typed', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-kit-tile')));
    await reveal(tester, find.byKey(const ValueKey('kit-helios-basic-36')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('kit-helios-basic-36')),
    );
    await tapAndSettle(tester, find.text('Add'));
    expect(await app.repo.productCount(), 36);
    expect(fieldWithText('Sepia'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Add into a slot has no Add kit', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(
      name: 'Case',
      slotCount: 4,
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(ValueKey('place-name-${kit.id}')));
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-1')));
    await tapAndSettle(tester, find.text('New product'));
    expect(find.byKey(const ValueKey('read-label')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-kit-tile')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('on the free version, a kit over the limit offers Pro and '
      'keeps the case', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    await _addHeliosBasic36(tester);

    expect(find.text('Aurum Pro'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('paywall-buy')));
    expect(await app.repo.productCount(), 36);
    await app.close(tester);
  }, variant: ios);

  testWidgets('declining Pro for a kit over the limit adds nothing, not even '
      'the case', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    await _addHeliosBasic36(tester);
    expect(find.text('Aurum Pro'), findsOneWidget);
    await tapAndSettle(tester, find.text('Not now'));

    expect(await app.repo.productCount(), 0);
    expect(await app.repo.locations(), isEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('adding only the first 20 of a kit keeps the case', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    await _addHeliosBasic36(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('paywall-partial')));

    expect(await app.repo.productCount(), 20);
    expect((await app.repo.locations()).single.slotCount, 36);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a kit remedy you already have is added to that product', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProduct(
      testProduct(
        'mine',
        'Aconitum napellus',
        potency: '30C',
      ).copyWith(maker: () => 'Helios'),
    );
    await app.launch(tester);

    await _addHeliosBasic36(tester);

    final products = await app.repo.products();
    expect(products, hasLength(36), reason: 'one Aconite, not two');
    final kit = (await app.repo.locations()).single;
    expect((await app.repo.product('mine'))!.places, [
      const Stock(),
      Stock(locationId: kit.id, slot: 1),
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets("a location's menu has no Add a kit here", (tester) async {
    final app = TestApp.create(pro: true);
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'kitchen', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kitchen'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    expect(find.byKey(const ValueKey('kit-here')), findsNothing);
    expect(find.text('Fill from a template'), findsNothing);
    await app.close(tester);
  }, variant: ios);
}
