import 'package:meta/meta.dart';

import 'potency.dart';
import 'product.dart';
import 'text_normalize.dart';

/// A remedy to buy that is not in the inventory yet, such as one a
/// protocol needs. A product already kept goes on To Buy by its own flag
/// instead. Adding a matching product takes the entry off the list.
@immutable
class ToBuyItem {
  const ToBuyItem({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.potency,
  });

  final String id;
  final String name;
  final Potency? potency;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// "Rhus toxicodendron 30C".
  String get label => potency == null ? name : '$name ${potency!.label}';

  /// One remedy at one potency, for not listing it twice.
  String get key => toBuyKey(name, potency);

  /// Whether [product] is what this entry is for: the same single remedy,
  /// at its potency (any, when it names none).
  bool isMetBy(Product product) =>
      product.kind == ProductKind.single &&
      compactKey(product.name) == compactKey(name) &&
      (potency == null || product.potency == potency);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'potency': potency?.label,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static ToBuyItem fromJson(Map<String, Object?> json) {
    final created =
        DateTime.tryParse(json['createdAt'] as String? ?? '')?.toUtc() ??
        DateTime.utc(2026);
    return ToBuyItem(
      id: json['id']! as String,
      name: json['name']! as String,
      potency: switch (json['potency']) {
        final String label => Potency.tryParse(label),
        _ => null,
      },
      createdAt: created,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          created,
    );
  }
}

String toBuyKey(String name, Potency? potency) =>
    '${compactKey(name)}|${potency?.label}';
