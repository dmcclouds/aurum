import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_import.dart';
import 'package:aurum/domain/protocol_reimport.dart';
import 'package:flutter_test/flutter_test.dart';

List<Protocol> _read(String csv) {
  final table = SheetTable.parse(csv);
  var n = 0;
  return readProtocols(
    table,
    columns: guessColumns(table.header),
    newId: () => 'new-${n++}',
    now: DateTime.utc(2026),
  ).protocols;
}

void main() {
  const file =
      'Condition,1st Line,2nd Line,Notes\n'
      'Fever,Belladonna 30C 3D,Aconite 30C,From the book\n'
      'Cough,Bryonia 30C,,\n';

  test('the same file again: everything already in Aurum, nothing copied', () {
    final kept = _read(file);
    final again = matchExisting(_read(file), kept);
    expect(again.map((m) => m.kind), [ImportKind.same, ImportKind.same]);
  });

  test('a changed protocol updates the kept one: same id, the file text, '
      'and the user\'s tags, choices and hand-added remedies stay', () {
    final kept = _read(file);
    final fever = kept.first;
    final edited = fever.copyWith(
      tags: const ['kids'],
      lines: [
        fever.lines[0].withRemedy(StepRemedy.read('Arnica 200C')),
        // "Not a remedy": the user removed Aconite from the 2nd line.
        fever.lines[1].withoutRemedy(fever.lines[1].remedies.single),
      ],
    );
    final changed = file.replaceFirst('3D', '4D');
    final matches = matchExisting(_read(changed), [edited, kept[1]]);
    expect(matches.map((m) => m.kind), [ImportKind.update, ImportKind.same]);
    final update = matches.first.protocol;
    expect(update.id, fever.id);
    expect(update.createdAt, fever.createdAt);
    expect(update.tags, ['kids']);
    expect(update.lines[0].steps.first.text, 'Belladonna 30C 4D');
    expect(
      update.remedies.map((r) => r.label),
      containsAll(['Belladonna 30C', 'Arnica montana 200C']),
    );
    expect(
      update.lines[1].remedies,
      isEmpty,
      reason: 'an unchanged line keeps the user\'s removal',
    );
  });

  test(
    'tags, headings and notes added in Aurum alone do not make an update',
    () {
      final kept = _read(file);
      final withTags = [
        for (final p in kept)
          p.copyWith(
            tags: const ['kids'],
            lines: [for (final l in p.lines) l.copyWith(label: () => 'Acute')],
          ),
      ];
      expect(
        matchExisting(_read(file), withTags).map((m) => m.kind),
        everyElement(ImportKind.same),
      );
    },
  );

  test('never merges on a guess: two kept protocols for Fever with no name '
      'mean the file\'s changed Fever is added, not written over', () {
    final kept = _read(file);
    final twoFevers = [kept.first, kept.first.copyWith(notes: () => 'other')];
    final changed = file.replaceFirst('3D', '4D');
    final matches = matchExisting(_read(changed), twoFevers);
    expect(matches.first.kind, ImportKind.add);
  });

  test('columns: clear with a For column, else asked', () {
    List<String> h(String s) => s.split(',');
    bool clear(String s) => columnsAreClear(h(s), guessColumns(h(s)));
    expect(clear('Condition,1st Line,2nd Line,Notes,Rating'), isTrue);
    expect(clear('Remedy,Potency'), isFalse, reason: 'nothing says what for');
    expect(clear('Condition,,Remedy'), isFalse, reason: 'an untitled column');
  });
}
