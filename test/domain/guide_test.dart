import 'package:aurum/domain/condition_type.dart';
import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_check.dart';
import 'package:aurum/domain/protocol_search.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../workflows/protocols_workflow_test.dart' show protocol;

final _t = DateTime.utc(2026, 3, 1);

/// Cough: "What is the cough like?" Dry → "After midnight?" (Yes → Spongia
/// + Aconite, or Hepar; No → nothing yet); Loose → Ant tart; Not sure →
/// same ending as Loose.
Guide coughGuide() {
  var n = 0;
  String id() => 'n${n++}';
  var g = Guide.start(
    id: 'g',
    title: 'Cough',
    newId: id,
    now: _t,
    question: 'What is the cough like?',
  );
  final root = g.root!;
  g = g.withNode(
    root.copyWith(
      answers: const [
        GuideAnswer(label: 'Dry and barking'),
        GuideAnswer(label: 'Loose and rattling'),
        GuideAnswer(label: 'Not sure'),
      ],
    ),
  );
  g = g.addAfter(
    root.id,
    0,
    const GuideQuestion.yesNo('night', 'Worse after midnight?'),
  );
  g = g.addAfter(
    'night',
    0,
    GuideEnding(
      id: 'croup',
      title: 'Croupy cough',
      groups: [
        ProtocolLine(
          note: 'Every 15 minutes, up to 3 doses each.',
          steps: [
            ProtocolStep(
              taken: Taken.alternately,
              remedies: [
                StepRemedy.read('Spongia 30C'),
                StepRemedy.read('Aconite 200C'),
              ],
            ),
            ProtocolStep(
              onlyIf: 'pain',
              remedies: [StepRemedy.read('Belladonna 30C')],
            ),
          ],
        ),
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [StepRemedy.read('Hepar sulph 30C')]),
          ],
        ),
      ],
      note: 'Steam helps either way.',
    ),
  );
  g = g.addAfter(
    root.id,
    1,
    GuideEnding(
      id: 'chesty',
      groups: [
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [StepRemedy.read('Ant tart 30C')]),
          ],
        ),
      ],
    ),
  );
  return g.setNext(root.id, 2, 'chesty');
}

void main() {
  group('a guide', () {
    test('starts with one question answered Yes or No, nothing after', () {
      final g = Guide.start(id: 'g', title: 'Fever', newId: () => 'q', now: _t);
      expect(g.root!.answers.map((a) => a.label), ['Yes', 'No']);
      expect(g.unfinished, 2);
      expect(g.endings, isEmpty);
    });

    test('walks: what is reached, unfinished answers, the trail', () {
      final g = coughGuide();
      expect(g.questions.map((q) => q.text), [
        'What is the cough like?',
        'Worse after midnight?',
      ]);
      expect(g.endings.map((e) => e.id), ['croup', 'chesty']);
      expect(g.unfinished, 1, reason: 'After midnight: No');
      final trail = g.pathTo('croup')!;
      expect(
        [for (final (q, i) in trail) q.answers[i].label],
        ['Dry and barking', 'Yes'],
      );
      expect(g.pathTo(g.rootId), isEmpty);
      expect(g.pathTo('nowhere'), isNull);
    });

    test('an ending shared by two answers: both lead to it; Unlink gives '
        'one its own copy', () {
      var g = coughGuide();
      expect(g.usesOf('chesty'), hasLength(2));
      var n = 0;
      g = g.unlink(g.rootId, 2, () => 'copy${n++}');
      expect(g.usesOf('chesty'), hasLength(1));
      final copy = g.root!.answers[2].next!;
      expect(copy, isNot('chesty'));
      expect(
        (g.node(copy)! as GuideEnding).remedies.single.label,
        'Antimonium tartaricum 30C',
      );
    });

    test('Copy from: a question and all after it, with new ids, changing '
        'nothing else', () {
      final g = coughGuide();
      var n = 0;
      final (copied, top) = g.copyOf('night', () => 'c${n++}');
      final q = copied.node(top)! as GuideQuestion;
      expect(q.text, 'Worse after midnight?');
      expect(q.answers.first.next, isNot('croup'));
      expect(copied.nodes['croup'], isNotNull, reason: 'the original stays');
      // Not reachable until an answer leads to it: tidied away.
      expect(copied.tidied().nodes.containsKey(top), isFalse);
      final placed = copied.setNext('night', 1, top);
      expect(placed.unfinished, 1, reason: "the copy's own No is empty");
    });

    test('pointing an answer elsewhere drops what only it reached', () {
      final g = coughGuide().setNext(coughGuide().rootId, 0, null);
      expect(g.nodes.containsKey('night'), isFalse);
      expect(g.nodes.containsKey('croup'), isFalse);
      expect(g.nodes.containsKey('chesty'), isTrue);
    });

    test('remedies, conditions it opens, groups: and/mixed/alternate, If', () {
      var g = coughGuide();
      expect(g.remedies.map((r) => r.label), [
        'Spongia tosta 30C',
        'Aconitum napellus 200C',
        'Belladonna 30C',
        'Hepar sulphuris calcareum 30C',
        'Antimonium tartaricum 30C',
      ]);
      g = g.addAfter(
        'night',
        1,
        const GuideEnding(id: 'cold', conditions: ['Chest cold'], note: 'Lee'),
      );
      expect(g.linkedConditions, ['Chest cold']);
      expect((g.node('cold')! as GuideEnding).leadsToProtocols, isTrue);
      final croup = g.node('croup')! as GuideEnding;
      expect(takenJoin(croup.groups.first.steps.first.taken), '⇄ alternate');
      expect(croup.groups.first.steps[1].onlyIf, 'pain');
      expect(takenJoin(Taken.together), 'and');
      expect(takenJoin(Taken.mixed), 'mixed');
    });

    test('stored and read back unchanged; lenient with what it does not '
        'know', () {
      final g = coughGuide().copyWith(tags: ['winter'], favorite: true);
      final back = Guide.fromJson(g.toJson());
      expect(back.toJson(), g.toJson());
      final odd = Guide.fromJson({
        'id': 'x',
        'title': 'Odd',
        'rootId': 'missing',
        'nodes': [
          {'type': 'question', 'id': 'q', 'text': 'Q?', 'answers': []},
          {'type': 'future-kind', 'id': 'z'},
        ],
        'somethingNew': 1,
      });
      expect(odd.root!.answers.map((a) => a.label), ['Yes', 'No']);
      final dangling = Guide.fromJson({
        'id': 'y',
        'title': 'Y',
        'rootId': 'q',
        'nodes': [
          {
            'type': 'question',
            'id': 'q',
            'text': 'Q?',
            'answers': [
              {'label': 'A', 'next': 'gone'},
              {'label': 'B'},
            ],
          },
        ],
      });
      expect(dangling.unfinished, 2, reason: 'a lost node is unfilled');
    });

    test('a step "mixed" is stored and read; an older reader sees "and"', () {
      const step = ProtocolStep(remedies: [], taken: Taken.mixed);
      expect(ProtocolStep.fromJson(step.toJson()).taken, Taken.mixed);
      expect(step.toJson()['taken'], 'mixed');
    });
  });

  test('search finds a guide by its questions, answers and remedies', () {
    final guides = [
      coughGuide(),
      Guide.start(id: 'f', title: 'Fever', newId: () => 'q', now: _t),
    ];
    expect(searchGuides(guides, 'barking').matches.single.id, 'g');
    expect(searchGuides(guides, 'spongia').matches.single.id, 'g');
    expect(searchGuides(guides, 'fever').matches.single.id, 'f');
    expect(searchGuides(guides, 'barkng').close.single.id, 'g');
  });

  test('an ending remedy is checked like a protocol remedy', () {
    final ending = coughGuide().node('croup')! as GuideEnding;
    final checks = [
      for (final r in ending.remedies)
        checkRemedy(r, [testProduct('s', 'Spongia tosta', potency: '30C')]),
    ];
    expect(checks.first.holding, Holding.onHand);
    expect(checks[1].holding, Holding.notOnHand);
  });

  test('shared: a guide with the protocols it opens; tags and stars stay '
      'home; an older file still reads', () {
    final g = coughGuide()
        .addAfter(
          'night',
          1,
          const GuideEnding(id: 'cold', conditions: ['Chest cold']),
        )
        .copyWith(tags: ['winter'], favorite: true);
    final p = protocol('p', 'Chest cold', [
      ['Ant tart 30C'],
    ]);
    final text = encodeShared(protocols: [p], guides: [g]);
    var n = 0;
    final got = decodeShared(text, newId: () => 'new${n++}', now: _t)!;
    expect(got.protocols.single.condition, 'Chest cold');
    final guide = got.guides.single;
    expect(guide.title, 'Cough');
    expect(guide.tags, isEmpty);
    expect(guide.favorite, isFalse);
    expect(guide.id, startsWith('new'));
    expect(guide.linkedConditions, ['Chest cold']);
    expect(guide.endings, hasLength(3));
    expect(sharedFileName([p], guides: [g]), 'Cough.aurum');

    // A protocols-only file, as an older version sends.
    final old = decodeShared(
      encodeSharedProtocols([p]),
      newId: () => 'o',
      now: _t,
    )!;
    expect(old.guides, isEmpty);
    expect(old.protocols, hasLength(1));
  });

  test('free version: one guide', () {
    expect(canAddGuide(currentCount: 0, unlocked: false), isTrue);
    expect(canAddGuide(currentCount: 1, unlocked: false), isFalse);
    expect(canAddGuide(currentCount: 9, unlocked: true), isTrue);
  });

  test('an ending shows each protocol once, under a condition it opens '
      'whole; sharing the guide sends what it opens', () {
    final t = DateTime.utc(2026, 12, 17);
    Protocol p(String id, List<String> conditions) => Protocol(
      id: id,
      conditions: conditions,
      lines: const [],
      createdAt: t,
      updatedAt: t,
    );
    final all = [
      p('both', ['Croup', 'Chest cold']),
      p('cold', ['Chest cold']),
      p('fever', ['Fever']),
      p('other', ['Earache']),
    ];
    const ending = GuideEnding(
      id: 'e',
      conditions: ['Chest cold'],
      protocolIds: ['fever', 'both'],
    );
    final sections = endingSections(ending, all);
    expect(sections.map((s) => s.$1), ['Chest cold', 'Fever']);
    expect(sections.first.$2.map((x) => x.id), ['both', 'cold']);
    expect(endingProtocols(ending, all).map((x) => x.id), [
      'both',
      'cold',
      'fever',
    ]);

    final guide = Guide.start(
      id: 'g',
      title: 'Cough',
      newId: () => 'q',
      now: t,
      question: 'Barking?',
    ).addAfter('q', 0, ending);
    final sent = sharedSelection(
      protocols: const [],
      guides: [guide],
      all: all,
    );
    expect(sent.protocols.map((x) => x.id), ['both', 'cold', 'fever']);
  });

  test('a condition opened whole opens its types, new ones too; a type '
      'opens only itself', () {
    expect(isUnderCondition('Cough › Gagging', 'Cough'), isTrue);
    expect(isUnderCondition('cough>gagging', 'COUGH'), isTrue);
    expect(isUnderCondition('Cough', 'Cough › Gagging'), isFalse);
    expect(isUnderCondition('Cough › Phlegm', 'Cough › Gagging'), isFalse);
    expect(isUnderCondition('Coughing', 'Cough'), isFalse);
    final cough = protocol('a', 'Cough', [
      ['Drosera 30C'],
    ]);
    final gagging = protocol('b', 'Cough › Gagging', [
      ['Ipecacuanha 30C'],
    ]);
    const whole = GuideEnding(id: 'e', conditions: ['Cough']);
    const type = GuideEnding(id: 'e', conditions: ['Cough › Gagging']);
    expect(endingOpens(whole, cough), isTrue);
    expect(endingOpens(whole, gagging), isTrue);
    expect(endingOpens(type, gagging), isTrue);
    expect(endingOpens(type, cough), isFalse);
  });
}
