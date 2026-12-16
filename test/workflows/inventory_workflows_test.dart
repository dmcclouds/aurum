import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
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
    expect(find.text('Arnica montana 1M'), findsOneWidget);
    expect(find.text('Arnica montana 30C'), findsNothing);
    expect(find.text('Sepia 30C'), findsNothing);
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
    expect(find.text('6 products'), findsOneWidget);

    await tapAndSettle(tester, find.text('Arnica montana'));
    expect(find.byKey(const ValueKey('remedy-screen')), findsOneWidget);
    expect(find.text('6 products · 2 locations'), findsOneWidget);
    expect(find.text('30C · 5'), findsOneWidget);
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

    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-remedy')));
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('delete from the product screen, then undo', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);
    await showProducts(tester);

    await tapAndSettle(tester, find.text('Sepia 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.productCount(), 0);

    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.productCount(), 1);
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

    expect(find.text('Arnica montana 30C'), findsOneWidget);
    expect(find.text('Sepia 30C'), findsNothing);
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

    // A to Z, nothing grouped.
    expect(
      tester.getTopLeft(find.text('Arnica montana 30C')).dy,
      lessThan(tester.getTopLeft(find.text('Sepia 30C')).dy),
    );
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

  testWidgets('Protocols are offered once: after the first tip, with five '
      'products; Turn on shows the tab and the tip is gone for good', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      for (final (i, n) in [
        'Arnica montana',
        'Belladonna',
        'Bryonia alba',
        'Nux vomica',
      ].indexed)
        testProduct('$i', n),
    ]);
    await app.launch(tester);
    // Never beside the first tip.
    expect(find.byKey(const ValueKey('protocols-tip')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('close-views-tip')));
    expect(
      find.byKey(const ValueKey('protocols-tip')),
      findsNothing,
      reason: 'four products: nothing to check a protocol against yet',
    );
    await app.repo.saveProduct(testProduct('4', 'Sulphur'));
    await settle(tester);
    expect(
      find.text('Keep your own protocols and see which remedies you have.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('tab-protocols')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-tip-on')));
    expect(find.byKey(const ValueKey('tab-protocols')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocols-tip')), findsNothing);

    // Turned off again in Settings: the tip does not come back.
    await app.repo.setSetting('protocols.on', null);
    await settle(tester);
    expect(find.byKey(const ValueKey('protocols-tip')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the Protocols tip closes for good', (tester) async {
    final app = TestApp.create();
    await app.repo.setSetting('tips.views', 'true');
    await app.repo.saveProducts([
      for (var i = 0; i < 5; i++) testProduct('$i', 'Remedy $i'),
    ]);
    await app.launch(tester);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('close-protocols-tip')),
    );
    expect(find.byKey(const ValueKey('protocols-tip')), findsNothing);
    expect(find.byKey(const ValueKey('tab-protocols')), findsNothing);
    expect(await app.repo.setting('tips.protocols'), 'true');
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

    await tapAndSettle(tester, find.text('Arnica montana 30C'));
    await reveal(tester, find.byKey(const ValueKey('tag-travel')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-travel')));

    expect(find.text('Arnica montana 30C'), findsOneWidget);
    expect(find.text('Sepia 30C'), findsOneWidget);
    expect(find.text('Sulphur 30C'), findsNothing);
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
