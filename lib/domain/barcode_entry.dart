import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'potency.dart';
import 'product.dart';

/// What a barcode means: a product type (remedy, potency, maker, form,
/// size and pellet size), never one particular bottle. Two identical bottles share a barcode.
///
/// Learned whenever the user saves a product with a barcode, and synced, so
/// a product scanned once is recognised on every device after that, whether
/// or not any public database knows it.
@immutable
class BarcodeEntry {
  const BarcodeEntry({
    required this.code,
    required this.kind,
    required this.name,
    required this.updatedAt,
    this.potency,
    this.ingredients = const [],
    this.strength,
    this.maker,
    this.form,
    this.sizeAmount,
    this.sizeUnit,
    this.pelletSize,
  });

  /// Learns what [product]'s barcode means from the product itself. A
  /// pellet size is often left out: one the barcode already had is kept
  /// unless the product gives another.
  factory BarcodeEntry.fromProduct(
    Product product,
    DateTime now, {
    BarcodeEntry? before,
  }) => BarcodeEntry(
    code: product.barcode!,
    kind: product.kind,
    name: product.name,
    potency: product.potency,
    ingredients: product.ingredients,
    strength: product.strength,
    maker: product.maker,
    form: product.form,
    sizeAmount: product.sizeAmount,
    sizeUnit: product.sizeUnit,
    pelletSize: product.pelletSize ?? before?.pelletSize,
    updatedAt: now,
  );

  /// Digits only, as scanned.
  final String code;
  final ProductKind kind;
  final String name;
  final Potency? potency;
  final List<Ingredient> ingredients;
  final String? strength;
  final String? maker;
  final String? form;
  final double? sizeAmount;
  final String? sizeUnit;

  /// "#35"; never needed, so often missing. Older entries have none.
  final String? pelletSize;
  final DateTime updatedAt;

  /// Whether [product] is the kind of product this barcode describes, for
  /// "Show the ones I have".
  bool describes(Product product) =>
      product.barcode == code ||
      (product.kind == kind &&
          product.name == name &&
          product.potency == potency &&
          product.maker == maker &&
          product.form == form);

  Map<String, Object?> toJson() => {
    'code': code,
    'kind': kind.name,
    'name': name,
    'potency': potency?.label,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
    'strength': strength,
    'maker': maker,
    'form': form,
    'sizeAmount': sizeAmount,
    'sizeUnit': sizeUnit,
    if (pelletSize != null) 'pelletSize': pelletSize,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static BarcodeEntry fromJson(Map<String, Object?> json) => BarcodeEntry(
    code: json['code']! as String,
    kind: enumByName(ProductKind.values, json['kind'], ProductKind.single),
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
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );

  @override
  bool operator ==(Object other) =>
      other is BarcodeEntry &&
      const DeepCollectionEquality().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality().hash(toJson());
}

/// Keeps only digits, so "0 12345 67890 5" and "012345678905" are one code.
String normalizeBarcode(String raw) => raw.replaceAll(RegExp(r'\D'), '');
