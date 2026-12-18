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
    this.note,
  });

  final String id;
  final String name;
  final Potency? potency;

  /// A short note ("for eczema, 2nd line"); it goes with the entry when it
  /// is received or removed. An older version drops it on saving.
  final String? note;

  ToBuyItem withNote(String? value, DateTime now) => ToBuyItem(
    id: id,
    name: name,
    potency: potency,
    note: value,
    createdAt: createdAt,
    updatedAt: now,
  );
  final DateTime createdAt;
  final DateTime updatedAt;

  /// "Rhus toxicodendron 30C".
  String get label => potency == null ? name : '$name ${potency!.label}';

  /// One remedy at one potency, for not listing it twice.
  String get key => toBuyKey(name, potency);

  /// Whether [product] is what this entry is for: the same single remedy,
  /// at its potency (any, when it names none); or, with no potency, any
  /// product of that name (a combination by its brand, a vitamin).
  bool isMetBy(Product product) =>
      compactKey(product.name) == compactKey(name) &&
      (product.kind == ProductKind.single
          ? potency == null || product.potency == potency
          : potency == null);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'potency': potency?.label,
    if (note != null) 'note': note,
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
      note: switch (json['note']) {
        final String note when note.trim().isNotEmpty => note.trim(),
        _ => null,
      },
      createdAt: created,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          created,
    );
  }
}

/// Whether [items] hold [name] at any of [potencies]: one for most
/// remedies, each of "30C or 200C" when either will do.
bool anyOnToBuy(
  Iterable<ToBuyItem> items,
  String name,
  Iterable<Potency?> potencies,
) {
  final keys = {for (final p in potencies) toBuyKey(name, p)};
  return items.any((item) => keys.contains(item.key));
}

String toBuyKey(String name, Potency? potency) =>
    '${compactKey(name)}|${potency?.label}';
