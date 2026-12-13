import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'inventory_filter.dart';
import 'product.dart';

/// A named filter and sort the user can return to in one tap, such as
/// "Travel kit" or "Everything in the basement".
@immutable
class SavedView {
  const SavedView({
    required this.id,
    required this.name,
    required this.filter,
    required this.updatedAt,
    this.sort = InventorySort.name,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final InventoryFilter filter;
  final InventorySort sort;
  final int sortOrder;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'filter': filter.toJson(),
    'sort': sort.name,
    'sortOrder': sortOrder,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static SavedView fromJson(Map<String, Object?> json) => SavedView(
    id: json['id']! as String,
    name: json['name']! as String,
    filter: InventoryFilter.fromJson(
      (json['filter'] as Map?)?.cast<String, Object?>() ?? const {},
    ),
    sort: enumByName(InventorySort.values, json['sort'], InventorySort.name),
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );

  @override
  bool operator ==(Object other) =>
      other is SavedView &&
      const DeepCollectionEquality.unordered().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality.unordered().hash(toJson());
}

/// Views every inventory needs, offered without setup.
const builtInViews = <(String, InventoryFilter)>[
  (
    'Running low',
    InventoryFilter(statuses: {StatusFacet.low, StatusFacet.empty}),
  ),
  (
    'Expiring soon',
    InventoryFilter(statuses: {StatusFacet.expiringSoon, StatusFacet.expired}),
  ),
];
