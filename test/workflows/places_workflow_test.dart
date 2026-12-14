import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  testWidgets('create a case, see its empty slots, fill one from the grid', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Add a location'));
    expect(find.text('Located in'), findsOneWidget);
    expect(find.text('Nowhere (top level)'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Case B');
    await tapAndSettle(tester, find.byKey(const ValueKey('place-is-case')));
    await enter(tester, fieldIn(const ValueKey('place-slots')), '12');
    await tapAndSettle(tester, find.text('Save'));

    final caseB = (await app.repo.locations()).single;
    expect(caseB.slotCount, 12);

    await tapAndSettle(tester, find.text('Case B'));
    expect(find.text('12 of 12 slots free · 0 products'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('slot-5')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final sepia = (await app.repo.products()).single;
    expect(sepia.locationId, caseB.id);
    expect(sepia.slot, 5);
    expect(find.text('11 of 12 slots free · 1 product'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('save a case as a template and fill another case from it', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    final service = app.services.inventory;
    final caseA = await service.createLocation(name: 'Case A', slotCount: 4);
    await service.createLocation(name: 'Case C', slotCount: 4);
    await app.repo.saveProducts([
      testProduct(
        '1',
        'Arnica montana',
        potency: '30C',
        locationId: caseA.id,
        slot: 1,
      ),
      testProduct(
        '2',
        'Belladonna',
        potency: '30C',
        locationId: caseA.id,
        slot: 2,
      ),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Case A'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Save as template'));
    await enter(tester, find.byType(EditableText).last, 'Travel');
    await tapAndSettle(tester, find.text('Save').last);
    expect((await app.repo.templates()).single.slots, hasLength(2));

    await goBack(tester);
    await tapAndSettle(tester, find.text('Case C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Fill from a template'));
    await tapAndSettle(tester, find.text('Travel'));

    final inC =
        (await app.repo.products())
            .where((p) => p.locationId != caseA.id)
            .toList()
          ..sort((a, b) => a.slot!.compareTo(b.slot!));
    expect(inC.map((p) => '${p.slot} ${p.title}'), [
      '1 Arnica montana 30C',
      '2 Belladonna 30C',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting a place moves what it held up a level', (tester) async {
    final app = TestApp.create();
    final service = app.services.inventory;
    final office = await service.createLocation(name: 'Office');
    final cabinet = await service.createLocation(
      name: 'Cabinet',
      parentId: office.id,
    );
    await app.repo.saveProduct(
      testProduct('a', 'Sepia', locationId: cabinet.id),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Office'));
    await tapAndSettle(tester, find.text('Cabinet'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete location'));
    expect(find.text('It holds 1 product.'), findsOneWidget);
    expect(find.text('Keep products'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-place-only')));

    expect((await app.repo.product('a'))!.locationId, office.id);
    expect(find.text('Office'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting a place with everything in it deletes the places and '
      'products inside, and nothing else', (tester) async {
    final app = TestApp.create();
    final service = app.services.inventory;
    final kit = await service.createLocation(name: 'Kit');
    final pocket = await service.createLocation(
      name: 'Pocket',
      parentId: kit.id,
    );
    final drawer = await service.createLocation(name: 'Drawer');
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', locationId: kit.id),
      testProduct('b', 'Arnica montana', locationId: pocket.id),
      testProduct('c', 'Sulphur', locationId: drawer.id),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete location'));
    expect(find.text('It holds 2 products and 1 location.'), findsOneWidget);
    expect(find.text('Delete all'), findsOneWidget);
    expect(find.text('Keep contents'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-everything')));

    expect((await app.repo.products()).map((p) => p.id), ['c']);
    expect((await app.repo.locations()).map((l) => l.id), [drawer.id]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('cancelling the delete keeps everything', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(name: 'Kit');
    await app.repo.saveProduct(testProduct('a', 'Sepia', locationId: kit.id));
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-menu')));
    await tapAndSettle(tester, find.text('Delete location'));
    await tapAndSettle(tester, find.text('Cancel').last);

    expect(await app.repo.productCount(), 1);
    expect(await app.repo.locations(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  for (final (choice, expectSlots) in [
    ('slot-keep-both', {'Sepia': 3, 'Arnica montana': 3}),
    ('slot-replace', {'Sepia': null, 'Arnica montana': 3}),
    ('slot-next-free', {'Sepia': 3, 'Arnica montana': 1}),
  ]) {
    testWidgets('saving into a filled slot asks: $choice', (tester) async {
      final app = TestApp.create();
      final t = DateTime.utc(2026);
      await app.repo.saveLocation(
        Location(
          id: 'kit',
          name: 'Kit',
          slotCount: 6,
          createdAt: t,
          updatedAt: t,
        ),
      );
      await app.repo.saveProducts([
        testProduct('s', 'Sepia', potency: '30C', locationId: 'kit', slot: 3),
      ]);
      await app.launch(tester);

      await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
      await tapAndSettle(tester, find.text('Kit'));
      await tapAndSettle(tester, find.byTooltip('Add here'));
      await enter(tester, fieldIn(const ValueKey('name')), 'Arnica montana');
      await enter(tester, fieldIn(const ValueKey('slot')), '3');
      expect(find.text('Slot 3 already holds Sepia 30C.'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const ValueKey('save')));

      expect(find.text('Slot 3 holds Sepia 30C'), findsOneWidget);
      expect(find.text('Use slot 1'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(ValueKey(choice)));

      final products = await app.repo.products();
      expect(products, hasLength(2));
      for (final product in products) {
        expect(product.locationId, 'kit', reason: product.name);
        expect(product.slot, expectSlots[product.name], reason: product.name);
      }
      await app.close(tester);
    }, variant: ios);
  }

  testWidgets('List | Grid: a case as a list of slots, with full names, '
      'empty slots that add, and the choice remembered', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(
        id: 'c1',
        name: 'Container 1',
        slotCount: 50,
        createdAt: t,
        updatedAt: t,
      ),
    );
    await app.repo.saveProducts([
      testProduct(
        'n',
        'Natrum muriaticum',
        potency: '30C',
        locationId: 'c1',
        slot: 1,
      ),
      testProduct(
        'a',
        'Arnica montana',
        potency: '200C',
        locationId: 'c1',
        slot: 2,
      ),
      testProduct(
        'b',
        'Bellis perennis',
        potency: '30C',
        locationId: 'c1',
        slot: 2,
      ),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Container 1'));

    // A grid until chosen.
    expect(find.byKey(const ValueKey('slot-1')), findsOneWidget);
    // A shared slot says so in the grid.
    expect(find.textContaining('+1 more'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('case-as-list')));
    expect(find.byKey(const ValueKey('slot-1')), findsNothing);
    expect(find.text('Natrum muriaticum 30C'), findsOneWidget);
    // Two in one slot: both listed.
    expect(find.text('Arnica montana 200C'), findsOneWidget);
    expect(find.text('Bellis perennis 30C'), findsOneWidget);
    expect(await app.repo.setting(caseAsListKey), 'true');

    // Press and hold works in List too, on each product of a shared slot.
    await tester.longPress(find.text('Bellis perennis 30C'));
    await settle(tester);
    expect(find.byKey(const ValueKey('menu-move')), findsOneWidget);
    expect(find.text('Bellis perennis 30C'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);

    // An empty slot adds to that slot.
    await reveal(tester, find.byKey(const ValueKey('slot-row-50')));
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-row-50')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final sepia = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Sepia',
    );
    expect((sepia.locationId, sepia.slot), ('c1', 50));

    // Still a list after leaving and coming back.
    await goBack(tester);
    await tapAndSettle(tester, find.text('Container 1'));
    expect(find.byKey(const ValueKey('slot-row-3')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
