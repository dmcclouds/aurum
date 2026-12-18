import 'dart:math' as math;

import 'package:veralume_domain/domain/observation/name_catalog.dart';

import 'remedy_catalog.dart';
import 'remedy_names.dart';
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
  String? bestWord; // set when the match was one word on its own
  var bestLength = 0;
  void consider(String phrase, String name) {
    final phraseWords = wordsOf(phrase);
    if (phraseWords.isEmpty || !_containsRun(words, phraseWords)) return;
    final length = phraseWords.join().length;
    if (phraseWords.length == 1 && length < 4) return;
    if (length > bestLength) {
      best = name;
      bestWord = phraseWords.length == 1 ? phraseWords.single : null;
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
      bestWord = words.contains(entry.key) ? entry.key : null;
      bestLength = entry.key.length;
    }
  }
  if (best != null) {
    // A family name on its own ("Arsenicum", "Mercurius") is what labels
    // print for the commonest of the family, but it could be any of them,
    // so ask. A remedy whose whole name is that word ("Sulphur") is clear.
    final word = bestWord;
    if (word != null && wordsOf(best!).length > 1) {
      final family = _family(names, word);
      // The rest of the line may finish the name: "Cuprum met" is Cuprum
      // metallicum, "Aurum mur nat" Aurum muriaticum natronatum.
      final finished = _finishedBy(family, words);
      if (finished != null) {
        return RemedyLineMatch.clear(finished, _readText(line));
      }
      if (family.length > 1) {
        return RemedyLineMatch.unclear(
          _ordered(family, ownedSet, likeliest: best),
          _printedWord(line, word),
        );
      }
    }
    return RemedyLineMatch.clear(best!, _readText(line));
  }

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
      final read = nonPotency.join(' ');
      // "Nat-m" names one remedy; a bare "Calc" or "Ars" starts a family.
      if (wordsOf(read).length == 1) {
        final family = [
          for (final name in names)
            if (wordsOf(name).first.startsWith(key)) name,
        ];
        if (family.length > 1) {
          return RemedyLineMatch.unclear(
            _ordered(family, ownedSet, likeliest: abbreviated),
            read,
          );
        }
      }
      return RemedyLineMatch.clear(abbreviated, read);
    }
  }

  // 4. The start of a name, on a short line (a name, not a sentence): a
  //    whole first word ("Kali", "Nux") or at least five letters of one
  //    ("Calcar"), since shorter starts are often ordinary words ("Form").
  if (nonPotency.length > 3) return null;

  // A close spelling of a whole name beats a family guess: "Nux vomlca" is
  // Nux vomica, not "some Nux".
  final close = _closeSpelling(words, ownedSet, _readText(line));
  if (close != null && close.isClear) return close;

  for (final word in words) {
    if (word.length < 3 || RegExp(r'^\d').hasMatch(word)) continue;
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

  // 5. A close spelling, for letters the camera misread ("Amica" for
  //    Arnica). One near name is filled in (above); several, or one that
  //    needs two changes, are offered to choose from.
  return close;
}

/// Folds letters the camera confuses ("rn" and "m", "l" and "i", "0" and
/// "o") so they count as the same.
String _foldOcr(String compact) => compact
    .replaceAll('rn', 'm')
    .replaceAll('vv', 'w')
    .replaceAll('cl', 'd')
    .replaceAll(RegExp('[l1]'), 'i')
    .replaceAll('0', 'o')
    .replaceAll('5', 's');

/// Edit distance with swapped neighbours counting as one change, stopping
/// early once it passes [limit].
int _distance(String a, String b, int limit) {
  if ((a.length - b.length).abs() > limit) return limit + 1;
  var before = List<int>.generate(b.length + 1, (i) => i);
  var previous = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    var best = current[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var value = [
        before[j] + 1,
        current[j - 1] + 1,
        before[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1] &&
          previous[j - 2] + 1 < value) {
        value = previous[j - 2] + 1;
      }
      current[j] = value;
      if (value < best) best = value;
    }
    if (best > limit) return limit + 1;
    previous = before;
    before = current;
  }
  return before[b.length];
}

/// Changes allowed for a name of [length] letters: none under five, where
/// a near miss is usually another word.
int _allowedChanges(int length) => length < 5 ? 0 : (length < 9 ? 1 : 2);

RemedyLineMatch? _closeSpelling(
  List<String> words,
  Set<String> owned,
  String read,
) {
  final letters = words.where((w) => !RegExp(r'^\d').hasMatch(w)).toList();
  if (letters.isEmpty || letters.length > 4) return null;

  final distances = <String, int>{};
  void consider(String phrase, String name) {
    final target = _foldOcr(compactKey(phrase));
    final allowed = _allowedChanges(target.length);
    if (allowed == 0) return;
    final span = wordsOf(phrase).length;
    for (var start = 0; start + span <= letters.length; start++) {
      final seen = _foldOcr(letters.sublist(start, start + span).join());
      // Camera misreads rarely change the first letter, and allowing it
      // would match unrelated words.
      if (seen.isEmpty || seen[0] != target[0]) continue;
      final distance = _distance(seen, target, allowed);
      if (distance <= allowed && distance < (distances[name] ?? allowed + 1)) {
        distances[name] = distance;
      }
    }
  }

  for (final name in {...remedyCatalog, ...owned}) {
    consider(name, name);
  }
  for (final entry in remedyOtherNames.entries) {
    // Other names are stored compact; a one-word phrase is all that can be
    // compared word for word.
    consider(entry.key, entry.value);
  }
  if (distances.isEmpty) return null;

  final closest = distances.values.reduce((a, b) => a < b ? a : b);
  final nearest = [
    for (final entry in distances.entries)
      if (entry.value == closest) entry.key,
  ];
  if (nearest.length == 1 && closest <= 1) {
    return RemedyLineMatch.clear(nearest.single, read);
  }
  // Closest first; among equals, ones the user owns, then A to Z.
  final ranked = distances.keys.toList()
    ..sort((a, b) {
      final byDistance = distances[a]!.compareTo(distances[b]!);
      if (byDistance != 0) return byDistance;
      final byOwned = (owned.contains(b) ? 1 : 0) - (owned.contains(a) ? 1 : 0);
      return byOwned != 0 ? byOwned : a.compareTo(b);
    });
  return RemedyLineMatch.unclear(ranked.take(6).toList(), read);
}

/// Every remedy whose first word is [word] ("Arsenicum album", "Arsenicum
/// iodatum", ...).
List<String> _family(Iterable<String> names, String word) => [
  for (final name in names)
    if (wordsOf(name).first == word) name,
];

/// Most likely first: names the user already owns, then the commonest of
/// the family ([commonestInFamily]), then [likeliest] (what the printed form
/// conventionally means), then remedies VeraLume lists (the common ones),
/// then alphabetical.
List<String> _ordered(
  List<String> names,
  Set<String> owned, {
  String? likeliest,
}) {
  int rank(String name) {
    if (owned.contains(name)) return 0;
    if (commonestInFamily[wordsOf(name).first] == name) return 1;
    if (name == likeliest) return 2;
    if (_common.contains(name)) return 3;
    return 4;
  }

  return [...names]..sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : a.compareTo(b);
  });
}

final _common = remedyNameCatalog.toSet();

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

/// The one name of [family] that [lineWords] write out in shorthand, the
/// one with the most words when several do ("Aurum mur nat" is Aurum
/// muriaticum natronatum, not Aurum muriaticum); null when none does, or
/// two equally.
String? _finishedBy(List<String> family, List<String> lineWords) {
  final written = [
    for (final name in family)
      if (_isShorthand(wordsOf(name), lineWords)) name,
  ];
  if (written.isEmpty) return null;
  final most = written.map((n) => wordsOf(n).length).reduce(math.max);
  final longest = [
    for (final n in written)
      if (wordsOf(n).length == most) n,
  ];
  return longest.length == 1 ? longest.single : null;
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
