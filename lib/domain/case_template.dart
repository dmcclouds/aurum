import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'potency.dart';
import 'product.dart';

/// One slot of a saved case layout.
@immutable
class TemplateSlot {
  const TemplateSlot({
    required this.slot,
    required this.kind,
    required this.name,
    this.potency,
    this.ingredients = const [],
    this.maker,
    this.form,
  });

  final int slot;
  final ProductKind kind;
  final String name;
  final Potency? potency;
  final List<Ingredient> ingredients;
  final String? maker;
  final String? form;

  String get title => potency == null ? name : '$name ${potency!.label}';

  Map<String, Object?> toJson() => {
    'slot': slot,
    'kind': kind.name,
    'name': name,
    'potency': potency?.label,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
    'maker': maker,
    'form': form,
  };

  static TemplateSlot fromJson(Map<String, Object?> json) => TemplateSlot(
    slot: (json['slot']! as num).toInt(),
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
    maker: json['maker'] as String?,
    form: json['form'] as String?,
  );
}

/// A saved layout of a case: which remedy goes in which slot.
///
/// Made by saving any case as a template; used to fill another case of the
/// same layout in one step.
@immutable
class CaseTemplate {
  const CaseTemplate({
    required this.id,
    required this.name,
    required this.slotCount,
    required this.slots,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final int slotCount;
  final List<TemplateSlot> slots;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'slotCount': slotCount,
    'slots': slots.map((s) => s.toJson()).toList(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static CaseTemplate fromJson(Map<String, Object?> json) => CaseTemplate(
    id: json['id']! as String,
    name: json['name']! as String,
    slotCount: (json['slotCount']! as num).toInt(),
    slots: [
      for (final raw in (json['slots'] as List<Object?>? ?? const []))
        TemplateSlot.fromJson((raw! as Map).cast<String, Object?>()),
    ]..sort((a, b) => a.slot.compareTo(b.slot)),
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );

  @override
  bool operator ==(Object other) =>
      other is CaseTemplate &&
      const DeepCollectionEquality().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality().hash(toJson());
}
