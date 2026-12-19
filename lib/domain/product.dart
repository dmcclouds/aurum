import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'potency.dart';

/// What a product is.
enum ProductKind {
  /// One remedy at one potency: Arnica montana 200C.
  single,

  /// A branded mix of remedies, each at its own potency.
  combination,

  /// Anything else kept alongside remedies: a supplement, flower essence,
  /// tincture or oil.
  other,
}

/// Whether a product is on the Reorder list.
enum ReorderState { none, needed }

/// The physical form a remedy comes in.
const productForms = <String>[
  'Pellets',
  'Globules',
  'Tablets',
  'Liquid',
  'Drops',
  'Granules',
  'Powder',
  'Cream',
  'Gel',
  'Ointment',
  'Spray',
  'Capsules',
  'Oil',
];

/// Units a product's size is measured in.
const sizeUnits = <String>['g', 'ml', 'oz', 'fl oz', 'count'];

/// How a size unit reads on screen. "count" is stored, for spreadsheets and
/// older data, but reads as "pieces": "80 pieces".
String unitLabel(String unit) => unit == 'count' ? 'pieces' : unit;

/// The built-in choices followed by the user's own, without repeating one
/// that differs only in case. The user's own are whatever their products
/// already use, so a value typed once is offered from then on.
List<String> choicesWithOwn(List<String> builtIn, Iterable<String> own) {
  final seen = {for (final value in builtIn) value.toLowerCase()};
  return [
    ...builtIn,
    for (final value in own)
      if (seen.add(value.toLowerCase())) value,
  ];
}

/// The few choices shown as chips: the user's most used first, then the
/// built-in ones in order, [count] in all. The rest are one tap away.
List<String> quickChoices(
  List<String> builtIn,
  List<String> byUse, {
  required int count,
}) {
  final seen = <String>{};
  final out = <String>[];
  for (final value in [...byUse, ...builtIn]) {
    if (out.length == count) break;
    if (seen.add(value.toLowerCase())) out.add(value);
  }
  return out;
}

/// [typed] matched to an existing choice ignoring case, so "pellets" saves
/// as "Pellets" rather than starting a near-duplicate.
String matchChoice(String typed, List<String> choices) {
  final lower = typed.toLowerCase();
  return choices.firstWhere(
    (c) => c.toLowerCase() == lower,
    orElse: () => typed,
  );
}

/// One remedy inside a combination product.
@immutable
class Ingredient {
  const Ingredient({required this.name, this.potency});

  final String name;
  final Potency? potency;

  String get label => potency == null ? name : '$name ${potency!.label}';

  Map<String, Object?> toJson() => {'name': name, 'potency': potency?.label};

  static Ingredient fromJson(Map<String, Object?> json) => Ingredient(
    name: json['name']! as String,
    potency: switch (json['potency']) {
      final String text => Potency.tryParse(text),
      _ => null,
    },
  );

  @override
  bool operator ==(Object other) =>
      other is Ingredient && other.name == name && other.potency == potency;

  @override
  int get hashCode => Object.hash(name, potency);
}

/// Some of a product in one place: [count] of it in [locationId] (null:
/// no location), in numbered [slot] when that place is a case. In a case
/// every one has a slot, and each slot entry holds one.
@immutable
class Stock {
  const Stock({this.locationId, this.slot, this.count = 1});

  final String? locationId;
  final int? slot;
  final int count;

  /// Whether this is the same spot as [other], whatever the counts.
  bool sameSpot(Stock other) =>
      other.locationId == locationId && other.slot == slot;

  Stock withCount(int count) =>
      Stock(locationId: locationId, slot: slot, count: count);

  Map<String, Object?> toJson() => {
    'locationId': locationId,
    'slot': slot,
    'count': count,
  };

  static Stock fromJson(Map<String, Object?> json) => Stock(
    locationId: json['locationId'] as String?,
    slot: (json['slot'] as num?)?.toInt(),
    count: math.max(1, (json['count'] as num?)?.toInt() ?? 1),
  );

  @override
  bool operator ==(Object other) =>
      other is Stock &&
      other.locationId == locationId &&
      other.slot == slot &&
      other.count == count;

  @override
  int get hashCode => Object.hash(locationId, slot, count);

  @override
  String toString() => 'Stock($locationId, $slot, $count)';
}

/// One product as it is kept: what it is, and how many of it there are in
/// each place. One product is one real product, however many places it is
/// in; with none left anywhere it is out, and stays with its notes.
@immutable
class Product {
  const Product({
    required this.id,
    required this.kind,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.potency,
    this.ingredients = const [],
    this.strength,
    this.maker,
    this.form,
    this.sizeAmount,
    this.sizeUnit,
    this.pelletSize,
    this.places = const [],
    this.lastPlace,
    this.barcode,
    this.notes,
    this.tags = const [],
    this.reorder = ReorderState.none,
    this.toBuyNote,
  });

  final String id;
  final ProductKind kind;

  /// The remedy name for a single remedy, the brand name for a combination,
  /// or the product name for anything else.
  final String name;

  /// Single remedies only.
  final Potency? potency;

  /// Combination products only.
  final List<Ingredient> ingredients;

  /// Other products only: "1000 IU", "1:5".
  final String? strength;

  final String? maker;
  final String? form;
  final double? sizeAmount;
  final String? sizeUnit;
  final String? pelletSize;

  /// Where it is and how many in each place. Empty: out.
  final List<Stock> places;

  /// Where the last one was, once it is out: where Received puts the next.
  final Stock? lastPlace;
  final String? barcode;
  final String? notes;
  final List<String> tags;
  final ReorderState reorder;

  /// A short note while it is on To Buy ("for eczema, 2nd line"). It goes
  /// when the product leaves the list: [copyWith] drops it then. An older
  /// version drops it on saving.
  final String? toBuyNote;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// How many in all places.
  int get quantity => places.fold(0, (sum, s) => sum + s.count);

  /// None left anywhere.
  bool get isOut => places.isEmpty;

  /// Every place it is in.
  Set<String?> get locationIds => {for (final s in places) s.locationId};

  /// Where an out product's place is kept for its next bottle: the last
  /// one it was in, shown there as Out, its slot taken, until one is back
  /// or the user removes it from there. Null while any are left.
  Stock? get keptPlace =>
      places.isEmpty && lastPlace?.locationId != null ? lastPlace : null;

  /// Every place it is in, and the one kept for it when it is out.
  Set<String?> get shownLocationIds => {
    ...locationIds,
    if (keptPlace case final kept?) kept.locationId,
  };

  /// "Arnica montana 200C", "Arnicare", "Vitamin D3 1000 IU".
  String get title => switch (kind) {
    ProductKind.single => potency == null ? name : '$name ${potency!.label}',
    ProductKind.combination => name,
    ProductKind.other => strength == null ? name : '$name $strength',
  };

  /// "Boiron · Pellets · 4 g".
  String get detailLine {
    final parts = <String>[?maker, ?form, ?sizeLabel];
    return parts.join(' · ');
  }

  String? get sizeLabel {
    final amount = sizeAmount;
    if (amount == null) return null;
    final text = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toString();
    return sizeUnit == null ? text : '$text ${unitLabel(sizeUnit!)}';
  }

  /// Every remedy name this product holds: one for a single remedy, each
  /// ingredient for a combination, none for other products.
  List<String> get remedyNames => switch (kind) {
    ProductKind.single => [name],
    ProductKind.combination => ingredients.map((i) => i.name).toList(),
    ProductKind.other => const [],
  };

  /// Every potency this product holds, the same way.
  List<Potency> get potencies => switch (kind) {
    ProductKind.single => [?potency],
    ProductKind.combination =>
      ingredients.map((i) => i.potency).nonNulls.toList(),
    ProductKind.other => const [],
  };

  Product copyWith({
    ProductKind? kind,
    String? name,
    Potency? Function()? potency,
    List<Ingredient>? ingredients,
    String? Function()? strength,
    String? Function()? maker,
    String? Function()? form,
    double? Function()? sizeAmount,
    String? Function()? sizeUnit,
    String? Function()? pelletSize,
    List<Stock>? places,
    Stock? Function()? lastPlace,
    String? Function()? barcode,
    String? Function()? notes,
    List<String>? tags,
    ReorderState? reorder,
    String? Function()? toBuyNote,
    String? id,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      potency: potency == null ? this.potency : potency(),
      ingredients: ingredients ?? this.ingredients,
      strength: strength == null ? this.strength : strength(),
      maker: maker == null ? this.maker : maker(),
      form: form == null ? this.form : form(),
      sizeAmount: sizeAmount == null ? this.sizeAmount : sizeAmount(),
      sizeUnit: sizeUnit == null ? this.sizeUnit : sizeUnit(),
      pelletSize: pelletSize == null ? this.pelletSize : pelletSize(),
      places: places ?? this.places,
      lastPlace: lastPlace == null ? this.lastPlace : lastPlace(),
      barcode: barcode == null ? this.barcode : barcode(),
      notes: notes == null ? this.notes : notes(),
      tags: tags ?? this.tags,
      reorder: reorder ?? this.reorder,
      // Only while on To Buy.
      toBuyNote: (reorder ?? this.reorder) == ReorderState.needed
          ? (toBuyNote == null ? this.toBuyNote : toBuyNote())
          : null,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// The one JSON shape for this entity, shared by iCloud sync and backup so
  /// a field can never reach one and miss the other.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'potency': potency?.label,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
    'strength': strength,
    'maker': maker,
    'form': form,
    'sizeAmount': sizeAmount,
    'sizeUnit': sizeUnit,
    'pelletSize': pelletSize,
    'places': places.map((s) => s.toJson()).toList(),
    'lastPlace': lastPlace?.toJson(),
    'barcode': barcode,
    'notes': notes,
    'tags': tags,
    'reorder': reorder.name,
    if (toBuyNote != null) 'toBuyNote': toBuyNote,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static Product fromJson(Map<String, Object?> json) => Product(
    id: json['id']! as String,
    kind: _enumByName(ProductKind.values, json['kind'], ProductKind.single),
    name: json['name']! as String,
    potency: switch (json['potency']) {
      final String text => Potency.tryParse(text),
      _ => null,
    },
    ingredients: [
      for (final raw in (json['ingredients'] as List<Object?>? ?? const []))
        Ingredient.fromJson((raw! as Map).cast<String, Object?>()),
    ],
    strength: json['strength'] as String?,
    maker: json['maker'] as String?,
    form: json['form'] as String?,
    sizeAmount: (json['sizeAmount'] as num?)?.toDouble(),
    sizeUnit: json['sizeUnit'] as String?,
    pelletSize: json['pelletSize'] as String?,
    places: switch (json['places']) {
      final List<Object?> list => [
        for (final raw in list)
          Stock.fromJson((raw! as Map).cast<String, Object?>()),
      ],
      // Written before places: one place, with its quantity.
      _ => [
        Stock(
          locationId: json['locationId'] as String?,
          slot: (json['slot'] as num?)?.toInt(),
          count: math.max(1, (json['quantity'] as num?)?.toInt() ?? 1),
        ),
      ],
    },
    lastPlace: switch (json['lastPlace']) {
      final Map<Object?, Object?> raw => Stock.fromJson(
        raw.cast<String, Object?>(),
      ),
      _ => null,
    },
    barcode: json['barcode'] as String?,
    notes: json['notes'] as String?,
    tags: [
      for (final tag in (json['tags'] as List<Object?>? ?? const []))
        tag! as String,
    ],
    // "ordered" was a list state of its own before 1.0: still to arrive,
    // so still on the list.
    reorder: json['reorder'] == 'ordered'
        ? ReorderState.needed
        : _enumByName(ReorderState.values, json['reorder'], ReorderState.none),
    // Only while on To Buy.
    toBuyNote: switch (json['toBuyNote']) {
      final String note
          when note.trim().isNotEmpty &&
              (json['reorder'] == 'needed' || json['reorder'] == 'ordered') =>
        note.trim(),
      _ => null,
    },
    createdAt: DateTime.parse(json['createdAt']! as String),
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );

  @override
  bool operator ==(Object other) =>
      other is Product &&
      const DeepCollectionEquality().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality().hash(toJson());
}

/// Reads an enum by its stored name, falling back to [fallback] for a value a
/// newer app version wrote that this version does not know.
T _enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) =>
    values.firstWhereOrNull((value) => value.name == raw) ?? fallback;

/// Public for other entities' codecs.
T enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) =>
    _enumByName(values, raw, fallback);
