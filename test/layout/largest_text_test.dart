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
}
