import 'package:aurum/domain/label_reader.dart';
import 'package:aurum/domain/product_draft.dart';
import 'package:aurum/features/capture/capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// Reads [labelText] as the camera would, then opens the choice the user
/// sees after taking the photo. The camera itself is device-only.
Future<ProductDraft?> Function() _readUnclear(
  WidgetTester tester,
  String labelText,
) {
  ProductDraft? result;
  final context = tester.element(find.byType(Scaffold).first);
  chooseRemedyName(
    context,
    readLabel(labelText),
  ).then((draft) => result = draft);
  return () async => result;
}

void main() {
  testWidgets('an unclear label name offers what it could be', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    final result = _readUnclear(tester, 'BOIRON\nCalcarea\n30C');
    await settle(tester);
    expect(find.text('Which remedy?'), findsOneWidget);
    expect(find.text('Label reads "Calcarea".'), findsOneWidget);

    await reveal(
      tester,
      find.byKey(const ValueKey('choice-Calcarea fluorica')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('choice-Calcarea fluorica')),
    );
    final draft = (await result())!;
    expect(draft.name, 'Calcarea fluorica');
    expect(draft.potency?.label, '30C');
    expect(draft.maker, 'Boiron');
    await app.close(tester);
  }, variant: ios);

  testWidgets('the user can name it when the choices are wrong', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.launch(tester);

    final result = _readUnclear(tester, 'Kali 6X');
    await settle(tester);
    await reveal(tester, find.byKey(const ValueKey('choice-other')));
    await tapAndSettle(tester, find.byKey(const ValueKey('choice-other')));
    await enter(tester, find.byType(TextField).last, 'Kalium bromatum');
    await tapAndSettle(tester, find.text('Use'));

    expect((await result())!.name, 'Kalium bromatum');
    await app.close(tester);
  }, variant: ios);

  testWidgets('skipping leaves the name to type', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    final result = _readUnclear(tester, 'Natrum 30C');
    await settle(tester);
    await tapAndSettle(tester, find.text('Skip'));

    final draft = (await result())!;
    expect(draft.name, '');
    expect(draft.potency?.label, '30C');
    await app.close(tester);
  }, variant: ios);
}
