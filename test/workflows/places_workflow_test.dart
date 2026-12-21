import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/common/widgets.dart';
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
    // Where it sits comes from where it was added, not a field.
    expect(find.text('Located in'), findsNothing);
    expect(find.byKey(const ValueKey('place-inside')), findsNothing);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Case B');
    await tapAndSettle(tester, find.byKey(const ValueKey('place-is-case')));
    await enter(tester, fieldIn(const ValueKey('place-slots')), '12');
    await tapAndSettle(tester, find.text('Save'));

    final caseB = (await app.repo.locations()).single;
    expect(caseB.slotCount, 12);

    await tapAndSettle(tester, find.text('Case B'));
    expect(headerStat('12', 'slots free'), findsOneWidget);
    expect(headerStat('0', 'products'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-here')), findsNothing);
    expect(
      find.text(
        'Tap an empty slot to put a product there: one you have, or a new one.',
      ),
      findsOneWidget,
    );

    await tapAndSettle(tester, find.byKey(const ValueKey('slot-5')));
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-new-product')));
    expect(find.text('Case B · Slot 5'), findsOneWidget);
    expect(find.text('next free'), findsNothing, reason: 'the slot tapped');
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final sepia = (await app.repo.products()).single;
    expect(sepia.locationId, caseB.id);
    expect(sepia.slot, 5);
    expect(headerStat('11', 'slots free'), findsOneWidget);
    expect(headerStat('1', 'product'), findsOneWidget);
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

  for (final moved in [true, false]) {
    testWidgets('tapping an empty slot offers your products first; one kept '
        'elsewhere asks: ${moved ? 'Moved from' : 'Add another'}', (
      tester,
    ) async {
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
      await app.repo.saveLocation(
        Location(id: 'k', name: 'Kitchen', createdAt: t, updatedAt: t),
      );
      await app.repo.saveProducts([
        testProduct('a', 'Arnica montana', potency: '30C', locationId: 'k'),
        testProduct('s', 'Sepia', potency: '30C'),
      ]);
      await app.launch(tester);

      await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
      await tapAndSettle(tester, find.text('Kit'));
      await tapAndSettle(tester, find.byKey(const ValueKey('slot-3')));
      expect(find.text('Your products'), findsWidgets);
      expect(find.byKey(const ValueKey('fill-new-product')), findsOneWidget);
      await enter(tester, fieldIn(const ValueKey('fill-search')), 'arn');
      expect(find.byKey(const ValueKey('fill-s')), findsNothing);
      await tapAndSettle(tester, find.byKey(const ValueKey('fill-a')));

      expect(find.text('Also in Kitchen'), findsOneWidget);
      expect(find.text('Moved from Kitchen'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(ValueKey(moved ? 'fill-moved' : 'fill-new')),
      );

      final arnica = (await app.repo.product('a'))!;
      expect(
        arnica.places,
        moved
            ? const [Stock(locationId: 'kit', slot: 3)]
            : const [Stock(locationId: 'k'), Stock(locationId: 'kit', slot: 3)],
      );
      expect(find.text('Arn.'), findsOneWidget);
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
    // A shared slot says so in the grid: +1 beside the badge.
    expect(find.text('+1'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('case-as-list')));
    expect(find.byKey(const ValueKey('slot-1')), findsNothing);
    expect(productRow('Natrum muriaticum 30C'), findsOneWidget);
    // Two in one slot: both listed.
    expect(productRow('Arnica montana 200C'), findsOneWidget);
    expect(productRow('Bellis perennis 30C'), findsOneWidget);
    expect(await app.repo.setting(caseAsListKey), 'true');

    // Press and hold works in List too, on each product of a shared slot.
    await tester.longPress(productRow('Bellis perennis 30C'));
    await settle(tester);
    expect(find.byKey(const ValueKey('slot-move')), findsOneWidget);
    expect(find.text('Bellis perennis 30C · Slot 2'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);

    // An empty slot adds to that slot.
    await reveal(tester, find.byKey(const ValueKey('slot-row-50')));
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-row-50')));
    await tapAndSettle(tester, find.byKey(const ValueKey('fill-new-product')));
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

  testWidgets('a case made smaller on one device while another put something '
      'in a slot past its new end: it shows under Not in a slot, in Grid '
      'and List, and is not counted as taking a slot', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(
        id: 'c',
        name: 'Case A',
        slotCount: 24,
        createdAt: t,
        updatedAt: t,
      ),
    );
    await app.repo.saveProducts([
      testProduct('a', 'Aconitum napellus', locationId: 'c', slot: 1),
      testProduct('s', 'Sepia', potency: '30C', locationId: 'c', slot: 28),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    expect(find.text('23 of 24 slots free'), findsOneWidget);
    await tapAndSettle(tester, find.text('Case A'));

    expect(headerStat('23', 'slots free'), findsOneWidget);
    // Below the grid.
    final page = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Not in a slot'),
      300,
      scrollable: page,
    );
    expect(find.widgetWithText(SectionLabel, 'Not in a slot'), findsOneWidget);
    expect(productRow('Sepia 30C'), findsOneWidget);
    // Aconitum is in its slot, not listed again.
    expect(productRow('Aconitum napellus'), findsNothing);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('case-as-list')),
      -300,
      scrollable: page,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('case-as-list')));
    await tester.scrollUntilVisible(
      find.text('Not in a slot'),
      300,
      scrollable: page,
    );
    expect(find.widgetWithText(SectionLabel, 'Not in a slot'), findsOneWidget);
    expect(productRow('Sepia 30C'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
