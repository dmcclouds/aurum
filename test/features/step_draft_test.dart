import 'package:aurum/domain/protocol.dart';
import 'package:aurum/features/protocols/line_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('How often is one for all or each remedy its own, never both: a step '
      'stored with both opens as each its own, and saves that way', () {
    final draft = StepDraft(
      ProtocolStep(
        frequency: '2D',
        remedies: [
          StepRemedy.read('Graphites 200C'),
          StepRemedy.read('Arsenicum album 200C').withFrequency('e3D'),
        ],
      ),
    );
    expect(draft.eachOwnFrequency, isTrue);
    expect(draft.frequency.text, '');
    final built = draft.build();
    expect(built.frequency, isNull);
    expect(built.remedies.map((r) => r.frequency), ['2D', 'e3D']);

    draft.oneFrequencyForAll('2D');
    expect(draft.eachOwnFrequency, isFalse);
    expect(draft.build().frequency, '2D');
    expect(draft.build().remedies.map((r) => r.frequency), [null, null]);
    draft.dispose();
  });

  test('a remedy left on its own gives its How often to the step', () {
    final draft = StepDraft(
      ProtocolStep(
        remedies: [StepRemedy.read('Sepia 30C').withFrequency('1D')],
      ),
    );
    expect(draft.frequency.text, '1D');
    expect(draft.remedies.single.frequency, isNull);
    draft.dispose();
  });

  test('one for all with no remedy of its own stays as it is', () {
    final draft = StepDraft(
      ProtocolStep(
        frequency: '2D',
        remedies: [
          StepRemedy.read('Sepia 30C'),
          StepRemedy.read('Sulphur 30C'),
        ],
      ),
    );
    expect(draft.eachOwnFrequency, isFalse);
    expect(draft.frequency.text, '2D');
    draft.dispose();
  });
}
