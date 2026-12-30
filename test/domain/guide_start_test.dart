import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guide_test.dart' show coughGuide;

final _t = DateTime.utc(2026, 12, 30);

const _note = GuideEnding(id: 'note', note: 'Check for a fever.');

Guide _blank() => Guide.start(id: 'b', title: 'New', newId: () => 'q', now: _t);

void main() {
  test('starting with a step: an empty first question is replaced; one with '
      'something in it follows the step, and nothing is lost', () {
    final fresh = _blank().startingWith(_note);
    expect(fresh.start, _note);
    expect(fresh.nodes.keys, ['note']);

    final before = coughGuide();
    final g = before.startingWith(_note);
    expect(g.rootId, 'note');
    expect(g.start!.exits.single.label, 'Next');
    expect(g.start!.exits.single.next, before.rootId);
    expect(g.nodes.keys, containsAll(before.nodes.keys));
    // And back again: exactly what it was.
    expect(g.afterStart!.id, before.rootId);
    expect(g.withoutStart().toJson(), before.toJson());
  });

  test('a question can go before a starting step, as its first answer', () {
    final g = _blank()
        .startingWith(_note)
        .startingWith(const GuideQuestion.yesNo('q2', 'Hot?'));
    expect(g.rootId, 'q2');
    expect([for (final a in g.start!.exits) a.next], ['note', null]);
  });

  test('the start cannot be removed when more than one thing follows it', () {
    final g = coughGuide();
    expect(g.afterStart, isNull);
    expect(g.withoutStart(), same(g));
  });

  group('stored', () {
    test('a starting step is behind a question, which older versions need, '
        'and reads back as the start', () {
      final g = coughGuide().startingWith(_note);
      final json = g.toJson();
      final nodes = (json['nodes']! as List).cast<Map<String, Object?>>();
      final root = nodes.firstWhere((n) => n['id'] == json['rootId']);
      expect(root['type'], 'question');
      expect(root['answers'], hasLength(2));
      final read = Guide.fromJson(json);
      expect(read.rootId, 'note');
      expect(read.nodes.keys, unorderedEquals(g.nodes.keys));
      expect(read.toJson(), json);
    });

    test('that question, changed on an older version, stays', () {
      final json = coughGuide().startingWith(_note).toJson();
      final nodes = (json['nodes']! as List).cast<Map<String, Object?>>();
      nodes.first['text'] = 'Is it a cough?';
      final read = Guide.fromJson(json);
      expect((read.start! as GuideQuestion).text, 'Is it a cough?');
      expect(read.reachable, contains(isA<GuideEnding>()));
    });

    test('a step the guide goes back to can be its start', () {
      var g = coughGuide().startingWith(_note);
      g = g.setNext('night', 1, 'note');
      final read = Guide.fromJson(g.toJson());
      expect(read.rootId, 'note');
      expect(read.node('night')!.exits[1].next, 'note');
    });

    test('a shared guide keeps its starting step and Choose one', () {
      final g = _blank().startingWith(
        const GuideEnding(id: 's', conditions: ['Cough'], chooseOne: true),
      );
      final got = decodeShared(
        encodeShared(guides: [g]),
        newId: () => 'new',
        now: _t,
      )!.guides.single;
      final step = got.start! as GuideEnding;
      expect(step.conditions, ['Cough']);
      expect(step.chooseOne, isTrue);
    });

    test('Choose one is off for a step stored without it, and never written '
        'for one', () {
      final old = {
        'type': 'ending',
        'id': 'e',
        'conditions': ['Cough'],
        'protocols': <String>[],
      };
      final step = GuideNode.fromJson(old)! as GuideEnding;
      expect(step.chooseOne, isFalse);
      expect(step.toJson().containsKey('chooseOne'), isFalse);
    });
  });
}
