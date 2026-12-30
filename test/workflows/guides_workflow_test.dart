import 'package:aurum/app/providers.dart';
import 'package:aurum/application/guide_service.dart';
import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:aurum/features/guides/guide_widgets.dart';
import 'package:aurum/features/protocols/step_cards.dart' show HoldingMark;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/guide_test.dart' show coughGuide;
import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

Guide _other() => Guide.start(
  id: 'other',
  title: 'Fever',
  newId: () => 'fq',
  now: DateTime.utc(2026, 12, 16),
);

/// The field whose key starts with [prefix]: keys that carry a new id.
Finder _startsWith(String prefix) => find.descendant(
  of: find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith(prefix),
  ),
  matching: find.byType(EditableText),
);

void main() {
  group('the guide service', () {
    test(
      'one guide free; a second needs Pro; changing one never does',
      () async {
        final app = TestApp.create();
        final service = app.services.guides;
        final first = coughGuide();
        await service.save(first);
        expect(await service.canAddOne(), isFalse);
        await expectLater(
          service.save(_other()),
          throwsA(isA<GuideLimitReached>()),
        );
        // Editing the one there is still saves.
        await service.save(first.copyWith(title: 'Coughs'));
        expect((await app.repo.guides()).single.title, 'Coughs');

        await app.purchases.buyPro();
        await service.save(_other());
        expect(await app.repo.guides(), hasLength(2));
        await app.services.database.close();
      },
    );

    test('a guide saved and read back is the same guide', () async {
      final app = TestApp.create();
      final guide = coughGuide();
      await app.repo.saveGuide(guide);
      final read = (await app.repo.guide('g'))!;
      expect(read.toJson(), guide.toJson());
      await app.repo.deleteGuide('g');
      expect(await app.repo.guides(), isEmpty);
      await app.services.database.close();
    });
  });

  testWidgets('guides are tiles, two to a row; four show until All, and a '
      'long title wraps', (tester) async {
    final app = await launchWithProtocols(tester);
    final titles = [
      'Cough',
      'Fever',
      'Sleep',
      'Sprains, strains and bruises after sport',
      'Teething',
      'Travel',
    ];
    for (final (i, title) in titles.indexed) {
      await app.repo.saveGuide(
        Guide.start(
          id: 'g$i',
          title: title,
          newId: () => 'q$i',
          now: DateTime.utc(2026, 12, 17),
        ),
      );
    }
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byType(GuideTile), findsNWidgets(4));
    expect(find.text('All 6'), findsOneWidget);
    // Two columns: the second tile beside the first, the third below.
    final first = tester.getRect(find.byKey(const ValueKey('guide-g0')));
    final second = tester.getRect(find.byKey(const ValueKey('guide-g1')));
    final third = tester.getRect(find.byKey(const ValueKey('guide-g2')));
    expect(second.top, first.top);
    expect(second.left, greaterThan(first.right));
    expect(third.top, greaterThan(first.bottom));
    // A long title wraps to two lines, and the tile keeps to its column.
    final long = tester.getRect(find.byKey(const ValueKey('guide-g3')));
    expect(long.width, first.width);
    // Its neighbour is as tall: no ragged row.
    expect(long.height, greaterThan(first.height));
    expect(third.height, long.height);
    expect(third.top, long.top);

    await tapAndSettle(tester, find.byKey(const ValueKey('all-guides')));
    expect(find.byType(GuideTile), findsNWidgets(6));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select › Share: tick protocols and guides, share them in one '
      'file; a guide brings the protocols it opens', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Croup', [
          ['Spongia 30C'],
        ]),
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
        protocol('e', 'Eczema', [
          ['Sulphur 30C'],
        ]),
      ],
    );
    // The guide's chesty ending opens the protocols for Croup.
    await app.repo.saveGuide(
      coughGuide().withNode(
        const GuideEnding(id: 'chesty', conditions: ['Croup']),
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-select')));
    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Tap to choose'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('pick-guide-g')));
    expect(find.text('1 selected'), findsOneWidget);
    // Croup comes with the guide, ticked but not chosen.
    expect(find.text('Shared with the guide, not deleted'), findsOneWidget);
    // Ticked as well, it is chosen: the caption goes; untick it again.
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-croup-c')));
    expect(find.text('Shared with the guide, not deleted'), findsNothing);
    expect(find.text('2 selected'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-croup-c')));
    expect(find.text('Shared with the guide, not deleted'), findsOneWidget);
    expect(find.text('Share sends 1 guide, 1 protocol'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-fever-f')));
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Share sends 1 guide, 2 protocols'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('share-several-send')),
    );
    final sent = app.shared.single;
    expect(sent.guides.map((g) => g.id), ['g']);
    expect(sent.protocols.map((p) => p.id).toSet(), {'c', 'f'});
    // Back on Protocols.
    expect(find.byKey(const ValueKey('share-several-list')), findsNothing);

    // Select all, then none.
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-select')));
    await tapAndSettle(tester, find.byKey(const ValueKey('share-several-all')));
    expect(find.text('4 selected'), findsOneWidget);
    expect(find.text('Share sends 1 guide, 3 protocols'), findsOneWidget);
    await tapAndSettle(tester, find.text('Select none'));
    expect(find.text('Select'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('share-several-cancel')),
    );
    expect(app.shared, hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select › Delete: deletes only what is ticked, after asking; '
      'one Undo brings it all back', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Croup', [
          ['Spongia 30C'],
        ]),
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
        protocol('e', 'Eczema', [
          ['Sulphur 30C'],
        ]),
      ],
    );
    await app.repo.saveGuide(
      coughGuide().withNode(
        const GuideEnding(id: 'chesty', conditions: ['Croup']),
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocols-select')));
    // Nothing ticked: nothing to delete.
    await tapAndSettle(tester, find.byKey(const ValueKey('select-delete')));
    expect(find.byKey(const ValueKey('confirm-action')), findsNothing);

    // The guide (which brings Croup when shared) and Fever.
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-fever-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('select-delete')));
    expect(find.text('Delete 1 guide and 1 protocol?'), findsOneWidget);
    expect(
      find.text(
        'Removes them on all devices. The protocols a guide opens stay, '
        'unless ticked.',
      ),
      findsOneWidget,
    );

    // Cancel deletes nothing.
    await tapAndSettle(tester, find.byKey(const ValueKey('confirm-cancel')));
    expect(await app.repo.guides(), hasLength(1));
    expect(await app.repo.protocols(), hasLength(3));

    await tapAndSettle(tester, find.byKey(const ValueKey('select-delete')));
    await tapAndSettle(tester, find.byKey(const ValueKey('confirm-action')));
    // Back on Protocols; Croup, which only came with the guide, stays.
    expect(find.byKey(const ValueKey('share-several-list')), findsNothing);
    expect(find.text('Deleted 2.'), findsOneWidget);
    expect(await app.repo.guides(), isEmpty);
    expect((await app.repo.protocols()).map((p) => p.id).toSet(), {'c', 'e'});
    expect(sectionHeading('Fever'), findsNothing);
    expect(sectionHeading('Croup'), findsOneWidget);

    await tapAndSettle(tester, find.text('Undo'));
    expect(await app.repo.guides(), hasLength(1));
    expect((await app.repo.protocols()).map((p) => p.id).toSet(), {
      'c',
      'e',
      'f',
    });
    expect(sectionHeading('Fever'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Duplicate: the editor opens on a copy, titled as one; it is '
      'saved only on Save; the free limit applies', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-duplicate')));
    // The free version holds one guide: the paywall first.
    await tapAndSettle(tester, find.byKey(const ValueKey('paywall-buy')));
    expect(fieldWithText('Cough (copy)'), findsOneWidget);
    expect(await app.repo.guides(), hasLength(1), reason: 'not until Save');
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));

    final guides = await app.repo.guides();
    expect(guides, hasLength(2));
    final original = guides.firstWhere((g) => g.id == 'g');
    final copy = guides.firstWhere((g) => g.id != 'g');
    expect(copy.title, 'Cough (copy)');
    expect(copy.nodes.length, original.nodes.length);
    expect(original.title, 'Cough');
    await app.close(tester);
  }, variant: ios);

  testWidgets('the map: questions square, ends round and ringed by kind, '
      'and an answer not filled in says so', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    for (final kind in ['Question', 'Remedies', 'Protocols', 'Note']) {
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('guide-map')),
          matching: find.text(kind),
        ),
        findsOneWidget,
        reason: kind,
      );
    }
    expect(find.byKey(const ValueKey('map-g')), findsNothing);
    expect(find.text('What is the cough like?'), findsOneWidget);
    // Each ending is marked as an end; the empty answer is not.
    expect(find.bySemanticsLabel(RegExp('^End')), findsNWidgets(2));
    expect(find.text('Not filled in yet'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the map names a protocols end once: "Croup protocols", and '
      'several conditions as "Protocols: Croup, Eczema"', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(
      coughGuide().withNode(
        const GuideEnding(id: 'chesty', conditions: ['Croup']),
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    expect(find.text('Croup protocols'), findsOneWidget);
    expect(find.textContaining('Protocols: Croup'), findsNothing);
    await app.close(tester);

    final two = await launchWithProtocols(tester);
    await two.repo.saveGuide(
      coughGuide().withNode(
        const GuideEnding(id: 'chesty', conditions: ['Croup', 'Eczema']),
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    expect(find.text('Protocols: Croup, Eczema'), findsOneWidget);
    await two.close(tester);
  }, variant: ios);

  testWidgets('a guide is listed first and runs: answers, the trail, and '
      'what it recommends, checked against the shelf', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await app.repo.saveProduct(
      testProduct('s', 'Spongia tosta', potency: '30C'),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(sectionHeading('Guides'), findsOneWidget);
    expect(find.text('Cough'), findsOneWidget);
    expect(find.text('2 questions'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    expect(find.text('What is the cough like?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Dry and barking'));
    expect(find.text('Worse after midnight?'), findsOneWidget);
    // A Yes or No answer says nothing alone: the trail names its question.
    await tapAndSettle(tester, find.text('Yes'));
    expect(find.text('Worse after midnight: Yes'), findsOneWidget);

    expect(find.text('YOUR GUIDE RECOMMENDS'), findsOneWidget);
    expect(find.text('Croupy cough'), findsOneWidget);
    // The same cards as a protocol's page.
    expect(find.text('ALTERNATE WITH'), findsOneWidget);
    expect(find.byKey(const ValueKey('join-alternate')), findsOneWidget);
    expect(stepTitle('Remedies'), findsWidgets);
    expect(stepTitle('If pain'), findsOneWidget);
    expect(find.text('or'), findsOneWidget);
    expect(find.text('Every 15 minutes, up to 3 doses each.'), findsOneWidget);
    expect(find.text('Steam helps either way.'), findsOneWidget);

    // One line holds the answers; it lists them all, under their
    // questions, and goes back to one to answer it again.
    expect(find.text('2 answers'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-answers')));
    expect(find.text('Your answers'), findsOneWidget);
    expect(find.text('Dry and barking'), findsOneWidget);
    expect(find.text('Worse after midnight?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('trail-0')));
    expect(find.text('What is the cough like?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Not sure'));
    // Goes to the same step as Loose: Ant tart.
    expect(find.text('YOUR GUIDE RECOMMENDS'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-start-over')));
    expect(find.text('What is the cough like?'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a "30C or 200C" remedy in an ending: To Buy and Add to '
      'inventory… ask which potency', (tester) async {
    final app = await launchWithProtocols(tester);
    var n = 0;
    var g = Guide.start(
      id: 'g',
      title: 'Bruises',
      newId: () => 'n${n++}',
      now: DateTime.utc(2026, 12, 18),
      question: 'A fresh bruise?',
    );
    g = g.withNode(
      g.root!.copyWith(answers: const [GuideAnswer(label: 'Fresh')]),
    );
    g = g.addAfter(
      g.root!.id,
      0,
      GuideEnding(
        id: 'fresh',
        groups: [
          ProtocolLine(
            steps: [
              ProtocolStep(remedies: [StepRemedy.read('Arnica 30C or 200C')]),
            ],
          ),
        ],
      ),
    );
    await app.repo.saveGuide(g);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.text('Fresh'));
    final row = remedyOnPage('Arnica montana 30C or 200C');

    await tapAndSettle(tester, row);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('guide-remedy-to-buy')),
    );
    expect(find.text('Which potency to buy?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('get-potency-30C')));
    expect(
      (await app.repo.toBuyItems()).map((i) => (i.name, i.potency?.label)),
      [('Arnica montana', '30C')],
    );
    // On the list now, whichever potency went on it.
    await tapAndSettle(tester, row);
    expect(find.text('On To Buy'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('guide-remedy-add')));
    expect(find.text('Which potency to add?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('get-potency-200C')));
    expect(fieldWithText('Arnica montana'), findsOneWidget);
    expect(fieldWithText('200C'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a remedies ending: each remedy of an Or group its own How '
      'often, shown under it when run and changed in the guide editor; '
      'cleared, the group takes one again', (tester) async {
    final app = await launchWithProtocols(tester);
    StepRemedy r(String t) => StepRemedy.read(t);
    String? shown(Finder of) => tester
        .widget<Text>(find.descendant(of: of, matching: find.byType(Text)))
        .data;
    var n = 0;
    var g = Guide.start(
      id: 'g',
      title: 'Sprains',
      newId: () => 'n${n++}',
      now: DateTime.utc(2026, 12, 18),
      question: 'Twisted?',
    );
    g = g.withNode(
      g.root!.copyWith(answers: const [GuideAnswer(label: 'Yes')]),
    );
    g = g.addAfter(
      g.root!.id,
      0,
      GuideEnding(
        id: 'yes',
        groups: [
          ProtocolLine(
            steps: [
              ProtocolStep(
                taken: Taken.together,
                remedies: [
                  r('Arnica montana 30C').withFrequency('3 times a day'),
                  StepRemedy.group([
                    r('Bryonia alba 30C').withFrequency('every 2 hours'),
                    r('Rhus toxicodendron 30C').withFrequency('every 4 hours'),
                  ], Taken.either),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    await app.repo.saveGuide(g);

    // Run: each remedy of the group with its own, under it; the group's
    // heading none.
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.text('Yes'));
    expect(
      shown(find.byKey(const ValueKey('frequency-of-0'))),
      '3 times a day',
    );
    expect(
      shown(find.byKey(const ValueKey('frequency-of-1-0'))),
      'every 2 hours',
    );
    expect(
      shown(find.byKey(const ValueKey('frequency-of-1-1'))),
      'every 4 hours',
    );
    expect(find.byKey(const ValueKey('frequency-of-1')), findsNothing);

    // The guide editor: Rhus tox takes another of its own; the group's ⋯
    // has no How often while each has one.
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remedy-g0-0-1-1')));
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-frequency')),
      'every 6 hours',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('remedy-g0-0-1-1')),
        matching: find.text('every 6 hours'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('group-menu-g0-0-1')));
    expect(find.byKey(const ValueKey('remedy-frequency')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    var group = (await app.repo.guide(
      'g',
    ))!.endings.single.groups.single.steps.single.remedies.last;
    expect(group.frequency, isNull);
    expect(group.parts.map((p) => p.frequency), [
      'every 2 hours',
      'every 6 hours',
    ]);

    // Cleared, each of them: the group's ⋯ gives the group one, in its
    // heading.
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    for (final p in [1, 0]) {
      await tapAndSettle(tester, find.byKey(ValueKey('remedy-g0-0-1-$p')));
      await enter(tester, fieldIn(const ValueKey('remedy-frequency')), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }
    await tapAndSettle(tester, find.byKey(const ValueKey('group-menu-g0-0-1')));
    await enter(tester, fieldIn(const ValueKey('remedy-frequency')), 'e3H');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('group-frequency-g0-0-1')),
        matching: find.text('e3H'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    group = (await app.repo.guide(
      'g',
    ))!.endings.single.groups.single.steps.single.remedies.last;
    expect(group.frequency, 'e3H');
    expect(group.partsTimed, isFalse);
    await app.close(tester);
  }, variant: ios);

  testWidgets('an answer with nothing after it yet says so and stays put', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.text('Dry and barking'));
    await tapAndSettle(tester, find.text('No'));
    expect(find.text('Nothing follows this answer yet.'), findsOneWidget);
    expect(find.text('Worse after midnight?'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a protocols ending lists that condition’s protocols, which '
      'open', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Chest cold', [
          ['Ant tart 30C'],
        ], source: 'Banerji'),
        // No source: the condition alone.
        protocol('n', 'Chest cold', [
          ['Bryonia 30C', 'Phosphorus 30C', 'Hepar sulph 30C'],
        ]),
      ],
    );
    final guide =
        Guide.start(
          id: 'g',
          title: 'Cold',
          newId: () => 'q',
          now: DateTime.utc(2026, 12, 16),
          question: 'On the chest?',
        ).addAfter(
          'q',
          0,
          const GuideEnding(
            id: 'e',
            conditions: ['Chest cold'],
            note: 'Start with Banerji.',
          ),
        );
    await app.repo.saveGuide(guide);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.text('Yes'));
    expect(find.text('Chest cold protocols'), findsOneWidget);
    // Each protocol as a card: its source and Open protocol. Its remedies
    // and what is on hand show on the protocol, not in part here.
    final card = find.byKey(const ValueKey('guide-protocol-c'));
    expect(
      find.descendant(of: card, matching: find.text('Chest cold · Banerji')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Antimonium tartaricum')),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('Open protocol')),
      findsOneWidget,
    );
    expect(find.text('Start with Banerji.'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('guide-protocol-n')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('guide-protocol-n')),
        matching: find.text('Chest cold'),
      ),
      findsOneWidget,
    );
    // Nothing about what is on hand: the protocol itself shows that.
    expect(
      find.descendant(of: card, matching: find.byType(HoldingMark)),
      findsNothing,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-protocol-c')));
    expect(find.textContaining('Banerji'), findsWidgets);
    expect(find.byKey(const ValueKey('guide-run')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('an ending opens protocols chosen from any condition: a '
      'condition whole, or single ones, each under its condition', (
    tester,
  ) async {
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [
        protocol('a', 'Croup', [
          ['Aconite 30C'],
        ], source: 'Banerji'),
        protocol('b', 'Chest cold', [
          ['Bryonia 30C'],
        ], source: 'Kent'),
        protocol('c', 'Chest cold', [
          ['Phosphorus 30C'],
        ], source: 'Boericke'),
        protocol('d', 'Fever', [
          ['Belladonna 30C'],
        ], source: 'Clarke'),
      ],
    );
    final guide = Guide.start(
      id: 'g',
      title: 'Cough',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 17),
      question: 'Barking?',
    );
    await app.repo.saveGuide(guide);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-protocols')));

    // Nothing chosen yet: Done waits.
    TextButton done() =>
        tester.widget<TextButton>(find.byKey(const ValueKey('picker-done')));
    expect(done().onPressed, isNull);
    // Croup whole; from Chest cold, Boericke alone.
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-tick-Croup')));
    expect(find.text('All · new ones too'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('picker-open-Chest cold')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-protocol-c')));
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('2 chosen, from 2 conditions'), findsOneWidget);
    // Search narrows to what matches.
    await tester.enterText(find.byType(CupertinoSearchTextField), 'clarke');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('picker-protocol-d')), findsOneWidget);
    expect(find.byKey(const ValueKey('picker-condition-Croup')), findsNothing);
    await tester.enterText(find.byType(CupertinoSearchTextField), '');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-done')));

    // The editor shows the cards under their conditions.
    // Named over its cards, with how many, and Change beside it.
    expect(sectionHeading('Chest cold, Croup · 2'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    expect(find.byKey(const ValueKey('ending-protocol-a')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));

    final saved = (await app.repo.guide('g'))!.endings.single;
    expect(saved.conditions, ['Croup']);
    expect(saved.protocolIds, ['c']);

    await tapAndSettle(tester, find.text('Yes'));
    expect(
      find.byKey(const ValueKey('guide-protocol-heading-Chest cold')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('guide-protocol-heading-Croup')),
      findsOneWidget,
    );
    for (final id in ['a', 'c']) {
      await reveal(tester, find.byKey(ValueKey('guide-protocol-$id')));
      expect(find.byKey(ValueKey('guide-protocol-$id')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('guide-protocol-b')), findsNothing);
    expect(find.byKey(const ValueKey('guide-protocol-d')), findsNothing);

    // A new Croup protocol is opened too; a new Chest cold one is not.
    await app.repo.saveProtocol(
      protocol('e', 'Croup', [
        ['Spongia 30C'],
      ], source: 'Hering'),
    );
    await app.repo.saveProtocol(
      protocol('f', 'Chest cold', [
        ['Hepar sulph 30C'],
      ], source: 'Allen'),
    );
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('guide-protocol-e')));
    expect(find.byKey(const ValueKey('guide-protocol-e')), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-protocol-f')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('in the picker, unticking one protocol of a condition chosen '
      'whole keeps the others', (tester) async {
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [
        protocol('b', 'Chest cold', [
          ['Bryonia 30C'],
        ], source: 'Kent'),
        protocol('c', 'Chest cold', [
          ['Phosphorus 30C'],
        ], source: 'Boericke'),
      ],
    );
    final guide = Guide.start(
      id: 'g',
      title: 'Cold',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 17),
      question: 'On the chest?',
    ).addAfter('q', 0, const GuideEnding(id: 'e', conditions: ['Chest cold']));
    await app.repo.saveGuide(guide);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('ending-protocols')));
    expect(find.text('All · new ones too'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-protocol-b')));
    expect(find.text('1 of 2'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-done')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    final saved = (await app.repo.guide('g'))!.endings.single;
    expect(saved.conditions, isEmpty);
    expect(saved.protocolIds, ['c']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('make a guide: a question, a remedies ending, a note ending, '
      'saved', (tester) async {
    final app = await launchWithProtocols(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-guide')));
    await tester.enterText(find.byType(TextField).last, 'Fever');
    await tapAndSettle(tester, find.text('Next'));
    expect(find.text('New guide'), findsOneWidget);
    expect(find.text('2 answers still to fill in'), findsOneWidget);
    // Yes and No, nothing after them: no ⋯ with nothing in it.
    expect(find.byKey(const ValueKey('answer-menu-0')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('add-answer')));
    expect(find.byKey(const ValueKey('answer-menu-0')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-menu-2')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-remove')));
    expect(find.byKey(const ValueKey('answer-menu-0')), findsNothing);

    await enter(tester, _startsWith('question-text-'), 'Hot and red?');
    // Yes: remedies.
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-remedies')));
    expect(find.byKey(const ValueKey('guide-crumbs')), findsOneWidget);
    // Remedies are added as in a protocol: typed, then +.
    await enter(
      tester,
      fieldIn(const ValueKey('remedy-entry-g0-0')),
      'Belladonna 30C',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-g0-0')));
    expect(remedyRow('Belladonna 30C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit-up')));
    // One question so far: the depth bar is one segment, filled.
    expect(
      tester.getSemantics(find.byKey(const ValueKey('guide-depth'))).label,
      'Question 1 of 1 deep',
    );
    // No: a note.
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-note')));
    final note = _startsWith('ending-note-');
    await enter(tester, note, 'Rest and fluids.');
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit-up')));
    expect(find.text('Step: Belladonna 30C'), findsOneWidget);
    expect(find.text('Step: A note'), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-unfinished')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));

    final saved = (await app.repo.guides()).single;
    expect(saved.title, 'Fever');
    expect(saved.root!.text, 'Hot and red?');
    expect(saved.endings, hasLength(2));
    expect(saved.remedies.single.label, 'Belladonna 30C');
    expect(saved.endings.last.note, 'Rest and fluids.');
    expect(find.text('Fever'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets(
    'a second guide offers Pro; an answer can go to a step already there',
    (tester) async {
      final app = await launchWithProtocols(tester);
      await app.repo.saveGuide(coughGuide());
      await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('protocols-add-menu')),
      );
      await tapAndSettle(tester, find.byKey(const ValueKey('add-guide')));
      expect(
        find.text('Unlimited products, protocols and guides.'),
        findsOneWidget,
      );
      await tapAndSettle(tester, find.text('Not now'));
      expect(await app.repo.guides(), hasLength(1));

      // Edit: After midnight No reuses the croup ending.
      await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
      await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
      await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
      await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-1')));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('follow-goto-step')),
      );
      await tapAndSettle(tester, find.byKey(const ValueKey('pick-croup')));
      expect(find.textContaining('Go to: '), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
      final saved = (await app.repo.guides()).single;
      expect(saved.usesOf('croup'), hasLength(2));
      expect(saved.unfinished, 0);
      await app.close(tester);
    },
    variant: ios,
  );

  testWidgets("an ending's remedies get a note of their own only when it "
      'has more than one set; each note says what it is for', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));

    // Two sets, as alternatives: each may have its own, named for them.
    expect(find.text('Note for these remedies'), findsOneWidget);
    await addToLine(tester, 'g1', 'instructions');
    expect(find.text('Note for these remedies'), findsNWidgets(2));

    // Down to one set: the ending's own note covers it, so none is
    // offered; one already there still shows, and ✕ takes it off.
    await reveal(tester, find.byKey(const ValueKey('line-menu-g1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('line-menu-g1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('group-remove')));
    expect(find.text('Note for these remedies'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('remove-note-g0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('remove-note-g0')));
    expect(find.text('Note for these remedies'), findsNothing);
    await reveal(tester, find.byKey(const ValueKey('add-more-g0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-more-g0')));
    expect(find.byKey(const ValueKey('add-if-g0')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-instructions-g0')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('add-more-g0')));
    await reveal(tester, find.text('NOTE FOR THIS STEP'));
    expect(find.text('NOTE FOR THIS STEP'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('an If left without a when stops Save and opens its ending, '
      'which says what it lacks', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await addToLine(tester, 'g0', 'if');
    expect(find.byKey(const ValueKey('box-g0-2')), findsOneWidget);
    // Back to the first question, away from the ending.
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit-up')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit-up')));
    expect(find.byKey(const ValueKey('box-g0-2')), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    expect(find.byKey(const ValueKey('box-g0-2')), findsOneWidget);
    expect(find.text('Say when an If applies, e.g. pain.'), findsOneWidget);
    expect((await app.repo.guides()).single.updatedAt, coughGuide().updatedAt);

    await tapAndSettle(tester, find.byKey(const ValueKey('remove-step-g0-2')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    final croup = (await app.repo.guides()).single.endings.firstWhere(
      (e) => e.id == 'croup',
    );
    expect(croup.groups.first.steps, hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('search finds a guide by its words', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await enter(
      tester,
      find.byKey(const ValueKey('protocol-search')),
      'croupy',
    );
    expect(find.byKey(const ValueKey('guide-g')), findsOneWidget);
    expect(sectionHeading('Fever'), findsNothing);
    await enter(tester, find.byKey(const ValueKey('protocol-search')), 'bell');
    // Belladonna is in both.
    expect(find.byKey(const ValueKey('guide-g')), findsOneWidget);
    expect(sectionHeading('Fever'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a guide sent as a file: asked, added, then the protocols it '
      'opens go through the import', (tester) async {
    final cold = protocol('c', 'Chest cold', [
      ['Ant tart 30C'],
    ]);
    final guide = Guide.start(
      id: 'g',
      title: 'Cold',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 16),
      question: 'On the chest?',
    ).addAfter('q', 0, const GuideEnding(id: 'e', conditions: ['Chest cold']));
    final app = TestApp.create();
    await app.repo.setSetting(protocolsOnKey, 'true');
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(
      encodeShared(protocols: [cold], guides: [guide]),
    );
    await app.launch(tester);
    expect(find.text('Add the guide Cold?'), findsOneWidget);
    expect(find.text('Includes 1 protocol.'), findsOneWidget);
    await tapAndSettle(tester, find.text('Add'));
    // Whole: the guide and its protocol, with nothing to tick.
    expect(find.text('Added Cold and 1 protocol'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-protocols-go')), findsNothing);
    expect((await app.repo.guides()).single.title, 'Cold');
    expect((await app.repo.protocols()).single.conditions, ['Chest cold']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a guide sent with protocols past the free limit offers Pro '
      'first, and Not now adds none of it; one kept word for word is not '
      'added twice', (tester) async {
    final kept = protocol('k', 'Fever', [
      ['Belladonna 30C'],
    ]);
    final other = protocol('o', 'Sprains', [
      ['Arnica 30C'],
    ]);
    final cold = protocol('c', 'Chest cold', [
      ['Ant tart 30C'],
    ]);
    final guide = Guide.start(
      id: 'g',
      title: 'Cold',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 18),
      question: 'On the chest?',
    ).addAfter('q', 0, const GuideEnding(id: 'e', conditions: ['Chest cold']));
    final app = TestApp.create();
    await app.repo.setSetting(protocolsOnKey, 'true');
    await app.repo.saveProtocol(kept);
    await app.repo.saveProtocol(other);
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(
      encodeShared(protocols: [cold, kept], guides: [guide]),
    );
    await app.launch(tester);
    expect(find.text('Includes 2 protocols.'), findsOneWidget);
    await tapAndSettle(tester, find.text('Add'));
    // Two kept already: the new one needs Pro.
    await tapAndSettle(tester, find.text('Not now'));
    expect(await app.repo.guides(), isEmpty);
    expect(await app.repo.protocols(), hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('with Pro, a guide sent with a protocol kept word for word adds '
      'only the new one', (tester) async {
    final kept = protocol('k', 'Fever', [
      ['Belladonna 30C'],
    ]);
    final cold = protocol('c', 'Chest cold', [
      ['Ant tart 30C'],
    ]);
    final guide = Guide.start(
      id: 'g',
      title: 'Cold',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 18),
      question: 'On the chest?',
    ).addAfter('q', 0, const GuideEnding(id: 'e', conditions: ['Chest cold']));
    final app = TestApp.create(pro: true);
    await app.repo.setSetting(protocolsOnKey, 'true');
    await app.repo.saveProtocol(kept);
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(
      encodeShared(protocols: [cold, kept], guides: [guide]),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add'));
    expect(find.text('Added Cold and 1 protocol'), findsOneWidget);
    final protocols = await app.repo.protocols();
    expect(protocols, hasLength(2));
    expect(
      protocols.where((p) => p.conditions.contains('Fever')),
      hasLength(1),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('a guide sent with a protocol the user has word for word opens '
      'theirs, not one never added', (tester) async {
    // Someone else's copy: same words, another id.
    final theirs = protocol('theirs', 'Fever', [
      ['Belladonna 30C'],
    ]);
    final mine = protocol('mine', 'Fever', [
      ['Belladonna 30C'],
    ]);
    final guide = Guide.start(
      id: 'g',
      title: 'Hot',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 18),
      question: 'Burning hot?',
    ).addAfter('q', 0, const GuideEnding(id: 'e', protocolIds: ['theirs']));
    final app = TestApp.create(pro: true);
    await app.repo.setSetting(protocolsOnKey, 'true');
    await app.repo.saveProtocol(mine);
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(
      encodeShared(protocols: [theirs], guides: [guide]),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add'));
    expect(find.text('Added Hot'), findsOneWidget);
    expect((await app.repo.protocols()).single.id, 'mine');
    final ending = (await app.repo.guides()).single.endings.single;
    expect(ending.protocolIds, ['mine']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a second guide sent, past the free one: Not now adds nothing', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveGuide(coughGuide());
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(
      encodeShared(protocols: const [], guides: [_other()]),
    );
    await app.launch(tester);
    await tapAndSettle(tester, find.text('Add'));
    await tapAndSettle(tester, find.text('Not now'));
    expect(await app.repo.guides(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('removing an answer asks when what follows would go, and the '
      'rest keep their own words', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-menu-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-remove')));
    expect(find.text('What follows it goes too.'), findsOneWidget);
    await tapAndSettle(tester, find.text('Remove'));
    expect(fieldWithText('Dry and barking'), findsNothing);
    expect(fieldWithText('Loose and rattling'), findsOneWidget);
    expect(fieldWithText('Not sure'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    final saved = (await app.repo.guides()).single;
    expect(saved.questions, hasLength(1), reason: 'After midnight went too');
    expect(saved.endings.map((e) => e.id), ['chesty']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the guide editor in rows: an answer renamed in place, a '
      'hint added, tags from the Tags row; all kept on Save', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(
      Guide.start(
        id: 'g',
        title: 'Cold',
        newId: () => 'q',
        now: DateTime.utc(2026, 12, 18),
        question: 'On the chest?',
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    expect(sectionHeading('Starts by asking'), findsOneWidget);

    await enter(tester, _startsWith('answer-label-q-0-'), 'Yes, dry');
    await tapAndSettle(tester, find.byKey(const ValueKey('add-hint')));
    expect(find.byKey(const ValueKey('add-hint')), findsNothing);
    await enter(tester, _startsWith('question-hint-'), 'Listen first.');

    await reveal(tester, find.byKey(const ValueKey('guide-tags')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-tags')));
    await enter(tester, fieldIn(const ValueKey('guide-tag-input')), 'winter');
    await tapAndSettle(tester, find.byTooltip('Add tag'));
    await tapAndSettle(tester, find.text('Done'));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('guide-tags')),
        matching: find.text('winter'),
      ),
      findsOneWidget,
    );

    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    final saved = (await app.repo.guide('g'))!;
    expect(saved.root!.answers.first.label, 'Yes, dry');
    expect(saved.root!.hint, 'Listen first.');
    expect(saved.tags, ['winter']);
    await app.close(tester);
  }, variant: ios);

  testWidgets('in the picker, a condition holds its types: ticking Cough '
      'opens its types too; unticking one type keeps the rest', (tester) async {
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [
        protocol('a', 'Cough', [
          ['Drosera 30C'],
        ], source: 'Kent'),
        protocol('b', 'Cough › Gagging', [
          ['Ipecacuanha 30C'],
        ], source: 'Banerji'),
        protocol('c', 'Cough › Phlegm', [
          ['Kali bichromicum 30C'],
        ], source: 'Banerji'),
      ],
    );
    final guide = Guide.start(
      id: 'g',
      title: 'Cough',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 22),
      question: 'Barking?',
    );
    await app.repo.saveGuide(guide);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-protocols')));

    // One card for Cough, its types on a line under it.
    expect(
      find.byKey(const ValueKey('picker-condition-Cough')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('picker-condition-Cough › Gagging')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('picker-types-Cough')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('picker-tick-Cough')));
    expect(find.text('3 chosen, from 1 condition'), findsOneWidget);
    // Open, each type has its own tick: Phlegm off, the rest stays.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('picker-tick-Cough › Phlegm')),
    );
    expect(find.text('2 chosen, from 1 condition'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('picker-done')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));

    final saved = (await app.repo.guide('g'))!.endings.single;
    expect(saved.conditions, ['Cough › Gagging']);
    expect(saved.protocolIds, ['a']);
    await app.close(tester);
  }, variant: ios);
}
