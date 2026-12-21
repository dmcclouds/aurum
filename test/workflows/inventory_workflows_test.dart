import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  testWidgets('search finds a remedy by abbreviation and potency', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct('b', 'Arnica montana', potency: '1M'),
      testProduct('c', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);
    await showProducts(tester);

    await enter(tester, find.byType(EditableText).first, 'arn 1m');
    expect(productRow('Arnica montana 1M'), findsOneWidget);
    expect(productRow('Arnica montana 30C'), findsNothing);
    expect(productRow('Sepia 30C'), findsNothing);
    expect(find.text('1 of 3 products'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Remedies shows each remedy once with chips for the potencies '
      'held, and opens a remedy page grouped by potency', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'k', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.repo.saveLocation(
      Location(id: 'tr', name: 'Travel kit', createdAt: t, updatedAt: t),
    );
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C', locationId: 'k'),
      testProduct(
        'a2',
        'Arnica montana',
        potency: '30C',
        locationId: 'tr',
        count: 4,
      ),
      testProduct('b', 'Arnica montana', potency: '200C'),
    ]);
    await app.launch(tester);

    // Remedies is where the tab opens.
    expect(find.byKey(const ValueKey('remedy-list')), findsOneWidget);
    expect(find.text('Arnica montana'), findsOneWidget);
    // A chip for each potency held, counting every bottle; none for the
    // potencies not held.
    expect(find.text('30C ×5'), findsOneWidget);
    expect(find.text('200C'), findsOneWidget);
    expect(find.text('6C'), findsNothing);
    expect(find.text('1M'), findsNothing);
    // One remedy, however many products hold it.
    expect(find.text('1 remedy'), findsOneWidget);

    await tapAndSettle(tester, find.text('Arnica montana'));
    expect(find.byKey(const ValueKey('remedy-screen')), findsOneWidget);
    expect(headerStat('6', 'products'), findsOneWidget);
    expect(headerStat('2', 'locations'), findsOneWidget);
    expect(potencyHeading('30C'), findsOneWidget);
    expect(
      find.descendant(
        of: potencyHeading('30C'),
        matching: find.text('5 products'),
      ),
      findsOneWidget,
    );
    expect(find.text('200C'), findsOneWidget);
    // Each product of the remedy, each in its own place.
    expect(find.byKey(const ValueKey('product-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-a2')), findsOneWidget);
    // With no maker, form or size, where it is leads: the potency is
    // already the heading above it.
    expect(find.text('Kitchen', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('Travel kit', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Arnica montana 30C'), findsNothing);

    // + in the bar, not a button on the page.
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('add-to-remedy')),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-remedy')));
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('delete from the product screen, then undo', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, productRow('Sepia 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.productCount(), 0);

    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.productCount(), 1);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Products view: each row leads with its potency badge, '
      'COMBO for a combination, a bottle for anything else', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', potency: '30C'),
      testProduct('t', 'Calendula officinalis', potency: 'Q'),
      Product(
        id: 'c',
        kind: ProductKind.combination,
        name: 'ColdCalm',
        places: const [Stock()],
        createdAt: t,
        updatedAt: t,
      ),
      Product(
        id: 'v',
        kind: ProductKind.other,
        name: 'Fish oil',
        places: const [Stock()],
        createdAt: t,
        updatedAt: t,
      ),
    ]);
    await app.launch(tester);
    await showProducts(tester);

    Finder badgeIn(String id) => find.descendant(
      of: find.byKey(ValueKey('product-$id')),
      matching: find.byType(KindBadge),
    );
    // The potency in the badge, the name beside it without it.
    expect(
      find.descendant(of: badgeIn('a'), matching: find.text('30C')),
      findsOneWidget,
    );
    expect(find.text('Sepia', findRichText: true), findsOneWidget);
    expect(
      find.descendant(of: badgeIn('t'), matching: find.text('Ø')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: badgeIn('c'), matching: find.text('COMBO')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: badgeIn('v'),
        matching: find.byIcon(Icons.medication_liquid_outlined),
      ),
      findsOneWidget,
    );
    // VoiceOver hears what the badge means.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    for (final spoken in ['Combination', 'Other product', 'Mother tincture']) {
      expect(find.bySemanticsLabel(RegExp(spoken)), findsOneWidget);
    }
    semantics.dispose();
    // Every name starts in the same column.
    final lefts = {
      for (final id in ['a', 't', 'c', 'v']) tester.getTopRight(badgeIn(id)).dx,
    };
    expect(lefts, hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Delete remedy at the bottom of its page deletes every product '
      'of it, after asking; combinations stay; Undo puts them back', (
    tester,
  ) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', potency: '30C'),
      testProduct('b', 'Sepia', potency: '200C'),
      testProduct('s', 'Sulphur', potency: '30C'),
      Product(
        id: 'c',
        kind: ProductKind.combination,
        name: 'ColdCalm',
        ingredients: const [Ingredient(name: 'Sepia')],
        places: const [Stock()],
        createdAt: t,
        updatedAt: t,
      ),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Sepia'));
    // The combination is listed under Also in, with its badge.
    expect(find.text('COMBO'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('delete-remedy')));
    expect(find.text('Delete remedy'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-remedy')));
    expect(find.text('Delete Sepia?'), findsOneWidget);
    expect(
      find.textContaining('Combinations that contain it stay'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Delete 2'));

    final left = (await app.repo.products()).map((p) => p.id).toSet();
    expect(left, {'s', 'c'});
    expect(find.byKey(const ValueKey('remedy-list')), findsOneWidget);

    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.productCount(), 4);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy with one product offers Delete product', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Sepia'));
    await reveal(tester, find.byKey(const ValueKey('delete-remedy')));
    expect(find.text('Delete product'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-remedy')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.productCount(), 0);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a product page keeps the tab bar; tapping the tab goes back; '
      'Edit opens over the tabs', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, productRow('Sepia 30C'));
    expect(find.byKey(const ValueKey('delete')), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('edit')));
    expect(find.byType(NavigationBar).hitTestable(), findsNothing);
    await tapAndSettle(tester, find.text('Cancel'));

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-inventory')));
    expect(find.byKey(const ValueKey('delete')), findsNothing);
    expect(productRow('Sepia 30C'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a VeraLume "find" link opens the inventory searched', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct('b', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);

    GoRouter.of(
      tester.element(find.byType(Scaffold).first),
    ).go('/find?q=Arnica');
    await settle(tester);
    await showProducts(tester);

    expect(productRow('Arnica montana 30C'), findsOneWidget);
    expect(productRow('Sepia 30C'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('on the To Buy list, Received asks how many and where, '
      'starting where the last one was, and takes it off the list', (
    tester,
  ) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'k', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.repo.saveProducts([
      testProduct('a', 'Sepia', potency: '30C', count: 0).copyWith(
        reorder: ReorderState.needed,
        lastPlace: () => const Stock(locationId: 'k'),
      ),
      testProduct(
        'b',
        'Arnica montana',
        potency: '30C',
      ).copyWith(reorder: ReorderState.needed),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));

    // A to Z, nothing grouped; each led by its potency badge.
    expect(
      tester.getTopLeft(find.text('Arnica montana')).dy,
      lessThan(tester.getTopLeft(find.text('Sepia')).dy),
    );
    expect(find.text('30C'), findsNWidgets(2));
    expect(find.text('2 to buy'), findsOneWidget);
    expect(find.text('Ordered'), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('received-a')));
    expect(find.text('Kitchen'), findsOneWidget, reason: 'where it was');
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('quantity-plus-received')),
    );
    await tapAndSettle(tester, find.text('Done'));

    final received = (await app.repo.product('a'))!;
    expect(received.places, const [Stock(locationId: 'k', count: 2)]);
    expect(received.reorder, ReorderState.none);
    expect(find.text('Sepia 30C'), findsNothing, reason: 'off the list');
    await app.close(tester);
  }, variant: ios);

  testWidgets('the tip on Remedies and Products shows until closed, and '
      'stays closed', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Arnica montana'));
    await app.launch(tester);
    expect(find.byKey(const ValueKey('views-tip')), findsOneWidget);
    expect(
      find.text(
        'Remedies: one entry per remedy, which includes every potency you '
        'have. Products: one entry per product.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('close-views-tip')));
    expect(find.byKey(const ValueKey('views-tip')), findsNothing);
    expect(await app.repo.setting('tips.views'), 'true');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Add and Settings are in the navigation bar, not floating', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Arnica montana'));
    await app.launch(tester);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('add')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('settings')),
      ),
      findsOneWidget,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Clear beside Filter clears every filter and keeps the search', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C', count: 0),
      testProduct('b', 'Arnica montana', potency: '200C'),
      testProduct('c', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);

    // No filters: no Clear.
    expect(find.byKey(const ValueKey('clear-filters')), findsNothing);

    await enter(tester, find.byType(PasSearchField), 'arnica');
    await tapAndSettle(tester, find.byKey(const ValueKey('filters')));
    await tapAndSettle(tester, find.text('Out'));
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-show')));
    expect(find.text('Filter · 1'), findsOneWidget);
    // Only the Arnica that is out: the 30C.
    expect(find.text('30C'), findsOneWidget);
    expect(find.text('200C'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('clear-filters')));
    await settle(tester);
    expect(find.text('Filter'), findsOneWidget);
    expect(find.byKey(const ValueKey('clear-filters')), findsNothing);
    // The search is kept: both Arnicas, not Sepia.
    expect(find.text('arnica'), findsOneWidget);
    expect(find.text('Sepia'), findsNothing);
    expect(find.text('200C'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the filter: a potency range typed in From and To, and a '
      'location chosen in its row', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(name: 'Kit');
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '6C', locationId: kit.id),
      testProduct('b', 'Belladonna', potency: '30C', locationId: kit.id),
      testProduct('c', 'Sepia', potency: '1M'),
    ]);
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('filters')));
    expect(sectionHeading('Potency'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('filter-from')), '30c');
    await enter(tester, fieldIn(const ValueKey('filter-to')), '1m');
    expect(find.text('Show 2 products'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('filter-location')));
    expect(find.text('Anywhere'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-location')));
    await tapAndSettle(tester, find.text('Kit').last);
    expect(find.text('Includes locations inside it.'), findsOneWidget);
    expect(find.text('Show 1 product'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-show')));
    expect(find.byKey(const ValueKey('product-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-a')), findsNothing);
    expect(find.byKey(const ValueKey('product-c')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the filter: No location shows only products kept in no '
      'location, and Anywhere undoes it; the potency chips are the scales '
      'held, CK among them', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(name: 'Kit');
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '6C', locationId: kit.id),
      testProduct('b', 'Belladonna', potency: '30CK'),
    ]);
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('filters')));
    expect(find.widgetWithText(FilterChip, 'C'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'CK'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'LM / Q'), findsNothing);

    await reveal(tester, find.byKey(const ValueKey('filter-location')));
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-location')));
    await tapAndSettle(tester, find.text('No location').last);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('filter-location')),
        matching: find.text('No location'),
      ),
      findsOneWidget,
    );
    expect(find.text('Show 1 product'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-show')));
    expect(find.text('Filter · 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('product-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-a')), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('filters')));
    await reveal(tester, find.byKey(const ValueKey('filter-location')));
    await tapAndSettle(tester, find.byKey(const ValueKey('filter-location')));
    await tapAndSettle(tester, find.text('Anywhere').last);
    expect(find.text('Show 2 products'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('tapping a tag on a product page shows everything with it', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct(
        'a',
        'Arnica montana',
        potency: '30C',
      ).copyWith(tags: ['travel']),
      testProduct('b', 'Sepia', potency: '30C').copyWith(tags: ['travel']),
      testProduct('c', 'Sulphur', potency: '30C'),
    ]);
    await app.launch(tester);
    await showProducts(tester);
    await enter(tester, find.byType(PasSearchField), 'arnica');

    await tapAndSettle(tester, productRow('Arnica montana 30C'));
    await reveal(tester, find.byKey(const ValueKey('tag-travel')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-travel')));

    expect(productRow('Arnica montana 30C'), findsOneWidget);
    expect(productRow('Sepia 30C'), findsOneWidget);
    expect(productRow('Sulphur 30C'), findsNothing);
    expect(find.text('Filter · 1'), findsOneWidget);
    // The search gives way to the tag.
    expect(find.text('arnica'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting the last product of a remedy from its remedy page '
      'returns to the list, not an empty page', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct('s', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Sepia'));
    expect(find.byKey(const ValueKey('remedy-screen')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-s')));
    await reveal(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.text('Delete').last);

    expect(find.text('No products'), findsNothing);
    expect(find.byKey(const ValueKey('remedy-list')), findsOneWidget);
    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('Sepia'), findsNothing);

    // Undo brings it back to the list.
    await tapAndSettle(tester, find.text('Undo'));
    expect(find.text('Sepia'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('deleting one of two on a remedy page stays on the page', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('s1', 'Sepia', potency: '30C'),
      testProduct('s2', 'Sepia', potency: '200C'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Sepia'));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-s1')));
    await reveal(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.text('Delete').last);

    expect(find.byKey(const ValueKey('remedy-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-s2')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-s1')), findsNothing);
    await app.close(tester);
  }, variant: ios);
}
