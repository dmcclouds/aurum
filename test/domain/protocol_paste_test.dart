import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_import.dart';
import 'package:flutter_test/flutter_test.dart';

List<Protocol> _paste(String text) {
  final sheet = pastedSheet(text);
  var n = 0;
  return readProtocols(
    sheet.table,
    columns: sheet.columns,
    newId: () => 'p${n++}',
    now: DateTime.utc(2026),
    separateRows: true,
  ).protocols;
}

void main() {
  const text = '''
Fever – Banerji
1st line: Belladonna 30C 3D
Rest and fluids
2nd line: Aconite 200C SOS
Notes: From the clinic handout

Fever – Dr Lee
Ferrum phos 6X every 2 hours

Bruises: Arnica 200C 1D
''';

  test('pasted text: blocks, lines, names and notes, text kept as written', () {
    final protocols = _paste(text);
    expect(protocols, hasLength(3));
    final banerji = protocols[0];
    expect(banerji.conditions, ['Fever']);
    expect(banerji.name, 'Banerji');
    expect(banerji.lines, hasLength(2));
    expect(banerji.lineHeading(0), '1st line');
    expect(
      banerji.lines[0].steps.single.text,
      'Belladonna 30C 3D\nRest and fluids',
    );
    expect(banerji.notes, 'From the clinic handout');
    expect(protocols[1].name, 'Dr Lee', reason: 'not merged with Banerji');
    expect(protocols[1].lines.single.remedies, isNotEmpty);
    expect(protocols[2].conditions, ['Bruises']);
    expect(protocols[2].remedies.single.label, 'Arnica montana 200C');
  });

  test('Option 1, Option 2: options to choose between', () {
    final sheet = pastedSheet(
      'Cough\nOption 1: Bryonia 30C\nOption 2: Drosera 30C',
    );
    expect(sheet.options, isTrue);
    expect(pastedSheet(text).options, isFalse);
  });
}
