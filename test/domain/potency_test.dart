import 'package:aurum/domain/potency.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Potency.tryParse', () {
    test('collapses equivalent spellings onto one canonical label', () {
      for (final text in ['200C', '200c', '200 C', 'C200', '200CH', 'ch 200']) {
        expect(Potency.tryParse(text)?.label, '200C', reason: text);
      }
      for (final text in ['6X', '6x', 'D6', '6D', '6 DH', 'X6']) {
        expect(Potency.tryParse(text)?.label, '6X', reason: text);
      }
    });

    test('reads the M shorthands as high centesimals', () {
      expect(
        Potency.tryParse('1M'),
        const Potency(PotencyScale.centesimal, 1000),
      );
      expect(Potency.tryParse('10M')?.label, '10M');
      expect(Potency.tryParse('1000C')?.label, '1M');
      expect(Potency.tryParse('CM')?.label, 'CM');
      expect(Potency.tryParse('MM')?.label, 'MM');
      expect(Potency.tryParse('100000C')?.label, 'CM');
    });

    test('reads LM, Q, Korsakovian and mother tincture', () {
      expect(Potency.tryParse('LM 1')?.label, 'LM1');
      expect(Potency.tryParse('Q6')?.label, 'LM6');
      expect(Potency.tryParse('200K')?.label, '200CK');
      expect(Potency.tryParse('200CK')?.label, '200CK');
      expect(Potency.tryParse('MT'), Potency.motherTincture);
      expect(Potency.tryParse('Ø'), Potency.motherTincture);
      expect(Potency.tryParse('Q'), Potency.motherTincture);
    });

    test('rejects text that is not a potency', () {
      for (final text in ['', 'arnica', '4g', '80', 'C', '0C', 'LOT123']) {
        expect(Potency.tryParse(text), isNull, reason: text);
      }
    });
  });

  test('orders by scale then value, and compares dilution across scales', () {
    final potencies = [
      '1M',
      '6X',
      '30C',
      'LM1',
      '200C',
      'MT',
    ].map((t) => Potency.tryParse(t)!).toList()..sort();
    expect(potencies.map((p) => p.label), [
      'MT',
      '6X',
      '30C',
      '200C',
      '1M',
      'LM1',
    ]);
    expect(
      Potency.tryParse('12X')!.dilutionExponent,
      Potency.tryParse('6C')!.dilutionExponent,
    );
  });

  test('every potency falls in one colour band by scale and number', () {
    PotencyBand band(String text) => Potency.tryParse(text)!.band;
    expect(band('MT'), PotencyBand.tincture);
    expect(band('3X'), PotencyBand.decimal);
    expect(band('30X'), PotencyBand.decimal);
    expect(band('6C'), PotencyBand.lowC);
    expect(band('29C'), PotencyBand.lowC);
    expect(band('30C'), PotencyBand.c30);
    expect(band('30K'), PotencyBand.c30);
    expect(band('199C'), PotencyBand.c30);
    expect(band('200C'), PotencyBand.c200);
    expect(band('200CK'), PotencyBand.c200);
    expect(band('999C'), PotencyBand.c200);
    expect(band('1M'), PotencyBand.high);
    expect(band('CM'), PotencyBand.high);
    expect(band('LM3'), PotencyBand.lm);
  });

  test('every potency offered as one is typed is one Aurum reads', () {
    for (final label in commonPotencies) {
      expect(Potency.tryParse(label)?.label, label, reason: label);
    }
    expect(commonPotencies.toSet(), hasLength(commonPotencies.length));
  });
}
