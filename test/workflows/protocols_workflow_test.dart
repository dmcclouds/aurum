import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
    expect(remedyRow('Belladonna 30C'), findsOneWidget);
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
    // Headed Remedies, as in the editor.
    expect(sectionHeading('Remedies'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('five lines, or a long line name: a menu with ‹ › instead of '
      'tabs, so no line is out of sight', (tester) async {
    final five = protocol('c', 'Chronic cough', [
      ['Belladonna 30C'],
      ['Bryonia 30C'],
      ['Drosera 30C'],
      ['Spongia 30C'],
      ['Hepar sulph 30C'],
    ]);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        five,
        protocol('f', 'Fever', [
          ['Aconite 30C'],
          ['Gelsemium 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-c')));
    expect(find.byKey(const ValueKey('line-tab-0')), findsNothing);
    expect(find.byKey(const ValueKey('line-menu-button')), findsOneWidget);
    expect(
      find.text('1 of 5 · Tried in order: the next if no change.'),
      findsOneWidget,
    );
    expect(remedyChip('Belladonna 30C', 'not on hand'), findsOneWidget);

    // › steps to the next line; ‹ back.
    await tapAndSettle(tester, find.byKey(const ValueKey('line-next')));
    expect(remedyChip('Bryonia alba 30C', 'not on hand'), findsOneWidget);
    expect(find.textContaining('2 of 5'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('line-prev')));
    expect(find.textContaining('1 of 5'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('line-prev')))
          .onPressed,
      isNull,
      reason: 'nothing before the 1st line',
    );

    // The menu lists every line; pick the 5th.
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-button')));
    for (var i = 0; i < 5; i++) {
      expect(find.byKey(ValueKey('line-pick-$i')), findsOneWidget);
    }
    await tapAndSettle(tester, find.byKey(const ValueKey('line-pick-4')));
    expect(find.textContaining('5 of 5'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('line-next')))
          .onPressed,
      isNull,
    );

    // Four lines: tabs, all in view (an overflow would fail the test).
    await app.repo.saveProtocol(
      five.copyWith(lines: five.lines.take(4).toList()),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('line-tab-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('line-menu-button')), findsNothing);

    // Two lines: tabs; a long name turns them into the menu too.
    await app.repo.saveProtocol(
      five.copyWith(lines: five.lines.take(2).toList()),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('line-tab-1')), findsOneWidget);
    final two = (await app.repo.protocol('c'))!;
    await app.repo.saveProtocol(
      two.copyWith(
        lines: [
          two.lines.first,
          two.lines.last.copyWith(
            label: () => 'Acute flare-up, first 48 hours',
          ),
        ],
      ),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('line-tab-1')), findsNothing);
    expect(find.byKey(const ValueKey('line-menu-button')), findsOneWidget);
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
    await tapAndSettle(tester, find.byKey(const ValueKey('multi-line')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-line')));
    expect(find.text('1st line'), findsOneWidget);
    expect(find.text('2nd line'), findsOneWidget);
    await enter(tester, fieldIn(const ValueKey('remedy-entry-1-0')), 'ruta 6C');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-1-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.protocols()).single;
    expect(saved.lines, hasLength(2));
    expect(
      saved.lines.first.steps.single.frequency,
      'Every 15 minutes for 4 doses, then hourly as it eases',
    );
    // Two lines: one at a time, 1st line first; the other a tap away.
    expect(find.byKey(const ValueKey('line-tab-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('line-tab-1')), findsOneWidget);
    expect(find.text('Tried in order: the next if no change.'), findsOneWidget);
    expect(remedyChip('Arnica montana 200C', 'not on hand'), findsOneWidget);
    expect(remedyChip('Ruta graveolens 6C', 'not on hand'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('line-tab-1')));
    expect(remedyChip('Ruta graveolens 6C', 'not on hand'), findsOneWidget);
    expect(remedyChip('Arnica montana 200C', 'not on hand'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('two remedies in a step: And, Alternate, Mixed or Or', (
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
    // Two remedies: Taken says how, And until changed; How often is for
    // them all.
    expect(find.byKey(const ValueKey('taken-0-0')), findsOneWidget);
    for (final word in ['And', 'Alternate', 'Mixed', 'Or']) {
      expect(find.text(word), findsOneWidget, reason: word);
    }
    expect(find.text('How often, for all'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('join-alternately')));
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

  testWidgets('How often for all, or each remedy its own, never both; the '
      'page shows each; Or means either will do', (tester) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-protocol')));
    await enter(tester, fieldIn(const ValueKey('protocol-for')), 'Eczema');
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'Graphites 200C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('add-remedy-open-0-0')),
    );
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-0-0')),
      'Arsenicum album 200C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-0-0')));
    await enter(tester, fieldIn(const ValueKey('frequency-0-0')), '2D');

    // Tap a remedy: its How often shows the one for all, in grey, until
    // typed over.
    await tapAndSettle(tester, remedyRow('Arsenicum album 200C'));
    final own = fieldIn(const ValueKey('remedy-frequency'));
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('remedy-frequency')))
          .decoration!
          .hintText,
      '2D',
    );
    expect(find.text('All'), findsOneWidget);
    await enter(tester, own, 'e3D');
    expect(find.text('All'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(remedyRow('Arsenicum album 200C'), findsOneWidget);
    expect(find.text('e3D'), findsOneWidget);
    // One remedy has its own, so each does: the other takes the one for
    // all, which goes.
    expect(find.byKey(const ValueKey('frequency-0-0')), findsNothing);
    expect(find.text('2D'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('frequency-one-for-all-0-0')),
      findsOneWidget,
    );
    // Back to one for all: they differ, so it asks, keeping the first.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('frequency-one-for-all-0-0')),
    );
    expect(find.text('One How often for all?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Use 2D'));
    expect(fieldWithText('2D'), findsOneWidget);
    expect(find.text('e3D'), findsNothing);
    // And each its own again.
    await tapAndSettle(tester, remedyRow('Arsenicum album 200C'));
    await enter(tester, fieldIn(const ValueKey('remedy-frequency')), 'e3D');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final step = (await app.repo.protocols()).single.lines.single.steps.single;
    expect(step.frequency, isNull);
    expect(step.remedies.map((r) => r.frequency), ['2D', 'e3D']);
    // The page: each remedy with its own How often under it.
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('frequency-of-0')),
              matching: find.byType(Text),
            ),
          )
          .data,
      '2D',
    );
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('frequency-of-1')),
              matching: find.byType(Text),
            ),
          )
          .data,
      'e3D',
    );

    // Or: either one will do.
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await reveal(tester, find.byKey(const ValueKey('join-either')));
    // Each choice on one line, Alternate included.
    final alternate = find.byKey(const ValueKey('join-alternately'));
    expect(
      tester.renderObject<RenderParagraph>(alternate).didExceedMaxLines,
      isFalse,
    );
    expect(
      tester.getSize(alternate).height,
      lessThan(
        tester.getSize(find.byKey(const ValueKey('join-mixed'))).height + 1,
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('join-either')));
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    expect(
      (await app.repo.protocols()).single.lines.single.steps.single.taken,
      Taken.either,
    );
    expect(find.text('or'), findsOneWidget);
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
    // Marked as yours, but not chosen until tapped.
    expect(find.text('Potency · green: you have it'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
    await tapAndSettle(tester, owned);
    expect(picker, findsNothing);
    expect(remedyRow('Belladonna 200C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final step = (await app.repo.protocols()).single.lines.single.steps.single;
    expect(step.remedies.single.label, 'Belladonna 200C');
    expect(remedyChip('Belladonna 200C', 'on hand'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('If needs a when and a remedy before it saves; Later adds what '
      'comes after, with when; both show on the protocol', (tester) async {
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
    await enter(tester, fieldIn(const ValueKey('after-0-2')), 'After 3 days');

    // One line: no notes of its own; the protocol's Notes cover it.
    expect(find.byKey(const ValueKey('add-instructions-0')), findsNothing);
    await enter(
      tester,
      fieldIn(const ValueKey('protocol-notes')),
      'Steam helps.',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.protocols()).single;
    expect(saved.notes, 'Steam helps.');
    final line = saved.lines.single;
    expect(line.note, isNull);
    expect(line.steps.last.after, 'After 3 days');
    expect(line.steps.map((s) => s.onlyIf), [null, 'pain', null]);
    expect(line.steps.map((s) => s.remedies.single.label), [
      'Spongia tosta 30C',
      'Belladonna 30C',
      'Hepar sulphuris calcareum 30C',
    ]);
    expect(line.steps.last.frequency, '3 times daily');
    // The protocol page shows them as written: If pain, Later, notes.
    expect(find.text('If pain'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('After 3 days'), findsOneWidget);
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

  testWidgets('tapping outside a field puts the keyboard away', (tester) async {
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
