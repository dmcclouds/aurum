import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  testWidgets('first launch: add a remedy by quick entry, see it listed', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    expect(find.text('Nothing here yet'), findsOneWidget);
    await tapAndSettle(tester, find.text('Add a remedy'));

    await enter(tester, fieldIn(const ValueKey('name')), 'arn 200 boi');
    await tapAndSettle(tester, find.text('Arnica montana 200C · Boiron'));
    expect(fieldWithText('200C'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.products()).single;
    expect(saved.title, 'Arnica montana 200C');
    expect(saved.maker, 'Boiron');
    // Listed under Remedies, with its potency.
    expect(find.text('Arnica montana'), findsOneWidget);
    expect(find.text('200C'), findsOneWidget);
    expect(find.text('1 product'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets(
    'save and add another keeps maker and place, and moves to the next slot',
    (tester) async {
      final app = TestApp.create();
      final caseB = await app.services.inventory.createLocation(
        name: 'Case B',
        slotCount: 10,
      );
      await app.repo.saveProduct(
        testProduct('x', 'Sepia', locationId: caseB.id, slot: 1),
      );
      await app.launch(tester);

      await tapAndSettle(tester, find.byKey(const ValueKey('add')));
      await enter(tester, fieldIn(const ValueKey('name')), 'Belladonna');
      await enter(tester, fieldIn(const ValueKey('potency')), '30c');
      await enter(tester, fieldIn(const ValueKey('maker')), 'Boiron');
      await tapAndSettle(tester, find.byKey(const ValueKey('location')));
      await tapAndSettle(tester, find.text('Case B  ·  10 slots'));
      expect(fieldWithText('2'), findsOneWidget);

      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('save-add-another')),
      );
      await reveal(tester, fieldWithText('3'));
      expect(fieldWithText('3'), findsOneWidget);
      await reveal(tester, fieldWithText('Boiron'));
      expect(fieldWithText('Boiron'), findsOneWidget);

      await enter(tester, fieldIn(const ValueKey('name')), 'Bryonia alba');
      await tapAndSettle(tester, find.byKey(const ValueKey('save')));

      final products = await app.repo.products();
      final bell = products.firstWhere((p) => p.name == 'Belladonna');
      final bry = products.firstWhere((p) => p.name == 'Bryonia alba');
      expect(bell.slot, 2);
      expect(bell.potency?.label, '30C');
      expect(bry.slot, 3);
      expect(bry.maker, 'Boiron');
      expect(bry.locationId, caseB.id);
      await app.close(tester);
    },
    variant: ios,
  );

  testWidgets('a new product starts with the maker blank; makers you have '
      'are suggested', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('x', 'Sepia'));
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Belladonna');
    await enter(tester, fieldIn(const ValueKey('maker')), 'Corner Pharmacy');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await reveal(tester, find.byKey(const ValueKey('maker')));
    expect(fieldWithText('Corner Pharmacy'), findsNothing);
    await enter(tester, fieldIn(const ValueKey('maker')), 'Cor');
    expect(find.text('Corner Pharmacy'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a duplicate shows where the one you have is', (tester) async {
    final app = TestApp.create();
    final kitchen = await app.services.inventory.createLocation(
      name: 'Kitchen',
    );
    await app.repo.saveProduct(
      testProduct('a', 'Nux vomica', potency: '30C', locationId: kitchen.id),
    );
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Nux vomica');
    await enter(tester, fieldIn(const ValueKey('potency')), '30C');
    expect(find.text('Already have 1 · Kitchen'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('product 21 asks for Pro; unlocking saves it', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      for (var i = 0; i < 20; i++) testProduct('$i', 'Remedy $i'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    expect(find.text('Aurum Pro'), findsOneWidget);
    expect(find.text(r'Unlock Pro for $9.99'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('paywall-buy')));

    expect(app.purchases.isPro, isTrue);
    expect(await app.repo.productCount(), 21);
    await app.close(tester);
  }, variant: ios);

  testWidgets('declining Pro saves nothing and keeps the form', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      for (var i = 0; i < 20; i++) testProduct('$i', 'Remedy $i'),
    ]);
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await tapAndSettle(tester, find.text('Not now'));

    expect(await app.repo.productCount(), 20);
    expect(fieldWithText('Sepia'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a product set to Low goes on the shopping list', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Arnica montana');
    await tapAndSettle(tester, find.byKey(const ValueKey('level-low')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    expect((await app.repo.products()).single.reorder, ReorderState.needed);
    await app.close(tester);
  }, variant: ios);
}
