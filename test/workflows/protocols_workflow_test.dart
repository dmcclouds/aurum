import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/features/protocols/step_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

Protocol protocol(
  String id,
  String condition,
  List<List<String>> lines, {
  String? source,
}) => Protocol(
  id: id,
  conditions: [condition],
  source: source,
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
      find.text('Your protocols and guides, checked against your inventory.'),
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

  testWidgets(
    'Copy on the title of a protocol or a product (the header a remedy '
    'shares) '
    'copies the whole title',
    (tester) async {
      final app = await launchWithProtocols(
        tester,
        protocols: [
          protocol('a', 'Anaphylaxis', [
            ['Apis mellifica 30C'],
          ]),
        ],
      );
      await app.repo.saveProduct(
        testProduct('p', 'Apis mellifica', potency: '30C'),
      );
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      // Copy, then the whole title is on the clipboard.
      Future<void> copies(Finder title, String text) async {
        await tester.longPress(title);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy'));
        await tester.pumpAndSettle();
        expect(copied, text);
        expect(find.text('Copy'), findsNothing);
      }

      await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
      await tapAndSettle(tester, find.byKey(const ValueKey('protocol-a')));
      await copies(find.byKey(const ValueKey('protocol-title')), 'Anaphylaxis');

      await tapAndSettle(tester, find.byKey(const ValueKey('tab-inventory')));
      // The product page; the remedy page has the same header.
      await showProducts(tester);
      await tapAndSettle(tester, productRow('Apis mellifica 30C'));
      expect(find.byKey(const ValueKey('product-header')), findsOneWidget);
      await copies(find.byKey(const ValueKey('page-title')), 'Apis mellifica');
      await app.close(tester);
    },
    variant: ios,
  );

  testWidgets('a protocol of IF steps alone shows each as its own card, with '
      'nothing empty before them', (tester) async {
    final t = DateTime.utc(2026);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'h',
          conditions: const ['Headaches'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  onlyIf: 'with nausea',
                  remedies: [StepRemedy.read('Sanguinaria 200C')],
                ),
                ProtocolStep(
                  onlyIf: 'basic migraine',
                  remedies: [StepRemedy.read('Sepia 200C')],
                ),
              ],
            ),
          ],
          createdAt: t,
          updatedAt: t,
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-h')));
    expect(find.text('If with nausea'), findsOneWidget);
    expect(find.text('If basic migraine'), findsOneWidget);
    expect(find.byType(RemedyPotencyBadge), findsNWidgets(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('"30C or 200C or 1M": one potency a line in the badge, each '
      'full size; the row says which the user has', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('a', 'Stings', [
          ['Apis mellifica 30C or 200C or 1M'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-a')));
    final badge = find.byType(RemedyPotencyBadge);
    for (final p in ['30C', '200C', '1M']) {
      expect(find.descendant(of: badge, matching: find.text(p)), findsOne);
    }
    // Stacked, not squeezed onto one line: each is read at its own size.
    final size = tester.getSize(
      find.descendant(of: badge, matching: find.text('200C')),
    );
    expect(size.height, greaterThanOrEqualTo(12));
    expect(find.text('Missing'), findsOneWidget);

    await app.repo.saveProduct(
      testProduct('1', 'Apis mellifica', potency: '200C'),
    );
    await settle(tester);
    expect(find.text('Have 200C'), findsOneWidget);
    expect(find.text('In your inventory'), findsNothing);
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
    expect(stepTitle('Remedies'), findsOneWidget);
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
    expect(find.text('1 of 5'), findsOneWidget);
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

    // Two lines: tabs.
    await app.repo.saveProtocol(
      five.copyWith(lines: five.lines.take(2).toList()),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('line-tab-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('line-menu-button')), findsNothing);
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
    expect(find.text('ALTERNATE WITH'), findsOneWidget);
    expect(find.byKey(const ValueKey('join-alternate')), findsOneWidget);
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
    // Back to one for all, at once, keeping the first: no question.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('frequency-one-for-all-0-0')),
    );
    expect(find.byKey(const ValueKey('confirm-action')), findsNothing);
    expect(fieldWithText('2D'), findsOneWidget);
    expect(find.text('e3D'), findsNothing);
    // Undo puts each remedy's own back.
    expect(find.text('One How often for all'), findsWidgets);
    await tapAndSettle(tester, find.text('Undo'));
    expect(find.byKey(const ValueKey('frequency-0-0')), findsNothing);
    expect(find.text('2D'), findsOneWidget);
    expect(find.text('e3D'), findsOneWidget);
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
    expect(find.text('OR'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the protocol page: a card for Remedies, each If and each '
      'Later; How often in the header when it is for all, under each remedy '
      'when each has its own; where it is, another potency, or Missing', (
    tester,
  ) async {
    final t = DateTime.utc(2026, 12, 17);
    final fever = Protocol(
      id: 'f',
      conditions: const ['Fever'],
      lines: [
        ProtocolLine(
          steps: [
            ProtocolStep(
              taken: Taken.alternately,
              frequency: 'Every 2 hours',
              remedies: [
                StepRemedy.read('Belladonna 30C'),
                StepRemedy.read('Aconitum napellus 30C'),
              ],
            ),
            ProtocolStep(
              onlyIf: 'sweating',
              remedies: [
                StepRemedy.read(
                  'Ferrum phos 6X',
                ).withFrequency('3 times daily'),
                StepRemedy.read('Gelsemium 30C').withFrequency('Every 4H'),
              ],
            ),
            ProtocolStep(
              after: 'After 3 days',
              frequency: '1D',
              remedies: [StepRemedy.read('China 6C')],
            ),
          ],
          note: 'Stop once the fever breaks.',
        ),
      ],
      createdAt: t,
      updatedAt: t,
    );
    final app = await launchWithProtocols(tester, protocols: [fever]);
    await app.repo.saveLocation(
      Location(id: 'k', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.repo.saveProducts([
      testProduct('b', 'Belladonna', potency: '30C', locationId: 'k'),
      testProduct('a', 'Aconitum napellus', potency: '200C', locationId: 'k'),
    ]);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));

    Finder inCard(int s, Finder f) =>
        find.descendant(of: find.byKey(ValueKey('step-card-$s')), matching: f);
    // Remedies: one How often for all, in its header.
    expect(stepTitle('Remedies'), findsOneWidget);
    expect(inCard(0, find.text('Every 2 hours')), findsOneWidget);
    expect(inCard(0, find.text('ALTERNATE WITH')), findsOneWidget);
    // Where it is; another potency says which, and where.
    expect(
      find.descendant(
        of: remedyOnPage('Belladonna 30C'),
        matching: find.text('Kitchen', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: remedyOnPage('Aconitum napellus 30C'),
        matching: find.textContaining('Have 200C', findRichText: true),
      ),
      findsOneWidget,
    );
    // The If: each its own How often, under each remedy; none in the header.
    await reveal(tester, find.byKey(const ValueKey('step-card-1')));
    expect(stepTitle('If sweating'), findsOneWidget);
    expect(
      inCard(1, find.byKey(const ValueKey('step-frequency'))),
      findsNothing,
    );
    expect(inCard(1, find.text('3 times daily')), findsOneWidget);
    expect(inCard(1, find.text('Every 4H')), findsOneWidget);
    expect(
      find.descendant(
        of: remedyOnPage('Ferrum phosphoricum 6X'),
        matching: find.text('Missing', findRichText: true),
      ),
      findsOneWidget,
    );
    // Later, with when, and the line's note last.
    await reveal(tester, find.byKey(const ValueKey('line-instructions')));
    expect(stepTitle('Later, After 3 days'), findsOneWidget);
    expect(inCard(2, find.text('1D')), findsOneWidget);
    expect(find.text('Stop once the fever breaks.'), findsOneWidget);
    // No count of what is on hand: the rows say it.
    expect(find.textContaining(' of 5'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Duplicate: the editor opens on a copy with everything in '
      'it, saved as a new protocol only on Save; the free limit applies', (
    tester,
  ) async {
    final original = protocol('f', 'Fever', [
      ['Belladonna 30C'],
    ], source: 'Materia medica notes').copyWith(favorite: true);
    final app = await launchWithProtocols(tester, protocols: [original]);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('duplicate-protocol')),
    );
    expect(find.text('Copy of protocol'), findsOneWidget);
    expect(find.text('New protocol'), findsNothing);
    expect(fieldWithText('Fever'), findsOneWidget);
    expect(fieldWithText('Materia medica notes'), findsOneWidget);
    expect(remedyRow('Belladonna 30C'), findsOneWidget);
    expect(await app.repo.protocols(), hasLength(1), reason: 'not until Save');
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final all = await app.repo.protocols();
    expect(all, hasLength(2));
    final copy = all.firstWhere((p) => p.id != 'f');
    expect(copy.conditions, ['Fever']);
    expect(copy.source, 'Materia medica notes');
    expect(copy.lines.single.steps.single.remedies.map((r) => r.label), [
      'Belladonna 30C',
    ]);
    expect(copy.favorite, isFalse, reason: 'a copy starts unstarred');
    expect((await app.repo.protocol('f'))!.favorite, isTrue);

    // Two is the free limit: a third copy asks first.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('duplicate-protocol')),
    );
    expect(
      find.text('Unlimited products, protocols and guides.'),
      findsOneWidget,
    );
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

    await addToLine(tester, '0', 'if');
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

    await addToLine(tester, '0', 'next');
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

    // One line: no note of its own; the protocol note covers it.
    await reveal(tester, find.byKey(const ValueKey('add-more-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-more-0')));
    expect(find.byKey(const ValueKey('add-if-0')), findsOneWidget);
    expect(find.text('Only when something happens'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-instructions-0')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('add-more-0')));
    expect(find.byKey(const ValueKey('add-if-0')), findsNothing);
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
    expect(stepTitle('If pain'), findsOneWidget);
    expect(stepTitle('Later, After 3 days'), findsOneWidget);
    expect(find.text('Steam helps.'), findsOneWidget);
    // Named for its level, as in the editor.
    expect(find.text('Protocol note'), findsOneWidget);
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
    await addToLine(tester, '0', 'if');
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
    await tapAndSettle(tester, remedyOnPage('Calc 6X'));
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
    expect(find.textContaining('Have 30C', findRichText: true), findsOneWidget);
    await tapAndSettle(tester, remedyOnPage('Aconitum napellus 200C'));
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
    expect((await app.repo.protocol('a'))!.source, 'Mine');

    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('delete-protocol')));
    await tapAndSettle(tester, find.text('Delete').last);
    expect(await app.repo.protocol('a'), isNull);
    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.protocol('a'), isNotNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedy with a form goes on To Buy with the form as its '
      'note', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'f',
          conditions: const ['Bruises'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  remedies: [
                    StepRemedy.read('Arnica montana 200C').withForm('Liquid'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, remedyOnPage('Arnica montana 200C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-to-buy')));
    final item = (await app.repo.toBuyItems()).single;
    expect(
      (item.name, item.potency?.label, item.note),
      ('Arnica montana', '200C', 'liquid'),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('"30C or 200C" missing: To Buy asks which potency, and the '
      'one chosen counts as on the list', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('e', 'Bruises', [
          ['Arnica 30C or 200C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-e')));
    final row = remedyOnPage('Arnica montana 30C or 200C');

    // Cancelling the question adds nothing.
    await tapAndSettle(tester, row);
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-to-buy')));
    expect(find.text('Which potency to buy?'), findsOneWidget);
    expect(find.byKey(const ValueKey('get-potency-30C')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(await app.repo.toBuyItems(), isEmpty);

    await tapAndSettle(tester, row);
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-to-buy')));
    await tapAndSettle(tester, find.byKey(const ValueKey('get-potency-200C')));
    expect(find.text('Added to To Buy'), findsOneWidget);
    final items = await app.repo.toBuyItems();
    expect(items.map((i) => (i.name, i.potency?.label)), [
      ('Arnica montana', '200C'),
    ]);
    expect(
      find.descendant(of: row, matching: find.text('Missing · On To Buy')),
      findsOneWidget,
    );

    // Adding it to the inventory asks too, and starts the form with it.
    await tapAndSettle(tester, row);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('remedy-add-to-inventory')),
    );
    expect(find.text('Which potency to add?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('get-potency-30C')));
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    expect(fieldWithText('30C'), findsOneWidget);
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
    // One at a time, from each remedy's own sheet: the menu has no
    // bulk add.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    expect(find.byKey(const ValueKey('choose-to-buy')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    for (final remedy in ['Rhus toxicodendron 30C', 'Belladonna 30C']) {
      await tapAndSettle(tester, remedyOnPage(remedy));
      await tapAndSettle(tester, find.byKey(const ValueKey('remedy-to-buy')));
      expect(find.text('Added to To Buy'), findsOneWidget);
    }

    // Once on the list, the row and its sheet say so.
    expect(
      find.descendant(
        of: remedyOnPage('Rhus toxicodendron 30C'),
        matching: find.text('Missing · On To Buy', findRichText: true),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, remedyOnPage('Rhus toxicodendron 30C'));
    expect(find.text('On To Buy'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    await goBack(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('tab-reorder')));
    // The name, its potency in the badge.
    expect(find.text('Rhus toxicodendron'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reorder-list')),
        matching: find.text('30C'),
      ),
      findsWidgets,
    );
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
    await tapAndSettle(tester, remedyOnPage('Arnica montana 200C'));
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
    expect(remedyOnPage('Arnica montana 200X'), findsOneWidget);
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
    expect(
      find.text('Case B · Slot 14 +1', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Kitchen', findRichText: true), findsOneWidget);
    expect(remedyOnPage('Ledum palustre 30C'), findsOneWidget);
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
    await tapAndSettle(tester, remedyOnPage('Arnica montana 30C / 200C'));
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
    await tapAndSettle(tester, remedyOnPage('Brionia 30C'));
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

  testWidgets('the list: under each condition, a row says what it is for, '
      'which protocol (its source) and its shape, and nothing about what is '
      'on hand', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('b', 'Chest cold', [
          ['Aconite 30C'],
          ['Bryonia 30C'],
        ], source: 'Banerji'),
      ],
    );
    await app.repo.saveProduct(
      testProduct('p', 'Aconitum napellus', potency: '30C'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Chest cold'), findsOneWidget);
    final row = find.byKey(const ValueKey('protocol-b'));
    expect(
      find.descendant(of: row, matching: find.byIcon(Icons.menu_book_outlined)),
      findsNothing,
    );
    final texts = tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .map((t) => t.data)
        .toList();
    // Its condition, though the heading says it too, then its source.
    // Lines, but not remedies, counted.
    expect(texts, ['Chest cold', 'Banerji', '2 lines']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('every protocol with a reference shows it after its source, '
      'quiet and cut to one line; one without shows its source alone', (
    tester,
  ) async {
    const long =
        'The Complete Guide to Homeopathic Treatment, chapter 4, Fevers in '
        'children, page 112, second column';
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol(
          'a',
          'Fever',
          [
            ['Belladonna 30C'],
          ],
          source: 'Banerji',
        ).copyWith(reference: () => long, tags: const ['children']),
        protocol('b', 'Fever', [
          ['Aconitum napellus 30C'],
        ], source: 'Banerji').copyWith(reference: () => 'p. 40'),
        protocol('c', 'Fever', [
          ['Ferrum phosphoricum 6X'],
        ], source: 'Lee').copyWith(reference: () => 'p. 9'),
        protocol('d', 'Fever', [
          ['Gelsemium sempervirens 30C'],
        ], source: 'My notes'),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    final first = find.byKey(const ValueKey('protocol-reference-a'));
    expect(first, findsOneWidget);
    final text = tester.widget<Text>(first);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
    // Quiet: the same grey as the line under it, not the title's ink.
    final detail = tester.widget<Text>(find.text('children'));
    expect(text.style?.color, detail.style?.color);
    expect(find.text('Banerji · p. 40'), findsOneWidget);
    // Lee is the only one from Lee, and still shows its reference.
    expect(find.byKey(const ValueKey('protocol-reference-c')), findsOneWidget);
    expect(find.text('Lee · p. 9'), findsOneWidget);
    // One without: its source alone.
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('protocol-reference-d')))
          .data,
      'My notes',
    );
    // Under the source, above the shape.
    final row = find.byKey(const ValueKey('protocol-c'));
    final texts = tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .map((t) => t.data)
        .toList();
    expect(texts, ['Fever', 'Lee · p. 9']);
    await app.close(tester);
  }, variant: ios);
}
