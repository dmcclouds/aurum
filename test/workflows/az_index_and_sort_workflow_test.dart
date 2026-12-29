import 'package:aurum/domain/inventory_filter.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/features/inventory/remedy_list.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

/// Remedy names from A to Z, two per letter (B to Y), so the list is long.
List<String> _names() => [
  for (var c = 'A'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) ...[
    '${String.fromCharCode(c)}remedy one',
    '${String.fromCharCode(c)}remedy two',
  ],
];

void main() {
  group('rules', () {
    test('indexLetter files A to Z under their letter, the rest under #', () {
      expect(indexLetter('Arnica montana'), 'A');
      expect(indexLetter('nux vomica'), 'N');
      expect(indexLetter('5 Phos'), '#');
      expect(indexLetter('Échinacea'), '#');
      expect(indexLetter(''), '#');
    });

    test('byNewest: most recently added first, then A to Z', () {
      final old = testProduct(
        'a',
        'Arnica montana',
      ).copyWith(createdAt: DateTime.utc(2025));
      final newB = testProduct(
        'b',
        'Belladonna',
      ).copyWith(createdAt: DateTime.utc(2026));
      final newA = testProduct(
        'c',
        'Aconite',
      ).copyWith(createdAt: DateTime.utc(2026));
      expect(([old, newB, newA]..sort(byNewest)).map((p) => p.id), [
        'c',
        'b',
        'a',
      ]);
    });
  });

  testWidgets('the A–Z index shows from ${RemedyList.indexFrom} remedies, '
      'and a letter jumps to the first remedy under it', (tester) async {
    final app = TestApp.create(pro: true);
    final names = _names();
    await app.repo.saveProducts([
      for (final (i, name) in names.indexed) testProduct('$i', name),
    ]);
    await app.launch(tester);

    expect(find.byKey(const ValueKey('az-index')), findsOneWidget);
    expect(find.text('Sremedy one'), findsNothing, reason: 'far down');

    await tester.tap(find.byKey(const ValueKey('az-S')));
    await settle(tester);
    expect(find.text('Sremedy one'), findsOneWidget);

    // And back up to the top.
    await tester.tap(find.byKey(const ValueKey('az-A')));
    await settle(tester);
    expect(find.text('Aremedy one'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('with a combination, + ends the index and jumps to '
      'Combinations', (tester) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      for (final (i, name) in _names().indexed) testProduct('$i', name),
      testProduct('c', 'Cold Mix').copyWith(
        kind: ProductKind.combination,
        ingredients: [
          Ingredient(
            name: 'Aconitum napellus',
            potency: Potency.tryParse('200C'),
          ),
          Ingredient(name: 'Bryonia alba', potency: Potency.tryParse('30C')),
        ],
      ),
      testProduct('o', 'Fish oil').copyWith(kind: ProductKind.other),
    ]);
    await app.launch(tester);

    final plus = find.byKey(const ValueKey('az-${RemedyList.endMark}'));
    expect(plus, findsOneWidget);
    // Last, below Z.
    expect(
      tester.getTopLeft(plus).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('az-Z'))).dy),
    );
    expect(find.text('Cold Mix'), findsNothing, reason: 'far down');

    await tester.tap(plus);
    await settle(tester);
    expect(find.byKey(const ValueKey('section-combinations')), findsOneWidget);
    expect(find.text('Cold Mix'), findsOneWidget);
    expect(find.bySemanticsLabel('Jump to Combinations'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('no combination: no +, even with Other products', (tester) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      for (final (i, name) in _names().indexed) testProduct('$i', name),
      testProduct('o', 'Fish oil').copyWith(kind: ProductKind.other),
    ]);
    await app.launch(tester);
    expect(find.byKey(const ValueKey('az-index')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('az-${RemedyList.endMark}')),
      findsNothing,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('dragging along the index scrolls with the finger', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      for (final (i, name) in _names().indexed) testProduct('$i', name),
    ]);
    await app.launch(tester);

    final index = find.byKey(const ValueKey('az-index'));
    final top = tester.getTopLeft(index);
    final size = tester.getSize(index);
    // From A down to the bottom: Z.
    await tester.dragFrom(
      top + Offset(size.width / 2, 4),
      Offset(0, size.height - 8),
    );
    await settle(tester);
    expect(find.text('Zremedy two'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('fewer than ${RemedyList.indexFrom} remedies: no index', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      for (var i = 0; i < 5; i++) testProduct('$i', 'Remedy $i'),
    ]);
    await app.launch(tester);
    expect(find.byKey(const ValueKey('az-index')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Products view: sort by Recently added, remembered; Remedies '
      'has no sort', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct(
        'a',
        'Arnica montana',
      ).copyWith(createdAt: DateTime.utc(2025)),
      testProduct(
        'z',
        'Zincum metallicum',
      ).copyWith(createdAt: DateTime.utc(2026)),
    ]);
    await app.launch(tester);
    expect(
      find.byKey(const ValueKey('sort')),
      findsNothing,
      reason: 'Remedies',
    );
    // Remedies, too, under their letters, as in Products.
    expect(find.byKey(const ValueKey('letter-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-Z')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('Arnica montana'), lessThan(y('Zincum metallicum')));
    expect(find.text('A to Z'), findsOneWidget);
    // A to Z: a card per letter, under it.
    expect(find.byKey(const ValueKey('letter-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-Z')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('sort')));
    await tapAndSettle(tester, find.byKey(const ValueKey('sort-newest')));
    expect(find.text('Recently added'), findsOneWidget);
    expect(y('Zincum metallicum'), lessThan(y('Arnica montana')));
    // Newest first: one card, no letters.
    expect(find.byKey(const ValueKey('letter-A')), findsNothing);
    expect(await app.repo.setting('ui.newestFirst'), 'true');

    await tapAndSettle(tester, find.byKey(const ValueKey('sort')));
    await tapAndSettle(tester, find.byKey(const ValueKey('sort-name')));
    expect(y('Arnica montana'), lessThan(y('Zincum metallicum')));
    expect(await app.repo.setting('ui.newestFirst'), isNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Products view, A to Z: the index too, from '
      '${RemedyList.indexFrom} products; Recently added has none', (
    tester,
  ) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      for (final (i, name) in _names().indexed) testProduct('$i', name),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    expect(find.byKey(const ValueKey('az-index')), findsOneWidget);
    expect(find.text('Sremedy one'), findsNothing, reason: 'far down');

    await tester.tap(find.byKey(const ValueKey('az-S')));
    await settle(tester);
    expect(find.text('Sremedy one'), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-S')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('sort')));
    await tapAndSettle(tester, find.byKey(const ValueKey('sort-newest')));
    expect(find.byKey(const ValueKey('az-index')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Products view: fewer than ${RemedyList.indexFrom} products, '
      'no index', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      for (var i = 0; i < 5; i++) testProduct('$i', 'Remedy $i'),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    expect(find.byKey(const ValueKey('az-index')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  Protocol condition(int i, String name) => Protocol(
    id: 'p$i',
    conditions: [name],
    lines: [
      ProtocolLine(
        steps: [
          ProtocolStep(remedies: [StepRemedy.read('Arnica 30C')]),
        ],
      ),
    ],
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  testWidgets('Protocols: from ${RemedyList.indexFrom} conditions an index, '
      'and a letter jumps to the first condition under it; search stays '
      'above the list', (tester) async {
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [for (final (i, name) in _names().indexed) condition(i, name)],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byKey(const ValueKey('az-index')), findsOneWidget);
    final search = find.byKey(const ValueKey('protocol-search'));
    final searchTop = tester.getTopLeft(search).dy;
    expect(find.text('Sremedy one'), findsNothing, reason: 'far down');

    await tester.tap(find.byKey(const ValueKey('az-S')));
    await settle(tester);
    expect(find.text('Sremedy one'), findsOneWidget);
    // The list moved; search did not.
    expect(tester.getTopLeft(search).dy, searchTop);

    // Searching narrows the list below the index's threshold: no index.
    await tester.enterText(search, 'Aremedy');
    await settle(tester);
    expect(find.byKey(const ValueKey('az-index')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Protocols: fewer than ${RemedyList.indexFrom} conditions, no '
      'index', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [for (var i = 0; i < 2; i++) condition(i, 'Remedy $i')],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byKey(const ValueKey('az-index')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Remedies, searching a remedy: it and the combinations it is '
      'in, not the other remedies in them', (tester) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C'),
      testProduct('b', 'Bellis perennis', potency: '6C'),
      testProduct('c', 'Bump Mix').copyWith(
        kind: ProductKind.combination,
        ingredients: [
          Ingredient(name: 'Arnica montana', potency: Potency.tryParse('6X')),
          Ingredient(name: 'Bellis perennis', potency: Potency.tryParse('6X')),
        ],
      ),
    ]);
    await app.launch(tester);
    await tester.enterText(find.byType(CupertinoSearchTextField), 'arnica');
    await settle(tester);
    expect(find.byKey(const ValueKey('remedy-Arnica montana')), findsOneWidget);
    expect(find.byKey(const ValueKey('remedy-Bellis perennis')), findsNothing);
    expect(find.text('Bump Mix'), findsOneWidget, reason: 'Combinations');
    await app.close(tester);
  }, variant: ios);
}
