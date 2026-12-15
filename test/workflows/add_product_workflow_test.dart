import 'dart:async';

import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
      await tapAndSettle(tester, find.byKey(const ValueKey('place-name-0')));
      await tapAndSettle(tester, find.text('Case B  ·  10 slots'));
      // A case always uses a slot: choosing it asks which, starting on the
      // first free one.
      await tapAndSettle(tester, find.text('Slot 2'));
      expect(find.text('Case B › Slot 2'), findsOneWidget);

      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('save-add-another')),
      );
      await reveal(tester, find.text('Case B › Slot 3'));
      expect(find.text('next free'), findsOneWidget);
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

  testWidgets('Add into a case suggests the next free slot; a full case asks '
      'for one to share', (tester) async {
    final app = TestApp.create();
    final kit = await app.services.inventory.createLocation(
      name: 'Kit',
      slotCount: 2,
    );
    await app.repo.saveProduct(
      testProduct('x', 'Sepia', locationId: kit.id, slot: 1),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    await tapAndSettle(tester, find.text('Kit'));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-here')));
    expect(find.text('Kit › Slot 2'), findsOneWidget);
    expect(find.text('next free'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('name')), 'Belladonna');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    await tapAndSettle(tester, find.byKey(const ValueKey('add-here')));
    expect(find.text('next free'), findsNothing, reason: 'none is free');
    await enter(tester, fieldIn(const ValueKey('name')), 'Bryonia alba');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Which slot in Kit?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('slot-1')).last);

    final bry = (await app.repo.products()).firstWhere(
      (p) => p.name == 'Bryonia alba',
    );
    expect(bry.places, [Stock(locationId: kit.id, slot: 1)]);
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

  testWidgets('the form has no quantity, level or per-bottle fields', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await reveal(tester, find.byKey(const ValueKey('more-details')));
    await tapAndSettle(tester, find.byKey(const ValueKey('more-details')));
    for (final gone in [
      'Level',
      'Quantity',
      'Expires',
      'Opened',
      'Lot',
      'Price',
      'Where to buy',
      'Link to buy again',
      'Reorder',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.text('Pellet size'), findsOneWidget);
    expect(find.text('Barcode'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a barcode scanned into a product being edited fills only '
      'the barcode, and is remembered', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(
      testProduct('a', 'Arnica montana', potency: '30C'),
    );
    app.scannedCode = '306960123456';
    await app.launch(tester);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/product/a/edit'));
    await settle(tester);

    await reveal(tester, find.byKey(const ValueKey('more-details')));
    await tapAndSettle(tester, find.byKey(const ValueKey('more-details')));
    await reveal(tester, find.byKey(const ValueKey('scan-barcode-only')));
    await tapAndSettle(tester, find.byKey(const ValueKey('scan-barcode-only')));

    expect(fieldWithText('306960123456'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.product('a'))!;
    expect(saved.barcode, '306960123456');
    expect(saved.title, 'Arnica montana 30C');
    expect((await app.repo.barcode('306960123456'))?.name, 'Arnica montana');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Cancel with nothing entered closes Add at once', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byKey(const ValueKey('save')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Cancel after typing asks: Keep editing stays, Discard closes '
      'and saves nothing', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');

    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Keep editing'));
    expect(fieldWithText('Sepia'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    await tapAndSettle(tester, find.text('Discard'));
    expect(find.byKey(const ValueKey('save')), findsNothing);
    expect(await app.repo.productCount(), 0);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Edit: Cancel closes at once until something changes, then '
      'asks', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await app.launch(tester);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/product/a/edit'));
    await settle(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byKey(const ValueKey('save')), findsNothing);

    unawaited(GoRouter.of(context).push('/product/a/edit'));
    await settle(tester);
    await enter(tester, fieldIn(const ValueKey('potency')), '200C');
    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Discard'));
    expect((await app.repo.product('a'))!.potency?.label, '30C');
    await app.close(tester);
  }, variant: ios);

  testWidgets('after Save and add another, Cancel on the fresh form closes '
      'at once', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add a remedy'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');
    await tapAndSettle(tester, find.byKey(const ValueKey('save-add-another')));
    await tapAndSettle(tester, find.byKey(const ValueKey('cancel')));
    expect(find.text('Discard changes?'), findsNothing);
    expect(await app.repo.productCount(), 1);
    await app.close(tester);
  }, variant: ios);
}
