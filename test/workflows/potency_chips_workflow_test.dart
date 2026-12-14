import 'package:aurum/app/theme.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/inventory/remedy_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

BoxDecoration _decorationOf(WidgetTester tester, Finder pill) =>
    tester
            .widget<Container>(
              find.descendant(of: pill, matching: find.byType(Container)),
            )
            .decoration!
        as BoxDecoration;

void main() {
  testWidgets('potency chips: mother tincture is Ø, a held potency with no '
      'level is gold, and ×N counts every bottle', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(
      testProduct('t', 'Calendula officinalis', potency: 'MT'),
    );
    await app.repo.saveProduct(
      testProduct(
        'a',
        'Calendula officinalis',
        potency: '30C',
      ).copyWith(quantity: 2),
    );
    await app.repo.saveProduct(
      testProduct('b', 'Calendula officinalis', potency: '30C'),
    );
    await app.launch(tester);

    expect(find.text('Ø'), findsOneWidget);
    expect(find.text('MT'), findsNothing);
    // Two products, one of them with 2 bottles: 3 bottles of 30C.
    expect(find.text('30C ×3'), findsOneWidget);

    final pill = find.ancestor(
      of: find.text('Ø'),
      matching: find.byType(PotencyPill),
    );
    expect(tester.widget<PotencyPill>(pill).level, isNull);
    expect(_decorationOf(tester, pill).color, AurumColors.light.heldTint);
    expect(tester.getSemantics(pill).label, contains('Mother tincture'));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a chip with a level set takes that level\'s colour', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(
      testProduct('a', 'Sepia', potency: '200C', level: StockLevel.low),
    );
    await app.launch(tester);
    final pill = find.ancestor(
      of: find.text('200C'),
      matching: find.byType(PotencyPill),
    );
    expect(_decorationOf(tester, pill).color, AurumColors.light.lowTint);
    await app.close(tester);
  }, variant: ios);
}
