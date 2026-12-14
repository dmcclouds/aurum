import 'package:collection/collection.dart';

import 'combination_directory.dart';
import 'potency.dart';
import 'product.dart';
import 'product_draft.dart';
import 'remedy_catalog.dart';
import 'remedy_matcher.dart';
import 'text_normalize.dart';

/// Turns the text recognised on a label photo into a draft.
///
/// Works from text alone, on the device: no image or text leaves the phone.
/// Lines naming a lot, expiry or code are ignored, because "LOT C123" or
/// "EXP 12 26" would otherwise read as potencies. Anything it cannot
/// identify is left blank for the user rather than guessed; a name that
/// could be several remedies comes back as [ProductDraft.nameChoices].
ProductDraft readLabel(
  String recognizedText, {
  Iterable<String> makers = knownMakers,
  Iterable<String> ownedNames = const [],
}) {
  final lines = recognizedText
      .split(RegExp(r'[\r\n]+'))
      .map(tidy)
      .where((line) => line.isNotEmpty && !_isCodeLine(line))
      .map(fixPotencyMisreads)
      .toList();
  final fullText = lines.join(' ');

  final (remedies, unclear) = _findRemedies(lines, ownedNames);
  final potencies = _findPotencies(fullText);
  final maker = _findMaker(fullText, makers);
  final (amount, unit) = _findSize(fullText);
  final form = _findForm(fullText);

  // A known combination by its name (ColdCalm, Traumeel): its remedies
  // come from the directory, so the front label alone is enough.
  final known = knownCombinationOnLabel(lines);
  if (known != null) {
    return ProductDraft(
      kind: ProductKind.combination,
      name: known.name,
      ingredients: known.parsedIngredients,
      maker: known.maker,
      form: form ?? known.form,
      sizeAmount: amount,
      sizeUnit: unit,
      source: DraftSource.label,
    );
  }

  if (remedies.length >= 2) {
    // A label naming several remedies is a combination. Pair each remedy
    // with the potency printed after it on its own line where there is one.
    final ingredients = [
      for (final remedy in remedies)
        Ingredient(name: remedy.name, potency: remedy.potency),
    ];
    return ProductDraft(
      kind: ProductKind.combination,
      ingredients: ingredients,
      maker: maker,
      form: form,
      sizeAmount: amount,
      sizeUnit: unit,
      source: DraftSource.label,
    );
  }

  final remedy = remedies.firstOrNull;
  return ProductDraft(
    kind: ProductKind.single,
    name: remedy?.name ?? '',
    potency: remedy?.potency ?? potencies.firstOrNull,
    maker: maker,
    form: form,
    sizeAmount: amount,
    sizeUnit: unit,
    source: DraftSource.label,
    nameChoices: unclear?.choices ?? const [],
    nameRead: unclear?.read,
  );
}

/// Corrects letters the camera reads in place of digits inside a potency:
/// "3OC" is 30C, "2OOC" is 200C, "1OM" is 10M, "l2X" is not touched (it
/// starts with a letter, so it may be a word). Only a run that starts with
/// a digit and ends in a potency scale is changed.
String fixPotencyMisreads(String line) => line.replaceAllMapped(
  RegExp(
    r'(?<![A-Za-z0-9])(\d[\dOoIl]*)(\s?)(CH|CK|DH|C|X|D|K|M)(?![A-Za-z0-9])',
    caseSensitive: false,
  ),
  (match) =>
      '${match[1]!.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp('[Il]'), '1')}'
      '${match[2]}${match[3]}',
);

bool _isCodeLine(String line) => RegExp(
  r'\b(LOT|EXP|EXPIRES?|NDC|UPC|BATCH|USE BY|BEST BEFORE)\b',
  caseSensitive: false,
).hasMatch(line);

class _FoundRemedy {
  _FoundRemedy(this.name, this.potency);
  final String name;
  final Potency? potency;
}

/// Remedy names the label states clearly, in the order they appear, each
/// with the potency printed on the same line if there is one; and, when it
/// states none clearly, the first line that could mean several.
(List<_FoundRemedy>, RemedyLineMatch?) _findRemedies(
  List<String> lines,
  Iterable<String> owned,
) {
  final found = <_FoundRemedy>[];
  final seen = <String>{};
  RemedyLineMatch? unclear;

  for (final line in lines) {
    final match = matchRemedyLine(line, owned: owned);
    if (match == null) continue;
    if (match.isClear) {
      if (seen.add(match.name!)) {
        found.add(_FoundRemedy(match.name!, _findPotencies(line).firstOrNull));
      }
    } else {
      unclear ??= match;
    }
  }
  return (found, found.isEmpty ? unclear : null);
}

final _suffixPotency = RegExp(
  r'(?<![A-Za-z0-9])(\d{1,6})\s?(CH|CK|DH|C|X|D|K|M)(?![A-Za-z0-9])',
  caseSensitive: false,
);
final _prefixPotency = RegExp(
  r'(?<![A-Za-z0-9])(LM|Q|CH|D|C)\s?(\d{1,4})(?![A-Za-z0-9])',
  caseSensitive: false,
);
final _namedPotency = RegExp(r'(?<![A-Za-z0-9])(CM|MM)(?![A-Za-z0-9])');

List<Potency> _findPotencies(String text) {
  final matches = <(int, Potency)>[];
  for (final match in _suffixPotency.allMatches(text)) {
    final potency = Potency.tryParse('${match.group(1)}${match.group(2)}');
    if (potency != null) matches.add((match.start, potency));
  }
  for (final match in _prefixPotency.allMatches(text)) {
    final potency = Potency.tryParse('${match.group(1)}${match.group(2)}');
    if (potency != null) matches.add((match.start, potency));
  }
  for (final match in _namedPotency.allMatches(text)) {
    final potency = Potency.tryParse(match.group(1)!);
    if (potency != null) matches.add((match.start, potency));
  }
  matches.sort((a, b) => a.$1.compareTo(b.$1));
  return matches.map((m) => m.$2).toList();
}

String? _findMaker(String text, Iterable<String> makers) {
  final textKey = compactKey(text);
  final candidates = makers.where((maker) {
    final key = compactKey(maker);
    return key.length >= 3 && textKey.contains(key);
  }).toList()..sort((a, b) => b.length.compareTo(a.length));
  return candidates.firstOrNull;
}

(double?, String?) _findSize(String text) {
  final weight = RegExp(
    r'(\d+(?:[.,]\d+)?)\s?(fl\.?\s?oz|oz|ml|g|gm|grams?)(?![A-Za-z])',
    caseSensitive: false,
  ).firstMatch(text);
  if (weight != null) {
    final amount = double.tryParse(weight.group(1)!.replaceAll(',', '.'));
    final rawUnit = weight
        .group(2)!
        .toLowerCase()
        .replaceAll(RegExp(r'[\s.]'), '');
    final unit = switch (rawUnit) {
      'floz' => 'fl oz',
      'oz' => 'oz',
      'ml' => 'ml',
      _ => 'g',
    };
    return (amount, unit);
  }
  final count = RegExp(
    r'(\d{1,5})\s?(pellets|tablets|globules|capsules|softgels)',
    caseSensitive: false,
  ).firstMatch(text);
  if (count != null) return (double.tryParse(count.group(1)!), 'count');
  return (null, null);
}

String? _findForm(String text) {
  final lower = text.toLowerCase();
  const keywords = {
    'pellet': 'Pellets',
    'globule': 'Globules',
    'tablet': 'Tablets',
    'granule': 'Granules',
    'drops': 'Drops',
    'liquid': 'Liquid',
    'dilution': 'Liquid',
    'ointment': 'Ointment',
    'cream': 'Cream',
    'gel': 'Gel',
    'spray': 'Spray',
    'capsule': 'Capsules',
  };
  for (final entry in keywords.entries) {
    if (RegExp('\\b${entry.key}').hasMatch(lower)) return entry.value;
  }
  return null;
}
