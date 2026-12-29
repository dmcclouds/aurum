import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guide_test.dart' show coughGuide;

final _t = DateTime.utc(2026, 12, 29);

GuideEnding _remedy(String id, String remedy) => GuideEnding(
  id: id,
  groups: [
    ProtocolLine(
      steps: [
        ProtocolStep(remedies: [StepRemedy.read(remedy)]),
      ],
    ),
  ],
);

/// Cough, with a follow-up on the croup step: No better → Spongia 1M,
/// whose own follow-up (Still the same) goes back to "Worse after
/// midnight?".
Guide _withFollowUps() {
  var g = coughGuide();
  final croup = g.node('croup')! as GuideEnding;
  g = g.withNode(
    croup.copyWith(followUps: const [GuideAnswer(label: 'No better')]),
  );
  g = g.addAfter('croup', 0, _remedy('spongia', 'Spongia 1M'));
  final spongia = g.node('spongia')! as GuideEnding;
  g = g.withNode(
    spongia.copyWith(followUps: const [GuideAnswer(label: 'Still the same')]),
  );
  return g.setNext('spongia', 0, 'night');
}

void main() {
  group('follow-ups', () {
    test('a step leads on: what follows it is reached, counted when empty, '
        'and on the path to what comes after', () {
      var g = coughGuide();
      final croup = g.node('croup')! as GuideEnding;
      g = g.withNode(
        croup.copyWith(followUps: const [GuideAnswer(label: 'No better')]),
      );
      expect(g.unfinished, 2, reason: 'After midnight: No, and No better');
      g = g.addAfter('croup', 0, _remedy('spongia', 'Spongia 1M'));
      expect(g.unfinished, 1);
      expect(g.reachable.map((n) => n.id), contains('spongia'));
      expect(
        [for (final (n, i) in g.pathTo('spongia')!) n.exits[i].label],
        ['Dry and barking', 'Yes', 'No better'],
      );
      // A question after a step counts toward how deep it goes.
      final spongia = g.node('spongia')! as GuideEnding;
      g = g.withNode(
        spongia.copyWith(followUps: const [GuideAnswer(label: 'Next')]),
      );
      g = g.addAfter(
        'spongia',
        0,
        const GuideQuestion.yesNo('worse', 'Worse at night?'),
      );
      expect(g.depthFrom(g.rootId), 3);
    });

    test('one or several follow-ups, each with its own next; stored and '
        'read back; a step without any writes none', () {
      var g = _withFollowUps();
      final croup = g.node('croup')! as GuideEnding;
      g = g.withNode(
        croup.copyWith(
          followUps: [
            ...croup.followUps,
            const GuideAnswer(label: 'Worse'),
          ],
        ),
      );
      g = g.addAfter('croup', 1, const GuideEnding(id: 'doc', note: 'Call'));
      final read = Guide.fromJson(g.toJson());
      expect(read.toJson(), g.toJson());
      expect(
        (read.node('croup')! as GuideEnding).followUps.map((a) => a.label),
        ['No better', 'Worse'],
      );
      expect(read.node('chesty')!.toJson().containsKey('followUps'), isFalse);
    });

    test('a step stored before follow-ups reads with none; one going to a '
        'step not in the file is left unfilled', () {
      final json = coughGuide().toJson();
      final nodes = [
        for (final n in json['nodes']! as List)
          if ((n as Map<String, Object?>)['id'] == 'chesty')
            {
              ...n,
              'followUps': [
                {'label': 'No better', 'next': 'gone'},
              ],
            }
          else
            n,
      ];
      final read = Guide.fromJson({...json, 'nodes': nodes});
      expect((read.node('croup')! as GuideEnding).followUps, isEmpty);
      final chesty = read.node('chesty')! as GuideEnding;
      expect(chesty.followUps.single.next, isNull);
      expect(read.unfinished, 2);
    });

    test('pointing a follow-up elsewhere drops only what lived under it', () {
      final g = _withFollowUps().setNext('croup', 0, null);
      expect(g.node('spongia'), isNull);
      expect(g.node('night'), isNotNull);
    });
  });

  group('Go to a step', () {
    test('a loop back to an earlier question: walked once, no deeper, its '
        'home where it was first reached', () {
      final g = _withFollowUps();
      expect(g.reachable.map((n) => n.id).toSet(), hasLength(5));
      expect(g.depthFrom(g.rootId), 2);
      expect(g.tidied().nodes.keys, containsAll(['night', 'spongia']));
      expect(g.isHome(g.rootId, 0), isTrue);
      expect(g.isHome('spongia', 0), isFalse);
      expect(g.homeOf('night'), (g.root!, 0));
      final uses = g.usesOf('night');
      expect([for (final (n, i) in uses) '${n.id}$i'], ['n00', 'spongia0']);
    });

    test('two answers join: the first way in is its home; Unlink gives the '
        'other its own copy', () {
      var g = coughGuide();
      expect(g.isHome(g.rootId, 1), isTrue);
      expect(g.isHome(g.rootId, 2), isFalse);
      var n = 0;
      g = g.unlink(g.rootId, 2, () => 'c${n++}');
      expect(g.usesOf('chesty'), hasLength(1));
      expect(g.isHome(g.rootId, 2), isTrue);
    });

    test('Copy from copies what lives under it; a Go to out of it still '
        'goes there, one back into it goes to the copy', () {
      var g = _withFollowUps();
      final croup = g.node('croup')! as GuideEnding;
      g = g.withNode(
        croup.copyWith(
          followUps: [
            ...croup.followUps,
            const GuideAnswer(label: 'Loose'),
          ],
        ),
      );
      g = g.setNext('croup', 1, 'chesty');
      expect(g.ownedBy('night'), {'night', 'croup', 'spongia'});
      var n = 0;
      final (copied, top) = g.copyOf('night', () => 'k${n++}');
      final copy = copied.node(top)! as GuideQuestion;
      final croupCopy = copied.node(copy.answers[0].next!)! as GuideEnding;
      expect(croupCopy.id, isNot('croup'));
      expect(croupCopy.followUps[1].next, 'chesty');
      final spongiaCopy = copied.node(croupCopy.followUps[0].next!)!;
      expect(spongiaCopy.id, isNot('spongia'));
      expect(spongiaCopy.exits.single.next, top);
      // The original is unchanged.
      expect(copied.node('spongia')!.exits.single.next, 'night');
    });
  });

  group('Go to another guide', () {
    Guide flu() => Guide.start(
      id: 'flu',
      title: 'Flu',
      newId: () => 'fq',
      now: _t,
      question: 'Aching all over?',
    ).addAfter('fq', 0, const GuideLink(id: 'back', guideId: 'g'));

    test('a link names its guide, has nothing after it, and is stored and '
        'read back', () {
      final g = _withFollowUps().addAfter(
        'night',
        1,
        const GuideLink(id: 'toFlu', guideId: 'flu'),
      );
      expect(g.linkedGuideIds, {'flu'});
      expect(g.links.single.exits, isEmpty);
      expect(g.unfinished, 0);
      final read = Guide.fromJson(g.toJson());
      expect(read.toJson(), g.toJson());
      expect(read.withGuideIds({'flu': 'flu2'}).linkedGuideIds, {'flu2'});
    });

    test('shared, a guide brings every guide it can lead to, once; on the '
        'other phone each link goes to its new copy', () {
      final cough = coughGuide().addAfter(
        'night',
        1,
        const GuideLink(id: 'toFlu', guideId: 'flu'),
      );
      final both = [cough, flu()];
      final chosen = sharedSelection(
        protocols: const [],
        guides: [cough],
        all: const [],
        allGuides: both,
      );
      expect(chosen.guides.map((g) => g.id), ['g', 'flu']);
      var n = 0;
      final got = decodeShared(
        encodeShared(protocols: const [], guides: chosen.guides),
        newId: () => 'new${n++}',
        now: _t,
      )!;
      final [gotCough, gotFlu] = got.guides;
      expect(gotCough.linkedGuideIds, {gotFlu.id});
      expect(gotFlu.linkedGuideIds, {gotCough.id});
    });

    test('a guide shared alone, whose linked guide is not sent, keeps a '
        'link the other phone shows as deleted', () {
      final cough = coughGuide().addAfter(
        'night',
        1,
        const GuideLink(id: 'toFlu', guideId: 'flu'),
      );
      final got = decodeShared(
        encodeShared(protocols: const [], guides: [cough]),
        newId: () => 'x',
        now: _t,
      )!;
      final link = got.guides.single.links.single;
      expect(link.guideId, isNot('x'));
    });
  });
}
