import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:aurum/features/product/product_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _t = DateTime.utc(2026);

Location _place(String id, String name, {String? parent, int? slots}) =>
    Location(
      id: id,
      name: name,
      parentId: parent,
      slotCount: slots,
      createdAt: _t,
      updatedAt: _t,
    );

/// Edit shows ⋯ on each row; then ⋯ › [action].
Future<void> _more(WidgetTester tester, String id, String action) async {
  if (find.byKey(ValueKey('place-more-$id')).evaluate().isEmpty) {
    await tapAndSettle(tester, find.byKey(const ValueKey('places-edit')));
  }
  await tapAndSettle(tester, find.byKey(ValueKey('place-more-$id')));
  await tapAndSettle(tester, find.byKey(ValueKey('location-menu-$action')));
}

void main() {
  group('roomFor', () {
    test('into a case, each bottle needs an empty slot; a shared slot is not '
        'free', () {
      final kit = _place('kit', 'Kit', slots: 4);
      final room = roomFor(
        kit,
        [
          (
            testProduct('a', 'Arnica montana', locationId: 'b', count: 2),
            const [Stock(locationId: 'b', count: 2)],
          ),
        ],
        [testProduct('x', 'Sepia', locationId: 'kit', slot: 1)],
      );
      expect(room, (needed: 2, free: 3));
    });

    test('anywhere but a case, everything fits', () {
      final room = roomFor(_place('d', 'Drawer'), [
        (testProduct('a', 'Arnica montana', count: 9), const [Stock(count: 9)]),
      ], const []);
      expect(room.needed <= room.free, isTrue);
    });
  });

  testWidgets('the outline: + adds at the top level; ⋯ › Add a location '
      'inside adds under it and opens it; a case has no Add inside', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    expect(find.text("Or add a manufacturer's kit"), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('new-place')));
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Kitchen');
    await tapAndSettle(tester, find.text('Save'));
    final kitchen = (await app.repo.locations()).single;
    expect(kitchen.parentId, isNull);

    await _more(tester, kitchen.id, 'add-inside');
    expect(find.text('Kitchen'), findsWidgets);
    expect(find.byKey(const ValueKey('place-inside')), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Desk');
    await tapAndSettle(tester, find.text('Save'));
    final desk = (await app.repo.locations()).firstWhere(
      (l) => l.name == 'Desk',
    );
    expect(desk.parentId, kitchen.id);
    // Its parent opened to show it.
    expect(find.byKey(ValueKey('place-${desk.id}')), findsOneWidget);
    expect(find.text('1 inside'), findsOneWidget);

    await _more(tester, desk.id, 'add-inside');
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Case A');
    await tapAndSettle(tester, find.byKey(const ValueKey('place-is-case')));
    await enter(tester, fieldIn(const ValueKey('place-slots')), '10');
    await tapAndSettle(tester, find.text('Save'));
    final caseA = (await app.repo.locations()).firstWhere(
      (l) => l.name == 'Case A',
    );
    expect(caseA.parentId, desk.id);
    expect(find.text('10 of 10 slots free'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(ValueKey('place-more-${caseA.id}')));
    expect(
      find.byKey(const ValueKey('location-menu-add-inside')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('location-menu-move-to')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the outline opens and closes a level, and remembers it', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('k', 'Kitchen'));
    await app.repo.saveLocation(_place('d', 'Desk', parent: 'k'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    expect(find.text('Desk'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('open-k')));
    expect(find.text('Desk'), findsOneWidget);
    expect(await app.repo.setting('locations.open'), 'k');
    await tapAndSettle(tester, find.byKey(const ValueKey('open-k')));
    expect(find.text('Desk'), findsNothing);

    // Tapping the name opens the location's page.
    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-k')));
    expect(find.byKey(const ValueKey('place-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-here')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Move to: a location moves with what is in it, never into '
      'itself, what is inside it, or a case; Undo puts it back', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('k', 'Kitchen'));
    await app.repo.saveLocation(_place('o', 'Office'));
    await app.repo.saveLocation(_place('d', 'Desk', parent: 'k'));
    await app.repo.saveLocation(_place('dr', 'Drawer', parent: 'd'));
    await app.repo.saveLocation(_place('kit', 'Kit', slots: 4));
    await app.repo.saveProduct(testProduct('a', 'Sepia', locationId: 'dr'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(const ValueKey('open-k')));

    await _more(tester, 'd', 'move-to');
    expect(find.text('Move Desk to'), findsOneWidget);
    expect(find.text('Top level'), findsOneWidget);
    expect(find.text('Kit  ·  4 slots'), findsNothing, reason: 'a case');
    expect(find.text('Drawer'), findsNothing, reason: 'inside Desk');
    expect(find.text('New location'), findsNothing, reason: 'only chooses');
    await tapAndSettle(tester, find.text('Office').last);

    final desk = (await app.repo.locations()).firstWhere((l) => l.id == 'd');
    expect(desk.parentId, 'o');
    final drawer = (await app.repo.locations()).firstWhere((l) => l.id == 'dr');
    expect(drawer.parentId, 'd', reason: 'it went with Desk');
    expect((await app.repo.product('a'))!.locationId, 'dr');
    expect(find.text('Moved Desk to Office'), findsOneWidget);

    await tapAndSettle(tester, find.text('Undo'));
    expect(
      (await app.repo.locations()).firstWhere((l) => l.id == 'd').parentId,
      'k',
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Move contents checks first: into a case without a slot for '
      'every bottle, nothing moves; Choose another then moves it all', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('a', 'Container A', slots: 5));
    await app.repo.saveLocation(_place('b', 'Container B', slots: 15));
    await app.repo.saveLocation(_place('s', 'Shelf'));
    await app.repo.saveProducts([
      for (var i = 1; i <= 15; i++)
        testProduct('$i', 'Remedy $i', locationId: 'b', slot: i),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    await _more(tester, 'b', 'move-contents');
    await tapAndSettle(tester, find.text('Container A  ·  5 slots').last);
    expect(find.text('Not enough room in Container A'), findsOneWidget);
    expect(
      find.text(
        'Container B needs 15 slots. Container A has 5 free. Nothing was '
        'moved.',
      ),
      findsOneWidget,
    );
    expect(
      (await app.repo.products()).every((p) => p.locationId == 'b'),
      isTrue,
    );

    await tapAndSettle(tester, find.byKey(const ValueKey('choose-another')));
    await tapAndSettle(tester, find.text('Shelf').last);
    expect(
      (await app.repo.products()).every(
        (p) => p.locationId == 's' && p.slot == null,
      ),
      isTrue,
    );
    await tapAndSettle(tester, find.text('Cancel').last);
    expect(find.text('Moved 15 products to Shelf'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Move contents: a case cannot take the locations inside', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('k', 'Kitchen'));
    await app.repo.saveLocation(_place('d', 'Desk', parent: 'k'));
    await app.repo.saveLocation(_place('kit', 'Kit', slots: 20));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    await _more(tester, 'k', 'move-contents');
    await tapAndSettle(tester, find.text('Kit  ·  20 slots').last);
    expect(find.text("Kit can't hold locations"), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('cannot-move-ok')));
    expect(
      (await app.repo.locations()).firstWhere((l) => l.id == 'd').parentId,
      'k',
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Edit: a location holding others cannot become a case', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('k', 'Kitchen'));
    await app.repo.saveLocation(_place('d', 'Desk', parent: 'k'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    await _more(tester, 'k', 'edit');
    expect(find.text('Located in'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('place-is-case')));
    await enter(tester, fieldIn(const ValueKey('place-slots')), '10');
    await tapAndSettle(tester, find.text('Save'));
    expect(
      find.text(
        'It holds other locations, and a case cannot. Move them first.',
      ),
      findsOneWidget,
    );
    expect(
      (await app.repo.locations()).firstWhere((l) => l.id == 'k').isCase,
      isFalse,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('with no locations set up, Save does not ask where, and says '
      'where to set them up', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('x', 'Arnica montana'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Where is it?'), findsNothing);
    expect(find.text('Saved Sepia. $noLocationsYetNote'), findsOneWidget);
    final sepia = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Sepia',
    );
    expect(sepia.places, const [Stock()]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a location picker only chooses, and says where locations are '
      'set up', (tester) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('k', 'Kitchen'));
    await app.repo.saveProduct(testProduct('x', 'Arnica montana'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Where is it?'), findsOneWidget);
    expect(find.text('New location'), findsNothing);
    expect(
      find.text('Locations are set up on the Locations tab.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Kitchen').last);
    final sepia = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Sepia',
    );
    expect(sepia.places, const [Stock(locationId: 'k')]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('types: a new location defaults to Place at the top level and '
      'Container inside one; the choice is kept; each row shows its type, '
      'and Edit shows ⋯ on each', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));

    await tapAndSettle(tester, find.byKey(const ValueKey('new-place')));
    expect(find.text('A room or a building.'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Home');
    await tapAndSettle(tester, find.text('Save'));
    final home = (await app.repo.locations()).single;
    expect(home.type, LocationType.place);
    // No ⋯ until Edit; the row opens its page.
    expect(find.byKey(ValueKey('place-more-${home.id}')), findsNothing);

    await _more(tester, home.id, 'add-inside');
    expect(find.text('A cabinet, shelf, bag or box.'), findsOneWidget);
    // Kitchen is a room: chosen over the default.
    await tapAndSettle(tester, find.byKey(const ValueKey('place-type-place')));
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Kitchen');
    await tapAndSettle(tester, find.text('Save'));
    final kitchen = (await app.repo.locations()).firstWhere(
      (l) => l.name == 'Kitchen',
    );
    expect(kitchen.type, LocationType.place);

    await _more(tester, kitchen.id, 'add-inside');
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Cabinet');
    await tapAndSettle(tester, find.text('Save'));
    final cabinet = (await app.repo.locations()).firstWhere(
      (l) => l.name == 'Cabinet',
    );
    expect(cabinet.type, LocationType.container);

    Finder typeOf(String id, LocationType type) => find.descendant(
      of: find.byKey(ValueKey('place-$id')),
      matching: find.byKey(ValueKey('location-type-${type.name}')),
    );
    expect(typeOf(home.id, LocationType.place), findsOneWidget);
    expect(typeOf(kitchen.id, LocationType.place), findsOneWidget);
    expect(typeOf(cabinet.id, LocationType.container), findsOneWidget);

    // Done hides ⋯ again.
    expect(find.byKey(ValueKey('place-more-${home.id}')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('places-edit')));
    expect(find.byKey(ValueKey('place-more-${home.id}')), findsNothing);

    // Editing keeps the type, and can change it.
    await tapAndSettle(tester, find.byKey(const ValueKey('places-edit')));
    await _more(tester, cabinet.id, 'edit');
    expect(find.text('A cabinet, shelf, bag or box.'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('place-type-place')));
    await tapAndSettle(tester, find.text('Save'));
    expect(
      (await app.repo.locations()).firstWhere((l) => l.id == cabinet.id).type,
      LocationType.place,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Edit: a location is dragged by its handle among those beside '
      'it, at the top level and inside another, and the order is kept', (
    tester,
  ) async {
    final app = TestApp.create();
    for (final location in [
      _place('a', 'Attic'),
      _place('b', 'Bedroom'),
      _place('c', 'Car'),
      _place('x', 'Drawer', parent: 'b'),
      _place('y', 'Shelf', parent: 'b'),
    ]) {
      await app.repo.saveLocation(location);
    }
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(const ValueKey('open-b')));
    expect(find.byKey(const ValueKey('place-handle-a')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('places-edit')));

    Future<void> drag(String id, String above) async {
      final from = tester.getCenter(find.byKey(ValueKey('place-handle-$id')));
      final to = tester.getTopLeft(find.byKey(ValueKey('place-$above')));
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(
          Offset(from.dx, from.dy + (to.dy - from.dy - 8) * i / 10),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    Future<List<String>> order(String? parent) async {
      final tree = LocationTree(await app.repo.locations());
      return [
        for (final l in parent == null ? tree.roots : tree.childrenOf(parent))
          l.name,
      ];
    }

    // Car to the top, past Bedroom and what is open inside it.
    await drag('c', 'a');
    expect(await order(null), ['Car', 'Attic', 'Bedroom']);
    // Inside Bedroom: Shelf above Drawer.
    await drag('y', 'x');
    expect(await order('b'), ['Shelf', 'Drawer']);
    expect(await order(null), ['Car', 'Attic', 'Bedroom']);

    // Done: the outline in the new order, without handles.
    await tapAndSettle(tester, find.byKey(const ValueKey('places-edit')));
    expect(find.byKey(const ValueKey('place-handle-c')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('place-c'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('place-a'))).dy),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('a location page: a header with where it is and its counts, '
      'Inside over the locations in it, and + to add one inside', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveLocation(_place('h', 'Home'));
    await app.repo.saveLocation(_place('k', 'Kitchen', parent: 'h'));
    await app.repo.saveLocation(_place('c', 'Cabinet', parent: 'k'));
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', locationId: 'k', count: 2),
      testProduct('b', 'Sepia', locationId: 'c'),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(const ValueKey('open-h')));
    await tapAndSettle(tester, find.byKey(const ValueKey('place-name-k')));

    expect(find.byKey(const ValueKey('place-header')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('place-header')),
        matching: find.text('In Home'),
      ),
      findsOneWidget,
    );
    expect(headerStat('1', 'location inside'), findsOneWidget);
    expect(headerStat('3', 'products in all'), findsOneWidget);
    expect(find.widgetWithText(SectionLabel, 'Inside'), findsOneWidget);
    expect(find.widgetWithText(SectionLabel, 'Products'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('place-add-inside')));
    expect(find.byKey(const ValueKey('place-inside')), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('place-name')), 'Shelf');
    await tapAndSettle(tester, find.text('Save'));
    final shelf = (await app.repo.locations()).firstWhere(
      (l) => l.name == 'Shelf',
    );
    expect(shelf.parentId, 'k');
    expect(headerStat('2', 'locations inside'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a sheet leaves no status bar gap above its title: the kit '
      'list starts right under the handle', (tester) async {
    // An iPhone's status bar and home indicator.
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.resetPadding);
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-kit')));
    final title = find.text("Add a manufacturer's kit");
    expect(title, findsOneWidget);
    // The header sits at the top of the sheet's own SafeArea, not a status
    // bar's height below it.
    final header = find.byType(PasSheetHeader);
    final safeArea = find
        .ancestor(of: header, matching: find.byType(SafeArea))
        .first;
    expect(tester.getTopLeft(header).dy - tester.getTopLeft(safeArea).dy, 0);
    await app.close(tester);
  }, variant: ios);
}
