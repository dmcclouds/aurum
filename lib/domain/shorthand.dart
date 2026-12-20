import 'potency.dart';
import 'protocol.dart';

/// Protocol shorthand Aurum can spell out, as homeopaths write it (the
/// Academy of Practical Homeopathy's symbols, and the common Latin ones):
/// 2D, e3H, eoD, VMB, SOS, < and >. Only these are spelled out; anything
/// else is shown as written, never guessed.
class Shorthand {
  const Shorthand(this.written, this.meaning);

  /// As it was written: "2D", "e3H".
  final String written;

  /// In plain words: "twice a day (morning and evening)".
  final String meaning;

  @override
  bool operator ==(Object other) =>
      other is Shorthand && other.written == written;

  @override
  int get hashCode => written.hashCode;
}

String _times(int n) => switch (n) {
  1 => 'once a day',
  2 => 'twice a day (morning and evening)',
  _ => '$n times a day',
};

String _every(int? n, String unit) => n == null || n == 1
    ? 'every $unit'
    : 'every $n ${unit}s';

/// The plain words for one written word, or null when it is not
/// shorthand Aurum knows.
String? _meaningOf(String word) {
  // Symbols, as written in notes and conditions: "< cold", "> rest".
  switch (word) {
    case '<':
      return 'worse, or worse from';
    case '>':
      return 'better, or better from';
    case '#':
      return 'alternating with';
    case 'VMB':
      return 'very much better';
    case 'SOS':
      return 'as needed, in an acute situation';
  }
  final lower = word.toLowerCase();
  switch (lower) {
    case 'mw':
      return 'mixed with';
    case 'prn':
      return 'as needed';
    case 'eod':
      return 'every other day';
    case 'bid':
      return 'twice a day';
    case 'tid' || 'tds':
      return '3 times a day';
    case 'qid' || 'qds':
      return '4 times a day';
    case 'qh':
      return 'every hour';
  }
  // 1D to 12D: times a day.
  if (RegExp(r'^(\d{1,2})d$').firstMatch(lower) case final m?) {
    final n = int.parse(m[1]!);
    if (n >= 1 && n <= 12) return _times(n);
  }
  // eH, e3H, e15min, eD, e3D, eW, e2W; q4h, q15min.
  if (RegExp(r'^[eq](\d{0,3})(mins?|m|h|d|w)$').firstMatch(lower)
      case final m?) {
    final n = m[1]!.isEmpty ? null : int.parse(m[1]!);
    if (n == 0) return null;
    // q is the Latin form, used with hours and minutes only.
    if (lower.startsWith('q') && !(m[2]!.startsWith('m') || m[2] == 'h')) {
      return null;
    }
    return switch (m[2]!) {
      'h' => _every(n, 'hour'),
      'd' => _every(n, 'day'),
      'w' => _every(n, 'week'),
      _ => _every(n, 'minute'),
    };
  }
  return null;
}

final _word = RegExp(r'[^\s,;:()]+');

/// Each word of [text] with where it is, a < or > written against the
/// word after it ("<cold") taken apart.
Iterable<(int, String)> _words(String text) sync* {
  for (final m in _word.allMatches(text)) {
    var word = m[0]!;
    var start = m.start;
    if (word.length > 1 && (word.startsWith('<') || word.startsWith('>'))) {
      yield (start, word[0]);
      word = word.substring(1);
      start += 1;
    }
    // A full stop after it is the sentence's.
    if (word.length > 1 && word.endsWith('.')) {
      word = word.substring(0, word.length - 1);
    }
    yield (start, word);
  }
}

/// The shorthand in [text] Aurum knows, each once, in order.
List<Shorthand> shorthandIn(String text) => {
  for (final (_, word) in _words(text))
    if (_meaningOf(word) case final meaning?) Shorthand(word, meaning),
}.toList();

/// [text] with each shorthand Aurum knows in plain words: "e3H until VMB"
/// reads "every 3 hours until very much better". Unchanged when it has
/// none.
String spellOut(String text) {
  final out = StringBuffer();
  var at = 0;
  for (final (start, word) in _words(text)) {
    final meaning = _meaningOf(word);
    if (meaning == null) continue;
    out
      ..write(text.substring(at, start))
      ..write(meaning);
    at = start + word.length;
  }
  out.write(text.substring(at));
  return out.toString();
}

const _units = {
  'ml', 'mg', 'g', 'oz', 'cc', 'l', //
  'm', 'min', 'mins', 'hr', 'hrs', 'h', 'sec', 'secs', //
  'am', 'pm', 'st', 'nd', 'rd', 'th', 'x',
};

// (A lone "+" is left as written: "2D + 10 drops" is not a join.)

/// Words in [text] that look like shorthand ("BP", "q4x", "2xd") but are
/// not shorthand Aurum knows, potencies or amounts: shown as written.
List<String> unknownShorthandIn(String text) {
  final found = <String>[];
  for (final (_, word) in _words(text)) {
    if (_meaningOf(word) != null || found.contains(word)) continue;
    if (Potency.tryParse(word) != null) continue;
    final mixed = RegExp(r'^([a-zA-Z]*)(\d+)([a-zA-Z]+)$').firstMatch(word);
    final caps = RegExp(r'^[A-Z]{2,5}$').hasMatch(word);
    if (mixed != null) {
      // An amount ("10ml", "15min", "3rd", "2x"): a number and a unit.
      if (mixed[1]!.isEmpty && _units.contains(mixed[3]!.toLowerCase())) {
        continue;
      }
      found.add(word);
    } else if (caps && !_units.contains(word.toLowerCase())) {
      found.add(word);
    }
  }
  return found;
}

/// How the remedies of a step are taken, as the start of a sentence; null
/// when the source did not say. [count] is how many there are.
String? takenSentence(Taken taken, int count) => switch (taken) {
  Taken.together => 'Each one separately',
  Taken.mixed => 'Mixed in one dose, or taken at the same time',
  Taken.alternately =>
    count == 2
        ? 'One, then the other at the next dose, in turn'
        : 'One at each dose, in turn',
  Taken.either => count == 2 ? 'Either one will do' : 'Any one will do',
  Taken.unstated => null,
};

/// What each way of taking remedies means, as the joins between them say
/// it: the protocol page and the editor explain them in the same words.
const takenMeanings = [
  (Taken.together, 'And', 'Take each one, separately.'),
  (
    Taken.alternately,
    'Alternate',
    'Take one, then the other at the next dose, in turn.',
  ),
  (
    Taken.mixed,
    'Mixed',
    'Take them together: mixed in one dose, or at the same time.',
  ),
  (Taken.either, 'Or', 'Any one of them will do.'),
];

/// The shorthand Aurum knows anywhere in [protocol]: how often, If and
/// Later, and the notes. Each once, in the order read.
List<Shorthand> shorthandInProtocol(Protocol protocol) {
  final texts = <String>[
    for (final line in protocol.lines) ...[
      ?line.note,
      for (final step in line.steps) ...[
        ?step.frequency,
        ?step.onlyIf,
        ?step.after,
        for (final remedy in step.remedies) ...[
          ?remedy.frequency,
          for (final part in remedy.parts) ?part.frequency,
        ],
      ],
    ],
    ?protocol.notes,
  ];
  return {for (final text in texts) ...shorthandIn(text)}.toList();
}
