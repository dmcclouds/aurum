import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'location.dart';
import 'potency.dart';
import 'product.dart';
import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// Status facets a product can be filtered on: on the Reorder list, and
/// out (none left anywhere). A product can hold both.
enum StatusFacet { toBuy, out }

/// Everything the inventory can be narrowed by. Empty sets mean "any".
@immutable
class InventoryFilter {
  const InventoryFilter({
    this.query = '',
    this.kinds = const {},
    this.potencyScales = const {},
    this.minPotency,
    this.maxPotency,
    this.makers = const {},
    this.forms = const {},
    this.locationId,
    this.unplaced = false,
    this.statuses = const {},
    this.tags = const {},
  });

  static const empty = InventoryFilter();

  final String query;
  final Set<ProductKind> kinds;
  final Set<PotencyScale> potencyScales;
  final Potency? minPotency;
  final Potency? maxPotency;
  final Set<String> makers;
  final Set<String> forms;

  /// Includes everything nested under this location.
  final String? locationId;

  /// Only products kept in no location. [locationId] is then null.
  final bool unplaced;
  final Set<StatusFacet> statuses;
  final Set<String> tags;

  /// Facet filters applied, not counting the search text.
  int get activeFacetCount =>
      (kinds.isEmpty ? 0 : 1) +
      (potencyScales.isEmpty ? 0 : 1) +
      (minPotency == null && maxPotency == null ? 0 : 1) +
      (makers.isEmpty ? 0 : 1) +
      (forms.isEmpty ? 0 : 1) +
      (locationId == null && !unplaced ? 0 : 1) +
      (statuses.isEmpty ? 0 : 1) +
      (tags.isEmpty ? 0 : 1);

  bool get isEmpty => query.trim().isEmpty && activeFacetCount == 0;

  InventoryFilter copyWith({
    String? query,
    Set<ProductKind>? kinds,
    Set<PotencyScale>? potencyScales,
    Potency? Function()? minPotency,
    Potency? Function()? maxPotency,
    Set<String>? makers,
    Set<String>? forms,
    String? Function()? locationId,
    bool? unplaced,
    Set<StatusFacet>? statuses,
    Set<String>? tags,
  }) => InventoryFilter(
    query: query ?? this.query,
    kinds: kinds ?? this.kinds,
    potencyScales: potencyScales ?? this.potencyScales,
    minPotency: minPotency == null ? this.minPotency : minPotency(),
    maxPotency: maxPotency == null ? this.maxPotency : maxPotency(),
    makers: makers ?? this.makers,
    forms: forms ?? this.forms,
    locationId: locationId == null ? this.locationId : locationId(),
    unplaced: unplaced ?? this.unplaced,
    statuses: statuses ?? this.statuses,
    tags: tags ?? this.tags,
  );

  Map<String, Object?> toJson() => {
    'query': query,
    'kinds': kinds.map((k) => k.name).toList(),
    'potencyScales': potencyScales.map((s) => s.name).toList(),
    'minPotency': minPotency?.label,
    'maxPotency': maxPotency?.label,
    'makers': makers.toList(),
    'forms': forms.toList(),
    'locationId': locationId,
    // Left out when off, so a filter saved before it reads back the same.
    if (unplaced) 'unplaced': true,
    'statuses': statuses.map((s) => s.name).toList(),
    'tags': tags.toList(),
  };

  static InventoryFilter fromJson(Map<String, Object?> json) {
    Set<T> enums<T extends Enum>(List<T> values, Object? raw) => {
      for (final name in (raw as List<Object?>? ?? const []))
        ?values.firstWhereOrNull((v) => v.name == name),
    };
    Set<String> strings(Object? raw) => {
      for (final value in (raw as List<Object?>? ?? const [])) value! as String,
    };
    Potency? potency(Object? raw) =>
        raw is String ? Potency.tryParse(raw) : null;

    return InventoryFilter(
      query: json['query'] as String? ?? '',
      kinds: enums(ProductKind.values, json['kinds']),
      potencyScales: enums(PotencyScale.values, json['potencyScales']),
      minPotency: potency(json['minPotency']),
      maxPotency: potency(json['maxPotency']),
      makers: strings(json['makers']),
      forms: strings(json['forms']),
      locationId: json['locationId'] as String?,
      unplaced: json['unplaced'] == true,
      statuses: enums(StatusFacet.values, json['statuses']),
      tags: strings(json['tags']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is InventoryFilter &&
      const DeepCollectionEquality.unordered().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality.unordered().hash(toJson());
}

/// The status facets [product] currently has.
Set<StatusFacet> statusesOf(Product product) => {
  if (product.reorder == ReorderState.needed) StatusFacet.toBuy,
  if (product.isOut) StatusFacet.out,
};

/// Applies [filter] to [products], A to Z.
///
/// Search text is split into words and every word must match something:
/// a word that reads as a potency ("1m", "200c") must match one of the
/// product's potencies; any other word may match the name, an ingredient,
/// a remedy abbreviation, the maker, form, any of its locations, tags or
/// notes, or "out". So "arnica 1m" finds Arnica 1M wherever it is, and
/// "kitchen boiron" finds the Boiron products in the kitchen.
List<Product> applyInventoryFilter(
  Iterable<Product> products, {
  required InventoryFilter filter,
  required LocationTree locations,
  bool typos = false,
}) {
  final words = filter.query.trim().isEmpty
      ? const <String>[]
      : filter.query.trim().split(RegExp(r'\s+'));
  final locationScope = filter.locationId == null
      ? null
      : locations.subtreeIds(filter.locationId!);
  final makerKeys = filter.makers.map(compactKey).toSet();
  final formKeys = filter.forms.map(compactKey).toSet();

  bool matches(Product product) {
    if (filter.kinds.isNotEmpty && !filter.kinds.contains(product.kind)) {
      return false;
    }
    if (filter.potencyScales.isNotEmpty &&
        !product.potencies.any((p) => filter.potencyScales.contains(p.scale))) {
      return false;
    }
    if (filter.minPotency != null || filter.maxPotency != null) {
      final min = filter.minPotency?.dilutionExponent;
      final max = filter.maxPotency?.dilutionExponent;
      final inRange = product.potencies.any((p) {
        final exponent = p.dilutionExponent;
        return (min == null || exponent >= min) &&
            (max == null || exponent <= max);
      });
      if (!inRange) return false;
    }
    if (makerKeys.isNotEmpty &&
        !makerKeys.contains(compactKey(product.maker ?? ''))) {
      return false;
    }
    if (formKeys.isNotEmpty &&
        !formKeys.contains(compactKey(product.form ?? ''))) {
      return false;
    }
    if (locationScope != null &&
        !product.shownLocationIds.any(locationScope.contains)) {
      return false;
    }
    // In no location: some kept nowhere in particular, or out with no
    // place kept for it.
    if (filter.unplaced &&
        product.shownLocationIds.isNotEmpty &&
        !product.shownLocationIds.contains(null)) {
      return false;
    }
    if (filter.statuses.isNotEmpty &&
        !statusesOf(product).any(filter.statuses.contains)) {
      return false;
    }
    if (filter.tags.isNotEmpty && !product.tags.any(filter.tags.contains)) {
      return false;
    }
    return words.every(
      (word) => _wordMatches(word, product, locations, typos: typos),
    );
  }

  return products.where(matches).toList()..sort(byName);
}

/// Products a search with a misspelling finds ("Brionia" for Bryonia):
/// every word matches, one or more only within a typo, under the same
/// filters. Shown apart from what matches as typed, as close matches.
List<Product> closeInventoryMatches(
  Iterable<Product> products, {
  required InventoryFilter filter,
  required LocationTree locations,
}) {
  if (filter.query.trim().isEmpty) return const [];
  final exact = {
    for (final p in applyInventoryFilter(
      products,
      filter: filter,
      locations: locations,
    ))
      p.id,
  };
  return [
    for (final p in applyInventoryFilter(
      products,
      filter: filter,
      locations: locations,
      typos: true,
    ))
      if (!exact.contains(p.id)) p,
  ];
}

bool _wordMatches(
  String word,
  Product product,
  LocationTree locations, {
  bool typos = false,
}) => _wordIn(
  word,
  remedyNames: product.remedyNames,
  potencies: product.potencies,
  haystack: [
    product.name,
    ...product.ingredients.map((i) => i.name),
    ?product.strength,
    ..._bottleDetails(product, locations),
  ],
  typos: typos,
);

/// What a search finds on a bottle besides its names: its maker, form,
/// notes, tags, where it is kept and whether it is out.
List<String> _bottleDetails(Product product, LocationTree locations) => [
  ?product.maker,
  ?product.form,
  ?product.notes,
  ...product.tags,
  for (final id in product.shownLocationIds.nonNulls)
    ...locations.pathTo(id).map((l) => l.name),
  if (product.isOut) 'out',
];

/// Whether [ingredient] of [combination] matches [filter] as a remedy of
/// its own in that bottle, for the Remedies view: the search and the
/// potency filters are checked against the remedy's own name and potency
/// and the bottle's details, never the other remedies' names or the
/// product's name. So a search for Arnica shows Arnica, and not each
/// remedy that shares a combination with it; a search for a maker or a
/// location still shows every remedy in a bottle it finds. The rest of
/// [filter] is about the bottle, which [applyInventoryFilter] has checked.
bool combinationRemedyMatches(
  Product combination,
  Ingredient ingredient, {
  required InventoryFilter filter,
  required LocationTree locations,
}) {
  final potency = ingredient.potency;
  if (filter.potencyScales.isNotEmpty &&
      (potency == null || !filter.potencyScales.contains(potency.scale))) {
    return false;
  }
  if (filter.minPotency != null || filter.maxPotency != null) {
    final min = filter.minPotency?.dilutionExponent;
    final max = filter.maxPotency?.dilutionExponent;
    final exponent = potency?.dilutionExponent;
    if (exponent == null ||
        (min != null && exponent < min) ||
        (max != null && exponent > max)) {
      return false;
    }
  }
  final query = filter.query.trim();
  if (query.isEmpty) return true;
  final details = _bottleDetails(combination, locations);
  return query
      .split(RegExp(r'\s+'))
      .every(
        (word) => _wordIn(
          word,
          remedyNames: [ingredient.name],
          potencies: [?potency],
          haystack: [ingredient.name, ...details],
        ),
      );
}

bool _wordIn(
  String word, {
  required List<String> remedyNames,
  required List<Potency> potencies,
  required List<String> haystack,
  bool typos = false,
}) {
  final potency = Potency.tryParse(word);
  if (potency != null) {
    return potencies.contains(potency);
  }
  final key = compactKey(word);
  if (key.isEmpty) return true;

  final abbreviated = remedyAbbreviations[key] ?? remedyOtherNames[key];
  if (abbreviated != null && remedyNames.contains(abbreviated)) {
    return true;
  }

  return haystack.any(
    (text) => wordsOf(text).any(
      (w) =>
          w.startsWith(key) ||
          // A misspelling, of the word or of its start: "brionia",
          // "brion" for Bryonia. Short words must be typed right.
          (typos &&
              key.length >= 4 &&
              (isTypo(key, w) ||
                  // Its start, a letter shorter or longer as well:
                  // "belad" is the start of Belladonna less one l.
                  [key.length - 1, key.length, key.length + 1].any(
                    (n) => n < w.length && isTypo(key, w.substring(0, n)),
                  ))),
    ),
  );
}

/// Recently added first: newest by when it was added, then A to Z, so
/// products added together (an import, a kit) stay in order.
int byNewest(Product a, Product b) {
  final added = b.createdAt.compareTo(a.createdAt);
  return added != 0 ? added : byName(a, b);
}

/// The letter a remedy files under in the A–Z index: its first letter, A to
/// Z, or # for anything else (a number, a symbol, an accented letter).
String indexLetter(String name) {
  final first = name.trim().isEmpty ? '' : name.trim()[0].toUpperCase();
  return RegExp('[A-Z]').hasMatch(first) ? first : '#';
}

/// A to Z by name, then by potency, so the list never reshuffles between
/// refreshes.
int byName(Product a, Product b) {
  final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  if (name != 0) return name;
  final pa = a.potency;
  final pb = b.potency;
  if (pa != null && pb != null) {
    final potency = pa.compareTo(pb);
    if (potency != 0) return potency;
  }
  return a.id.compareTo(b.id);
}

/// One remedy and everything held of it, for the grouped view: its own
/// bottles, and the combinations that contain it.
class RemedyGroup {
  RemedyGroup(this.name, this.products, {this.combinations = const []});

  final String name;

  /// Bottles of the remedy itself.
  final List<Product> products;

  /// Combinations with this remedy among their ingredients.
  final List<Product> combinations;

  /// Each potency held, with how many bottles of it (each product's
  /// quantity), lowest potency first.
  Map<Potency, int> get potencyCounts {
    final counts = <Potency, int>{};
    for (final product in products) {
      for (final potency in product.potencies) {
        counts[potency] = (counts[potency] ?? 0) + product.quantity;
      }
    }
    final ordered = counts.keys.toList()..sort();
    return {for (final potency in ordered) potency: counts[potency]!};
  }

  /// Potencies of this remedy found only inside combinations, lowest first.
  /// A combination that gives none adds null, shown only when nothing else
  /// is.
  List<Potency?> get inCombinationsOnly {
    final held = potencyCounts.keys.toSet();
    final found = <Potency>{};
    var unstated = false;
    for (final combination in combinations) {
      for (final ingredient in ingredientsOf(combination)) {
        final potency = ingredient.potency;
        if (potency == null) {
          unstated = true;
        } else if (!held.contains(potency)) {
          found.add(potency);
        }
      }
    }
    final ordered = found.toList()..sort();
    return [...ordered, if (unstated && ordered.isEmpty && held.isEmpty) null];
  }

  /// This remedy's ingredients in [combination].
  Iterable<Ingredient> ingredientsOf(Product combination) =>
      combination.ingredients.where((i) => sameRemedyName(i.name, name));

  /// Every bottle of this remedy.
  int get quantity => products.fold(0, (sum, p) => sum + p.quantity);
}

/// Whether two remedy names are the same remedy, case aside.
bool sameRemedyName(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// The Remedies view: single remedies by name, each with the combinations
/// that contain it (a remedy held only in combinations too); then the
/// combinations, and other products, each on their own.
typedef RemedyIndex = ({
  List<RemedyGroup> remedies,
  List<Product> combinations,
  List<Product> others,
});

///
/// [keeps] says which remedies of a combination it brings in as remedies
/// of their own: all of them by default; in a search, those that match it
/// themselves ([combinationRemedyMatches]). The combination is listed in
/// [RemedyIndex.combinations] either way.
RemedyIndex remedyIndex(
  List<Product> products, {
  bool Function(Product combination, Ingredient ingredient)? keeps,
}) {
  int byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  final singles = <String, List<Product>>{};
  final names = <String, String>{};
  final combinations = <Product>[];
  final others = <Product>[];
  for (final product in products) {
    switch (product.kind) {
      case ProductKind.single:
        final key = product.name.trim().toLowerCase();
        names.putIfAbsent(key, () => product.name);
        singles.putIfAbsent(key, () => []).add(product);
      case ProductKind.combination:
        combinations.add(product);
      case ProductKind.other:
        others.add(product);
    }
  }
  final inCombinations = <String, List<Product>>{};
  for (final combination in combinations) {
    for (final ingredient in combination.ingredients) {
      final key = ingredient.name.trim().toLowerCase();
      if (key.isEmpty) continue;
      if (keeps != null && !keeps(combination, ingredient)) continue;
      names.putIfAbsent(key, () => ingredient.name);
      final list = inCombinations.putIfAbsent(key, () => []);
      if (!list.contains(combination)) list.add(combination);
    }
  }
  final keys = names.keys.toList()
    ..sort((a, b) => byName(names[a]!, names[b]!));
  return (
    remedies: [
      for (final key in keys)
        RemedyGroup(
          names[key]!,
          singles[key] ?? const [],
          combinations: [...?inCombinations[key]]
            ..sort((a, b) => byName(a.name, b.name)),
        ),
    ],
    combinations: combinations..sort((a, b) => byName(a.name, b.name)),
    others: others..sort((a, b) => byName(a.name, b.name)),
  );
}

/// The Remedies view of [products], the ones [filter] found: each remedy
/// of a combination only where it matches [filter] itself.
RemedyIndex filteredRemedyIndex(
  List<Product> products, {
  required InventoryFilter filter,
  required LocationTree locations,
}) => remedyIndex(
  products,
  keeps: (combination, ingredient) => combinationRemedyMatches(
    combination,
    ingredient,
    filter: filter,
    locations: locations,
  ),
);

/// The single remedies of [products], for the grouped view: see
/// [remedyIndex].
List<RemedyGroup> groupByRemedy(List<Product> products) =>
    remedyIndex(products).remedies;
