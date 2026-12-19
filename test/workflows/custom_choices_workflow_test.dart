import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void main() {
  test('own choices follow the built-in ones, without case duplicates', () {
    expect(
      choicesWithOwn(['Pellets', 'Liquid'], ['pellets', 'Suppositories']),
      ['Pellets', 'Liquid', 'Suppositories'],
    );
    expect(matchChoice('gLoBuLeS', productForms), 'Globules');
    expect(matchChoice('Vials', sizeUnits), 'Vials');
  });

  test('a count reads as pieces', () {
    final p = Product(
      id: 'a',
      kind: ProductKind.single,
      name: 'Sepia',
      sizeAmount: 80,
      sizeUnit: 'count',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(p.sizeLabel, '80 pieces');
  });

  testWidgets('a typed form and unit are saved and offered next time', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    await tapAndSettle(tester, find.text('Add a remedy'));
    await enter(tester, fieldIn(const ValueKey('name')), 'Sepia');

    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-other')));
    await enter(tester, find.byType(EditableText).last, 'suppositories');
    await tapAndSettle(tester, find.text('Use'));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('form-more')),
        matching: find.text('Suppositories'),
      ),
      findsOneWidget,
    );

    await enter(tester, fieldIn(const ValueKey('size')), '6');
    await tapAndSettle(tester, find.byKey(const ValueKey('size-unit')));
    await tapAndSettle(tester, find.text('Other…').last);
    await enter(tester, find.byType(EditableText).last, 'vials');
    await tapAndSettle(tester, find.text('Use'));

    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    await answerNoLocation(tester);
    final saved = (await app.repo.products()).single;
    expect(saved.form, 'Suppositories');
    expect(saved.sizeUnit, 'vials');

    // The "Saved" message must not cover the + button.
    final message = tester.getRect(find.byType(SnackBar));
    final add = tester.getRect(find.byKey(const ValueKey('add')));
    expect(message.overlaps(add), isFalse);
    // And it sits just above the tab bar, with no empty space kept below
    // it for a button no tab has.
    final tabs = tester.getRect(find.byType(NavigationBar));
    expect(tabs.top - message.bottom, inInclusiveRange(0, 16));

    // The next product offers both without typing them again.
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    await reveal(tester, find.byKey(const ValueKey('form-more')));
    await tapAndSettle(tester, find.byKey(const ValueKey('form-more')));
    expect(find.widgetWithText(ListTile, 'Suppositories'), findsOneWidget);
    await tapAndSettle(tester, find.text('Cancel').last);
    await tapAndSettle(tester, find.byKey(const ValueKey('size-unit')));
    expect(find.text('vials'), findsWidgets);
    await app.close(tester);
  }, variant: ios);
}
