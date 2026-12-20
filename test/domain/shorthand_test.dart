import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/shorthand.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('spellOut', () {
    test('the shorthand on the APH chart, as it defines it', () {
      expect(spellOut('1D'), 'once a day');
      expect(spellOut('2D'), 'twice a day (morning and evening)');
      expect(spellOut('3D'), '3 times a day');
      expect(spellOut('eH'), 'every hour');
      expect(spellOut('e3H'), 'every 3 hours');
      expect(spellOut('e4H'), 'every 4 hours');
      expect(spellOut('eoD'), 'every other day');
      expect(spellOut('e3D'), 'every 3 days');
      expect(spellOut('E14D'), 'every 14 days');
    });

    test('minutes, weeks and the common Latin forms', () {
      expect(spellOut('e15min'), 'every 15 minutes');
      expect(spellOut('e15m'), 'every 15 minutes');
      expect(spellOut('e2W'), 'every 2 weeks');
      expect(spellOut('prn'), 'as needed');
      expect(spellOut('BID'), 'twice a day');
      expect(spellOut('BD'), 'twice a day');
      expect(spellOut('tds'), '3 times a day');
      expect(spellOut('q4h'), 'every 4 hours');
    });

    test('only the shorthand changes; the rest stays as written', () {
      expect(spellOut('e3H until VMB'), 'every 3 hours until very much better');
      expect(spellOut('SOS'), 'as needed, in an acute situation');
      expect(
        spellOut('2D, 10 drops'),
        'twice a day (morning and evening), 10 drops',
      );
      const plain = 'Every hour, then as it eases';
      expect(spellOut(plain), plain);
    });

    test('nothing is guessed: unknown words, potencies and amounts stay', () {
      for (final text in ['BP', 'q4x', '200C', '10ml', '#10']) {
        expect(spellOut(text), text);
      }
      // A lone + is not a join here.
      expect(spellOut('2D + 1'), 'twice a day (morning and evening) + 1');
      expect(spellOut('e0H'), 'e0H');
      expect(spellOut('qD'), 'qD', reason: 'q is for hours and minutes');
    });
  });

  test('shorthandIn: each once, in order; < and > against a word too', () {
    expect(
      [
        for (final s in shorthandIn('e3H, then 2D. < cold, >rest; e3H'))
          s.written,
      ],
      ['e3H', '2D'],
    );
    expect(shorthandIn('worse at night'), isEmpty);
    // Only how often: symbols and notes' shorthand are left as written.
    for (final text in ['mw', '<', '>', '#', 'BP', 'sos', 'vmb']) {
      expect(shorthandIn(text), isEmpty, reason: text);
      expect(spellOut(text), text);
    }
  });

  test('unknownShorthandIn: what looks like shorthand but is not known', () {
    expect(unknownShorthandIn('BP until q4x'), ['BP', 'q4x']);
    expect(unknownShorthandIn('2D, 10 drops in 30ml, 15min apart'), isEmpty);
    expect(unknownShorthandIn('200C then 1M, MT, AM and PM'), isEmpty);
    expect(unknownShorthandIn('Every 3 hours'), isEmpty);
  });

  test('the joins, true to the APH chart (+ and #) and Aurum (and, or)', () {
    final meaning = {for (final (t, _, m) in takenMeanings) t: m};
    expect(meaning[Taken.together], 'Take each one, separately.');
    expect(meaning[Taken.either], 'Choose one.');
    expect(
      meaning[Taken.mixed],
      'Take them together: mixed in one dose, or at the same time.',
    );
    expect(
      meaning[Taken.alternately],
      'Take one, then the other at the next dose, in turn.',
    );
    expect(takenSentence(Taken.unstated, 2), isNull);
  });
}
