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

    test('the start of only one name is clear', () {
      expect(clear('Bryon. 30C'), 'Bryonia alba');
    });

    test('names no remedy in ordinary label text', () {
      expect(matchRemedyLine('Homeopathic medicine'), isNull);
      expect(matchRemedyLine('80 pellets approx.'), isNull);
    });
  });
}
