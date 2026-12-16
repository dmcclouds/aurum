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

  test('word for word the same is "same"; the same condition with other '
      'words adds to it; a new condition is added', () {
    final kept = _read(file);
    final again = matchExisting(
      _read('${file.replaceFirst('3D', '4D')}Flu,Gelsemium 30C,,\n'),
      kept,
    );
    expect(again.map((m) => m.kind), [
      ImportKind.addsTo,
      ImportKind.same,
      ImportKind.add,
    ]);
    expect(again.first.existing, [kept.first]);
    expect(again.first.heading, 'Fever');
  });

  test('case and spacing, tags, In order or Choose one, and how names were '
      'settled do not make it different', () {
    final kept = _read(
      file,
    ).map((p) => p.copyWith(tags: const ['kids'], chooseOne: true));
    final again = matchExisting(
      _read(file.replaceFirst('Fever', 'fever ').replaceFirst('30C', '30c')),
      kept.toList(),
    );
    expect(again.first.kind, ImportKind.same);
    expect(again.first.heading, 'Fever', reason: 'your wording');
  });

  test('Notes: yours added in Aurum still match a file with none; a file '
      'with other Notes is different', () {
    const bare = 'Condition,1st Line\nCough,Bryonia 30C\n';
    final mine = _read(bare).single.copyWith(notes: () => 'Mine');
    expect(matchExisting(_read(bare), [mine]).single.kind, ImportKind.same);
    final other = _read('Condition,1st Line,Notes\nCough,Bryonia 30C,Theirs\n');
    expect(matchExisting(other, [mine]).single.kind, ImportKind.addsTo);
  });

  test('an Also called column is read, split on commas; a file for another '
      'name of yours adds to yours, under your heading', () {
    final kept = _read(
      'Condition,Also called,1st Line\n'
      'Colds,"Coryza, Common cold",Aconite 30C\n',
    );
    expect(kept.single.alsoCalled, ['Coryza', 'Common cold']);
    final match = matchExisting(
      _read('Condition,1st Line\nCommon cold,Gelsemium 30C\n'),
      kept,
    ).single;
    expect(match.kind, ImportKind.addsTo);
    expect(match.heading, 'Colds');
    // Your other names do not make the same protocol different.
    final same = matchExisting(
      _read('Condition,1st Line\nColds,Aconite 30C\n'),
      kept,
    ).single;
    expect(same.kind, ImportKind.same);
  });

  test('columns: clear with a For column, else asked', () {
    List<String> h(String s) => s.split(',');
    bool clear(String s) => columnsAreClear(h(s), guessColumns(h(s)));
    expect(clear('Condition,1st Line,2nd Line,Notes,Rating'), isTrue);
    expect(clear('Remedy,Potency'), isFalse, reason: 'nothing says what for');
    expect(clear('Condition,,Remedy'), isFalse, reason: 'an untitled column');
  });
}
