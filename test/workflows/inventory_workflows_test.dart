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
      ).copyWith(quantity: 4),
      testProduct(
        'b',
        'Arnica montana',
        potency: '200C',
        level: StockLevel.low,
      ),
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

  testWidgets('select several and set them all to Empty', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Sepia'),
      testProduct('b', 'Sulphur'),
      testProduct('c', 'Silicea'),
    ]);
    await app.launch(tester);
    await showProducts(tester);

    await tester.longPress(find.byKey(const ValueKey('product-a')));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-b')));
    expect(find.text('2 selected'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('bulk-level')));
    await tapAndSettle(tester, find.byKey(const ValueKey('level-empty')).last);

    final byId = {for (final p in await app.repo.products()) p.id: p};
    expect(byId['a']!.level, StockLevel.empty);
    expect(byId['b']!.level, StockLevel.empty);
    expect(byId['b']!.reorder, ReorderState.needed);
    expect(byId['c']!.level, null);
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

  testWidgets(
    'a level change on the product screen reaches the shopping list',
    (tester) async {
      final app = TestApp.create();
      await app.repo.saveProduct(
        testProduct(
          'a',
          'Sepia',
          potency: '30C',
        ).copyWith(vendor: () => 'Shop A'),
      );
      await app.launch(tester);
      await showProducts(tester);

      await tapAndSettle(tester, find.text('Sepia 30C'));
      await tapAndSettle(tester, find.byKey(const ValueKey('level-low')));
      await tester.pageBack();
      await settle(tester);
      await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));

      expect(find.text('SHOP A'), findsOneWidget);
      expect(find.text('Sepia 30C'), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const ValueKey('ordered-a')));
      expect((await app.repo.product('a'))!.reorder, ReorderState.ordered);

      await tapAndSettle(tester, find.text('Ordered · 1'));
      await tapAndSettle(tester, find.byKey(const ValueKey('received-a')));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('receive-same-place')),
      );

      // The low one is still there; the new one joins it.
      final received = (await app.repo.product('a'))!;
      expect(received.quantity, 2);
      expect(received.level, StockLevel.low);
      expect(received.reorder, ReorderState.none);
      await app.close(tester);
    },
    variant: ios,
  );

  testWidgets('the × on Filter clears every filter and keeps the search', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C', level: StockLevel.low),
      testProduct('b', 'Arnica montana', potency: '200C'),
      testProduct('c', 'Sepia', potency: '30C'),
    ]);
    await app.launch(tester);

    // No filters: no ×.
    expect(find.byKey(const ValueKey('clear-filters')), findsNothing);

    await enter(tester, find.byType(PasSearchField), 'arnica');
    // Taps where the chips are, as on a phone; the row is not scrolled.
    await tester.tap(find.text('Running low'));
    await settle(tester);
    expect(find.text('Filter · 1'), findsOneWidget);
    expect(find.text('1 of 3 products'), findsOneWidget);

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
}
