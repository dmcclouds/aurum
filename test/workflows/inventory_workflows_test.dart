import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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

    await enter(tester, find.byType(EditableText).first, 'arn 1m');
    expect(find.text('Arnica montana 1M'), findsOneWidget);
    expect(find.text('Arnica montana 30C'), findsNothing);
    expect(find.text('Sepia 30C'), findsNothing);
    expect(find.text('1 of 3 products'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the potency view shows each remedy once, with gaps to add', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct(
        'b',
        'Arnica montana',
        potency: '200C',
        level: StockLevel.low,
      ),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('potency-view')));
    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('30C'), findsOneWidget);
    expect(find.text('200C'), findsOneWidget);

    // 6C is a ladder step not held: tapping it starts adding exactly that.
    await tapAndSettle(tester, find.text('6C'));
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    expect(fieldWithText('6C'), findsOneWidget);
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
    expect(byId['c']!.level, StockLevel.full);
    await app.close(tester);
  }, variant: ios);

  testWidgets('delete from the product screen, then undo', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);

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

      final received = (await app.repo.product('a'))!;
      expect(received.level, StockLevel.full);
      expect(received.reorder, ReorderState.none);
      await app.close(tester);
    },
    variant: ios,
  );
}
