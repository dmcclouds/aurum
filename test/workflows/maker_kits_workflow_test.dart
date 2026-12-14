import 'package:aurum/domain/location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

  testWidgets('fill an existing case from a maker kit', (tester) async {
    final app = TestApp.create(pro: true);
    final travel = await app.services.inventory.createLocation(
      name: 'Travel',
      slotCount: 16,
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Travel'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Fill from a template'));
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-from-kit')));
    await reveal(tester, find.byKey(const ValueKey('kit-boiron-homeotravel')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('kit-boiron-homeotravel')),
    );

    final products = await app.repo.products();
    expect(products, hasLength(16));
    expect(products.every((p) => p.locationId == travel.id), isTrue);
    expect(products.every((p) => p.maker == 'Boiron'), isTrue);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Add a kit here, from a location, puts the kit inside it', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'kitchen', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kitchen'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('kit-here')));
    await reveal(tester, find.byKey(const ValueKey('kit-helios-basic-36')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('kit-helios-basic-36')),
    );

    // Located in is preset to where the user is.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('kit-located-in')),
        matching: find.text('Kitchen'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Add'));

    final kit = (await app.repo.locations()).firstWhere(
      (l) => l.id != 'kitchen',
    );
    expect(kit.parentId, 'kitchen');
    expect(await app.repo.products(), hasLength(36));
    await app.close(tester);
  });
}
