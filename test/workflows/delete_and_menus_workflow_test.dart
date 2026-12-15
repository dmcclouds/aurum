import 'package:aurum/domain/barcode_entry.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);

Future<void> _swipeLeft(WidgetTester tester, Finder row) async {
  await tester.drag(row, const Offset(-200, 0));
  await settle(tester);
}

void main() {
  testWidgets('swipe a product left, tap Delete: it is deleted, and Undo '
      'brings it back', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct('b', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));

    // A swipe alone deletes nothing: it only shows the button.
    await _swipeLeft(tester, find.byKey(const ValueKey('product-a')));
    expect(await app.repo.products(), hasLength(2));

    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-delete-a')));
    expect((await app.repo.products()).map((p) => p.id), ['b']);
    expect(find.text('Deleted Arnica montana 30C'), findsOneWidget);

    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.products(), hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a swiped row closes again when tapped, without opening it', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([testProduct('a', 'Arnica montana')]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));

    await _swipeLeft(tester, find.byKey(const ValueKey('product-a')));
    expect(find.byKey(const ValueKey('swipe-delete-a')), findsOneWidget);
    // The row's visible part, left of the button.
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('product-a'))),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('swipe-delete-a')), findsNothing);
    expect(find.text('Edit'), findsNothing, reason: 'still on Inventory');
    expect(await app.repo.products(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('on the Reorder list, a swipe takes it off the list, with '
      'Undo', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana').copyWith(reorder: ReorderState.needed),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));

    await _swipeLeft(tester, find.text('Arnica montana'));
    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-off-list-a')));
    final product = (await app.repo.products()).single;
    expect(product.reorder, ReorderState.none);

    await tapAndSettle(tester, find.text('Undo'));
    expect((await app.repo.products()).single.reorder, ReorderState.needed);

    // A message with Undo still goes away by itself: Flutter keeps one with
    // a button until it is tapped unless told otherwise.
    await _swipeLeft(tester, find.text('Arnica montana'));
    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-off-list-a')));
    expect(find.text('Off the Reorder list'), findsOneWidget);
    await tester.pump(messageDuration + const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('Off the Reorder list'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold a location row for its menu', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(
      Location(id: 'car', name: 'Car', createdAt: _t, updatedAt: _t),
    );
    await app.repo.saveLocation(
      Location(id: 'home', name: 'Home', createdAt: _t, updatedAt: _t),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    await tester.longPress(find.byKey(const ValueKey('place-car')));
    await settle(tester);
    expect(find.byKey(const ValueKey('location-menu-edit')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('location-menu-kit-here')),
      findsOneWidget,
    );

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('location-menu-delete')),
    );
    await tapAndSettle(tester, find.text('Delete').last);

    expect((await app.repo.locations()).map((l) => l.id), ['home']);
    // Still on the list of locations: nothing was popped.
    expect(find.text('Home'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('press and hold a filled slot for the product menu', (
    tester,
  ) async {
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
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-delete')));
    // From a slot, Delete could read as "empty the slot": it asks, naming
    // the product, and Cancel keeps it.
    expect(find.text('Delete Sepia 30C?'), findsOneWidget);
    expect(
      find.text('Deletes the product itself, on all your devices.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Cancel'));
    expect(await app.repo.products(), hasLength(1));

    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-delete')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.products(), isEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Delete all data needs ERASE typed, then deletes everything '
      'everywhere and keeps learned barcodes', (tester) async {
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
      testProduct('a', 'Arnica montana', locationId: 'kit', slot: 1),
      testProduct('b', 'Sepia'),
    ]);
    await app.repo.saveBarcode(
      BarcodeEntry(
        code: '0123',
        kind: ProductKind.single,
        name: 'Arnica montana',
        updatedAt: _t,
      ),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-all-data')));
    expect(find.text('Delete everything?'), findsOneWidget);

    // Not until ERASE is typed.
    final confirm = find.byKey(const ValueKey('erase-confirm'));
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    await enter(tester, find.byKey(const ValueKey('erase-phrase')), 'eras');
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    await enter(tester, find.byKey(const ValueKey('erase-phrase')), 'erase');
    await tapAndSettle(tester, confirm);

    expect(await app.repo.products(), isEmpty);
    expect(await app.repo.locations(), isEmpty);
    expect(await app.repo.barcodes(), hasLength(1));
    expect(find.text('Everything deleted'), findsOneWidget);

    // Each deletion waits to go to iCloud, so other devices delete it too.
    final pending = await app.repo.dirtyRecords();
    expect(
      pending.where((r) => r.deleted).map((r) => r.id).toSet(),
      containsAll(<String>{'a', 'b', 'kit'}),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('cancelling Delete all data deletes nothing', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([testProduct('a', 'Arnica montana')]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-all-data')));
    await enter(tester, find.byKey(const ValueKey('erase-phrase')), 'ERASE');
    await tapAndSettle(tester, find.text('Cancel'));
    expect(await app.repo.products(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Move into a filled slot asks, like saving: Replace, and Undo '
      'puts both back', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(
      Location(
        id: 'c1',
        name: 'Container 1',
        slotCount: 50,
        createdAt: _t,
        updatedAt: _t,
      ),
    );
    await app.repo.saveLocation(
      Location(
        id: 'c2',
        name: 'Container 2',
        slotCount: 6,
        createdAt: _t,
        updatedAt: _t,
      ),
    );
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', locationId: 'c1', slot: 40),
      testProduct('s', 'Sepia', locationId: 'c2', slot: 5),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Container 1'));

    // From its slot in the grid: slot 40 of 50.
    await reveal(tester, find.byKey(const ValueKey('slot-40')));
    await tester.longPress(find.byKey(const ValueKey('slot-40')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('menu-move')));
    await tapAndSettle(tester, find.textContaining('Container 2').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-5')).last);
    expect(find.text('Slot 5 holds Sepia'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-replace')));

    Future<Map<String, (String?, int?)>> where() async => {
      for (final p in await app.repo.products()) p.id: (p.locationId, p.slot),
    };
    expect(await where(), {'a': ('c2', 5), 's': ('c2', null)});

    await tapAndSettle(tester, find.text('Undo'));
    expect(await where(), {'a': ('c1', 40), 's': ('c2', 5)});
    await app.close(tester);
  }, variant: ios);
}
