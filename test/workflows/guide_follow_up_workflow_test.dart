import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/features/guides/guide_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/guide_test.dart' show coughGuide;
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

final _t = DateTime.utc(2026, 12, 29);

GuideEnding _remedy(String id, String remedy, {List<GuideAnswer>? follow}) =>
    GuideEnding(
      id: id,
      groups: [
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [StepRemedy.read(remedy)]),
          ],
        ),
      ],
      followUps: follow ?? const [],
    );

/// Cough: the croup step leads on (No better → Spongia 1M, whose Still the
/// same goes back to "Worse after midnight?"), and After midnight No goes
/// to the Flu guide.
Guide _cough() {
  var g = coughGuide();
  final croup = g.node('croup')! as GuideEnding;
  g = g.withNode(
    croup.copyWith(followUps: const [GuideAnswer(label: 'No better')]),
  );
  g = g.addAfter(
    'croup',
    0,
    _remedy(
      'spongia',
      'Spongia 1M',
      follow: const [GuideAnswer(label: 'Still the same')],
    ),
  );
  g = g.setNext('spongia', 0, 'night');
  return g.addAfter('night', 1, const GuideLink(id: 'toFlu', guideId: 'flu'));
}

Guide _flu() => Guide.start(
  id: 'flu',
  title: 'Flu',
  newId: () => 'fq',
  now: _t,
  question: 'Aching all over?',
);

Future<void> _openCough(WidgetTester tester) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
  await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
}

void main() {
  testWidgets('a step shows its follow-ups, by name, under it; one goes on, '
      'one goes back to an earlier question; Back retraces them', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(_cough());
    await app.repo.saveGuide(_flu());
    await _openCough(tester);
    await tapAndSettle(tester, find.text('Dry and barking'));
    await tapAndSettle(tester, find.text('Yes'));
    expect(find.text('Croupy cough'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('follow-up-0')));
    expect(find.text('No better'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-up-0')));
    expect(find.textContaining('Spongia'), findsWidgets);
    await reveal(tester, find.byKey(const ValueKey('follow-up-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-up-0')));
    expect(find.text('Worse after midnight?'), findsOneWidget);
    // Two questions answered before; the follow-ups are not counted.
    expect(find.bySemanticsLabel('Question 3 of up to 3'), findsOneWidget);
    // The answers say each step taken, a follow-up under its step.
    expect(find.text('4 answers'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-answers')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('trail-2')),
        matching: find.text('Croupy cough'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('trail-2')),
        matching: find.text('No better'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Done'));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-back')));
    expect(find.text('Still the same'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Go to another guide carries on from its first question, '
      'says where it came from, and Back returns', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(_cough());
    await app.repo.saveGuide(_flu());
    await _openCough(tester);
    await tapAndSettle(tester, find.text('Dry and barking'));
    await tapAndSettle(tester, find.text('No'));
    expect(find.text('Aching all over?'), findsOneWidget);
    expect(find.text('From Cough · Worse after midnight: No'), findsOneWidget);
    expect(find.text('Flu'), findsWidgets);
    // The list names each guide over its answers.
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-answers')));
    expect(find.byKey(const ValueKey('trail-guide-0')), findsOneWidget);
    expect(find.text('COUGH'), findsOneWidget);
    await tapAndSettle(tester, find.text('Done'));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-back')));
    expect(find.text('Worse after midnight?'), findsOneWidget);
    expect(find.textContaining('From Cough'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a Go to a deleted guide says so and stays; deleting a guide '
      'another goes to asks first, naming it', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(_cough());
    await app.repo.saveGuide(_flu());
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-flu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-delete')));
    expect(
      find.text('Cough goes to it, and will show it as deleted.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Delete'));
    expect(await app.repo.guide('flu'), isNull);

    await tapAndSettle(tester, find.byKey(const ValueKey('guide-g')));
    await tapAndSettle(tester, find.text('Dry and barking'));
    await tapAndSettle(tester, find.text('No'));
    expect(find.text('That guide was deleted.'), findsOneWidget);
    expect(find.text('Worse after midnight?'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('the map: each step drawn once; a Go to is a chip saying '
      'where it goes, tapped to get there; Also from counts the ways in; a '
      'link to a guide opens its map', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(_cough());
    await app.repo.saveGuide(_flu());
    await _openCough(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    expect(find.text('Worse after midnight?'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('map-goto-night')));
    expect(find.text('Go to Worse after midnight?'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('map-goto-night-place')))
          .data,
      'Dry and barking',
    );
    // Croupy follow-up rings no end; Spongia's loops on, so neither is an
    // end; Ant tart is, once (Not sure goes to it).
    expect(find.text('Go to Antimonium tartaricum 30C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('map-goto-night')));
    expect(find.byKey(const ValueKey('map-uses-night')), findsOneWidget);
    expect(find.text('Also from 1 place'), findsNWidgets(2));
    await reveal(tester, find.byKey(const ValueKey('map-guide-toFlu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('map-guide-toFlu')));
    expect(find.text('Map: Flu'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('in the editor, a step takes follow-ups (No better to start), '
      'and one can go to a step already there', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(coughGuide());
    await _openCough(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-edit')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    await reveal(tester, find.byKey(const ValueKey('add-follow-up')));
    await tapAndSettle(tester, find.byKey(const ValueKey('add-follow-up')));
    expect(find.text('No better'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('answer-open-0')));
    await tapAndSettle(tester, find.byKey(const ValueKey('answer-open-0')));
    expect(find.text('Go to a step in this guide'), findsOneWidget);
    // No other guide yet: nothing to go to.
    expect(find.text('Go to another guide'), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('follow-goto-step')));
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-chesty')));
    expect(find.text('Go to: Antimonium tartaricum 30C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-save')));
    final saved = (await app.repo.guides()).single;
    final croup = saved.node('croup')! as GuideEnding;
    expect(croup.followUps.single.label, 'No better');
    expect(croup.followUps.single.next, 'chesty');
    expect(saved.usesOf('chesty'), hasLength(3));
    await app.close(tester);
  }, variant: ios);

  test('where a Go to goes, on one line: the last parts kept, each cut '
      'short; the whole of it for VoiceOver', () {
    var g = coughGuide();
    var owner = 'night';
    // Five more questions deep, each long.
    for (var i = 0; i < 5; i++) {
      g = g.addAfter(
        owner,
        1,
        GuideQuestion.yesNo(
          'q$i',
          'Is it question number $i, which is a very long one indeed?',
        ),
      );
      owner = 'q$i';
    }
    final short = placeLabel(g, 'q4');
    expect(short, startsWith('… › '));
    expect(short.split(' › '), hasLength(3));
    for (final part in short.split(' › ').skip(1)) {
      expect(part.length, lessThanOrEqualTo(24));
    }
    expect(placeLabel(g, 'night'), 'Dry and barking');
    expect(
      fullPlace(g, 'q1'),
      'Dry and barking, Worse after midnight: No, '
      'Is it question number 0, which is a very long one indeed: No',
    );
  });

  testWidgets('a deep guide with long questions and a Go to fits the map at '
      'the largest text size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var g = _cough();
    var owner = 'spongia';
    // Spongia's follow-up goes to a long chain instead, ending back at the
    // first question.
    for (var i = 0; i < 6; i++) {
      final q = GuideQuestion.yesNo(
        'q$i',
        'Has the cough at night changed in any way since step $i was taken '
            'and the remedy given?',
      );
      g = g.addAfter(owner, 0, q);
      owner = 'q$i';
    }
    g = g.setNext('q5', 1, g.rootId);
    final app = await launchWithProtocols(tester);
    await app.repo.saveGuide(g);
    await app.repo.saveGuide(_flu());
    await _openCough(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('guide-map')));
    await reveal(tester, find.byKey(ValueKey('map-goto-${g.rootId}')));
    expect(tester.takeException(), isNull);
    await app.close(tester);
  }, variant: ios);
}
