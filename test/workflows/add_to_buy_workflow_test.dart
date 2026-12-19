import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  testWidgets('+ on To Buy adds any remedy with the remedy field and '
      'potency chips; a product you have goes on as itself', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProducts([
      testProduct('1', 'Belladonna', potency: '200C'),
    ]);
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    expect(
      find.text(
        'Tap + to add any remedy, or Add to To Buy at the bottom of a '
        'product.',
      ),
      findsOneWidget,
    );

    // A remedy not kept: name from the suggestions, then a common potency.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    expect(find.text('Add to To Buy'), findsWidgets);
    await enter(tester, fieldIn(const ValueKey('remedy-entry-to-buy')), 'arn');
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('suggestion-Arnica montana')),
    );
    expect(find.byKey(const ValueKey('potency-to-buy-30C')), findsOneWidget);
    expect(find.byKey(const ValueKey('potency-to-buy-any')), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('potency-to-buy-200C')),
    );
    expect(find.text('Added to To Buy'), findsOneWidget);
    final item = (await app.repo.toBuyItems()).single;
    expect(item.name, 'Arnica montana');
    expect(item.potency, Potency.tryParse('200C'));
    expect(find.text('Arnica montana'), findsOneWidget);

    // Again: said, not listed twice.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-to-buy')),
      'arn 200',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-to-buy')));
    expect(find.text('Already on To Buy'), findsOneWidget);
    expect(await app.repo.toBuyItems(), hasLength(1));

    // One you have, at your potency (shown green): the product itself.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-to-buy')),
      'bella',
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('suggestion-Belladonna')),
    );
    expect(find.text('Potency · green: you have it'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('potency-to-buy-200C')),
    );
    final belladonna = (await app.repo.products()).single;
    expect(belladonna.reorder, ReorderState.needed);
    expect(await app.repo.toBuyItems(), hasLength(1));
    expect(find.text('2 to buy'), findsOneWidget);

    // A name Aurum does not list, typed and added: its potency is still
    // asked, and kept as typed.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-to-buy')),
      'Zzyzx officinalis',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-to-buy')));
    expect(find.byKey(const ValueKey('potency-picker-to-buy')), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('potency-to-buy-30C')),
    );
    final typed = (await app.repo.toBuyItems()).singleWhere(
      (i) => i.name == 'Zzyzx officinalis',
    );
    expect(typed.potency, Potency.tryParse('30C'));

    // Any: the badge says so, not a dash.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-to-buy')),
      'Coffea tosta',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-to-buy')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('potency-to-buy-any')),
    );
    expect(
      (await app.repo.toBuyItems()).any(
        (i) => i.name == 'Coffea tosta' && i.potency == null,
      ),
      isTrue,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reorder-list')),
        matching: find.text('Any'),
      ),
      findsOneWidget,
    );
    expect(find.text('4 to buy'), findsOneWidget);

    // Cancel adds nothing.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-to-buy-cancel')));
    expect(find.text('4 to buy'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
