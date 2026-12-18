import 'package:collection/collection.dart';

import 'potency.dart';
import 'product.dart';
import 'product_draft.dart';
import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// Reads one line of quick entry, such as "arn 200 boi", into a draft.
///
/// A word that reads as a potency becomes the potency ("200C", "1m", or a
/// bare number, which reads as centesimal because that is how a bare number
/// is almost always meant on a remedy). A word that starts a known maker's
/// name becomes the maker. Everything else is the remedy, resolved through
/// abbreviations and the name list; text that matches nothing is kept as
/// typed, never discarded.
ProductDraft parseQuickEntry(
  String input, {
  Iterable<String> makers = knownMakers,
  Iterable<String> ownedNames = const [],
  Set<String> combinationNames = const {},
}) {
  final tokens = input.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  Potency? potency;
  String? maker;
  final nameTokens = <String>[];

  for (final token in tokens) {
    if (potency == null) {
      final parsed =
          Potency.tryParse(token) ??
          (RegExp(r'^\d{1,6}$').hasMatch(token)
              ? Potency(PotencyScale.centesimal, int.parse(token))
              : null);
      if (parsed != null && parsed.value > 0) {
        potency = parsed;
        continue;
      }
    }
    if (maker == null && nameTokens.isNotEmpty) {
      final matched = matchMaker(token, makers);
      if (matched != null) {
        maker = matched;
        continue;
      }
    }
    nameTokens.add(token);
  }

  final typedName = tidy(nameTokens.join(' '));
  final resolved = typedName.isEmpty
      ? null
      : searchRemedyNames(
          typedName,
          extraNames: ownedNames,
          preferred: ownedNames.toSet(),
          combinations: combinationNames,
          limit: 1,
        ).firstOrNull;

  return ProductDraft(
    kind: ProductKind.single,
    name: resolved ?? _capitalized(typedName),
    potency: potency,
    maker: maker,
  );
}

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
