import 'package:aurum/domain/remedy_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('matchRemedyLine', () {
    String? clear(String line) {
      final match = matchRemedyLine(line);
      return match != null && match.isClear ? match.name : null;
    }

    test('reads the full name', () {
      expect(clear('Arnica montana 30C'), 'Arnica montana');
      expect(clear('CALCAREA PHOSPHORICA 6X'), 'Calcarea phosphorica');
    });

    test('reads another name the remedy is sold under', () {
      expect(clear('Natrium chloratum D6'), 'Natrum muriaticum');
      expect(clear('Silica 30C'), 'Silicea');
      expect(clear('Arnica 200C'), 'Arnica montana');
      expect(clear('Oscillococcinum'), contains('Anas barbariae'));
    });

    test('reads shorthand made of the start of each word', () {
      expect(clear('Nat mur 6X'), 'Natrum muriaticum');
      expect(clear('Rhus tox 200C'), 'Rhus toxicodendron');
      expect(clear('Calc. phos.'), 'Calcarea phosphorica');
    });

    test('reads a repertory abbreviation standing alone', () {
      expect(clear('Nat-m. 30C'), 'Natrum muriaticum');
      expect(clear('Arn. 1M'), 'Arnica montana');
    });

    test('ignores abbreviations that are ordinary words in a sentence', () {
      expect(matchRemedyLine('Form: pellets'), isNull);
      expect(matchRemedyLine('Dissolve 1 tab under the tongue'), isNull);
    });

    test('a name several remedies share is unclear, with each as a choice', () {
      final match = matchRemedyLine('Calcarea 30C')!;
      expect(match.isClear, isFalse);
      expect(match.read, 'Calcarea');
      expect(
        match.choices,
        containsAll([
          'Calcarea carbonica',
          'Calcarea fluorica',
          'Calcarea phosphorica',
        ]),
      );
    });

    test('the user\'s own remedies come first among choices', () {
      final match = matchRemedyLine('Kali 6X', owned: ['Kali phosphoricum'])!;
      expect(match.choices.first, 'Kali phosphoricum');
    });

    test('a family name on its own asks, commonest first', () {
      for (final (line, first, also) in [
        ('Arsenicum 30C', 'Arsenicum album', 'Arsenicum iodatum'),
        ('MERCURIUS 6C', 'Mercurius solubilis', 'Mercurius corrosivus'),
        ('Natrum', 'Natrum muriaticum', 'Natrum sulphuricum'),
        ('Calcarea 200C', 'Calcarea carbonica', 'Calcarea fluorica'),
        ('Kali 6X', 'Kali carbonicum', 'Kali bichromicum'),
        ('Nux 30C', 'Nux vomica', 'Nux moschata'),
      ]) {
        final match = matchRemedyLine(line)!;
        expect(match.isClear, isFalse, reason: line);
        expect(match.choices.first, first, reason: line);
        expect(match.choices, contains(also), reason: line);
      }
    });

    test('a bare abbreviation of a family asks too', () {
      final match = matchRemedyLine('Ars 30C')!;
      expect(match.isClear, isFalse);
      expect(match.choices.first, 'Arsenicum album');
      expect(matchRemedyLine('Calc 6X')!.choices.first, 'Calcarea carbonica');
      expect(matchRemedyLine('Bell 30C')!.choices.first, 'Belladonna');
    });

    test(
      'a full name, one-remedy name or specific abbreviation stays clear',
      () {
        expect(clear('Arsenicum album 30C'), 'Arsenicum album');
        expect(clear('Arnica 200C'), 'Arnica montana');
        expect(clear('Sulphur 30C'), 'Sulphur');
        expect(clear('Calc-p 6X'), 'Calcarea phosphorica');
      },
    );

    test("the user's own remedy outranks the commonest", () {
      final match = matchRemedyLine('Arsenicum', owned: ['Arsenicum iodatum'])!;
      expect(match.choices.first, 'Arsenicum iodatum');
    });

    test('the start of only one name is clear', () {
      expect(clear('Bryon. 30C'), 'Bryonia alba');
    });

    test('names no remedy in ordinary label text', () {
      expect(matchRemedyLine('Homeopathic medicine'), isNull);
      expect(matchRemedyLine('80 pellets approx.'), isNull);
    });
  });
}
