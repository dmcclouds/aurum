import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

Protocol protocol(
  String id,
  String condition,
  List<List<String>> lines, {
  String? name,
}) => Protocol(
  id: id,
  conditions: [condition],
  name: name,
  lines: [
    for (final line in lines)
      ProtocolLine(
        steps: [
          for (final remedy in line)
            ProtocolStep(
              remedies: [StepRemedy.read(remedy)],
              frequency: 'Twice daily',
            ),
        ],
      ),
  ],
  createdAt: DateTime.utc(2026, 12, 16),
  updatedAt: DateTime.utc(2026, 12, 16),
);

Future<TestApp> launchWithProtocols(
  WidgetTester tester, {
  List<Protocol> protocols = const [],
  bool on = true,
  bool pro = false,
}) async {
  final app = TestApp.create(pro: pro);
  for (final p in protocols) {
    await app.repo.saveProtocol(p);
  }
  if (!on) await app.repo.setSetting(protocolsOnKey, 'false');
  await app.launch(tester);
  return app;
}

void main() {
  testWidgets('Protocols start on, even on a fresh install; off in '
      'Settings hides the tab, keeps the protocols and stays off', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProtocol(
      protocol('f', 'Fever', [
        ['Belladonna 30C'],
      ]),
    );
    await app.launch(tester);
    expect(await app.repo.setting(protocolsOnKey), isNull);
    expect(find.byKey(const ValueKey('tab-protocols')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Fever'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-inventory')));
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    expect(
      find.text('Your protocols and guides, checked against your inventory'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-switch')));
    expect(
      find.text(
        'Off: Aurum is inventory only. Your protocols and guides are kept.',
      ),
      findsOneWidget,
    );
    // Pro covers protocols: there is no separate unlock.
    expect(find.byKey(const ValueKey('unlock-protocols')), findsNothing);
    await goBack(tester);
    expect(find.byKey(const ValueKey('tab-protocols')), findsNothing);
    expect(find.text('To Buy'), findsWidgets);
    expect(await app.repo.protocols(), hasLength(1));
    expect(await app.repo.setting(protocolsOnKey), 'false');

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-switch')));
    await goBack(tester);
    expect(find.byKey(const ValueKey('tab-protocols')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('add a protocol: quick entry, How often by suggestion, saved and '
      'checked against the shelf, one line with no heading', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProduct(testProduct('b', 'Belladonna', potency: '30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.text('No protocols yet'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('empty-add-protocol')),
    );

    // For is required.
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Add a condition, e.g. Fever.'), findsOneWidget);

    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Fever');
    // "bell" could be Belladonna or Bellis perennis: a suggestion settles
    // it, as in Add.
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'bell 30');
    await tapAndSettle(tester, find.text('Belladonna 30C'));
    expect(find.text('Belladonna 30C'), findsOneWidget);
    // How often suggests as the field is tapped; a suggestion fills it.
    await tapAndSettle(tester, fieldIn(const ValueKey('frequency-0-0')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('frequency-option-Every hour')),
    );
    expect(fieldWithText('Every hour'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.protocols()).single;
    expect(saved.conditions, ['Fever']);
    final step = saved.lines.single.steps.single;
    expect(step.remedies.single.label, 'Belladonna 30C');
    expect(step.frequency, 'Every hour');

    // The protocol page: one line, so no "1st line".
    expect(remedyChip('Belladonna 30C', 'on hand'), findsOneWidget);
    expect(find.text('1st line'), findsNothing);
    expect(find.text('Every hour'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('How often takes any words, and a second line brings headings', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Sprains');
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'arn 200');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    await enter(
      tester,
      fieldIn(const ValueKey('frequency-0-0')),
      'Every 15 minutes for 4 doses, then hourly as it eases',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-line')));
    expect(find.text('1st line'), findsOneWidget);
    expect(find.text('2nd line'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('remedy-entry-1-0')), 'ruta 6');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-1-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.protocols()).single;
    expect(saved.lines, hasLength(2));
    expect(
      saved.lines.first.steps.single.frequency,
      'Every 15 minutes for 4 doses, then hourly as it eases',
    );
    expect(find.text('1st line'), findsOneWidget);
    expect(find.text('2nd line'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(', not on hand')), findsNWidgets(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('two remedies in a step: And, Mixed or Alternate', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Fever');
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'bry 30');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    // One remedy: nothing to join, and the field folds to "Add remedy".
    expect(find.byKey(const ValueKey('join-0-0-1')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-remedy-open-0-0')),
    );
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'rhus tox 30',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    // The word between them is "and" until tapped.
    expect(find.text('and'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('join-0-0-1')));
    expect(find.text('And'), findsOneWidget);
    expect(find.text('Mixed'), findsOneWidget);
    await tapAndSettle(tester, find.text('Alternate'));
    expect(find.text('alternate'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocols()).single.lines.single.steps.single;
    expect(step.taken, Taken.alternately);
    expect(step.remedies.map((r) => r.label), [
      'Bryonia alba 30C',
      'Rhus toxicodendron 30C',
    ]);
    expect(find.text('alternate'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy name, then a potency to tap: the ones you have '
      'first, marked; Other and Any too', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProduct(testProduct('b', 'Belladonna', potency: '200C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Fever');
    await enter(tester, fieldIn(const ValueKey('remedy-entry-0-0')), 'bella');
    // The inventory is asked: a name you have says so.
    expect(find.text('You have it'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('suggestion-Belladonna')),
    );
    final picker = find.byKey(const ValueKey('potency-picker-0-0'));
    expect(picker, findsOneWidget);
    final owned = find.byKey(const ValueKey('potency-0-0-200C'));
    final common = find.byKey(const ValueKey('potency-0-0-6X'));
    expect(owned, findsOneWidget);
    expect(find.byKey(const ValueKey('potency-0-0-other')), findsOneWidget);
    expect(find.byKey(const ValueKey('potency-0-0-any')), findsOneWidget);
    // Yours come first.
    final ownedAt = tester.getTopLeft(owned);
    final commonAt = tester.getTopLeft(common);
    expect(
      ownedAt.dy < commonAt.dy ||
          (ownedAt.dy == commonAt.dy && ownedAt.dx < commonAt.dx),
      isTrue,
    );
    // 200C, once: not offered again among the common ones.
    expect(owned, findsOneWidget);
    await tapAndSettle(tester, owned);
    expect(picker, findsNothing);
    expect(find.text('Belladonna 200C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final step = (await app.repo.protocols()).single.lines.single.steps.single;
    expect(step.remedies.single.label, 'Belladonna 200C');
    expect(remedyChip('Belladonna 200C', 'on hand'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('If needs a when and a remedy before it saves; Next adds what '
      'comes after; both show on the protocol', (tester) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Croup');
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'Spongia tosta 30C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));

    await reveal(tester, find.byKey(const ValueKey('add-if-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-if-0')));
    expect(find.byKey(const ValueKey('box-0-1')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Say when an If applies, e.g. pain.'), findsOneWidget);
    expect(await app.repo.protocols(), isEmpty);

    await enter(tester, fieldIn(const ValueKey('only-if-0-1')), 'pain');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(find.text('Add a remedy to take if pain.'), findsOneWidget);
    expect(await app.repo.protocols(), isEmpty);

    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-1')),
      'Belladonna 30C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-1')));

    await reveal(tester, find.byKey(const ValueKey('add-next-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-next-0')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-2')),
      'Hepar sulphuris calcareum 30C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-2')));
    await enter(
      tester,
      fieldIn(const ValueKey('frequency-0-2')),
      '3 times daily',
    );

    await reveal(tester, find.byKey(const ValueKey('add-instructions-0')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-instructions-0')),
    );
    await enter(tester, fieldIn(const ValueKey('line-note-0')), 'Steam helps.');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final line = (await app.repo.protocols()).single.lines.single;
    expect(line.note, 'Steam helps.');
    expect(line.steps.map((s) => s.onlyIf), [null, 'pain', null]);
    expect(line.steps.map((s) => s.remedies.single.label), [
      'Spongia tosta 30C',
      'Belladonna 30C',
      'Hepar sulphuris calcareum 30C',
    ]);
    expect(line.steps.last.frequency, '3 times daily');
    // The protocol page shows them as written: If pain, Next, instructions.
    expect(find.text('If pain'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Steam helps.'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('an empty If, removed with ×, asks nothing', (tester) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Fever');
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'Belladonna 30C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    await reveal(tester, find.byKey(const ValueKey('add-if-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-if-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remove-step-0-1')));
    expect(find.byKey(const ValueKey('box-0-1')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(
      (await app.repo.protocols()).single.lines.single.steps,
      hasLength(1),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('tapping outside a field puts the keyboard away', (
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
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    final search = find.byKey(const ValueKey('protocol-search'));
    await tapAndSettle(tester, search);
    EditableText field() => tester.widget<EditableText>(
      find.descendant(of: search, matching: find.byType(EditableText)),
    );
    expect(field().focusNode.hasFocus, isTrue);
    // An empty part of the screen, below everything.
    await tester.tapAt(const Offset(200, 600));
    await settle(tester);
    expect(field().focusNode.hasFocus, isFalse);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a third protocol offers Pro; buying it opens the new protocol', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('a', 'Fever', [
          ['Belladonna 30C'],
        ]),
        protocol('b', 'Cough', [
          ['Drosera 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    expect(
      find.text('Unlimited products, protocols and guides.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('paywall-buy')));
    expect(app.purchases.isPro, isTrue);
    expect(find.text('New protocol'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a ? remedy: tap to choose which, and the choice is saved', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('s', 'Sprains', [
          ['Calc 6X'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct('c', 'Calcarea phosphorica', potency: '6X'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-s')));
    expect(remedyChip('Calc 6X', 'tap to choose which remedy'), findsOneWidget);
    await tapAndSettle(tester, find.text('Calc 6X'));
    expect(find.text('"Calc" could be'), findsOneWidget);
    expect(find.text('You have 6X'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('choose-Calcarea phosphorica')),
    );
    final remedy = (await app.repo.protocol(
      's',
    ))!.lines.single.steps.single.remedies.single;
    expect(remedy.name, 'Calcarea phosphorica');
    expect(remedyChip('Calcarea phosphorica 6X', 'on hand'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy not on hand offers Add to inventory, filled in', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Aconite 200C'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct('a', 'Aconitum napellus', potency: '30C'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    // The list shows no count: what is on hand is on the protocol.
    expect(find.textContaining('on hand'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    expect(
      remedyChip('Aconitum napellus 200C', 'other potency'),
      findsOneWidget,
    );
    expect(find.text('You have 30C'), findsOneWidget);
    await tapAndSettle(tester, find.text('Aconitum napellus 200C'));
    expect(find.text('You have 30C.'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('remedy-add-to-inventory')),
    );
    expect(fieldWithText('Aconitum napellus'), findsOneWidget);
    expect(fieldWithText('200C'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('delete a protocol, with Undo; editing is never limited', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        for (final id in ['a', 'b', 'c'])
          protocol(id, 'Fever $id', [
            ['Belladonna 30C'],
          ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-a')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-name')), 'Mine');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect((await app.repo.protocol('a'))!.name, 'Mine');

    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-protocol')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.protocol('a'), isNull);
    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.protocol('a'), isNotNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('remedies not kept go on To Buy from a protocol; Received '
      'adds the product and takes the entry off', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Rhus tox 30C', 'Belladonna 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    // Nothing is ticked: a protocol may list a remedy only in case.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('choose-to-buy')));
    expect(find.text('Which to buy?'), findsOneWidget);
    final add = find.byKey(const ValueKey('buy-picked'));
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('buy-pick-rhus toxicodendron|30C')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('buy-pick-belladonna|30C')),
    );
    expect(find.text('Add 2 to To Buy'), findsOneWidget);
    await tapAndSettle(tester, add);
    expect(find.text('Added 2 to To Buy'), findsOneWidget);
    // Nothing is missing now: the menu no longer offers it.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    expect(find.byKey(const ValueKey('choose-to-buy')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);

    // Once on the list, the chip says so.
    await tapAndSettle(tester, find.text('Rhus toxicodendron 30C'));
    expect(find.text('On To Buy'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    await goBack(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    expect(find.text('Rhus toxicodendron 30C'), findsOneWidget);
    expect(find.text('Not in your inventory yet'), findsNWidgets(2));
    final rhus = (await app.repo.toBuyItems()).firstWhere(
      (i) => i.name == 'Rhus toxicodendron',
    );
    await tapAndSettle(tester, find.byKey(ValueKey('received-${rhus.id}')));
    expect(fieldWithText('Rhus toxicodendron'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    await answerNoLocation(tester);

    final left = await app.repo.toBuyItems();
    expect(left.map((i) => i.label), ['Belladonna 30C']);
    expect(find.text('Rhus toxicodendron 30C'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a potency written as a number alone says so, and can be '
      'changed to another scale', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('s', 'Sprains', [
          ['Arnica 200'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-s')));
    await tapAndSettle(tester, find.text('Arnica montana 200C'));
    expect(
      find.text(
        'Not in your inventory. Written as a number alone, read as 200C.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-potency')));
    await enter(tester, find.byType(EditableText).last, '200x');
    await tapAndSettle(tester, find.text('Save').last);
    final remedy = (await app.repo.protocol(
      's',
    ))!.lines.single.steps.single.remedies.single;
    expect(remedy.label, 'Arnica montana 200X');
    expect(find.text('Arnica montana 200X'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy on hand says where it is; one in two places shows '
      '+1; none set shows nothing', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('i', 'Injury', [
          ['Arnica 30C', 'Hypericum 30C', 'Ledum 30C'],
        ]),
      ],
    );
    final caseB = await app.services.inventory.createLocation(
      name: 'Case B',
      slotCount: 20,
    );
    final kitchen = await app.services.inventory.createLocation(
      name: 'Kitchen',
    );
    await app.repo.saveProducts([
      testProduct(
        'a',
        'Arnica montana',
        potency: '30C',
        locationId: caseB.id,
        slot: 14,
      ),
      testProduct(
        'a2',
        'Arnica montana',
        potency: '30C',
        locationId: kitchen.id,
      ),
      testProduct(
        'h',
        'Hypericum perforatum',
        potency: '30C',
        locationId: kitchen.id,
      ),
      testProduct('l', 'Ledum palustre', potency: '30C'),
    ]);
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-i')));
    expect(find.text('Case B · Slot 14 +1'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Ledum palustre 30C'), findsOneWidget);
    expect(find.text('No location'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('"30C or 200C": either counts as on hand, nothing to confirm', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('s', 'Sprains', [
          ['Arnica 30C or 200C'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct('a', 'Arnica montana', potency: '200C'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.textContaining('to confirm'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-s')));
    expect(remedyChip('Arnica montana 30C or 200C', 'on hand'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a list of potencies: tap to choose which, and it is checked', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('s', 'Sprains', [
          ['Arnica 30C, 200C'],
        ]),
      ],
    );
    await app.repo.saveProduct(
      testProduct('a', 'Arnica montana', potency: '200C'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.textContaining('1 to confirm'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-s')));
    expect(
      remedyChip('Arnica montana 30C / 200C', 'tap to choose'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Arnica montana 30C / 200C'));
    expect(find.text('Which potency of Arnica montana?'), findsOneWidget);
    expect(find.text('You have it'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('potency-200C')));
    final remedy = (await app.repo.protocol(
      's',
    ))!.lines.single.steps.single.remedies.single;
    expect(remedy.label, 'Arnica montana 200C');
    expect(remedy.written, 'Arnica 30C, 200C');
    expect(remedyChip('Arnica montana 200C', 'on hand'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a misspelt name is offered, never filled in silently', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Cough', [
          ['Brionia 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-c')));
    await tapAndSettle(tester, find.text('Brionia 30C'));
    expect(find.text('Did "Brionia" mean'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('choose-Bryonia alba')),
    );
    final remedy = (await app.repo.protocol(
      'c',
    ))!.lines.single.steps.single.remedies.single;
    expect(remedy.label, 'Bryonia alba 30C');
    await app.close(tester);
  }, variant: ios);
}
