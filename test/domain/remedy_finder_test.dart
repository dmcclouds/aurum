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

  test('"#" between remedies parts them, as "+" does', () {
    expect(
      [
        for (final r in findRemedies('Thuja 30C # Arsenicum album 200C'))
          r.label,
      ],
      ['Thuja occidentalis 30C', 'Arsenicum album 200C'],
    );
  });

  test('2D after the potency is twice a day, never a second potency', () {
    List<String> found(String t) => [for (final r in findRemedies(t)) r.label];
    expect(found('Thuja 30, 2D.'), ['Thuja occidentalis 30C']);
    // 6 alone is as often X as C: asked, never read as C.
    expect(found('Antimonium crud 6, 2D'), ['Antimonium crudum 6C / 6X']);
    expect(
      findRemedies('Antimonium crud 6, 2D').single.potencyToConfirm,
      isTrue,
    );
    expect(found('Arnica 30 or 200, 3D'), ['Arnica montana 30C or 200C']);
    expect(findRemedies('Thuja 30, 2D.').single.potencyToConfirm, isFalse);
    // Ending the sentence before, or a list number: not part of the name.
    expect(found('Sepia 30, 2D. Colocynthis 200C every hour'), [
      'Sepia 30C',
      'Colocynthis 200C',
    ]);
    expect(found('2. Thuja 200C, e3D'), ['Thuja occidentalis 200C']);
  });

  test('an amount is not a potency: after "to", or before a measure', () {
    final r = findRemedies(
      '1 teaspoon of Calendula to 19 teaspoons of water',
    ).single;
    expect(r.name, 'Calendula officinalis');
    expect(r.potency, isNull, reason: 'any potency, not 19C');
    expect(
      findRemedies('Calendula 30').single.label,
      'Calendula officinalis 30C',
    );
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
