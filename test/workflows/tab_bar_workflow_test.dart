import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

/// Remedy names from A to Z, two per letter, so the list is long.
List<String> _names() => [
  for (var c = 'A'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) ...[
    '${String.fromCharCode(c)}remedy one',
    '${String.fromCharCode(c)}remedy two',
  ],
];

void main() {
  testWidgets('the tab showing, tapped again: from a page, back to its '
      'first screen; there, back to the top, in either view', (tester) async {
    final app = TestApp.create(pro: true);
    await app.repo.saveProducts([
      for (final (i, name) in _names().indexed) testProduct('$i', name),
    ]);
    await app.launch(tester);
    final tab = find.byKey(const ValueKey('tab-inventory'));

    // Remedies: down the list, then the tab.
    await tapAndSettle(tester, find.byKey(const ValueKey('az-S')));
    expect(find.text('Aremedy one'), findsNothing);
    await tapAndSettle(tester, tab);
    expect(find.text('Aremedy one'), findsOneWidget);

    // From a remedy's page: the first tap goes back to the list, where it
    // was; the second goes to the top.
    await tapAndSettle(tester, find.byKey(const ValueKey('az-S')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('remedy-Sremedy one')),
    );
    expect(find.byKey(const ValueKey('remedy-list')), findsNothing);
    await tapAndSettle(tester, tab);
    expect(find.byKey(const ValueKey('remedy-list')), findsOneWidget);
    expect(find.text('Sremedy one'), findsOneWidget);
    expect(find.text('Aremedy one'), findsNothing);
    await tapAndSettle(tester, tab);
    expect(find.text('Aremedy one'), findsOneWidget);

    // Products: the same.
    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    await tester.drag(
      find.byKey(const ValueKey('inventory-list')),
      const Offset(0, -3000),
    );
    await settle(tester);
    expect(find.text('Aremedy one'), findsNothing);
    await tapAndSettle(tester, tab);
    expect(find.text('Aremedy one'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Protocols, tapped again, goes back to the top of the list', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        for (final (i, name) in _names().indexed)
          Protocol(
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
          ),
      ],
    );
    final tab = find.byKey(const ValueKey('tab-protocols'));
    await tapAndSettle(tester, tab);
    expect(find.text('Aremedy one'), findsOneWidget);
    // The protocol list, under search (a field scrolls too, sideways).
    await tester.drag(
      find.byKey(const ValueKey('protocol-list')),
      const Offset(0, -3000),
    );
    await settle(tester);
    expect(find.text('Aremedy one'), findsNothing);
    await tapAndSettle(tester, tab);
    expect(find.text('Aremedy one'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
