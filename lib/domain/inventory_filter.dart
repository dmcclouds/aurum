import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'location.dart';
import 'potency.dart';
import 'product.dart';
import 'remedy_catalog.dart';
import 'text_normalize.dart';

/// Status facets a product can be filtered on. A product can hold several.
enum StatusFacet { low, empty, needed, ordered, expired, expiringSoon }

/// How the inventory list is ordered.
enum InventorySort { name, potency, location, level, expiry, recentlyAdded }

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
  final Set<StatusFacet> statuses;
  final Set<String> tags;

  /// Facet filters applied, not counting the search text.
  int get activeFacetCount =>
      (kinds.isEmpty ? 0 : 1) +
      (potencyScales.isEmpty ? 0 : 1) +
      (minPotency == null && maxPotency == null ? 0 : 1) +
      (makers.isEmpty ? 0 : 1) +
      (forms.isEmpty ? 0 : 1) +
      (locationId == null ? 0 : 1) +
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
Set<StatusFacet> statusesOf(Product product, DateTime now) => {
  if (product.level == StockLevel.low) StatusFacet.low,
  if (product.level == StockLevel.empty) StatusFacet.empty,
  if (product.reorder == ReorderState.needed) StatusFacet.needed,
  if (product.reorder == ReorderState.ordered) StatusFacet.ordered,
  if (product.expiryStatus(now) == ExpiryStatus.expired) StatusFacet.expired,
  if (product.expiryStatus(now) == ExpiryStatus.soon) StatusFacet.expiringSoon,
};

/// Applies [filter] and [sort] to [products].
///
/// Search text is split into words and every word must match something:
/// a word that reads as a potency ("1m", "200c") must match one of the
/// product's potencies; any other word may match the name, an ingredient,
/// a remedy abbreviation, the maker, form, location, tags, lot or notes.
/// So "arnica 1m" finds Arnica 1M wherever it is, and "kitchen low" finds
/// what is running low in the kitchen.
List<Product> applyInventoryFilter(
  Iterable<Product> products, {
  required InventoryFilter filter,
  required LocationTree locations,
  required DateTime now,
  InventorySort sort = InventorySort.name,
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
        (product.locationId == null ||
            !locationScope.contains(product.locationId))) {
      return false;
    }
    if (filter.statuses.isNotEmpty &&
        !statusesOf(product, now).any(filter.statuses.contains)) {
      return false;
    }
    if (filter.tags.isNotEmpty && !product.tags.any(filter.tags.contains)) {
      return false;
    }
    return words.every((word) => _wordMatches(word, product, locations, now));
  }

  final result = products.where(matches).toList();
  result.sort(comparatorFor(sort, locations));
  return result;
}

bool _wordMatches(
  String word,
  Product product,
  LocationTree locations,
  DateTime now,
) {
  final potency = Potency.tryParse(word);
  if (potency != null) {
    return product.potencies.contains(potency);
  }
  final key = compactKey(word);
  if (key.isEmpty) return true;

  final abbreviated = remedyAbbreviations[key] ?? remedyOtherNames[key];
  if (abbreviated != null && product.remedyNames.contains(abbreviated)) {
    return true;
  }

  final haystack = <String>[
    product.name,
    ...product.ingredients.map((i) => i.name),
    ?product.strength,
    ?product.maker,
    ?product.form,
    ?product.lot,
    ?product.notes,
    ?product.vendor,
    ...product.tags,
    if (product.locationId != null)
      ...locations.pathTo(product.locationId!).map((l) => l.name),
    ..._levelWords(product),
  ];
  return haystack.any((text) => wordsOf(text).any((w) => w.startsWith(key)));
}

/// Lets plain words such as "low" or "empty" in the search box find levels.
List<String> _levelWords(Product product) => switch (product.level) {
  StockLevel.low => const ['low'],
  StockLevel.empty => const ['empty'],
  _ => const [],
};

/// Ordering for each [InventorySort]. Ties fall back to name then potency so
/// the list never reshuffles between refreshes.
Comparator<Product> comparatorFor(InventorySort sort, LocationTree locations) {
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

  return switch (sort) {
    InventorySort.name => byName,
    InventorySort.potency => (a, b) {
      final pa = a.potencies.firstOrNull;
      final pb = b.potencies.firstOrNull;
      if (pa == null && pb == null) return byName(a, b);
      if (pa == null) return 1;
      if (pb == null) return -1;
      final byExponent = pa.dilutionExponent.compareTo(pb.dilutionExponent);
      return byExponent != 0 ? byExponent : byName(a, b);
    },
    InventorySort.location => (a, b) {
      final la = locations.label(a.locationId).toLowerCase();
      final lb = locations.label(b.locationId).toLowerCase();
      if (la.isEmpty != lb.isEmpty) return la.isEmpty ? 1 : -1;
      final byLocation = la.compareTo(lb);
      if (byLocation != 0) return byLocation;
      final bySlot = (a.slot ?? 0).compareTo(b.slot ?? 0);
      return bySlot != 0 ? bySlot : byName(a, b);
    },
    InventorySort.level => (a, b) {
      // Emptiest first: that is what someone sorting by level is after.
      // Products with no level set come last.
      final la = a.level;
      final lb = b.level;
      if (la == null && lb == null) return byName(a, b);
      if (la == null) return 1;
      if (lb == null) return -1;
      final byLevel = lb.index.compareTo(la.index);
      return byLevel != 0 ? byLevel : byName(a, b);
    },
    InventorySort.expiry => (a, b) {
      final ea = a.expiresOn;
      final eb = b.expiresOn;
      if (ea == null && eb == null) return byName(a, b);
      if (ea == null) return 1;
      if (eb == null) return -1;
      final byExpiry = ea.compareTo(eb);
      return byExpiry != 0 ? byExpiry : byName(a, b);
    },
    InventorySort.recentlyAdded => (a, b) {
      final byDate = b.createdAt.compareTo(a.createdAt);
      return byDate != 0 ? byDate : byName(a, b);
    },
  };
}

/// One remedy and everything held of it, for the grouped view.
class RemedyGroup {
  RemedyGroup(this.name, this.products);

  final String name;
  final List<Product> products;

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

  /// Every bottle of this remedy.
  int get quantity => products.fold(0, (sum, p) => sum + p.quantity);
}

/// Groups single remedies by remedy name; combinations and other products
/// each stand as their own group under their own name.
List<RemedyGroup> groupByRemedy(List<Product> products) {
  final groups = <String, List<Product>>{};
  for (final product in products) {
    groups.putIfAbsent(product.name, () => []).add(product);
  }
  final names = groups.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final name in names) RemedyGroup(name, groups[name]!)];
}
