import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

/// An iPad: 1194 × 834 points sideways, 834 × 1194 upright.
Future<void> _ipad(WidgetTester tester, {bool upright = false}) async {
  tester.view.physicalSize = upright
      ? const Size(1668, 2388)
      : const Size(2388, 1668);
  tester.view.devicePixelRatio = 2;
  await tester.pumpAndSettle();
}

final _back = find.byType(BackButton);

void main() {
  testWidgets('iPad sideways: the sidebar in place of the tab bar; a remedy '
      'opens beside the list, which marks it, with no back button; another '
      'takes its place', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProduct(
      testProduct('a', 'Arnica montana', potency: '30C'),
    );
    await app.repo.saveProduct(testProduct('b', 'Belladonna', potency: '30C'));
    await _ipad(tester);

    expect(find.byKey(const ValueKey('sidebar')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    expect(find.text('Choose a remedy'), findsOneWidget);
    // Settings is in the sidebar, not the list's top bar.
    expect(find.byKey(const ValueKey('settings')), findsNothing);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('remedy-Arnica montana')),
    );
    expect(find.text('Choose a remedy'), findsNothing);
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('split-selected')), findsOneWidget);
    expect(_back, findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-Belladonna')));
    expect(find.byKey(const ValueKey('split-selected')), findsOneWidget);
    // In its place, not on top: still nothing to go back to.
    expect(_back, findsNothing);

    // A page opened from that page goes on top of it, with a way back.
    await tapAndSettle(tester, find.byKey(const ValueKey('product-b')).last);
    expect(_back, findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('iPad: Protocols opens from the sidebar, a protocol beside its '
      'list; Settings full width; the sidebar folds away and comes back', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    await _ipad(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.text('Choose a protocol'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-protocol')), findsOneWidget);
    expect(_back, findsNothing);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('sidebar-settings')),
    );
    expect(find.byKey(const ValueKey('split-list')), findsNothing);
    expect(find.byKey(const ValueKey('help-row')), findsOneWidget);
    await tapAndSettle(tester, _back);
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('sidebar-hide')));
    expect(find.byKey(const ValueKey('sidebar')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('sidebar-show')));
    expect(find.byKey(const ValueKey('sidebar')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('iPad upright: the sidebar folded, over the rest when shown, '
      'and away again once a tab is chosen; narrower, the iPhone layout', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _ipad(tester, upright: true);
    expect(find.byKey(const ValueKey('sidebar')), findsNothing);
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('sidebar-show')));
    expect(find.byKey(const ValueKey('sidebar-scrim')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    expect(find.byKey(const ValueKey('sidebar')), findsNothing);
    expect(find.text('Locations'), findsWidgets);

    // Split View, a third of the screen: tabs at the bottom, as on iPhone.
    tester.view.physicalSize = const Size(640, 2388);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-show')), findsNothing);
    await app.close(tester);
  }, variant: ios);
}
