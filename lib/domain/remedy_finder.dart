import 'potency.dart';
import 'protocol.dart';
import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// Finds the remedies written in a piece of a protocol, strictly.
///
/// The text itself is never changed or split up for showing: this only
/// decides which chips go with it. A remedy is found where a name stands
/// before a potency ("Belladonna 30C SOS if pain"), or where a whole piece
/// is a remedy name ("Arnica" in a Remedy column). Anything Aurum is not
/// sure of is a remedy to confirm (?), never a guess; anything that is not
/// clearly a remedy is left as text.
///
/// [potency] is a potency written separately (a Potency column) for
/// remedies written without one. [numbersAs] is the scale a number alone is
/// read on; null leaves it to confirm. [loose] is for text known to name
/// remedies (a Remedy column): a short piece that could be several
/// remedies ("Calc") counts there; in other text only a name followed by a
/// potency does.
List<StepRemedy> findRemedies(
  String text, {
  Iterable<String> owned = const [],
  PotencyScale? numbersAs = PotencyScale.centesimal,
  String? potency,
  bool loose = false,
}) {
  final found = <StepRemedy>[];
  final keys = <String>{};
  void add(StepRemedy remedy) {
    if (keys.add(remedy.key)) found.add(remedy);
  }

  StepRemedy read(String written) =>
      StepRemedy.read(written, owned: owned, numbersAs: numbersAs);

  for (final piece in splitRemedyPieces(text)) {
    final words = [
      for (final word in piece.split(RegExp(r'\s+')))
        if (_clean(word).isNotEmpty) _clean(word),
    ];
    final potencyAt = [
      for (var i = 0; i < words.length; i++)
        if (_isPotency(words[i]) && !_isAmount(words, i)) i,
    ];

    if (potencyAt.isEmpty) {
      // A piece that is all name: "Arnica", or "Calc" in a Remedy column.
      if (words.isEmpty || words.length > 4) continue;
      final written = [...words, ?potency].join(' ');
      final remedy = read(written);
      if (remedy.isSettled ||
          (loose && words.length <= 2 && _couldBe(remedy, owned))) {
        add(remedy);
      }
      continue;
    }

    var from = 0;
    var i = 0;
    while (i < words.length) {
      if (!potencyAt.contains(i)) {
        i++;
        continue;
      }
      if (i == from) {
        // A potency with no name before it ("2D. Colocynthis 200C", a list
        // number "2. Thuja 200C") is never part of the next name.
        from = ++i;
        continue;
      }
      // The potencies written together: "30C", "30C or 200C", "30/200".
      var end = i + 1;
      while (end + 1 < words.length &&
          words[end].toLowerCase() == 'or' &&
          _isPotency(words[end + 1])) {
        end += 2;
      }
      final potencies = words.sublist(i, end).join(' ');

      // The longest name before it that is plainly a remedy; else, in a
      // remedy column or right before the potency, one to confirm.
      StepRemedy? chosen;
      for (var k = (i - from).clamp(0, 4); k >= 1; k--) {
        final remedy = read([...words.sublist(i - k, i), potencies].join(' '));
        if (remedy.isSettled) {
          chosen = remedy;
          break;
        }
      }
      if (chosen == null && i - from >= 1) {
        final nearest = read('${words[i - 1]} $potencies');
        final tooShort = compactKey(words[i - 1]).length < 3;
        if (!tooShort && _couldBe(nearest, owned)) chosen = nearest;
      }
      if (chosen != null) add(chosen);
      from = end;
      i = end;
    }
  }
  // A remedy written out in a sentence with no potency ("Give Arnica every
  // hour"): only a full name, or the one remedy a name starts with, never
  // shorthand. Any potency will do.
  final named = {for (final r in found) ?r.name};
  for (final name in namesWrittenIn(text)) {
    if (named.add(name)) {
      add(StepRemedy(written: name, name: name));
    }
  }
  return found;
}

/// Remedy names written out in [text], in order: a full name ("Nux
/// vomica"), or the first word of exactly one remedy ("Arnica"). Words that
/// are also everyday words (Iris, China, Opium) and acid names alone
/// ("Phosphoricum") are left out, as are abbreviations.
List<String> namesWrittenIn(String text) {
  final words = [
    for (final w in text.split(RegExp(r'[\s,;:+#()/]+')))
      if (_clean(w).isNotEmpty) _clean(w).toLowerCase(),
  ];
  final result = <String>[];
  var i = 0;
  while (i < words.length) {
    String? name;
    var length = 1;
    for (var k = 4; k >= 1 && name == null; k--) {
      if (i + k > words.length) continue;
      final found = _writtenNames[words.sublist(i, i + k).join(' ')];
      if (found != null) {
        name = found;
        length = k;
      }
    }
    if (name != null && !result.contains(name)) result.add(name);
    i += length;
  }
  return result;
}

/// Everyday words that are also the start of a remedy's name.
const _everydayWords = {
  'alfalfa',
  'aloe',
  'alpha-lipoicum',
  'arum',
  'asparagus',
  'borax',
  'cactus',
  'cartilago',
  'castor',
  'china',
  'coca',
  'coenzyme',
  'cortisone',
  'crocus',
  'embryo',
  'eucalyptus',
  'ficus',
  'formica',
  'geranium',
  'ginkgo',
  'ginseng',
  'iris',
  'lappa',
  'lithium',
  'luffa',
  'magnolia',
  'medusa',
  'opium',
  'paris',
  'petroleum',
  'placenta',
  'radium',
  'salix',
  'senna',
  'tilia',
  'uranium',
  'vinca',
  'yucca',
};

final Map<String, String> _writtenNames = () {
  final firstWords = <String, List<String>>{};
  for (final name in remedyCatalog) {
    firstWords
        .putIfAbsent(name.split(' ').first.toLowerCase(), () => [])
        .add(name);
  }
  bool plain(String word) =>
      word.length >= 4 &&
      !_everydayWords.contains(word) &&
      !word.endsWith('icum');
  return {
    for (final e in firstWords.entries)
      if (e.value.length == 1 && plain(e.key)) e.key: e.value.single,
    for (final name in remedyCatalog)
      if (name.contains(' ') || plain(name.toLowerCase()))
        name.toLowerCase(): name,
  };
}();

/// Splits text into the pieces that may each name one remedy: at "+", "#"
/// (alternate, in many sources), ";", new lines, and words that join
/// remedies ("and", "then", "alternately").
/// A comma splits only where a name follows it, so "Arnica 30C, 200C" stays
/// one piece.
List<String> splitRemedyPieces(String text) {
  final rough = text
      .split(
        RegExp(
          r'\s*(?:\+|#|;|\n|\band\b|\bthen\b|\bwith\b|⇄|<->|'
          r'\balternately\b|\balternating\b|\balternate\b|\balt\.?(?=\s))\s*',
          caseSensitive: false,
        ),
      )
      .map(tidy)
      .where((p) => p.isNotEmpty);
  final result = <String>[];
  for (final part in rough) {
    final commaParts = part.split(',').map(tidy).where((p) => p.isNotEmpty);
    for (final piece in commaParts) {
      final words = piece.split(RegExp(r'\s+'));
      final potencyOnly =
          words.every(
            (w) => _isPotency(_clean(w)) || w.toLowerCase() == 'or',
          ) &&
          // "Thuja 30, 2D": 2D is twice daily, not a second potency.
          !words.any((w) => _timesADay.hasMatch(_clean(w)));
      if (potencyOnly && result.isNotEmpty) {
        result[result.length - 1] = '${result.last} or $piece';
      } else {
        result.add(piece);
      }
    }
  }
  return result;
}

/// The places in [text] where each of [remedies] was written, for marking
/// them: start and end offsets, in order, not overlapping.
List<(int, int)> remedySpans(String text, Iterable<StepRemedy> remedies) {
  final lower = text.toLowerCase();
  final spans = <(int, int)>[];
  for (final remedy in remedies) {
    // The name as written, without the potency: what the eye looks for.
    final name = remedy.writtenName.toLowerCase();
    if (name.isEmpty) continue;
    var at = lower.indexOf(name);
    while (at >= 0) {
      final end = at + name.length;
      final clash = spans.any((s) => at < s.$2 && end > s.$1);
      final wordStart = at == 0 || !_letter(lower[at - 1]);
      final wordEnd = end == lower.length || !_letter(lower[end]);
      if (!clash && wordStart && wordEnd) {
        spans.add((at, end));
        break;
      }
      at = lower.indexOf(name, at + 1);
    }
  }
  return spans..sort((a, b) => a.$1.compareTo(b.$1));
}

bool _letter(String c) => RegExp('[a-z]').hasMatch(c);

/// A word without the punctuation around it: "(30C)," → "30C".
String _clean(String word) =>
    word.replaceAll(RegExp(r'^[\s"“”‘’(\[{.:,]+|[\s"“”‘’)\]}.:,!?]+$'), '');

/// "2D", "3D": how many times a day, as Banerji protocols write it after
/// the potency ("Thuja 30, 2D").
final _timesADay = RegExp(r'^\d{1,2}D$', caseSensitive: false);

/// Measures a number can come before: "19 teaspoons" is an amount.
const _measures = {
  'teaspoon',
  'teaspoons',
  'tsp',
  'tablespoon',
  'tablespoons',
  'tbsp',
  'drop',
  'drops',
  'ml',
  'cc',
  'oz',
  'cup',
  'cups',
  'glass',
  'glasses',
  'pellet',
  'pellets',
  'pill',
  'pills',
  'tablet',
  'tablets',
  'pilules',
  'granules',
  'globules',
  'doses',
  'dose',
  'times',
  'minutes',
  'mins',
  'min',
  'hours',
  'hrs',
  'hour',
  'days',
  'day',
  'weeks',
  'week',
  'months',
  'parts',
  'part',
  'g',
  'mg',
  'grams',
  'liters',
  'litres',
  'l',
};

/// Whether the number at [i] is an amount, not a potency: written after
/// "to" ("Calendula to 19 teaspoons", "1:20") or before a measure.
bool _isAmount(List<String> words, int i) {
  if (!RegExp(r'^\d+$').hasMatch(words[i])) return false;
  if (i > 0 &&
      const {'to', 'of', 'in', 'x'}.contains(words[i - 1].toLowerCase())) {
    return true;
  }
  return i + 1 < words.length && _measures.contains(words[i + 1].toLowerCase());
}

bool _isPotency(String word) =>
    word.isNotEmpty &&
    word
        .split('/')
        .where((p) => p.isNotEmpty)
        .every(
          (p) =>
              Potency.tryParse(p) != null ||
              (RegExp(r'^\d{1,4}$').hasMatch(p) && int.parse(p) > 0),
        );

/// Whether an unsettled [remedy] is at least a likely remedy: one with
/// names to choose from.
bool _couldBe(StepRemedy remedy, Iterable<String> owned) =>
    remedy.choices(owned: owned).isNotEmpty;
