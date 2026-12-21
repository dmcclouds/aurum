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

    test('reads names older books print', () {
      expect(clear('Hamamelis Virginica 200C'), 'Hamamelis virginiana');
      expect(clear('Baryta Carbonicum 200C'), 'Baryta carbonica');
      expect(clear('Kreosote 200C'), 'Kreosotum');
      expect(clear('Mercurius Proto Iodide 200C'), 'Mercurius iodatus flavus');
      expect(clear('Sarsaparilla Officinalis 30C'), 'Sarsaparilla');
      expect(clear('Teucrium Marum Verum 200C'), 'Teucrium marum');
      expect(clear('Staphisagria 200C'), 'Staphysagria');
    });

    test('reads shorthand made of the start of each word', () {
      expect(clear('Nat mur 6X'), 'Natrum muriaticum');
      expect(clear('Rhus tox 200C'), 'Rhus toxicodendron');
      expect(clear('Calc. phos.'), 'Calcarea phosphorica');
    });

    test('a family name with the rest in shorthand is that one remedy; '
        'the family name alone still asks', () {
      expect(clear('Cuprum met 6C'), 'Cuprum metallicum');
      expect(clear('Aurum met 200C'), 'Aurum metallicum');
      expect(clear('Argentum nit 200C'), 'Argentum nitricum');
      expect(clear('Mercurius sol 200C'), 'Mercurius solubilis');
      expect(clear('Mercurius cor 30C'), 'Mercurius corrosivus');
      // The most words written out wins.
      expect(clear('Aurum mur nat 4X'), 'Aurum muriaticum natronatum');
      expect(clear('Aurum mur 4X'), 'Aurum muriaticum');
      for (final alone in ['Cuprum 6C', 'Arsenicum 200C', 'Plumbum 200C']) {
        expect(matchRemedyLine(alone)!.isClear, isFalse, reason: alone);
      }
      // Two equally: still asked.
      expect(matchRemedyLine('Mercurius s 30C')?.isClear ?? false, isFalse);
    });

    test('remedies written as protocols write them', () {
      expect(clear('Aurum arsenicum 200C'), 'Aurum arsenicicum');
      expect(clear('Aurum arsenicicum 200C'), 'Aurum arsenicicum');
      expect(clear('Glonoine 30C'), 'Glonoinum');
      expect(clear('Hippozaeninum 30C'), 'Hippozaeninum');
      expect(clear('Citrus vulgaris MT'), 'Citrus vulgaris');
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

    test('reads a name the camera misread by a letter', () {
      expect(clear('Amica montana 30C'), 'Arnica montana');
      expect(clear('Nux vomlca 200C'), 'Nux vomica');
      expect(clear('Belladonha 30C'), 'Belladonna');
      expect(clear('Arnlca 6X'), 'Arnica montana');
      expect(clear('Hyperlcum perforatum'), 'Hypericum perforatum');
    });

    test('a doubtful close spelling is offered, not filled', () {
      // Two letters off: close to Gelsemium, but not certain.
      final match = matchRemedyLine('Gelsamiun 30C')!;
      expect(match.isClear, isFalse);
      expect(match.choices.first, 'Gelsemium sempervirens');
    });

    test(
      'close spelling never turns short or ordinary words into remedies',
      () {
        expect(matchRemedyLine('Pellets'), isNull);
        expect(matchRemedyLine('Made in USA'), isNull);
        expect(matchRemedyLine('Directions'), isNull);
        expect(matchRemedyLine('Sugar'), isNull);
        expect(matchRemedyLine('Homeopathic'), isNull);
      },
    );

    test('names no remedy in ordinary label text', () {
      expect(matchRemedyLine('Homeopathic medicine'), isNull);
      expect(matchRemedyLine('80 pellets approx.'), isNull);
    });
  });
}
