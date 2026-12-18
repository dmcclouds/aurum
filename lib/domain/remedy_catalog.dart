import 'package:veralume_domain/domain/observation/name_catalog.dart';

import 'combination_directory.dart';
import 'remedy_names.dart';
import 'text_normalize.dart';

/// The remedy names Aurum knows: for suggestions while typing, quick entry
/// and reading labels.
///
/// A spelling aid, never a recommendation and never a restriction: a name
/// that is not here is typed and saved exactly as written. There is nothing
/// here about what a remedy is for, by design.
///
/// VeraLume's [remedyNameCatalog] plus Aurum's longer dispensary list
/// ([remedyNameData]), so both apps spell every shared remedy identically
/// (which is what lets VeraLume match an owned remedy later).
final List<String> remedyCatalog = List.unmodifiable(
  ({...remedyNameCatalog, ..._parsed.names}.toList()..sort()),
);

/// Standard repertory abbreviations, keyed by [compactKey], each resolving to
/// one full name in [remedyCatalog].
///
/// Abbreviations are shortcuts only: what is stored is always the full name,
/// so "Arn." and "Arnica montana" can never become two remedies.
final Map<String, String> remedyAbbreviations = Map.unmodifiable(
  _parsed.abbreviations,
);

/// Other names a remedy is sold under ("Natrium chloratum", "Silica"),
/// keyed by [compactKey], each resolving to its name in [remedyCatalog].
final Map<String, String> remedyOtherNames = Map.unmodifiable(_parsed.others);

/// The standard abbreviation of a remedy in [remedyCatalog], as written in
/// a repertory: "Arn.", "Nat-m.". Null for a name with none (and for
/// anything that is not a single remedy's name), which is then shown in
/// full.
String? remedyShortForm(String name) {
  final short = _parsed.shortForms[name];
  if (short == null) return null;
  return '${short[0].toUpperCase()}${short.substring(1)}.';
}

final _parsed = _parse(remedyNameData);

({
  List<String> names,
  Map<String, String> abbreviations,
  Map<String, String> others,
  Map<String, String> shortForms,
})
_parse(String data) {
  final names = <String>[];
  final abbreviations = <String, String>{};
  final others = <String, String>{};
  final shortForms = <String, String>{};
  for (final line in data.split('\n')) {
    final parts = line.split('|').map((part) => part.trim()).toList();
    if (parts.length != 3 || parts[0].isEmpty) continue;
    final name = parts[0];
    names.add(name);
    final first = parts[1].split(',').first.trim();
    if (first.isNotEmpty) shortForms[name] = first;
    for (final short in parts[1].split(',')) {
      final key = compactKey(short);
      if (key.isNotEmpty) abbreviations[key] = name;
    }
    for (final other in parts[2].split(';')) {
      final key = compactKey(other);
      if (key.isNotEmpty) others[key] = name;
    }
  }
  return (
    names: names,
    abbreviations: abbreviations,
    others: others,
    shortForms: shortForms,
  );
}

/// Makers whose names the app recognises on labels and in quick entry.
/// Makers the user types themselves are learned from their own inventory.
const knownMakers = <String>[
  'A. Vogel',
  'Ainsworths',
  'Arcana',
  "Bakson's",
  'Bjain',
  'Boericke & Tafel',
  'Boiron',
  'Brauer',
  'Deseret Biologicals',
  'DHU',
  'Dolisos',
  'Dr. Reckeweg',
  'Guna',
  'Gudjons',
  'Hahnemann Laboratories',
  'Hapdco',
  'Haslab',
  'Heel',
  'Helios',
  'Hevert',
  'Homeocan',
  'Homeolab',
  "Hyland's",
  'King Bio',
  'Lehning',
  'Liddell',
  "Lord's",
  'Luyties',
  'Martin & Pleasance',
  'Medisynth',
  'Natural Health Supply',
  "Neal's Yard Remedies",
  'Nelsons',
  'Newton Homeopathics',
  'OHM Pharma',
  'Pekana',
  'Rubimed',
  'Rxhomeo',
  'SBL',
  'Schwabe',
  'Seroyal',
  'Similasan',
  'Spagyros',
  'Staufen',
  'Unda',
  'Washington Homeopathic Products',
  'Weleda',
  'Wheezal',
];

/// Ranks [candidates] (catalog names plus the user's own) against [query].
///
/// Order: an exact abbreviation, a name starting with the query, every query
/// word starting a word of the name in order ("nux vom"), an abbreviation
/// starting with the query ("nat" offers every Natrum), then anything
/// containing it. [preferred] names (ones the user already owns) win ties.
///
/// Single remedies come before combination products, whatever they score:
/// "arni" offers Arnica montana before Arnicare. A combination is one Aurum
/// knows by name, or one of [combinations] (the user's own).
List<String> searchRemedyNames(
  String query, {
  Iterable<String> extraNames = const [],
  Set<String> preferred = const {},
  Set<String> combinations = const {},
  int limit = 12,
}) {
  final key = compactKey(query);
  if (key.isEmpty) return const [];
  final queryWords = wordsOf(query);

  final names = <String>{...remedyCatalog, ...extraNames};
  final scored = <String, int>{};

  void offer(String name, int score) {
    final boosted = preferred.contains(name) ? score + 5 : score;
    final current = scored[name];
    if (current == null || boosted > current) scored[name] = boosted;
  }

  final exact = remedyAbbreviations[key];
  if (exact != null) offer(exact, 100);

  // Another name for a remedy finds it under its own name: "natrium chl"
  // offers Natrum muriaticum.
  for (final entry in remedyOtherNames.entries) {
    if (entry.key == key) {
      offer(entry.value, 95);
    } else if (entry.key.startsWith(key)) {
      offer(entry.value, 70);
    }
  }

  for (final entry in remedyAbbreviations.entries) {
    if (entry.key != key && entry.key.startsWith(key)) offer(entry.value, 60);
  }

  for (final name in names) {
    final nameKey = compactKey(name);
    if (nameKey.startsWith(key)) {
      offer(name, 90);
    } else if (_wordsPrefixInOrder(queryWords, wordsOf(name))) {
      offer(name, 80);
    } else if (nameKey.contains(key)) {
      offer(name, 40);
    }
  }

  final combination = {
    for (final name in scored.keys)
      name:
          combinations.contains(name) || knownCombinationWritten(name) != null,
  };
  final ranked = scored.entries.toList()
    ..sort((a, b) {
      final byKind = (combination[a.key]! ? 1 : 0).compareTo(
        combination[b.key]! ? 1 : 0,
      );
      if (byKind != 0) return byKind;
      final byScore = b.value.compareTo(a.value);
      return byScore != 0 ? byScore : a.key.compareTo(b.key);
    });
  return ranked.take(limit).map((entry) => entry.key).toList();
}

bool _wordsPrefixInOrder(List<String> queryWords, List<String> nameWords) {
  if (queryWords.isEmpty) return false;
  var index = 0;
  for (final word in nameWords) {
    if (index < queryWords.length && word.startsWith(queryWords[index])) {
      index++;
    }
  }
  return index == queryWords.length;
}

/// Finds the maker [token] most plausibly refers to, from [makers], by a
/// prefix of at least three letters ("boi" for Boiron).
String? matchMaker(String token, Iterable<String> makers) {
  final key = compactKey(token);
  if (key.length < 3) return null;
  final matches = makers
      .where((maker) => compactKey(maker).startsWith(key))
      .toList();
  if (matches.length != 1) {
    final exact = matches.where((maker) => compactKey(maker) == key);
    return exact.isEmpty ? null : exact.first;
  }
  return matches.single;
}
