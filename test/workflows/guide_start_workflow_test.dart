import 'package:aurum/domain/guide.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/guide_test.dart' show coughGuide;
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _openGuide(WidgetTester tester) async {
  await tapAndSettle(tester, _key('tab-protocols'));
  await tapAndSettle(tester, _key('guide-g'));
}

void main() {
  testWidgets('Starts with a note: the questions follow it, under Next; it '
      'runs from the note; removing it brings the guide back', (tester) async {
    final app = await launchWithProtocols(tester);
    final before = coughGuide();
    await app.repo.saveGuide(before);
    await _openGuide(tester);
    await tapAndSettle(tester, _key('guide-edit'));
    expect(find.text('A question'), findsOneWidget);
    await tapAndSettle(tester, _key('guide-starts-with'));
    // Three answers lead on: removing the question would lose paths.
    expect(_key('start-remove'), findsNothing);
    await tapAndSettle(tester, _key('start-note'));
    expect(find.text('A note'), findsWidgets);
    await reveal(tester, find.text('What to do'));
    final note = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('ending-note-'),
    );
    await enter(
      tester,
      find.descendant(of: note, matching: find.byType(EditableText)),
      'Check for a fever.',
    );
    await tapAndSettle(tester, _key('guide-save'));

    final saved = (await app.repo.guides()).single;
    expect((saved.start! as GuideEnding).note, 'Check for a fever.');
    expect(saved.nodes, hasLength(before.nodes.length + 1));

    // Running it: the note first, recommending nothing, nothing to restart.
    expect(find.text('Check for a fever.'), findsOneWidget);
    expect(find.text('YOUR GUIDE RECOMMENDS'), findsNothing);
    expect(_key('guide-start-over'), findsNothing);
    await tapAndSettle(tester, find.text('Next'));
    expect(find.text('What is the cough like?'), findsOneWidget);
    await tapAndSettle(tester, _key('guide-back'));
    expect(find.text('Check for a fever.'), findsOneWidget);

    await tapAndSettle(tester, _key('guide-edit'));
    await tapAndSettle(tester, _key('guide-starts-with'));
    expect(find.text('Starts with “What is the cough like?”'), findsOneWidget);
    await tapAndSettle(tester, _key('start-remove'));
    await tapAndSettle(tester, find.text('Remove'));
    await tapAndSettle(tester, _key('guide-save'));
    final after = (await app.repo.guides()).single;
    expect(after.rootId, before.rootId);
    expect(after.nodes.keys, unorderedEquals(before.nodes.keys));
    await app.close(tester);
  }, variant: ios);

  testWidgets('Choose one: offered with two protocols, off to start; on, the '
      'guide says so above them', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Croup', [
          ['Spongia 30C'],
        ]),
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ]),
      ],
    );
    final blank = Guide.start(
      id: 'g',
      title: 'Cough',
      newId: () => 'q',
      now: DateTime.utc(2026, 12, 30),
    );
    await app.repo.saveGuide(
      blank.startingWith(const GuideEnding(id: 'e', protocolIds: ['c', 'f'])),
    );
    await tapAndSettle(tester, _key('tab-protocols'));
    // No questions in it, so its steps are counted.
    expect(find.text('1 step'), findsOneWidget);
    await tapAndSettle(tester, _key('guide-g'));
    expect(_key('guide-protocol-c'), findsOneWidget);
    expect(_key('guide-choose-one'), findsNothing);

    await tapAndSettle(tester, _key('guide-edit'));
    await reveal(tester, _key('ending-choose-one'));
    await tapAndSettle(tester, _key('ending-choose-one'));
    await tapAndSettle(tester, _key('guide-save'));
    expect(_key('guide-choose-one'), findsOneWidget);
    final saved = (await app.repo.guides()).single;
    expect((saved.start! as GuideEnding).chooseOne, isTrue);
    expect(
      tester.getTopLeft(_key('guide-choose-one')).dy,
      lessThan(tester.getTopLeft(_key('guide-protocol-c')).dy),
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('one protocol: no Choose one, nothing to choose', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('c', 'Croup', [
          ['Spongia 30C'],
        ]),
      ],
    );
    await app.repo.saveGuide(
      coughGuide().startingWith(
        const GuideEnding(id: 'e', protocolIds: ['c'], chooseOne: true),
      ),
    );
    await _openGuide(tester);
    expect(_key('guide-choose-one'), findsNothing);
    await app.close(tester);
  }, variant: ios);
}
