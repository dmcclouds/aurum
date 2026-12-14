import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// What one line of label text says about the remedy.
class RemedyLineMatch {
  const RemedyLineMatch.clear(String this.name, this.read) : choices = const [];

  const RemedyLineMatch.unclear(this.choices, this.read) : name = null;

  /// The remedy, when the line names exactly one.
  final String? name;

  /// The remedies the line could mean, best first, when it names no one
  /// remedy for certain ("Calcarea" alone).
  final List<String> choices;

  /// The words on the line that matched, as printed.
  final String read;

  bool get isClear => name != null;
}

/// Reads [line] for a remedy name in any of the forms labels use:
///
/// - the full name ("Natrum muriaticum") or another name for it ("Natrium
///   chloratum", "Silica"),
/// - shorthand made of the start of each word ("Nat mur", "Rhus tox"),
/// - a repertory abbreviation ("Nat-m.", "Arn."), only when it stands alone
///   on the line with at most a potency, because short abbreviations are
///   also ordinary words ("Form", "Tab"),
/// - the start of a name ("Calcarea"), which is unclear when several names
///   share it.
///
/// [owned] are names the user already has; they count as full names and
/// come first among choices. Returns null when the line names no remedy.
RemedyLineMatch? matchRemedyLine(
  String line, {
  Iterable<String> owned = const [],
}) {
  final printed = line
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  final words = wordsOf(line);
  if (words.isEmpty) return null;
  final ownedSet = owned.toSet();
  final names = <String>{...remedyCatalog, ...ownedSet};

  // 1. A full name, or another name, as whole words. The longest wins, so
  //    "Calcarea phosphorica" beats a shorter name inside it.
  String? best;
  var bestLength = 0;
  void consider(String phrase, String name) {
    final phraseWords = wordsOf(phrase);
    if (phraseWords.isEmpty || !_containsRun(words, phraseWords)) return;
    final length = phraseWords.join().length;
    if (phraseWords.length == 1 && length < 4) return;
    if (length > bestLength) {
      best = name;
      bestLength = length;
    }
  }

  for (final name in names) {
    consider(name, name);
  }
  // Other names are stored as compact keys, so "Natrium chloratum" is
  // matched as consecutive words that join to the key.
  for (final entry in remedyOtherNames.entries) {
    if (entry.key.length > bestLength &&
        entry.key.length >= 4 &&
        _containsCompactRun(words, entry.key)) {
      best = entry.value;
      bestLength = entry.key.length;
    }
  }
  if (best != null) return RemedyLineMatch.clear(best!, _readText(line));

  // 2. Shorthand: each word of a multi-word name started, in order, by a
  //    word of at least three letters ("Nat mur").
  final shorthand = [
    for (final name in names)
      if (_isShorthand(wordsOf(name), words)) name,
  ];
  if (shorthand.length == 1) {
    return RemedyLineMatch.clear(shorthand.single, _readText(line));
  }
  if (shorthand.length > 1) {
    return RemedyLineMatch.unclear(
      _ordered(shorthand, ownedSet),
      _readText(line),
    );
  }

  // 3. A repertory abbreviation standing alone, with at most a potency.
  final nonPotency = printed.where((word) => !_looksLikePotency(word)).toList();
  if (nonPotency.isNotEmpty && nonPotency.length <= 2) {
    final key = compactKey(nonPotency.join());
    final abbreviated = remedyAbbreviations[key];
    if (abbreviated != null && key.length >= 3) {
      return RemedyLineMatch.clear(abbreviated, nonPotency.join(' '));
    }
  }

  // 4. The start of a name, on a short line (a name, not a sentence): a
  //    whole first word ("Kali") or at least five letters of one
  //    ("Calcar"), since shorter starts are often ordinary words ("Form").
  if (nonPotency.length > 3) return null;
  for (final word in words) {
    if (word.length < 4 || RegExp(r'^\d').hasMatch(word)) continue;
    final starting = [
      for (final name in names)
        if (_startsFirstWord(wordsOf(name).first, word)) name,
    ];
    if (starting.length == 1) {
      return RemedyLineMatch.clear(starting.single, _printedWord(line, word));
    }
    if (starting.length > 1) {
      return RemedyLineMatch.unclear(
        _ordered(starting, ownedSet),
        _printedWord(line, word),
      );
    }
  }
  return null;
}

/// Names the user already owns first, then alphabetical.
List<String> _ordered(List<String> names, Set<String> owned) {
  final sorted = [...names]
    ..sort((a, b) {
      final byOwned = (owned.contains(b) ? 1 : 0) - (owned.contains(a) ? 1 : 0);
      return byOwned != 0 ? byOwned : a.compareTo(b);
    });
  return sorted;
}

bool _startsFirstWord(String first, String word) =>
    first == word || (word.length >= 5 && first.startsWith(word));

bool _containsRun(List<String> words, List<String> run) {
  for (var start = 0; start + run.length <= words.length; start++) {
    var matches = true;
    for (var i = 0; i < run.length; i++) {
      if (words[start + i] != run[i]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

/// True when consecutive [words] joined equal [key] exactly.
bool _containsCompactRun(List<String> words, String key) {
  for (var start = 0; start < words.length; start++) {
    var joined = '';
    for (var end = start; end < words.length; end++) {
      joined += words[end];
      if (joined == key) return true;
      if (joined.length >= key.length) break;
    }
  }
  return false;
}

bool _isShorthand(List<String> nameWords, List<String> lineWords) {
  if (nameWords.length < 2) return false;
  for (var start = 0; start + nameWords.length <= lineWords.length; start++) {
    var matches = true;
    for (var i = 0; i < nameWords.length; i++) {
      final word = lineWords[start + i];
      if (word.length < 3 || !nameWords[i].startsWith(word)) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

bool _looksLikePotency(String word) => RegExp(
  r'^(\d{1,6}\s?(CH|CK|DH|C|X|D|K|M)|(LM|Q)\s?\d{1,4}|CM|MM)$',
  caseSensitive: false,
).hasMatch(word.replaceAll(RegExp(r'[^A-Za-z0-9]'), ''));

/// The line without its potency, as printed, for showing the user what was
/// read.
String _readText(String line) => line
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty && !_looksLikePotency(word))
    .join(' ');

String _printedWord(String line, String word) => line
    .split(RegExp(r'\s+'))
    .firstWhere((printed) => compactKey(printed) == word, orElse: () => word)
    .replaceAll(RegExp(r'[^A-Za-z0-9\-]'), '');
