import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_search.dart';
import 'package:flutter_test/flutter_test.dart';

Protocol _p(String id, String condition, {String text = '', String? notes}) =>
    Protocol(
      id: id,
      conditions: [condition],
      notes: notes,
      lines: [
        // Searched as the step's words: How often holds any.
        ProtocolLine(
          steps: [ProtocolStep(remedies: const [], frequency: text)],
        ),
      ],
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

List<String> _ids(List<Protocol> ps) => [for (final p in ps) p.id];

void main() {
  final protocols = [
    _p('sore', 'Sore muscles', text: 'Arnica 30C after exercise'),
    _p('flu', 'Flu', text: 'Gelsemium 30C'),
    _p('fever', 'Fever', text: 'Rest and fluids'),
    _p('stomach', 'Stomach ache'),
    _p('jet', 'Jet lag'),
  ];

  test('another name it goes by is found as a match', () {
    final named = [
      ...protocols,
      _p('cold', 'Colds').copyWith(alsoCalled: ['Coryza', 'Common cold']),
    ];
    expect(_ids(searchProtocols(named, 'coryza').matches), ['cold']);
    expect(_ids(searchProtocols(named, 'common cold').matches), ['cold']);
  });

  test('other names belong to the condition: on one Colds protocol, they '
      'find every Colds protocol', () {
    final colds = [
      _p('a', 'Colds').copyWith(alsoCalled: ['Coryza']),
      _p('b', 'colds'),
      _p('c', 'Flu'),
    ];
    expect(_ids(searchProtocols(colds, 'coryza').matches), ['a', 'b']);
    expect(alsoCalledFor(colds[1], colds), ['Coryza']);
    expect(alsoCalledFor(colds[2], colds), isEmpty);
  });

  test('every word typed: a match, as before', () {
    final r = searchProtocols(protocols, 'sore musc');
    expect(_ids(r.matches), ['sore']);
  });

  test('muscle aches finds sore muscles, as a close match', () {
    final r = searchProtocols(protocols, 'muscle aches');
    expect(r.matches, isEmpty);
    expect(_ids(r.close), ['sore']);
  });

  test('a typo or another form of a word is close', () {
    expect(_ids(searchProtocols(protocols, 'stomak').close), ['stomach']);
    expect(_ids(searchProtocols(protocols, 'aching stomach').matches), [
      'stomach',
    ]);
  });

  test('related words: temperature finds Fever; influenza finds Flu, never '
      'a protocol that only mentions fluids', () {
    expect(_ids(searchProtocols(protocols, 'temperature').close), ['fever']);
    expect(_ids(searchProtocols(protocols, 'influenza').close), ['flu']);
  });

  test('nothing related: nothing found', () {
    final r = searchProtocols(protocols, 'eczema');
    expect(r.matches, isEmpty);
    expect(r.close, isEmpty);
  });

  test('an empty search shows everything', () {
    expect(searchProtocols(protocols, '  ').matches, hasLength(5));
  });

  test('nearest in meaning: within the limit, nearest first, at most five', () {
    final near = nearestInMeaning(protocols, [0.9, 0.2, 0.5, 1.4, 0.85]);
    expect(_ids(near), ['flu', 'fever', 'jet']);
    expect(meaningText(protocols.first), 'Sore muscles');
  });
}
