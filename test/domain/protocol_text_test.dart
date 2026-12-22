import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_check.dart';
import 'package:aurum/domain/protocol_reimport.dart';
import 'package:aurum/domain/protocol_text.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

var _n = 0;
final _now = DateTime.utc(2026, 12, 18);

ProtocolTextRead _read(String text, {bool numbersAreC = false}) =>
    readProtocolText(
      text,
      newId: () => 'p${_n++}',
      now: _now,
      numbersAreC: numbersAreC,
    );

List<Protocol> _ok(String text) {
  final read = _read(text);
  expect(read.issues, isEmpty, reason: read.issues.join('\n'));
  return read.protocols;
}

/// The issues, as "line: message start".
List<int> _lines(String text) => [for (final i in _read(text).issues) i.line];

String _messages(String text) => _read(text).issues.join('\n');

ProtocolStep _only(Protocol p) => p.lines.single.steps.single;

void main() {
  test('a joined line with more remedies joined on lines below is asked '
      'to be bracketed, with the fix spelled out, never read as a group', () {
    for (final text in [
      'CONDITION: X\n\nHypericum 200C MIXED Arsenicum album 200C\n'
          '  FREQUENCY: 2D\nAND Echinacea MT\n  FREQUENCY: 2D\n',
      'CONDITION: X\n\nEchinacea MT\n  FREQUENCY: 2D\n'
          'AND Hypericum 200C MIXED Arsenicum album 200C\n  FREQUENCY: 2D\n',
    ]) {
      final read = _read(text);
      expect(read.ok, isFalse);
      expect(
        read.issues.single.message,
        'Put this group in brackets: (Hypericum 200C MIXED Arsenicum album '
        '200C). Other remedies are joined to it on lines of their own.',
      );
    }
  });

  group('a note written like the protocol', () {
    test('remedies indented under a NOTE: are not taken as the note '
        'without a word: the first keyword row is a problem', () {
      final read = _read(
        'CONDITION: Burns\nNOTE: Cool water first.\n  Then cover it.\n\n'
        '  Arnica 30C\n    FREQUENCY: every hour\n  AND Hypericum 30C\n',
      );
      expect(read.ok, isFalse);
      expect(read.issues, [
        const TextIssue(
          6,
          'This is read as part of the NOTE: above, as it is indented under '
          'it. If it is not part of the note, indent it less.',
        ),
      ]);
    });

    test('a line NOTE: with a remedy row indented under it is one too', () {
      final read = _read(
        'CONDITION: Burns\n\nLINE 1\n  Arnica 30C\n  NOTE: Then line 2.\n'
        '    OR Hypericum 30C\n',
      );
      expect(read.issues.single.line, 6);
    });

    test('a note of paragraphs, in words not keywords, still reads', () {
      final p = _ok(
        'CONDITION: Burns\nNOTE: Cool water first.\n\n'
        '  Or a cold compress. And rest. If it blisters, see a doctor.\n\n'
        'Arnica 30C\n',
      ).single;
      expect(
        p.notes,
        'Cool water first.\n\nOr a cold compress. And rest. If it blisters, '
        'see a doctor.',
      );
      expect(
        p.lines.single.steps.single.remedies.single.label,
        'Arnica montana 30C',
      );
    });
  });

  group('protocol by protocol', () {
    test('the ones that read cleanly are readable; each other one is '
        'unreadable, with what it is for, its source and its own problems', () {
      final read = _read(
        'CONDITION: Fever\nSOURCE: Dr. Lee\n\nBelladonna 30C\n'
        '---\n'
        'CONDITION: Cough\nSOURCE: My notes\n\nDrosera 30C\nIF\n  Bryonia 30C\n'
        '---\n'
        'SOURCE: Book\n\nArnica 30C\n',
      );
      expect(read.ok, isFalse);
      expect(read.protocols, isEmpty);
      expect(read.readable.single.condition, 'Fever');
      expect(read.unreadable, hasLength(2));
      final cough = read.unreadable.first;
      expect(cough.condition, 'Cough');
      expect(cough.source, 'My notes');
      expect(cough.line, 6);
      expect(cough.issues, [
        const TextIssue(10, 'Say when, after IF: e.g. IF pain.'),
      ]);
      final book = read.unreadable.last;
      expect(book.condition, isNull);
      expect(book.source, 'Book');
      expect(book.line, 13);
      expect(
        book.issues.single.message,
        'Start each protocol with CONDITION:.',
      );
      expect(read.someReadable, isTrue);
    });

    test('nothing readable, or a problem in no protocol, is not some', () {
      expect(
        _read(
          'CONDITION: Cough\n\nDrosera 30C\nIF\n  Bryonia 30C\n',
        ).someReadable,
        isFalse,
      );
      final stray = _read('---\nCONDITION: Fever\n\nBelladonna 30C\n');
      expect(stray.readable, hasLength(1));
      expect(stray.unreadable, isEmpty);
      expect(stray.someReadable, isFalse);
    });

    test('a clean text is all readable', () {
      final read = _read('CONDITION: Fever\n\nBelladonna 30C\n');
      expect(read.ok, isTrue);
      expect(read.readable, read.protocols);
      expect(read.unreadable, isEmpty);
      expect(read.flagged, isEmpty);
    });
  });

  group('FLAG:', () {
    test('leaves the protocol out, unread, with what it is for and why', () {
      final read = _read(
        'CONDITION: Fever\n\nBelladonna 30C\n'
        '---\n'
        'CONDITION: Abscess\nSOURCE: Book\n'
        'FLAG: # has nothing after it.\n'
        '  Which remedy alternates?\n'
        'NOTE: x\n\n'
        // Anything at all may follow: none of it is read.
        'Hypericum 200C MIXED Arsenicum album 200C #\n  FREQUENCY: e3H\n'
        'IF\nLINE x\n'
        '---\n'
        'CONDITION: Cough\n\nDrosera 30C\n',
      );
      expect(read.ok, isTrue);
      expect(read.issues, isEmpty);
      expect(read.protocols.map((p) => p.condition), ['Fever', 'Cough']);
      expect(read.unreadable, isEmpty);
      final abscess = read.flagged.single;
      expect(abscess.condition, 'Abscess');
      expect(abscess.source, 'Book');
      expect(abscess.line, 5);
      expect(
        abscess.reason,
        '# has nothing after it.\nWhich remedy alternates?',
      );
    });

    test('in any case, with or without a reason; never one indented', () {
      final read = _read(
        'CONDITION: A\nFlag:\n\nArnica 30C\n'
        '---\n'
        'CONDITION: B\nNOTE: Keep warm.\n  FLAG: part of the note\n\n'
        'Bryonia 30C\n',
      );
      expect(read.flagged.single.condition, 'A');
      expect(read.flagged.single.reason, isNull);
      expect(read.protocols.single.notes, 'Keep warm.\nFLAG: part of the note');
    });

    test('a text of flagged protocols alone imports nothing, with no '
        'problem', () {
      final read = _read('CONDITION: A\nFLAG: unclear\n\nArnica 30C\n');
      expect(read.ok, isTrue);
      expect(read.protocols, isEmpty);
      expect(read.flagged, hasLength(1));
    });

    test('is never written: the writer has no such word', () {
      final p = _ok('CONDITION: A\nNOTE: x\n\nArnica 30C\n');
      expect(writeProtocolText(p), isNot(contains('FLAG')));
    });
  });

  group('reads', () {
    test('the template, cleanly: two protocols, every part', () {
      final ps = _ok(protocolTextTemplate);
      expect(ps, hasLength(2));
      final pain = ps.first;
      expect(pain.conditions, ['Muscle pain', 'Stiffness']);
      expect(pain.alsoCalled, ['Myalgia']);
      expect(pain.source, 'My notes');
      expect(pain.reference, 'p. 60');
      expect(pain.tags, ['injury', 'sport']);
      expect(pain.notes, 'After overexertion or a strain.');
      expect(pain.isMultiLine, isTrue);
      expect(pain.lines, hasLength(5));
      final first = pain.lines.first;
      expect(first.note, 'Next line if no change in 2 days');
      expect(first.steps, hasLength(3));
      expect(first.steps[0].taken, Taken.alternately);
      expect(first.steps[0].frequency, 'every 2 hours');
      expect(first.steps[1].onlyIf, 'worse from any movement');
      expect(first.steps[1].frequency, 'as needed');
      expect(first.steps[2].after, 'after 3 days');
      final group = pain.lines[1].steps.single.remedies.last;
      expect(group.isGroup, isTrue);
      expect(group.groupTaken, Taken.mixed);
      final either = pain.lines[2].steps.single;
      expect(either.taken, Taken.either);
      expect(either.remedies.map((r) => r.frequency), ['3 times a day', 'e4H']);
      expect(either.remedies.last.eitherPotency, isTrue);
      // A group over lines, each of its remedies with its own.
      final timed = pain.lines[3].steps.single;
      expect(timed.taken, Taken.together);
      expect(timed.remedies.first.frequency, '3 times a day');
      // A mix as one side of a group.
      final inside = pain.lines[4].steps.single.remedies.last;
      expect(inside.groupTaken, Taken.alternately);
      expect(inside.parts.last.isMix, isTrue);
      expect(inside.parts.last.parts.map((r) => r.name), [
        'Rhus toxicodendron',
        'Ruta graveolens',
      ]);
      final eitherOne = timed.remedies.last;
      expect(eitherOne.groupTaken, Taken.either);
      expect(eitherOne.frequency, isNull);
      expect(eitherOne.parts.map((r) => r.frequency), [
        'every 2 hours',
        'every 4 hours',
      ]);
      final cough = ps.last;
      expect(cough.isMultiLine, isFalse);
      expect(cough.notes, 'Steam in the bathroom helps.');
      expect(_only(cough).frequency, '3 times a day');
    });

    test('each join, and a group of three taken its own way', () {
      Taken taken(String row) => _only(_ok('CONDITION: X\n$row').single).taken;
      expect(taken('Arnica 30C AND Bellis perennis 30C'), Taken.together);
      expect(taken('Arnica 30C OR Bellis perennis 30C'), Taken.either);
      expect(taken('Arnica 30C + Bellis perennis 30C'), Taken.mixed);
      expect(taken('Arnica 30C # Bellis perennis 30C'), Taken.alternately);
      final step = _only(
        _ok(
          'CONDITION: X\n'
          'Sulphur 30C # (Nux vomica 30C AND Lycopodium 30C AND Sepia 30C)',
        ).single,
      );
      final group = step.remedies.last;
      expect(group.groupTaken, Taken.together);
      expect(group.parts, hasLength(3));
      final either = _only(
        _ok('CONDITION: X\nArnica 30C AND (Hypericum 30C OR Ledum 30C)').single,
      );
      expect(either.remedies.last.groupTaken, Taken.either);
    });

    test('joins in words, as Taken names them in the editor; + and # from '
        'older exports read the same', () {
      Taken taken(String row) => _only(_ok('CONDITION: X\n$row').single).taken;
      expect(taken('Arnica 30C MIXED Bellis perennis 30C'), Taken.mixed);
      expect(
        taken('Arnica 30C ALTERNATE Bellis perennis 30C'),
        Taken.alternately,
      );
      final words = _only(
        _ok(
          'CONDITION: X\n'
          'Thuja 30C ALTERNATE (Cantharis 200C MIXED Arsenicum album 200C)',
        ).single,
      );
      final symbols = _only(
        _ok(
          'CONDITION: X\n'
          'Thuja 30C # (Cantharis 200C + Arsenicum album 200C)',
        ).single,
      );
      expect(words.taken, Taken.alternately);
      expect(words.remedies.last.groupTaken, Taken.mixed);
      expect(
        [for (final r in words.remedies) r.key],
        [for (final r in symbols.remedies) r.key],
      );
      // Each on a row of its own, starting with the word.
      final rows = _only(
        _ok(
          'CONDITION: X\n'
          'Hepar sulph 200C\n'
          '  FREQUENCY: 2D\n'
          'ALTERNATE Arnica 30C\n'
          '  FREQUENCY: e3H\n',
        ).single,
      );
      expect(rows.taken, Taken.alternately);
      expect(rows.frequencyOf(rows.remedies.last), 'e3H');
    });

    test('a combination product by its name, whatever its words, and back', () {
      final step = _only(
        _ok(
          'CONDITION: X\n'
          "Arsenicum album 6C OR Boiron AllergyCalm OR Cold 'n Cough 4 Kids "
          'OR Chestal Cold and Cough',
        ).single,
      );
      expect(step.taken, Taken.either);
      expect(
        [for (final r in step.remedies) r.isCombination],
        [false, true, true, true],
      );
      final text = writeProtocolText(
        _ok('CONDITION: X\nArsenicum album 6C OR Boiron AllergyCalm'),
      );
      expect(text, contains('Arsenicum album 6C OR AllergyCalm'));
      expect(_ok(text), hasLength(1));
    });

    test('one line has one NOTE: after its remedies it is the protocol\'s; '
        'given above too, an error; one kept from before goes under LINE 1', () {
      final p = _ok('CONDITION: Cough\nDrosera 30C\nNOTE: Steam helps.').single;
      expect(p.notes, 'Steam helps.');
      expect(p.lines.single.note, isNull);
      expect(p.isMultiLine, isFalse);

      const both =
          'CONDITION: Cough\nNOTE: At night.\nDrosera 30C\nNOTE: Steam helps.';
      expect(_lines(both), [4]);
      expect(_read(both).protocols, isEmpty);
      expect(_messages(both), contains('One line has one NOTE:'));

      // Kept from an older import: written under LINE 1, read back whole.
      final older = Protocol(
        id: 'o',
        conditions: const ['Cough'],
        notes: 'At night.',
        lines: [
          ProtocolLine(
            note: 'Steam helps.',
            steps: [
              ProtocolStep(remedies: [StepRemedy.read('Drosera 30C')]),
            ],
          ),
        ],
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final text = writeProtocolText([older]);
      expect(text, contains('LINE 1'));
      final back = _ok(text).single;
      expect(back.notes, 'At night.');
      expect(back.lines.single.note, 'Steam helps.');
    });

    test('--- between protocols is optional: the next CONDITION: starts the '
        'next', () {
      final ps = _ok(
        'CONDITION: Burns\n'
        'Cantharis 30C\n'
        '\n'
        'CONDITION: Cough\n'
        'Drosera 30C\n'
        '---\n'
        'CONDITION: Fever\n'
        'Belladonna 30C\n',
      );
      expect([for (final p in ps) p.condition], ['Burns', 'Cough', 'Fever']);
    });

    test('notes keep their line breaks; a SOS protocol is an IF alone', () {
      final p = _ok(
        'CONDITION: Fever\n'
        'NOTES: First paragraph.\n'
        '  Still the notes.\n'
        '\n'
        '  Another paragraph.\n'
        '\n'
        'IF high fever\n'
        '  Belladonna 200C\n'
        '    FREQUENCY: as needed\n',
      ).single;
      expect(
        p.notes,
        'First paragraph.\nStill the notes.\n\nAnother paragraph.',
      );
      expect(_only(p).onlyIf, 'high fever');
      expect(_only(p).frequency, 'as needed');
    });

    test('LINE 1 alone is a multi-line protocol; no LINE is one line', () {
      expect(
        _ok('CONDITION: X\nLINE 1\n  Arnica 30C').single.isMultiLine,
        isTrue,
      );
      expect(_ok('CONDITION: X\nArnica 30C').single.isMultiLine, isFalse);
    });

    test('a number alone is a potency only when the user says it is C', () {
      final read = _read('CONDITION: X\nArnica 200 # Calc carb 6');
      expect(read.ok, isFalse);
      expect(read.numbersAlone, 2);
      final c = _read(
        'CONDITION: X\nArnica 200 # Calc carb 6',
        numbersAreC: true,
      );
      expect(c.issues, isEmpty);
      expect(_only(c.protocols.single).remedies.map((r) => r.potencyText), [
        '200C',
        '6C',
      ]);
    });

    test('a blank file, Windows line ends and a byte-order mark', () {
      expect(_messages(''), contains('empty'));
      expect(_ok('﻿CONDITION: X\r\nArnica 30C\r\n'), hasLength(1));
    });
  });

  group('refuses, by line, and adds nothing', () {
    test('every problem at once, in line order', () {
      final read = _read(
        'CONDITION: X\n'
        'Arnica 30C AND Bryonia 30C # Belladonna 30C\n'
        '---\n'
        'CONDITION: Y\n'
        'Arnica 200\n',
      );
      expect(read.protocols, isEmpty);
      expect([for (final i in read.issues) i.line], [2, 5]);
    });

    test('keywords: capitals, known, at the top, once', () {
      expect(_messages('Condition: X\nArnica 30C'), contains('capitals'));
      expect(_messages('CONDITION: X\nFREQUENCEY: 2D'), contains('spelling'));
      expect(_messages('NAME: X\nArnica 30C'), contains('CONDITION:'));
      expect(
        _messages('CONDITION: X\nArnica 30C\nSOURCE: Me'),
        contains('goes at the top'),
      );
      expect(
        _messages('CONDITION: X\nSOURCE: A\nSOURCE: B'),
        contains('twice'),
      );
      expect(_messages('CONDITION: X\nFAVORITE: maybe'), contains('yes'));
      expect(_messages('CONDITION:\nArnica 30C'), contains('what it is for'));
      expect(_messages('CONDITION: X\nDuration: 2 weeks'), contains('NOTE'));
      // DOSE: is known, but under a remedy, in capitals.
      expect(
        _messages('CONDITION: X\nDose: 2 pellets'),
        allOf(contains('capitals'), contains('under the remedy')),
      );
    });

    test('lines: numbered in order, LINE in capitals, nothing after its '
        'number, nothing before LINE 1', () {
      expect(
        _messages('CONDITION: X\nLINE 2\n  Arnica 30C'),
        contains('LINE 1'),
      );
      expect(
        _messages('CONDITION: X\nLine 1\n  Arnica 30C'),
        contains('capitals'),
      );
      expect(
        _messages('CONDITION: X\nLINE 1 Acute\n  Arnica 30C'),
        contains('Nothing goes after'),
      );
      expect(_messages('CONDITION: X\nLINE\n  Arnica 30C'), contains('number'));
      expect(
        _messages('CONDITION: X\nArnica 30C\nLINE 1\n  Bryonia 30C'),
        contains('under LINE 1'),
      );
      expect(
        _lines('CONDITION: X\nLINE 1\n  Arnica 30C\nLINE 3\n  Bryonia 30C'),
        [4],
      );
    });

    test('joins: one kind in a step, in capitals; a small "or" only '
        'between potencies; no commas', () {
      expect(
        _messages('CONDITION: X\nArnica 30C AND Bryonia 30C OR Sepia 30C'),
        contains('one of AND, OR, MIXED or ALTERNATE'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C and Bryonia 30C'),
        contains('AND in capitals'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C or Bryonia 30C'),
        contains('OR in capitals'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C, Bryonia 30C'),
        contains('not a comma'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C OR 200C'),
        contains('no remedy name'),
      );
      expect(_messages('CONDITION: X\nArnica 30C AND'), contains('missing'));
    });

    test('a missing join is an error, never one unknown remedy', () {
      for (final row in [
        'Thuja 30C then Cantharis 200C',
        'Thuja 30C with Cantharis 200C',
        'Thuja 30C alternating Cantharis 200C',
        'Thuja 30C plus Cantharis 200C',
      ]) {
        expect(
          _messages('CONDITION: X\n$row'),
          contains('isn’t a join'),
          reason: row,
        );
      }
      expect(
        _messages('CONDITION: X\nThuja 30C Cantharis 200C'),
        contains('Two remedies here?'),
      );
      expect(
        _messages('CONDITION: X\nThuja 30C mixed Cantharis 200C'),
        contains('MIXED in capitals'),
      );
      expect(
        _messages('CONDITION: X\nThuja 30C alternate Cantharis 200C'),
        contains('ALTERNATE in capitals'),
      );
      // Either potency is still one remedy.
      expect(_ok('CONDITION: X\nArnica 30C or 200C'), hasLength(1));
    });

    test('groups: one join, never the step\'s own; inside one, only a mix, '
        'one deep', () {
      expect(
        _messages('CONDITION: X\nA 30C # (B 30C + (C 30C AND D 30C))'),
        contains('Only a mix'),
      );
      expect(
        _messages('CONDITION: X\nA 30C AND (B 30C # (C 30C OR D 30C))'),
        contains('Only a mix'),
      );
      expect(
        _messages('CONDITION: X\nA 30C # (B 30C + (C 30C + D 30C))'),
        contains('one mix'),
      );
      expect(
        _messages(
          'CONDITION: X\nA 30C AND (B 30C # (C 30C + (D 30C + E 30C)))',
        ),
        contains('two deep only'),
      );
      expect(
        _messages('CONDITION: X\nA 30C AND (B 30C # (C 30C))'),
        contains('two remedies or more'),
      );
      expect(
        _messages('CONDITION: X\nThuja 30C # (Cantharis 200C # Sepia 30C)'),
        contains('can’t alternate'),
      );
      expect(
        _messages('CONDITION: X\nThuja 30C AND (Cantharis 200C AND Sepia 30C)'),
        contains('leave out the brackets'),
      );
      expect(
        _messages(
          'CONDITION: X\nThuja 30C # (Cantharis 200C + Sepia 30C OR '
          'Ledum 30C)',
        ),
        contains('one of AND'),
      );
      expect(
        _messages('CONDITION: X\n(Cantharis 200C + Sepia 30C)'),
        contains('beside other remedies'),
      );
      expect(
        _messages('CONDITION: X\nThuja 30C # (Sepia 30C'),
        contains('not closed'),
      );
      expect(
        _messages('CONDITION: X\nThuja (30C) # Sepia 30C'),
        contains('whole group'),
      );
    });

    test('groups over lines: ( and ) on lines of their own, lined up; two '
        'remedies or more, one join; each its own FREQUENCY only taken AND '
        'or OR, and never beside one for the group', () {
      String g(String body) =>
          'CONDITION: X\nArnica 30C\n  FREQUENCY: 2D\n$body';
      expect(
        _messages(
          g('AND (\n  Bryonia 30C\n    FREQUENCY: e2H\n  OR Sepia 30C'),
        ),
        contains('not closed'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n  OR Sepia 30C\n )')),
        contains('Line ) up'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n)')),
        contains('two remedies or more'),
      );
      expect(
        _messages(
          g('AND (\n  Bryonia 30C\n  OR Sepia 30C\n  AND Ledum 30C\n)'),
        ),
        contains('same one of'),
      );
      expect(
        _messages(
          g('AND (\n  Bryonia 30C\n    FREQUENCY: e2H\n  MIXED Sepia 30C\n)'),
        ),
        contains('one dose'),
      );
      expect(
        _messages(
          g(
            'AND (\n  Bryonia 30C\n    FREQUENCY: e2H\n  ALTERNATE Sepia 30C\n)',
          ),
        ),
        contains('share one FREQUENCY'),
      );
      expect(
        _messages(
          g(
            'AND (\n  Bryonia 30C\n    FREQUENCY: e2H\n  OR Sepia 30C\n)\n'
            '  FREQUENCY: e4H',
          ),
        ),
        contains('not both'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n  OR (Sepia 30C)\n)')),
        contains('two remedies or more'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n  OR (Sepia 30C AND Ledum 30C)\n)')),
        contains('Only a mix'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n  OR (\n    Sepia 30C\n  )\n)')),
        isNotEmpty,
      );
      expect(
        _messages(
          g(
            'AND (\n  Bryonia 30C\n  ALTERNATE (Sepia 30C MIXED Ledum 30C)\n'
            '    FORM: liquid\n)',
          ),
        ),
        contains('no FORM'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C OR Sepia 30C\n  OR Ledum 30C\n)')),
        contains('one remedy on each line'),
      );
      expect(
        _messages(g('AND (\n  OR Bryonia 30C\n  OR Sepia 30C\n)')),
        contains('Start the group with a remedy'),
      );
      expect(
        _messages(g('AND (\n  Bryonia 30C\n  OR Sepia 30C\n)\n  AND (\n')),
        isNotEmpty,
      );
      expect(
        _messages('CONDITION: X\n(\n  Bryonia 30C\n  OR Sepia 30C\n)'),
        contains('beside other remedies'),
      );
      expect(
        _messages(g('OR (\n  Bryonia 30C\n  OR Sepia 30C\n)')),
        contains('leave out the brackets'),
      );

      // One FREQUENCY under the ) is the group's; a remedy without its own
      // has none.
      final shared = _only(
        _ok(
          g('AND (\n  Bryonia 30C\n  MIXED Sepia 30C\n)\n  FREQUENCY: e4H'),
        ).single,
      ).remedies.last;
      expect(shared.groupTaken, Taken.mixed);
      expect(shared.frequency, 'e4H');
      expect(shared.partsTimed, isFalse);
      final some = _only(
        _ok(
          g('AND (\n  Bryonia 30C\n    FREQUENCY: e2H\n  OR Sepia 30C\n)'),
        ).single,
      ).remedies.last;
      expect(some.parts.map((r) => r.frequency), ['e2H', null]);
      // Under an IF too.
      final ifStep = _ok(
        'CONDITION: X\nArnica 30C\nIF pain\n  Sepia 30C\n    FREQUENCY: 3D\n'
        '  AND (\n    Bryonia 30C\n      FREQUENCY: e2H\n'
        '    OR Ledum 30C\n      FREQUENCY: e4H\n  )',
      ).single.lines.single.steps.last;
      expect(ifStep.onlyIf, 'pain');
      expect(ifStep.remedies.last.parts.map((r) => r.frequency), [
        'e2H',
        'e4H',
      ]);
    });

    test('IF and LATER: one level, in capitals, with what to take', () {
      expect(
        _messages(
          'CONDITION: X\nArnica 30C\nIF pain\n  IF worse\n    Sepia 30C',
        ),
        contains('one level only'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\nif pain\n  Sepia 30C'),
        contains('IF in capitals'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\nIF\n  Sepia 30C'),
        contains('Say when'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\nIF pain'),
        contains('under IF'),
      );
      expect(
        _messages('CONDITION: X\nIF pain\n  Sepia 30C\nArnica 30C'),
        contains('before its first IF'),
      );
    });

    test('FREQUENCY: indented under its remedies, once', () {
      expect(
        _messages('CONDITION: X\nArnica 30C\nFREQUENCY: 2D'),
        contains('Indent FREQUENCY'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\n  FREQUENCY: 2D\n  FREQUENCY: 3D'),
        contains('twice'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\n  FREQUENCY:'),
        contains('how often'),
      );
    });

    test('remedies on lines of their own: each starts with the same join, '
        'one remedy each', () {
      expect(
        _messages('CONDITION: X\nArnica 30C\nBryonia 30C'),
        contains('start it with AND, OR, MIXED or ALTERNATE'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\nOR Bryonia 30C\nAND Sepia 30C'),
        contains('the same one'),
      );
      expect(
        _messages('CONDITION: X\nArnica 30C\nOR Bryonia 30C # Sepia 30C'),
        contains('Put this group in brackets: (Bryonia 30C # Sepia 30C).'),
      );
      expect(
        _messages('CONDITION: X\nOR Arnica 30C'),
        contains('Start with a remedy'),
      );
    });

    test('NOTE: at the top is the protocol\'s notes, in a line the line\'s; '
        'NOTES: from older exports reads as NOTE: in either place', () {
      final p = _ok(
        'CONDITION: X\n'
        'NOTE: Rest.\n'
        '  Keep warm.\n'
        'LINE 1\n'
        '  Arnica montana 30C\n'
        '  NOTES: Next line if no change in 2 days\n'
        'LINE 2\n'
        '  Rhus tox 30C\n',
      ).single;
      expect(p.notes, 'Rest.\nKeep warm.');
      expect(p.lines.first.note, 'Next line if no change in 2 days');
      expect(_ok('CONDITION: X\nNOTES: Old.\nArnica 30C').single.notes, 'Old.');
      expect(
        _messages('CONDITION: X\nNOTE: One.\nNOTES: Two.\nArnica 30C'),
        contains('twice'),
      );
      final written = writeProtocolText([p]);
      expect(written, contains('NOTE: Rest.'));
      expect(written, isNot(contains('NOTES:')));
    });

    test('NOTE: last in its line, lined up with its remedies', () {
      expect(
        _messages('CONDITION: X\nArnica 30C\nNOTE: hi\nIF pain\n  Sepia 30C'),
        contains('goes last'),
      );
    });
  });

  group('writes what it reads', () {
    Protocol p(List<ProtocolLine> lines, {bool multiLine = false}) => Protocol(
      id: 'x',
      conditions: const ['Fever', 'Chills'],
      alsoCalled: const ['Pyrexia'],
      source: 'Banerji',
      reference: 'https://example.com/fever',
      tags: const ['Kids'],
      notes: 'One.\n\nTwo.',
      favorite: true,
      multiLine: multiLine,
      lines: lines,
      createdAt: _now,
      updatedAt: _now,
    );
    final thuja = StepRemedy.read('Thuja 30C');
    final canth = StepRemedy.read('Cantharis 200C');
    final ars = StepRemedy.read('Arsenicum album 200C');

    void roundTrips(Protocol protocol) {
      final text = writeProtocolText([protocol]);
      final back = _ok(text).single;
      expect(contentKey(back), contentKey(protocol), reason: text);
      expect(back.favorite, protocol.favorite, reason: text);
      expect(writeProtocolText([back]), text);
    }

    test('a protocol of IF steps alone, nothing before them: each its own '
        'case, read and written back the same', () {
      final read = _ok(
        'CONDITION: Headaches\n'
        'IF with nausea\n'
        '  Sanguinaria 200C MIXED Belladonna 3C\n'
        '    FREQUENCY: as needed, every 3 hours\n'
        'IF basic migraine\n'
        '  Sepia 200C\n'
        '    FREQUENCY: every other day\n',
      ).single;
      final steps = read.lines.single.steps;
      expect(steps.map((s) => s.onlyIf), ['with nausea', 'basic migraine']);
      expect(steps.every((s) => s.remedies.isNotEmpty), isTrue);
      roundTrips(p(read.lines));
    });

    test('joins as the words of Taken, never + or #', () {
      final text = writeProtocolText(
        _ok(
          'CONDITION: X\n'
          'Thuja 30C # (Cantharis 200C + Arsenicum album 200C)',
        ),
      );
      expect(
        text,
        contains(
          'Thuja occidentalis 30C ALTERNATE (Cantharis 200C MIXED '
          'Arsenicum album 200C)',
        ),
      );
      expect(text, isNot(contains('#')));
      expect(text, isNot(contains(' + ')));
    });

    test('every shape the editor makes', () {
      for (final taken in [
        Taken.together,
        Taken.either,
        Taken.mixed,
        Taken.alternately,
      ]) {
        for (final groupTaken in Taken.values.where(
          (t) => t != taken && t != Taken.unstated,
        )) {
          roundTrips(
            p([
              ProtocolLine(
                note: 'Next line if no change',
                steps: [
                  ProtocolStep(
                    taken: taken,
                    frequency: 'e3H',
                    remedies: [
                      thuja,
                      canth.groupWith([ars], groupTaken),
                    ],
                  ),
                  ProtocolStep(
                    onlyIf: 'restless',
                    remedies: [StepRemedy.read('Arnica 30C or 200C')],
                  ),
                  ProtocolStep(
                    after: 'after 3 days',
                    remedies: [StepRemedy.read('Sulphur 1M')],
                  ),
                ],
              ),
              ProtocolLine(
                steps: [
                  ProtocolStep(
                    taken: Taken.either,
                    remedies: [
                      StepRemedy.read('Hepar sulph 200C').withFrequency('2D'),
                      canth.groupWith([ars], Taken.mixed).withFrequency('e14D'),
                    ],
                  ),
                ],
              ),
            ]),
          );
        }
      }
      // A group whose remedies each have their own How often, Or in And
      // and And in Or, under an IF too.
      final bry = StepRemedy.read('Bryonia alba 30C');
      for (final (taken, groupTaken) in [
        (Taken.together, Taken.either),
        (Taken.either, Taken.together),
        (Taken.alternately, Taken.either),
        (Taken.mixed, Taken.together),
      ]) {
        final timed = StepRemedy.group([
          canth.withFrequency('every 2 hours'),
          ars.withFrequency('every 4 hours'),
        ], groupTaken);
        roundTrips(
          p([
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: taken,
                  remedies: [thuja.withFrequency('3 times a day'), timed],
                ),
                ProtocolStep(
                  onlyIf: 'restless',
                  taken: taken,
                  remedies: [timed, bry.withFrequency('2D')],
                ),
              ],
            ),
          ]),
        );
      }
      final written = writeProtocolText([
        p([
          ProtocolLine(
            steps: [
              ProtocolStep(
                remedies: [
                  thuja.withFrequency('3 times a day'),
                  StepRemedy.group([
                    canth.withFrequency('e2H'),
                    ars.withFrequency('e4H'),
                  ], Taken.either),
                ],
              ),
            ],
          ),
        ]),
      ]);
      expect(
        written,
        contains(
          'Thuja occidentalis 30C\n'
          '  FREQUENCY: 3 times a day\n'
          'AND (\n'
          '  Cantharis 200C\n'
          '    FREQUENCY: e2H\n'
          '  OR Arsenicum album 200C\n'
          '    FREQUENCY: e4H\n'
          ')\n',
        ),
      );

      // A mix as one side of a group: first, between or last; the group
      // timed as one or each side its own; a form on a remedy beside it.
      final ham = StepRemedy.read('Hamamelis virginiana 200C');
      final arn = StepRemedy.read('Arnica montana 3C');
      final mix = StepRemedy.group([ham, arn], Taken.mixed);
      for (final groupTaken in [
        Taken.alternately,
        Taken.together,
        Taken.either,
      ]) {
        // The step joined otherwise than the group, or no brackets.
        final stepTaken = groupTaken == Taken.together
            ? Taken.either
            : Taken.together;
        for (final parts in [
          [bry, mix],
          [mix, bry],
          [bry, mix, canth.withForm('Liquid')],
        ]) {
          final group = StepRemedy.group(parts, groupTaken);
          expect(group.parts.where((r) => r.isMix), hasLength(1));
          roundTrips(
            p([
              ProtocolLine(
                steps: [
                  ProtocolStep(
                    taken: stepTaken,
                    remedies: [
                      thuja.withFrequency('every alternate day'),
                      group.withFrequency('every 3 hours'),
                    ],
                  ),
                  ProtocolStep(
                    onlyIf: 'wheezing',
                    taken: stepTaken,
                    frequency: '2D',
                    remedies: [thuja, group],
                  ),
                ],
              ),
            ]),
          );
        }
        if (groupTaken != Taken.alternately) {
          // Each side its own How often: the mix's for its one dose.
          roundTrips(
            p([
              ProtocolLine(
                steps: [
                  ProtocolStep(
                    taken: stepTaken,
                    remedies: [
                      thuja,
                      StepRemedy.group([
                        bry.withFrequency('2D'),
                        mix.withFrequency('e3H'),
                      ], groupTaken),
                    ],
                  ),
                ],
              ),
            ]),
          );
        }
      }
      expect(
        writeProtocolText([
          p([
            ProtocolLine(
              steps: [
                ProtocolStep(
                  remedies: [
                    thuja,
                    StepRemedy.group([bry, mix], Taken.alternately),
                  ],
                ),
              ],
            ),
          ]),
        ]),
        contains(
          'Thuja occidentalis 30C AND (Bryonia alba 30C ALTERNATE '
          '(Hamamelis virginiana 200C MIXED Arnica montana 3C))',
        ),
      );

      // One line, with no LINE; and LINE 1 alone.
      final one = [
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [thuja]),
          ],
        ),
      ];
      roundTrips(p(one));
      roundTrips(p(one, multiLine: true));
    });

    test('FORM: under a remedy: read, written back, in a group, with the '
        'step How often', () {
      final p = _ok(
        'CONDITION: Bruising\n\n'
        'Arnica montana 200C\n'
        '  FORM: liquid\n'
        '  FREQUENCY: 3D\n'
        'AND Bellis perennis 30C\n'
        '  FREQUENCY: 3D\n'
        'IF swelling\n'
        '  Apis mellifica 30C\n'
        '  ALTERNATE (\n'
        '    Rhus tox 30C\n'
        '      FORM: Pellet\n'
        '    MIXED Ruta 6C\n'
        '  )\n'
        'LATER\n'
        '  Calendula MT\n'
        '    FREQUENCY: twice daily\n'
        '    FORM: cream\n',
      ).single;
      final steps = p.lines.single.steps;
      expect([for (final r in steps[0].remedies) r.form], ['Liquid', null]);
      // The same How often under each: the step's, as on one line.
      expect(steps[0].frequency, '3D');
      expect(steps[0].remedies.every((r) => r.frequency == null), isTrue);
      expect(
        [for (final r in steps[1].remedies.last.parts) r.form],
        ['Pellets', null],
      );
      expect(steps[2].remedies.single.form, 'Cream');
      expect(steps[2].frequency, 'twice daily');
      final text = writeProtocolText([p]);
      expect(
        text,
        contains(
          'Arnica montana 200C\n  FORM: liquid\n  FREQUENCY: 3D\n'
          'AND Bellis perennis 30C\n  FREQUENCY: 3D\n',
        ),
      );
      expect(text, contains('  Calendula officinalis MT\n    FORM: cream\n'));
      roundTrips(p);
      // With How often of their own, and in a group over lines.
      roundTrips(
        p.copyWith(
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.either,
                  remedies: [
                    thuja.withForm('Liquid').withFrequency('3D'),
                    StepRemedy.group([
                      canth.withForm('Pellets').withFrequency('e2H'),
                      ars.withFrequency('e4H'),
                    ], Taken.together),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    });

    test('a form in the words of a remedy, or a FORM: Aurum cannot place, is '
        'asked about, never guessed', () {
      expect(
        _messages('CONDITION: X\n\nArnica 30C, liquid\n'),
        'Line 3: Put the form on a line of its own, under the remedy: '
        'FORM: liquid.',
      );
      expect(
        _messages('CONDITION: X\n\nArnica 30C, Bryonia 30C\n'),
        contains('not a comma'),
      );
      // Under two remedies on one line: which one?
      expect(
        _messages(
          'CONDITION: X\n\nArnica 30C AND Bryonia 30C\n  FORM: liquid\n',
        ),
        contains('Which remedy is it for?'),
      );
      expect(
        _messages('CONDITION: X\n\nArnica 30C\n  FORM: tincture\n'),
        contains('doesn’t know the form “tincture”'),
      );
      expect(
        _messages('CONDITION: X\n\nArnica 30C\nFORM: liquid\n'),
        contains('Indent FORM: under the remedy'),
      );
      expect(
        _messages(
          'CONDITION: X\n\nArnica 30C\n  FORM: liquid\n  FORM: pellets\n',
        ),
        contains('FORM: is given twice'),
      );
    });

    test('every remedy Aurum knows reads back as itself', () {
      for (final name in remedyCatalog) {
        final r = StepRemedy.read('$name 30C');
        if (!r.isSettled) continue;
        final text = writeProtocolText([
          p([
            ProtocolLine(
              steps: [
                ProtocolStep(remedies: [r, StepRemedy.read('Thuja 30C')]),
              ],
            ),
          ]),
        ]);
        final read = _read(text);
        expect(read.issues, isEmpty, reason: '$name\n${read.issues}');
        expect(
          _only(read.protocols.single).remedies.first.name,
          r.name,
          reason: name,
        );
      }
    });
  });

  group('instructions for AI, and pasting its reply', () {
    test('the instructions name every keyword and carry the template, which '
        'reads cleanly', () {
      for (final keyword in [
        'CONDITION:',
        'AKA:',
        'SOURCE:',
        'REFERENCE:',
        'TAGS:',
        'NOTE:',
        'FREQUENCY:',
        'AND',
        'OR',
        'MIXED',
        'ALTERNATE',
        'IF',
        'LATER',
        'LINE 1',
        '---',
      ]) {
        expect(protocolAiInstructions, contains(keyword), reason: keyword);
      }
      // What the reader requires, and anything the notes leave unclear,
      // the chat asks the user about before writing anything, and never
      // fills in itself; what the instructions settle, it does not ask.
      expect(
        protocolAiInstructions,
        contains(
          '1. What Aurum needs that is missing: the condition each '
          'protocol is for, and for each IF, when it applies',
        ),
      );
      expect(
        protocolAiInstructions,
        contains(
          '2. What you are unsure how to write: anything my notes '
          'could mean more than one way',
        ),
      );
      expect(
        protocolAiInstructions,
        contains(
          'If there is anything to ask, do not convert yet. Ask in one '
          'message: a short numbered list',
        ),
      );
      expect(protocolAiInstructions, contains('Write no code block.'));
      // Learned from converting: "if X fails" before other remedies is
      // the next line; instead is OR; a named kind is its own protocol
      // with a type; several potencies are one remedy.
      expect(
        protocolAiInstructions,
        contains('means those remedies replace X: they are the next LINE'),
      );
      expect(
        protocolAiInstructions,
        contains('is joined to them with OR, and when it applies goes at'),
      );
      expect(protocolAiInstructions, contains('CONDITION: Anemia › Aplastic'));
      expect(protocolAiInstructions, contains('Apis 30C or 200C or 1M'));
      // What stays unclear after the user's answers is flagged, never
      // guessed: the protocol is left out of the import until fixed.
      expect(
        protocolAiInstructions,
        contains(
          'or I leave a question unanswered, never guess: still convert that '
          'protocol as far as my notes go, and add FLAG: as its second line',
        ),
      );
      expect(protocolAiInstructions, isNot(contains('plainest reading')));
      expect(protocolAiInstructions, isNot(contains('Check:')));
      expect(
        protocolAiInstructions,
        contains('Never fill in a missing condition or IF yourself'),
      );
      expect(
        protocolAiInstructions,
        contains('Do not ask about what these instructions settle'),
      );
      expect(
        protocolAiInstructions,
        contains('If you have nothing to ask, convert straight away.'),
      );
      expect(
        protocolAiInstructions,
        contains('If something is still unclear after my answers'),
      );
      expect(
        protocolAiInstructions.indexOf(
          'FIRST, ASK ABOUT WHAT IS MISSING OR UNCLEAR',
        ),
        allOf(
          greaterThan(0),
          lessThan(protocolAiInstructions.indexOf('OUTPUT')),
        ),
      );
      // Numbered items are AND; a group joined another way goes in
      // brackets, and the example of it reads.
      expect(protocolAiInstructions, contains('numbered 1., 2.,'));
      const bracketed =
          '(Hepar sulph 6C ALTERNATE Belladonna 30C)\n'
          '  FREQUENCY: e2H\nAND Thuja 200C\n  FREQUENCY: e3D';
      expect(protocolAiInstructions, contains('needs brackets around it'));
      expect(protocolAiInstructions, contains(bracketed));
      expect(
        protocolAiInstructions,
        contains(
          'every line of joined remedies followed by a line starting with '
          'AND, OR, MIXED or ALTERNATE is in brackets',
        ),
      );
      final grouped = _ok(
        'CONDITION: X\n\n$bracketed\n',
      ).single.lines.single.steps.single;
      expect(grouped.taken, Taken.together);
      expect(grouped.remedies.first.groupTaken, Taken.alternately);
      expect(grouped.remedies.first.frequency, 'e2H');
      expect(grouped.remedies.last.frequency, 'e3D');
      // Remedies listed without a join are AND; only said alternatives
      // are OR; neither, nor plain abbreviations, earns a FLAG:.
      expect(
        protocolAiInstructions,
        contains('without saying how they are taken, join them with AND'),
      );
      expect(
        protocolAiInstructions,
        contains('Use OR only where my notes say or, either or instead'),
      );
      expect(
        protocolAiInstructions,
        contains(
          'Otherwise write abbreviations such as 2D, e3H, eoD, SOS or MT '
          'as they are.',
        ),
      );
      // A key in the notes spells them out; "one dose" is not a DOSE:;
      // tags are lowercase; text after the lines is asked about.
      expect(
        protocolAiInstructions,
        contains('write each frequency spelled out as the key says'),
      );
      expect(
        protocolAiInstructions,
        contains('"one dose" gives no amount, so it stays in FREQUENCY:'),
      );
      expect(protocolAiInstructions, contains('in lowercase'));
      expect(
        protocolAiInstructions,
        contains('go into every LINE, the same in each'),
      );
      // Plain conventions are settled, not asked about.
      expect(
        protocolAiInstructions,
        contains('Ask only where the answer would change what you write'),
      );
      expect(
        protocolAiInstructions,
        contains(
          '1st Line, 2nd Line and 3rd Line are LINE 1, LINE 2 and '
          'LINE 3',
        ),
      );
      expect(
        protocolAiInstructions,
        contains('"In case of" something, before remedies, is IF'),
      );
      expect(
        protocolAiInstructions,
        contains('becomes the remedies in the brackets'),
      );
      expect(
        protocolAiInstructions,
        contains('in brackets only when other remedies are beside it'),
      );
      // Both ways the instructions give read: alone, and beside others.
      final alone = _ok(
        'CONDITION: X\n\nHypericum 200C MIXED Arsenicum album 200C\n',
      ).single.lines.single.steps.single;
      expect(alone.taken, Taken.mixed);
      expect(alone.remedies, hasLength(2));
      final beside = _ok(
        'CONDITION: X\n\n(Hypericum 200C MIXED Arsenicum album 200C) '
        'ALTERNATE Hepar sulph 6C\n',
      ).single.lines.single.steps.single;
      expect(beside.taken, Taken.alternately);
      expect(beside.remedies.first.groupTaken, Taken.mixed);
      expect(
        protocolAiInstructions,
        contains('remedies start at the left edge, never indented under NOTE:'),
      );
      // Favorite is the user's to choose in Aurum, never the chat's.
      expect(protocolAiInstructions, isNot(contains('FAVORITE')));
      expect(protocolAiInstructions, contains(protocolTextTemplate));
      expect(_ok(protocolTextTemplate), hasLength(2));
      // The worked example reads as its notes say.
      expect(protocolAiInstructions, contains(protocolAiExampleNotes));
      expect(protocolAiInstructions, contains(protocolAiExampleOutput));
      final example = _ok(protocolAiExampleOutput).single;
      expect(example.condition, 'Sore throat');
      expect(example.source, 'Dr. Lee');
      expect(example.reference, 'p. 12');
      expect(example.lines, hasLength(2));
      expect(example.lines.first.steps.last.onlyIf, 'glands swollen');
      expect(example.lines.first.note, 'Next line if not better in 2 days.');
    });

    test('a reply in a code block, with words around it, reads as the '
        'protocols inside', () {
      const reply =
          'Here are your protocols:\n\n```text\nCONDITION: Cough\n\n'
          'Drosera rotundifolia 30C\n  FREQUENCY: 3 times a day\n```\n\n'
          'Let me know if you need anything else.';
      final text = unwrapPastedText(reply);
      expect(text, startsWith('CONDITION: Cough'));
      expect(text, isNot(contains('```')));
      expect(text, isNot(contains('Let me know')));
      expect(looksLikeProtocolText(text), isTrue);
      expect(_ok(text).single.condition, 'Cough');
    });

    test('two code blocks are both kept; text with none is left as it is', () {
      const two =
          '```\nCONDITION: Cough\n\nDrosera rotundifolia 30C\n```\n'
          'and\n```\nCONDITION: Fever\n\nBelladonna 30C\n```';
      expect(_ok(unwrapPastedText(two)).map((p) => p.condition), [
        'Cough',
        'Fever',
      ]);
      const plain = 'CONDITION: Cough\n\nDrosera rotundifolia 30C\n';
      expect(unwrapPastedText(plain), plain);
    });
  });

  test('a name ending in a form word is a name, as it always was; a form '
      'after a potency or a comma goes on FORM:', () {
    for (final name in [
      'Calendula cream',
      'Arnica gel',
      'Bioplasma tablets',
      'Rescue Remedy spray',
      'Hypericum oil',
    ]) {
      final read = _read('CONDITION: X\n\n$name\n  FREQUENCY: 2D');
      expect(read.issues, isEmpty, reason: name);
      // Written out and read back, the same.
      final again = _ok(writeProtocolText(read.protocols));
      expect(
        again.single.lines.single.steps.single.remedies.single.written,
        read.protocols.single.lines.single.steps.single.remedies.single.written,
        reason: name,
      );
    }
    expect(
      _ok(
        'CONDITION: X\n\nArnica montana 30C AND (Bellis perennis 30C MIXED '
        'Calendula oil)\n  FREQUENCY: 2D',
      ),
      hasLength(1),
    );
    for (final text in [
      'Arnica montana 30C liquid',
      'Arnica montana, liquid',
    ]) {
      expect(_lines('CONDITION: X\n\n$text'), [3], reason: text);
    }
  });

  test('the same remedy and potency, with a form and without, is on hand '
      'or not once', () {
    final p = _ok(
      'CONDITION: X\n\nArnica montana 30C\n  FORM: liquid\n'
      'LATER after 3 days\n  Arnica montana 30C',
    ).single;
    expect(p.remedies, hasLength(1));
    expect(checkProtocol(p, const []).total, 1);
  });

  group('DOSE:', () {
    test('how much, under its remedy: read, kept, written and read back '
        'the same', () {
      const text =
          'CONDITION: X\n\n'
          'Helleborus niger 30C\n'
          '  FORM: liquid\n'
          '  DOSE: two drops\n'
          '  FREQUENCY: two doses daily\n'
          'LATER after a week\n'
          '  Kali carbonicum 200C\n'
          '    DOSE: one dose\n'
          '    FREQUENCY: 2D\n'
          '  AND Thuja occidentalis 30C\n'
          '    FREQUENCY: 2D\n'
          'IF hemoptysis\n'
          '  Arnica montana 30C\n'
          '    FREQUENCY: 2D\n'
          '  AND (\n'
          '    Kali muriaticum 3X\n'
          '      DOSE: two tablets\n'
          '    MIXED Ferrum phosphoricum 3X\n'
          '      DOSE: two tablets\n'
          '  )\n'
          '    FREQUENCY: two doses daily\n';
      final p = _ok(text).single;
      final steps = p.lines.single.steps;
      final first = steps[0].remedies.single;
      expect(first.dose, 'two drops');
      expect(first.form, 'Liquid');
      expect(steps[0].frequency, 'two doses daily');
      // A dose alone puts remedies over lines; their How often is the
      // step's.
      expect(steps[1].frequency, '2D');
      expect(steps[1].remedies.first.dose, 'one dose');
      expect(steps[1].remedies.last.dose, isNull);
      final group = steps[2].remedies.last;
      expect(group.groupTaken, Taken.mixed);
      expect(
        [for (final x in group.parts) x.dose],
        ['two tablets', 'two tablets'],
      );
      expect(steps[2].frequencyOf(group), 'two doses daily');

      final written = writeProtocolText([p]);
      expect(
        written,
        contains(
          'Helleborus niger 30C\n  FORM: liquid\n  DOSE: two drops\n  FREQUENCY: two doses daily\n',
        ),
      );
      final again = _ok(written).single;
      expect(
        again.lines.single.steps.map((s) => s.toJson()).toString(),
        p.lines.single.steps.map((s) => s.toJson()).toString(),
      );
    });

    test('asked about, never guessed', () {
      expect(
        _read(
          'CONDITION: X\n\nArnica montana 30C AND Bellis perennis 30C\n  DOSE: two drops',
        ).issues.single.message,
        startsWith('Which remedy is it for?'),
      );
      expect(_lines('CONDITION: X\n\nArnica montana 30C\n  DOSE:'), [4]);
      expect(
        _lines('CONDITION: X\n\nArnica montana 30C\n  DOSE: one\n  DOSE: two'),
        [5],
      );
      expect(_lines('CONDITION: X\n\nArnica montana 30C\nDOSE: two drops'), [
        4,
      ]);
      expect(
        _lines(
          'CONDITION: X\n\nArnica montana 30C\nAND (\n  Bryonia alba 30C\n  MIXED Rhus toxicodendron 30C\n)\n  DOSE: two',
        ),
        [8],
      );
    });

    test(
      'not part of the remedy: on hand and its key are the same without',
      () {
        final p = _ok(
          'CONDITION: X\n\nArnica montana 30C\n  DOSE: two drops\n'
          'LATER after 3 days\n  Arnica montana 30C',
        ).single;
        expect(p.remedies, hasLength(1));
        expect(checkProtocol(p, const []).total, 1);
      },
    );
  });

  group('a condition with a type (Cough › Gagging)', () {
    Protocol read(String text) {
      final result = readProtocolText(
        text,
        newId: () => 'x',
        now: DateTime.utc(2026),
      );
      expect(result.issues, isEmpty, reason: '${result.issues}');
      return result.protocols.single;
    }

    test('› or > read as a type, written back with ›, the same again', () {
      final p = read('CONDITION: Cough > Gagging; Colds\n\nDrosera 30C\n');
      expect(p.conditions, ['Cough › Gagging', 'Colds']);
      final text = writeProtocolText([p]);
      expect(text, startsWith('CONDITION: Cough › Gagging; Colds\n'));
      expect(read(text).conditions, p.conditions);
    });

    test('a type with no condition, or a type of a type, is an issue', () {
      for (final bad in ['› Gagging', 'Cough › Dry › Night']) {
        final result = readProtocolText(
          'CONDITION: $bad\n\nDrosera 30C\n',
          newId: () => 'x',
          now: DateTime.utc(2026),
        );
        expect(result.issues, hasLength(1), reason: bad);
        expect(result.protocols, isEmpty, reason: bad);
      }
    });
  });
}
