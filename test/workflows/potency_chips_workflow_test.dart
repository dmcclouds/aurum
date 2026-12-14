import 'package:aurum/app/theme.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/features/inventory/remedy_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

BoxDecoration _decorationOf(WidgetTester tester, Finder pill) =>
    tester
            .widget<Container>(
              find.descendant(of: pill, matching: find.byType(Container)).first,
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
    expect(
      _decorationOf(tester, pill).color,
      AurumColors.light.bandTint(PotencyBand.tincture),
    );
    expect(tester.getSemantics(pill).label, contains('Mother tincture'));
    await app.close(tester);
  }, variant: ios);

  testWidgets('each chip takes its band colour; only Low and Empty add a dot', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(
      testProduct('a', 'Sepia', potency: '200C', level: StockLevel.low),
    );
    await app.repo.saveProduct(
      testProduct('b', 'Sepia', potency: '30C', level: StockLevel.full),
    );
    await app.repo.saveProduct(
      testProduct('c', 'Sepia', potency: '1M', level: StockLevel.empty),
    );
    await app.launch(tester);

    Finder pill(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(PotencyPill));
    for (final (label, band) in [
      ('200C', PotencyBand.c200),
      ('30C', PotencyBand.c30),
      ('1M', PotencyBand.high),
    ]) {
      expect(
        _decorationOf(tester, pill(label)).color,
        AurumColors.light.bandTint(band),
        reason: label,
      );
    }
    expect(
      find.descendant(
        of: pill('200C'),
        matching: find.byKey(const ValueKey('pill-dot-low')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pill('1M'),
        matching: find.byKey(const ValueKey('pill-dot-empty')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pill('30C'),
        matching: find.byKey(const ValueKey('pill-dot-full')),
      ),
      findsNothing,
      reason: 'Full needs no attention',
    );
    expect(tester.getSemantics(pill('200C')).label, contains('Low'));
    await app.close(tester);
  }, variant: ios);
}
