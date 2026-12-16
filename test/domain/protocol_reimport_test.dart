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

  test('matched by title alone: the same name replaces, even with the same '
      'text; a new name is added', () {
    final kept = _read(file);
    final again = matchExisting(
      _read(
        '$file'
        'Flu,Gelsemium 30C,,\n',
      ),
      kept,
    );
    expect(again.map((m) => m.kind), [
      ImportKind.replace,
      ImportKind.replace,
      ImportKind.add,
    ]);
  });

  test('a replacement is the file\'s version under the kept id; tags stay, '
      'confirmed names are reused, Notes stay only when the file has none', () {
    final kept = _read(file);
    final fever = kept.first;
    final edited = fever.copyWith(
      tags: const ['kids'],
      notes: () => 'Mine',
      lines: [fever.lines[0].withRemedy(StepRemedy.read('Arnica 200C'))],
    );
    final match = matchExisting(_read(file.replaceFirst('3D', '4D')), [
      edited,
      kept[1],
    ]).first;
    final p = match.protocol;
    expect(match.existing, edited);
    expect(p.id, fever.id);
    expect(p.createdAt, fever.createdAt);
    expect(p.tags, ['kids']);
    expect(p.notes, 'From the book', reason: 'the file has Notes');
    expect(p.lines, hasLength(2), reason: 'the file\'s lines');
    expect(
      p.remedies.map((r) => r.label),
      isNot(contains('Arnica montana 200C')),
      reason: 'edits in Aurum are replaced',
    );

    final noNotes = matchExisting(
      _read('Condition,1st Line\nFever,Belladonna 30C\n'),
      [edited],
    ).single.protocol;
    expect(noNotes.notes, 'Mine');
  });

  test('never picks between two of yours: two called Fever means the file\'s '
      'Fever is added', () {
    final kept = _read(file);
    final twoFevers = [kept.first, kept.first.copyWith(notes: () => 'other')];
    expect(matchExisting(_read(file), twoFevers).first.kind, ImportKind.add);
  });

  test('the name counts: Fever · Banerji is not Fever · Dr Lee', () {
    final banerji = _read(
      'Condition,Name,1st Line\nFever,Banerji,Belladonna 30C\n',
    );
    final lee = _read('Condition,Name,1st Line\nFever,Dr Lee,Aconite 30C\n');
    expect(matchExisting(lee, banerji).single.kind, ImportKind.add);
    expect(matchExisting(banerji, banerji).single.kind, ImportKind.replace);
  });

  test('columns: clear with a For column, else asked', () {
    List<String> h(String s) => s.split(',');
    bool clear(String s) => columnsAreClear(h(s), guessColumns(h(s)));
    expect(clear('Condition,1st Line,2nd Line,Notes,Rating'), isTrue);
    expect(clear('Remedy,Potency'), isFalse, reason: 'nothing says what for');
    expect(clear('Condition,,Remedy'), isFalse, reason: 'an untitled column');
  });
}
