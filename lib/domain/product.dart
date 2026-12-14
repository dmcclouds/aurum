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

/// How full a product is. Levels, not counts: nobody counts pellets.
enum StockLevel { full, half, low, empty }

/// Where a product is in the reorder cycle. "Received" is an action, not a
/// state: receiving an order returns the product to [none] at full stock.
enum ReorderState { none, needed, ordered }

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

/// A date with no time of day, for expiry and opened dates, so a bottle that
/// expires "March 2027" never shifts a day across time zones.
@immutable
class CalendarDate implements Comparable<CalendarDate> {
  const CalendarDate(this.year, this.month, [this.day = 1]);

  factory CalendarDate.fromDateTime(DateTime date) =>
      CalendarDate(date.year, date.month, date.day);

  final int year;
  final int month;
  final int day;

  /// Parses "2027-03-15", "2027-03" or "2027/03".
  static CalendarDate? tryParse(String? text) {
    if (text == null) return null;
    final match = RegExp(
      r'^(\d{4})[-/](\d{1,2})(?:[-/](\d{1,2}))?$',
    ).firstMatch(text.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = match.group(3) == null ? 1 : int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return CalendarDate(year, month, day);
  }

  DateTime toDateTime() => DateTime(year, month, day);

  String toIso() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(CalendarDate other) =>
      toDateTime().compareTo(other.toDateTime());

  @override
  bool operator ==(Object other) =>
      other is CalendarDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}

/// How close a product is to its expiry date.
enum ExpiryStatus { none, ok, soon, expired }

/// Days before expiry at which a product counts as expiring soon.
const expiringSoonDays = 90;

/// One product as it is kept: what it is, where it is and how many of it
/// there are. Identical bottles in the same place are one product with a
/// [quantity]; the same remedy kept in two places is two products.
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
    this.quantity = 1,
    this.level,
    this.locationId,
    this.slot,
    this.lot,
    this.expiresOn,
    this.openedOn,
    this.price,
    this.vendor,
    this.vendorUrl,
    this.barcode,
    this.notes,
    this.tags = const [],
    this.reorder = ReorderState.none,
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

  /// How many identical bottles, tubes or vials: at least 1.
  final int quantity;

  /// How full the one in use is, only when the user has said. Null means
  /// not set: nothing is shown and nothing is assumed.
  final StockLevel? level;
  final String? locationId;

  /// The numbered slot inside a case, when the location is a case.
  final int? slot;
  final String? lot;
  final CalendarDate? expiresOn;
  final CalendarDate? openedOn;
  final double? price;
  final String? vendor;
  final String? vendorUrl;
  final String? barcode;
  final String? notes;
  final List<String> tags;
  final ReorderState reorder;
  final DateTime createdAt;
  final DateTime updatedAt;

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

  ExpiryStatus expiryStatus(DateTime now) {
    final expires = expiresOn;
    if (expires == null) return ExpiryStatus.none;
    final today = DateTime(now.year, now.month, now.day);
    final expiry = expires.toDateTime();
    if (expiry.isBefore(today)) return ExpiryStatus.expired;
    if (expiry.difference(today).inDays <= expiringSoonDays) {
      return ExpiryStatus.soon;
    }
    return ExpiryStatus.ok;
  }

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
    int? quantity,
    StockLevel? Function()? level,
    String? Function()? locationId,
    int? Function()? slot,
    String? Function()? lot,
    CalendarDate? Function()? expiresOn,
    CalendarDate? Function()? openedOn,
    double? Function()? price,
    String? Function()? vendor,
    String? Function()? vendorUrl,
    String? Function()? barcode,
    String? Function()? notes,
    List<String>? tags,
    ReorderState? reorder,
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
      quantity: quantity ?? this.quantity,
      level: level == null ? this.level : level(),
      locationId: locationId == null ? this.locationId : locationId(),
      slot: slot == null ? this.slot : slot(),
      lot: lot == null ? this.lot : lot(),
      expiresOn: expiresOn == null ? this.expiresOn : expiresOn(),
      openedOn: openedOn == null ? this.openedOn : openedOn(),
      price: price == null ? this.price : price(),
      vendor: vendor == null ? this.vendor : vendor(),
      vendorUrl: vendorUrl == null ? this.vendorUrl : vendorUrl(),
      barcode: barcode == null ? this.barcode : barcode(),
      notes: notes == null ? this.notes : notes(),
      tags: tags ?? this.tags,
      reorder: reorder ?? this.reorder,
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
    'quantity': quantity,
    'level': level?.name,
    'locationId': locationId,
    'slot': slot,
    'lot': lot,
    'expiresOn': expiresOn?.toIso(),
    'openedOn': openedOn?.toIso(),
    'price': price,
    'vendor': vendor,
    'vendorUrl': vendorUrl,
    'barcode': barcode,
    'notes': notes,
    'tags': tags,
    'reorder': reorder.name,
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
    // Absent in data written before quantities existed: one bottle.
    quantity: math.max(1, (json['quantity'] as num?)?.toInt() ?? 1),
    level: StockLevel.values.firstWhereOrNull((l) => l.name == json['level']),
    locationId: json['locationId'] as String?,
    slot: (json['slot'] as num?)?.toInt(),
    lot: json['lot'] as String?,
    expiresOn: CalendarDate.tryParse(json['expiresOn'] as String?),
    openedOn: CalendarDate.tryParse(json['openedOn'] as String?),
    price: (json['price'] as num?)?.toDouble(),
    vendor: json['vendor'] as String?,
    vendorUrl: json['vendorUrl'] as String?,
    barcode: json['barcode'] as String?,
    notes: json['notes'] as String?,
    tags: [
      for (final tag in (json['tags'] as List<Object?>? ?? const []))
        tag! as String,
    ],
    reorder: _enumByName(
      ReorderState.values,
      json['reorder'],
      ReorderState.none,
    ),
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
