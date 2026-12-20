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
  testWidgets('a product row has no swipe to delete', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([testProduct('a', 'Arnica montana')]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));

    await _swipeLeft(tester, find.byKey(const ValueKey('product-a')));
    expect(find.text('Delete'), findsNothing);
    expect(await app.repo.products(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('on the To Buy list, a swipe takes it off the list, with '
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
    expect(find.text('Removed from To Buy'), findsOneWidget);
    await tester.pump(messageDuration + const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('Removed from To Buy'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('To Buy: a swipe offers Note; the note shows under the name, '
      'and goes when the entry leaves the list', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana').copyWith(reorder: ReorderState.needed),
    ]);
    await app.services.inventory.addToBuy('Hypericum perforatum', null);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));

    await _swipeLeft(tester, find.text('Arnica montana'));
    expect(find.text('Note'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-note-a')));
    await tester.enterText(
      find.byType(EditableText).last,
      'For eczema, 2nd line',
    );
    await tapAndSettle(tester, find.text('Save').last);
    expect(find.text('For eczema, 2nd line'), findsOneWidget);
    expect(
      (await app.repo.products()).single.toBuyNote,
      'For eczema, 2nd line',
    );

    // A remedy not kept yet takes one too.
    final item = (await app.repo.toBuyItems()).single;
    await _swipeLeft(tester, find.text('Hypericum perforatum'));
    await tapAndSettle(tester, find.byKey(ValueKey('swipe-note-${item.id}')));
    await tester.enterText(find.byType(EditableText).last, 'For the kit');
    await tapAndSettle(tester, find.text('Save').last);
    expect((await app.repo.toBuyItems()).single.note, 'For the kit');

    // Removed: the note goes with it; Undo brings both back.
    await _swipeLeft(tester, find.text('Arnica montana'));
    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-off-list-a')));
    var product = (await app.repo.products()).single;
    expect(product.reorder, ReorderState.none);
    expect(product.toBuyNote, isNull);
    await tapAndSettle(tester, find.text('Undo'));
    product = (await app.repo.products()).single;
    expect(product.toBuyNote, 'For eczema, 2nd line');

    // Saved empty, it clears.
    await _swipeLeft(tester, find.text('Arnica montana'));
    await tapAndSettle(tester, find.byKey(const ValueKey('swipe-note-a')));
    await tester.enterText(find.byType(EditableText).last, '');
    await tapAndSettle(tester, find.text('Save').last);
    expect((await app.repo.products()).single.toBuyNote, isNull);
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
    expect(find.byKey(const ValueKey('location-menu-kit-here')), findsNothing);
    expect(find.byKey(const ValueKey('location-menu-inside')), findsNothing);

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

  testWidgets('press and hold a filled slot: Remove of the last one keeps '
      'the slot, marked Out, with Undo; Restock puts one back; Remove from '
      'slot frees it; there is no Delete', (tester) async {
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
    // The standard abbreviation, read in full by VoiceOver.
    expect(find.text('Sep.'), findsOneWidget);
    expect(find.bySemanticsLabel('Slot 2, Sepia 30C'), findsOneWidget);

    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    // Remove says nothing more: how many are left is on the slot.
    expect(find.textContaining('left'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-remove')));

    final sepia = (await app.repo.products()).single;
    expect(sepia.isOut, isTrue, reason: 'kept, with none left');
    expect(find.text('Sepia 30C: out · Kept in slot 2'), findsOneWidget);
    // Its slot waits for the next bottle: shown, marked Out.
    expect(find.text('Sep.'), findsOneWidget);
    expect(find.byKey(const ValueKey('slot-out-2')), findsOneWidget);
    expect(find.bySemanticsLabel('Slot 2, Sepia 30C, out'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect((await app.repo.products()).single.places, const [
      Stock(locationId: 'kit', slot: 2),
    ]);

    // Out again; then Restock puts one back in its slot.
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-remove')));
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    expect(find.byKey(const ValueKey('slot-remove')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-put-back')));
    expect((await app.repo.products()).single.places, const [
      Stock(locationId: 'kit', slot: 2),
    ]);
    expect(find.byKey(const ValueKey('slot-out-2')), findsNothing);

    // Out, and not being replaced: Remove from slot frees it.
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-remove')));
    await tester.longPress(find.byKey(const ValueKey('slot-2')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-release')));
    expect(find.text('Removed from slot 2'), findsOneWidget);
    expect(find.text('Sep.'), findsNothing, reason: 'the slot is free');
    final gone = (await app.repo.products()).single;
    expect((gone.isOut, gone.keptPlace), (true, null));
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

  testWidgets('Move from a slot into a filled slot shares it, and Undo puts '
      'it back', (tester) async {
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

    await reveal(tester, find.byKey(const ValueKey('slot-40')));
    await tester.longPress(find.byKey(const ValueKey('slot-40')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-move')));
    await tapAndSettle(tester, find.textContaining('Container 2').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-5')).last);

    Future<Map<String, List<Stock>>> where() async => {
      for (final p in await app.repo.products()) p.id: p.places,
    };
    expect(await where(), {
      'a': [const Stock(locationId: 'c2', slot: 5)],
      's': [const Stock(locationId: 'c2', slot: 5)],
    });

    await tapAndSettle(tester, find.text('Undo'));
    expect((await where())['a'], [const Stock(locationId: 'c1', slot: 40)]);
    await app.close(tester);
  }, variant: ios);
}
