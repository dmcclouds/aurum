import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'known_combinations.dart';
import 'potency.dart';
import 'product.dart';
import 'product_draft.dart';
import 'text_normalize.dart';

/// A well-known combination product and what is in it, as its maker lists
/// it with the FDA. Fills in a combination from its name alone.
@immutable
class KnownCombination {
  const KnownCombination({
    required this.name,
    required this.maker,
    required this.ingredients,
    this.form,
  });

  /// As the maker writes it: ColdCalm, Calms Forté.
  final String name;
  final String maker;
  final String? form;

  /// Each remedy and its potency, in the maker's order.
  final List<(String, String)> ingredients;

  List<Ingredient> get parsedIngredients => [
    for (final (name, potency) in ingredients)
      Ingredient(name: name, potency: Potency.tryParse(potency)),
  ];

  ProductDraft get draft => ProductDraft(
    kind: ProductKind.combination,
    name: name,
    ingredients: parsedIngredients,
    maker: maker,
    form: form,
  );
}

/// Shown wherever the directory's contents are offered.
const knownCombinationsSource =
    'Contents as each maker lists them with the FDA, December 2026. '
    'Formulas change: check against your label. Not affiliated with any '
    'maker.';

/// The known combination named exactly [text], ignoring case, spaces and
/// punctuation, or null.
KnownCombination? knownCombinationNamed(String text) {
  final key = _key(text);
  if (key.isEmpty) return null;
  return knownCombinations.firstWhereOrNull((c) => _key(c.name) == key);
}

/// Known combinations whose name starts with [query], or contains it as a
/// word, for suggestions while typing. Needs 3 letters.
List<KnownCombination> searchKnownCombinations(String query, {int limit = 4}) {
  final key = _key(query);
  if (key.length < 3) return const [];
  final starts = <KnownCombination>[];
  final contains = <KnownCombination>[];
  for (final combination in knownCombinations) {
    final name = _key(combination.name);
    if (name.startsWith(key)) {
      starts.add(combination);
    } else if (compactWords(
      combination.name,
    ).split(' ').any((word) => word.length >= 3 && word.startsWith(key))) {
      contains.add(combination);
    }
  }
  return [...starts, ...contains].take(limit).toList();
}

/// The known combination a label names, from its recognised lines, or null.
/// A longer name wins over one it contains: "Chestal Kids Cold and Cough"
/// over "Chestal Cold and Cough" is decided by the whole name matching.
KnownCombination? knownCombinationOnLabel(Iterable<String> lines) {
  final text = ' ${lines.map(compactWords).join(' ')} ';
  KnownCombination? best;
  for (final combination in knownCombinations) {
    final name = compactWords(combination.name);
    if (name.length < 4) continue;
    if (text.contains(' $name ') &&
        (best == null || name.length > compactWords(best.name).length)) {
      best = combination;
    }
  }
  return best;
}

/// Lower case, letters and digits only, single-spaced: "Calms Forté" →
/// "calms forte".
String compactWords(String text) =>
    tidy(_fold(text.toLowerCase()).replaceAll(RegExp('[^a-z0-9]+'), ' '));

String _key(String text) => compactKey(_fold(text.toLowerCase()));

String _fold(String text) {
  const from = 'àáâäãéèêëíìîïóòôöõúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final out = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final at = from.indexOf(char);
    out.write(at < 0 ? char : to[at]);
  }
  return out.toString();
}
