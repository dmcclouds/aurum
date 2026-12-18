import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:flutter_test/flutter_test.dart';

Protocol _fever() => Protocol(
  id: 'mine-1',
  conditions: const ['Fever'],
  source: 'Banerji',
  reference: 'p. 60',
  tags: const ['kids'],
  notes: 'Repeat as needed',
  favorite: true,
  lines: [
    ProtocolLine(
      steps: [
        ProtocolStep(
          remedies: [StepRemedy.read('Belladonna 30C')],
          frequency: 'every hour',
        ),
      ],
    ),
    ProtocolLine(
      steps: [
        ProtocolStep(
          taken: Taken.alternately,
          remedies: [
            StepRemedy.read('Thuja 30C'),
            StepRemedy.read(
              'Cantharis 200C',
            ).groupWith([StepRemedy.read('Arsenicum album 200C')]),
          ],
        ),
      ],
    ),
  ],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026, 2),
);

void main() {
  var n = 0;
  String newId() => 'new-${n++}';
  final now = DateTime.utc(2026, 12, 16);

  test('what a protocol says travels; the sender\'s tags, favorite, ids and '
      'dates do not', () {
    final file = encodeSharedProtocols([_fever()]);
    expect(file, isNot(contains('kids')));
    expect(file, isNot(contains('mine-1')));
    final got = decodeSharedProtocols(file, newId: newId, now: now)!.single;
    expect(got.id, startsWith('new-'));
    expect(got.conditions, ['Fever']);
    expect(got.source, 'Banerji');
    expect(got.reference, 'p. 60');
    expect(got.notes, 'Repeat as needed');
    expect(got.isMultiLine, isTrue);
    expect(got.tags, isEmpty);
    expect(got.favorite, isFalse);
    expect(got.createdAt, now);
    expect(got.lines.first.steps.single.frequency, 'every hour');
    expect(got.remedies.first.label, 'Belladonna 30C');
    // A mix arrives a mix, inside its step.
    final mix = got.lines.last.steps.single.remedies.last;
    expect(mix.isGroup, isTrue);
    expect(mix.parts.map((r) => r.written), [
      'Cantharis 200C',
      'Arsenicum album 200C',
    ]);
  });

  test('a guide opens the protocols sent with it, by their new ids, never '
      "the sender's", () {
    final fever = _fever();
    final guide = Guide.start(
      id: 'g',
      title: 'Hot',
      newId: () => 'q',
      now: now,
    ).addAfter('q', 0, GuideEnding(id: 'e', protocolIds: [fever.id, 'gone']));
    final file = encodeShared(protocols: [fever], guides: [guide]);
    expect(file, isNot(contains(fever.id)));
    expect(file, isNot(contains('gone')));
    final got = decodeShared(file, newId: newId, now: now)!;
    expect(got.guides.single.endings.single.protocolIds, [
      got.protocols.single.id,
    ]);
  });

  test('anything else is not read as protocols', () {
    for (final text in ['', 'Condition,1st Line', '{"kind":"other"}', '[1]']) {
      expect(decodeSharedProtocols(text, newId: newId, now: now), isNull);
    }
  });

  test('a protocol that does not read is left out; the rest still come', () {
    final got = decodeSharedProtocols(
      '{"kind":"aurum.protocols","version":2,"protocols":['
      '{"conditions":["Cough"],"lines":[],"later":true},'
      '{"conditions":[]}, 7]}',
      newId: newId,
      now: now,
    )!;
    expect(got.map((p) => p.condition), ['Cough']);
  });

  test('file names: the condition, else Protocols', () {
    expect(sharedFileName([_fever()]), 'Fever.aurum');
    expect(
      sharedFileName([
        _fever(),
        _fever().copyWith(conditions: ['Cough']),
      ]),
      'Protocols.aurum',
    );
    expect(
      sharedFileName([
        _fever().copyWith(conditions: ['a/b?']),
      ]),
      'ab.aurum',
    );
  });
}
