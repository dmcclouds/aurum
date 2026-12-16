import 'package:aurum/domain/remedy_finder.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _labels(String text) =>
    findRemedies(text).map((r) => r.label).toList();

void main() {
  test('a remedy written out in a sentence, with no potency: any potency', () {
    expect(_labels('Give Arnica every hour after the fall'), [
      'Arnica montana',
    ]);
    expect(_labels('nux vomica at bedtime'), ['Nux vomica']);
  });

  test('a name with a potency is not found twice', () {
    expect(_labels('Arnica 200C, then Arnica again if needed'), [
      'Arnica montana 200C',
    ]);
  });

  test('everyday words, acid names alone and shorthand are not remedies', () {
    expect(namesWrittenIn('Visit China; take opium? Iris and Paris'), isEmpty);
    expect(namesWrittenIn('Phosphoricum'), isEmpty);
    expect(namesWrittenIn('Rest and fluids, warm drinks, 1D'), isEmpty);
    expect(namesWrittenIn('Rhus tox'), isEmpty, reason: 'shorthand');
  });
}
