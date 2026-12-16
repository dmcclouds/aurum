import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

/// The most numbered slots a case can have: more than any real case, few
/// enough that a typo ("Slot 14000") cannot make a case of thousands.
const maxCaseSlots = 500;

/// A place products are kept: a room, a cabinet, a shelf, or a case.
///
/// Locations nest to any depth. A case is a location with numbered slots, so
/// a product can be placed as precisely as "Office › Case B › Slot 14" or as
/// loosely as "Kitchen".
@immutable
class Location {
  const Location({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.parentId,
    this.slotCount,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String? parentId;

  /// Number of numbered slots, when this location is a case. Null for an
  /// ordinary place.
  final int? slotCount;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isCase => (slotCount ?? 0) > 0;

  Location copyWith({
    String? name,
    String? Function()? parentId,
    int? Function()? slotCount,
    int? sortOrder,
    DateTime? updatedAt,
  }) => Location(
    id: id,
    name: name ?? this.name,
    parentId: parentId == null ? this.parentId : parentId(),
    slotCount: slotCount == null ? this.slotCount : slotCount(),
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'parentId': parentId,
    'slotCount': slotCount,
    'sortOrder': sortOrder,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static Location fromJson(Map<String, Object?> json) => Location(
    id: json['id']! as String,
    name: json['name']! as String,
    parentId: json['parentId'] as String?,
    slotCount: (json['slotCount'] as num?)?.toInt(),
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.parse(json['createdAt']! as String),
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );

  @override
  bool operator ==(Object other) =>
      other is Location &&
      const DeepCollectionEquality().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality().hash(toJson());
}

/// Read-only navigation over a set of locations.
///
/// Tolerates what sync can briefly produce: a parent that has not arrived
/// yet (treated as top level) and, defensively, a cycle (walking stops at
/// the first repeat rather than looping).
class LocationTree {
  LocationTree(Iterable<Location> locations)
    : _byId = {for (final location in locations) location.id: location};

  final Map<String, Location> _byId;

  Location? operator [](String? id) => id == null ? null : _byId[id];

  Iterable<Location> get all => _byId.values;

  /// Top-level locations, in display order.
  List<Location> get roots => _sorted(
    _byId.values.where(
      (l) => l.parentId == null || !_byId.containsKey(l.parentId),
    ),
  );

  List<Location> childrenOf(String id) =>
      _sorted(_byId.values.where((l) => l.parentId == id && l.id != id));

  /// The chain from the top level down to [id], inclusive.
  List<Location> pathTo(String id) {
    final path = <Location>[];
    final seen = <String>{};
    var current = _byId[id];
    while (current != null && seen.add(current.id)) {
      path.insert(0, current);
      current = current.parentId == null ? null : _byId[current.parentId];
    }
    return path;
  }

  /// "Office › Case B", plus " › Slot 14" when a slot is given.
  String label(String? id, {int? slot}) {
    if (id == null || !_byId.containsKey(id)) return '';
    final names = pathTo(id).map((l) => l.name).toList();
    if (slot != null) names.add('Slot $slot');
    return names.join(' › ');
  }

  /// [id] and every location nested under it, for "everything in the
  /// basement" filters.
  Set<String> subtreeIds(String id) {
    final result = <String>{};
    final pending = [id];
    while (pending.isNotEmpty) {
      final next = pending.removeLast();
      if (!result.add(next)) continue;
      pending.addAll(
        _byId.values.where((l) => l.parentId == next).map((l) => l.id),
      );
    }
    return result;
  }

  /// Whether moving [id] under [newParentId] would put it inside itself.
  bool wouldCreateCycle(String id, String? newParentId) =>
      newParentId != null && subtreeIds(id).contains(newParentId);

  static List<Location> _sorted(Iterable<Location> locations) =>
      locations.toList()..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0
            ? byOrder
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
}
