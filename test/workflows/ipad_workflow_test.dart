import 'package:aurum/domain/location.dart';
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

    await tapAndSettle(tester, find.byKey(const ValueKey('sidebar-settings')));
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

  testWidgets('iPad: Edit opens the editor in the page’s place, the list '
      'dimmed and waiting; saved, the page is back beside the list', (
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
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('save')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('split-list')),
        matching: find.byWidgetPredicate(
          (w) => w is IgnorePointer && w.ignoring,
        ),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.byKey(const ValueKey('edit-protocol')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('split-list')),
        matching: find.byWidgetPredicate(
          (w) => w is IgnorePointer && w.ignoring,
        ),
      ),
      findsNothing,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('iPad: a location opens beside the Locations list; Settings '
      'and Add keep to a readable width', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'car', name: 'Car', createdAt: t, updatedAt: t),
    );
    await app.repo.saveProduct(testProduct('a', 'Arnica', potency: '30C'));
    await app.launch(tester);
    await _ipad(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-places')));
    expect(find.text('Choose a location'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('place-car')).first);
    expect(find.text('Choose a location'), findsNothing);
    expect(find.byKey(const ValueKey('split-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('split-selected')), findsOneWidget);
    expect(_back, findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('sidebar-settings')));
    expect(find.byKey(const ValueKey('readable-width')), findsOneWidget);
    await tapAndSettle(tester, _back);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-inventory')));
    // Deleting a product beside the list: back to "Choose a remedy".
    await showProducts(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('product-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete')));
    await tapAndSettle(tester, find.text('Delete'));
    expect(find.text('Choose a remedy'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    await tapAndSettle(tester, find.byKey(const ValueKey('add')));
    expect(find.byKey(const ValueKey('readable-width')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('iPad: while an editor is open, the tabs wait; turned upright '
      'narrow, no tab bar under it', (tester) async {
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
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await tester.tap(
      find.byKey(const ValueKey('tab-protocols')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save')), findsOneWidget);

    tester.view.physicalSize = const Size(320 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('iPad: the list keeps its place through To Buy; the tab '
      'tapped again takes it to the top', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        for (var i = 0; i < 30; i++)
          protocol('p$i', 'Condition $i', [
            ['Belladonna 30C'],
          ]),
      ],
    );
    await _ipad(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    // The protocol list, under search (a field scrolls too, sideways).
    final list = find
        .descendant(
          of: find.descendant(
            of: find.byKey(const ValueKey('split-list')),
            matching: find.byKey(const ValueKey('protocol-list')),
          ),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(list, const Offset(0, -600));
    await tester.pumpAndSettle();
    double offset() => tester.state<ScrollableState>(list).position.pixels;
    final scrolled = offset();
    expect(scrolled, greaterThan(0));

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(offset(), scrolled);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(offset(), 0);
    await app.close(tester);
  }, variant: ios);
}
