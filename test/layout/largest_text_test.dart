import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/guide_test.dart' show coughGuide;
import '../support/harness.dart';

/// The largest accessibility text size iOS offers, about 3× the default.
const _largest = 3.0;

void main() {
  testWidgets('at the largest text size, every tab and Settings show their '
      'large title whole; a guide and its ⋯ menu fit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = _largest;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = TestApp.create();
    await app.repo.saveGuide(coughGuide());
    await app.launch(tester);
    for (final (tab, title) in [
      ('tab-inventory', 'Inventory'),
      ('tab-places', 'Locations'),
      ('tab-protocols', 'Protocols'),
      ('tab-reorder', 'To Buy'),
    ]) {
      await tapAndSettle(tester, find.byKey(ValueKey(tab)));
      expect(tester.takeException(), isNull, reason: title);
      expect(find.text(title), findsWidgets, reason: title);
    }
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-inventory')));
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    expect(tester.takeException(), isNull, reason: 'Settings');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    // A guide tile has the row to itself, so its words never break.
    final tile = tester.getRect(find.byKey(const ValueKey('guide-g')));
    final screen =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(tile.width, greaterThan(screen * 0.6));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    expect(tester.takeException(), isNull, reason: 'guide menu');
    await reveal(tester, find.byKey(const ValueKey('guide-map')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    expect(tester.takeException(), isNull, reason: 'map');
    await app.close(tester);
  }, variant: ios);

  for (final scale in [1.0, _largest]) {
    testWidgets('the answers so far keep to one line however many there '
        'are, and their list fits: at ${scale}x text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = TestApp.create();
      await app.repo.saveGuide(coughGuide());
      await app.launch(tester);
      await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
      await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
      await tapAndSettle(tester, find.text('Dry and barking'));
      final line = find.byKey(const ValueKey('guide-answers'));
      final one = tester.getSize(line).height;
      final top = tester.getTopLeft(line).dy;
      await reveal(tester, find.byKey(const ValueKey('answer-0')));
      await tapAndSettle(tester, find.byKey(const ValueKey('answer-0')));
      expect(tester.takeException(), isNull);
      // The next one opens at its top, the line with it.
      expect(tester.getSize(line).height, one);
      expect(tester.getTopLeft(line).dy, lessThanOrEqualTo(top));
      await tapAndSettle(tester, line);
      expect(tester.takeException(), isNull, reason: 'the list');
      // Long lists scroll.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('trail-1')),
        100,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('trail-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byKey(const ValueKey('trail-1')), findsOneWidget);
      await tapAndSettle(tester, find.text('Done'));
      await app.close(tester);
    }, variant: ios);
  }
}
