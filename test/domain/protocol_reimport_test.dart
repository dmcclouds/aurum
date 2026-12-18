import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_reimport.dart';
import 'package:flutter_test/flutter_test.dart';

var _n = 0;

/// A protocol for [condition], one line, each remedy a step taken 3D.
Protocol _p(
  String condition,
  List<String> remedies, {
  String? notes,
  List<String> alsoCalled = const [],
}) => Protocol(
  id: 'p${_n++}',
  conditions: [condition],
  alsoCalled: alsoCalled,
  notes: notes,
  lines: [
    ProtocolLine(
      steps: [
        for (final r in remedies)
          ProtocolStep(remedies: [StepRemedy.read(r)], frequency: '3D'),
      ],
    ),
  ],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  test('word for word the same is "same"; the same condition with other '
      'words adds to it; a new condition is added', () {
    final kept = [
      _p('Fever', ['Belladonna 30C']),
      _p('Cough', ['Bryonia 30C']),
    ];
    final again = matchExisting([
      _p('Fever', ['Belladonna 30C', 'Aconite 30C']),
      _p('Cough', ['Bryonia 30C']),
      _p('Flu', ['Gelsemium 30C']),
    ], kept);
    expect(again.map((m) => m.kind), [
      ImportKind.addsTo,
      ImportKind.same,
      ImportKind.add,
    ]);
    expect(again.first.existing, [kept.first]);
    expect(again.first.heading, 'Fever');
  });

  test('case and spacing, tags, Multi-line, and how names were '
      'settled do not make it different', () {
    final kept = _p('Fever', [
      'Belladonna 30C',
    ]).copyWith(tags: const ['kids'], multiLine: true);
    final again = matchExisting(
      [
        _p('fever ', ['Belladonna 30c']),
      ],
      [kept],
    );
    expect(again.first.kind, ImportKind.same);
    expect(again.first.heading, 'Fever', reason: 'your wording');
  });

  test('a mix counts as what it holds: the same mix is the same, another '
      'is different', () {
    Protocol mixed(String second) => _p('Burns', []).copyWith(
      lines: [
        ProtocolLine(
          steps: [
            ProtocolStep(
              remedies: [
                StepRemedy.read(
                  'Cantharis 200C',
                ).groupWith([StepRemedy.read(second)]),
              ],
            ),
          ],
        ),
      ],
    );
    final kept = mixed('Arsenicum album 200C');
    expect(
      matchExisting([mixed('Arsenicum album 200C')], [kept]).single.kind,
      ImportKind.same,
    );
    expect(
      matchExisting([mixed('Urtica urens 30C')], [kept]).single.kind,
      ImportKind.addsTo,
    );
  });

  test('Notes: yours added in Aurum still match one with none; one with '
      'other Notes is different', () {
    final mine = _p('Cough', ['Bryonia 30C'], notes: 'Mine');
    expect(
      matchExisting(
        [
          _p('Cough', ['Bryonia 30C']),
        ],
        [mine],
      ).single.kind,
      ImportKind.same,
    );
    final other = _p('Cough', ['Bryonia 30C'], notes: 'Theirs');
    expect(matchExisting([other], [mine]).single.kind, ImportKind.addsTo);
  });

  test('one for another name of yours adds to yours, under your heading', () {
    final kept = [
      _p('Colds', ['Aconite 30C'], alsoCalled: ['Coryza', 'Common cold']),
    ];
    final match = matchExisting([
      _p('Common cold', ['Gelsemium 30C']),
    ], kept).single;
    expect(match.kind, ImportKind.addsTo);
    expect(match.heading, 'Colds');
    // Your other names do not make the same protocol different.
    expect(
      matchExisting([
        _p('Colds', ['Aconite 30C']),
      ], kept).single.kind,
      ImportKind.same,
    );
  });
}
