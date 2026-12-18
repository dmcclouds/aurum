import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

Protocol _tagged(String id, String condition, String remedy) =>
    protocol(id, condition, [
      [remedy],
    ]).copyWith(tags: const ['travel']);

void main() {
  testWidgets('a tag shared by products and protocols opens one page with '
      'both, from a product, from a protocol, and from Inventory search', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [_tagged('j', 'Jet lag', 'Arnica 30C')],
    );
    await app.repo.saveProducts([
      testProduct(
        'a',
        'Arnica montana',
        potency: '30C',
      ).copyWith(tags: const ['travel']),
      testProduct('c', 'Sulphur', potency: '30C'),
    ]);
    await settle(tester);

    // From a product.
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await reveal(tester, find.byKey(const ValueKey('tag-travel')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-travel')));
    expect(find.byKey(const ValueKey('tag-screen')), findsOneWidget);
    expect(find.text('1 product · 1 protocol'), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-product-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-product-c')), findsNothing);
    expect(find.byKey(const ValueKey('protocol-j')), findsOneWidget);

    // The protocol opens, and its tag leads back to the same page.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-j')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-travel')));
    expect(find.text('1 product · 1 protocol'), findsOneWidget);

    // Show in Inventory: the products, filtered by the tag.
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-in-inventory')));
    expect(find.text('Filter · 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocols-tagged')), findsOneWidget);

    // Typing the tag in Inventory search offers the protocols too.
    await tapAndSettle(tester, find.text('Clear').first);
    await enter(tester, find.byType(PasSearchField), 'travel');
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-tagged')));
    expect(find.byKey(const ValueKey('tag-screen')), findsOneWidget);
    await tapAndSettle(tester, find.byType(BackButton).first);

    // And the other way: Protocols search for the tag offers its products.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await enter(
      tester,
      find.byKey(const ValueKey('protocol-search')),
      'travel',
    );
    expect(find.text('1 product tagged travel'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('products-tagged')));
    expect(find.byKey(const ValueKey('tag-screen')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Inventory: a misspelled search shows the product under Close '
      'matches', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProducts([
      testProduct('b', 'Bryonia alba', potency: '30C'),
      testProduct('c', 'Sulphur', potency: '30C'),
    ]);
    await settle(tester);
    await showProducts(tester);
    await enter(tester, find.byType(PasSearchField), 'brionia');
    expect(find.byKey(const ValueKey('close-matches')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-c')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-b')));
    // Its page: the potency in the tile, the name beside it.
    expect(find.text('Bryonia alba'), findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('product-header')),
        matching: find.text('30C'),
      ),
      findsOneWidget,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('Protocols search: words typed match; a word meaning much the '
      'same shows under Close matches', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('s', 'Sore muscles', [
          ['Arnica 30C'],
        ]),
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await enter(
      tester,
      find.byKey(const ValueKey('protocol-search')),
      'muscle aches',
    );
    expect(sectionHeading('Close matches'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-s')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-f')), findsNothing);

    await enter(tester, find.byKey(const ValueKey('protocol-search')), 'fever');
    expect(find.byKey(const ValueKey('close-matches')), findsNothing);
    expect(find.byKey(const ValueKey('protocol-f')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('words find nothing: the device\'s language model offers '
      'protocols near in meaning', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('h', 'Hangover', [
          ['Nux vomica 30C'],
        ]),
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    (app.services.meaning as FakeMeaningRanker).near.add('Hangover');
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await enter(
      tester,
      find.byKey(const ValueKey('protocol-search')),
      'too much wine',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(sectionHeading('Close matches'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-h')), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-f')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a tag only protocols have: the page counts only what it has, '
      'each protocol led by its condition, without the tag again', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('w', 'Chest cold', [
          ['Bryonia 30C'],
        ], name: 'Banerji').copyWith(tags: const ['winter']),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-w')));
    await reveal(tester, find.byKey(const ValueKey('tag-winter')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tag-winter')));
    expect(find.byKey(const ValueKey('tag-screen')), findsOneWidget);
    expect(find.text('1 protocol'), findsOneWidget);
    expect(find.textContaining('0 products'), findsNothing);
    expect(sectionHeading('Protocols'), findsOneWidget);
    expect(sectionHeading('Products'), findsNothing);
    final row = find.byKey(const ValueKey('protocol-w'));
    expect(
      find.descendant(of: row, matching: find.text('Chest cold · Banerji')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining('winter')),
      findsNothing,
    );
    await tapAndSettle(tester, row);
    expect(find.byKey(const ValueKey('tag-screen')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('empty To Buy and empty Protocols say what goes there', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    expect(find.text('Nothing to buy'), findsOneWidget);
    expect(
      find.text(
        'Tap Add to To Buy at the bottom of a product, or To Buy when the '
        'last one goes.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.text('No protocols yet'), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_outlined), findsWidgets);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('empty-import-protocols')),
    );
    // Import protocols starts with what it reads.
    final columns = find.byKey(const ValueKey('protocol-import-columns'));
    for (final column in ['Condition', 'Remedies', 'Line']) {
      expect(
        find.descendant(of: columns, matching: find.text(column)),
        findsOneWidget,
      );
    }
    expect(
      find.textContaining('Also Name, Potency, Notes, Tags, Source'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('choose-protocol-file')), findsOneWidget);
    expect(find.byKey(const ValueKey('paste-protocols')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
