import 'package:collection/collection.dart';

import 'case_template.dart';
import 'location.dart';
import 'product.dart';

/// Sets [product]'s level, or clears it when [level] is null.
///
/// With more than one, Empty means the one in use is finished: the next is
/// opened, so the quantity drops by one and the level is cleared, since
/// nobody has said how full the new one is.
///
/// Dropping to Low or Empty puts the last one on the reorder list, unless
/// it is already there or already ordered; spares mean nothing is needed
/// yet. Going back up never takes it off, because the user may still want
/// a spare.
Product withLevel(Product product, StockLevel? level, DateTime now) {
  if (level == StockLevel.empty && product.quantity > 1) {
    return product.copyWith(
      quantity: product.quantity - 1,
      level: () => null,
      openedOn: () => null,
      updatedAt: now,
    );
  }
  final falling =
      (level == StockLevel.low || level == StockLevel.empty) &&
      product.quantity <= 1 &&
      product.reorder == ReorderState.none;
  return product.copyWith(
    level: () => level,
    reorder: falling ? ReorderState.needed : product.reorder,
    updatedAt: now,
  );
}

/// The product as it is after an order of it arrives: off the reorder list
/// and wherever the user says it now lives. An empty one is replaced, and
/// its level cleared; otherwise the new one joins it and the quantity
/// grows.
Product received(
  Product product, {
  required DateTime now,
  String? locationId,
  int? slot,
}) {
  final replaces = product.level == StockLevel.empty;
  return product.copyWith(
    level: replaces ? () => null : null,
    quantity: replaces ? product.quantity : product.quantity + 1,
    reorder: ReorderState.none,
    locationId: () => locationId ?? product.locationId,
    slot: () => locationId == null ? product.slot : slot,
    openedOn: replaces ? () => null : null,
    updatedAt: now,
  );
}

/// Every bottle across [products], counting each product's quantity.
int totalQuantity(Iterable<Product> products) =>
    products.fold(0, (sum, p) => sum + p.quantity);

/// The product [candidate] would duplicate: the same thing, from the same
/// maker, in the same form and size, kept in the same place and slot, with
/// no lot or expiry that tells them apart. Adding [candidate] should add to
/// its quantity instead of making a second entry.
Product? sameStock(Iterable<Product> products, Product candidate) {
  String? norm(String? text) => text?.trim().toLowerCase();
  bool same(Product p) =>
      p.id != candidate.id &&
      p.kind == candidate.kind &&
      norm(p.name) == norm(candidate.name) &&
      p.potency == candidate.potency &&
      const ListEquality<Ingredient>().equals(
        p.ingredients,
        candidate.ingredients,
      ) &&
      norm(p.strength) == norm(candidate.strength) &&
      norm(p.maker) == norm(candidate.maker) &&
      norm(p.form) == norm(candidate.form) &&
      p.sizeAmount == candidate.sizeAmount &&
      (p.sizeAmount == null || p.sizeUnit == candidate.sizeUnit) &&
      norm(p.pelletSize) == norm(candidate.pelletSize) &&
      p.locationId == candidate.locationId &&
      p.slot == candidate.slot &&
      norm(p.lot) == norm(candidate.lot) &&
      p.expiresOn == candidate.expiresOn;
  return products.firstWhereOrNull(same);
}

/// Which product sits in each slot of [caseLocation].
Map<int, Product> slotOccupancy(
  Location caseLocation,
  Iterable<Product> products,
) => {
  for (final product in products)
    if (product.locationId == caseLocation.id && product.slot != null)
      product.slot!: product,
};

/// The lowest empty slot of [caseLocation], or null when it is full or is
/// not a case.
int? nextFreeSlot(Location caseLocation, Iterable<Product> products) {
  final count = caseLocation.slotCount ?? 0;
  final taken = slotOccupancy(caseLocation, products).keys.toSet();
  for (var slot = 1; slot <= count; slot++) {
    if (!taken.contains(slot)) return slot;
  }
  return null;
}

/// What deleting [location] does to everything in it: nested places and
/// products move up to its parent (or to no place at all), and products
/// lose their slot numbers, which only meant something in that case.
({List<Location> locations, List<Product> products}) contentsAfterDeleting(
  Location location,
  Iterable<Location> allLocations,
  Iterable<Product> allProducts,
  DateTime now,
) => (
  locations: [
    for (final child in allLocations)
      if (child.parentId == location.id && child.id != location.id)
        child.copyWith(parentId: () => location.parentId, updatedAt: now),
  ],
  products: [
    for (final product in allProducts)
      if (product.locationId == location.id)
        product.copyWith(
          locationId: () => location.parentId,
          slot: () => null,
          updatedAt: now,
        ),
  ],
);

/// What "Move contents" does: everything directly in [from], products and
/// the places inside it, moves into [to]. [to] must not be [from] or inside
/// it.
///
/// Into a case, a product keeps its slot number when that slot exists and
/// is free there; otherwise it goes in with no slot, never on top of
/// another. Anywhere else, slots are cleared.
({List<Location> locations, List<Product> products}) contentsAfterMoving(
  Location from,
  Location to,
  Iterable<Location> allLocations,
  Iterable<Product> allProducts,
  DateTime now,
) {
  final taken = to.isCase
      ? slotOccupancy(to, allProducts).keys.toSet()
      : <int>{};
  final capacity = to.slotCount ?? 0;
  final moving = [
    for (final product in allProducts)
      if (product.locationId == from.id) product,
  ]..sort((a, b) => (a.slot ?? 1 << 30).compareTo(b.slot ?? 1 << 30));
  return (
    locations: [
      for (final child in allLocations)
        if (child.parentId == from.id && child.id != to.id)
          child.copyWith(parentId: () => to.id, updatedAt: now),
    ],
    products: [
      for (final product in moving)
        product.copyWith(
          locationId: () => to.id,
          slot: () {
            final slot = product.slot;
            if (slot == null || slot > capacity || !taken.add(slot)) {
              return null;
            }
            return slot;
          },
          updatedAt: now,
        ),
    ],
  );
}

/// A template of [caseLocation] as it is now, one slot per occupied slot.
CaseTemplate templateFromCase({
  required String id,
  required String name,
  required Location caseLocation,
  required Iterable<Product> products,
  required DateTime now,
}) {
  final occupied = slotOccupancy(caseLocation, products);
  final slots = occupied.keys.toList()..sort();
  return CaseTemplate(
    id: id,
    name: name,
    slotCount: caseLocation.slotCount ?? 0,
    slots: [
      for (final slot in slots)
        TemplateSlot(
          slot: slot,
          kind: occupied[slot]!.kind,
          name: occupied[slot]!.name,
          potency: occupied[slot]!.potency,
          ingredients: occupied[slot]!.ingredients,
          maker: occupied[slot]!.maker,
          form: occupied[slot]!.form,
        ),
    ],
    updatedAt: now,
  );
}

/// New products filling [caseLocation] from [template], one per template
/// slot that is empty in the case. Occupied slots are left alone, so
/// applying a template twice never duplicates anything.
List<Product> productsFromTemplate({
  required CaseTemplate template,
  required Location caseLocation,
  required Iterable<Product> existing,
  required String Function() newId,
  required DateTime now,
}) {
  final taken = slotOccupancy(caseLocation, existing).keys.toSet();
  final capacity = caseLocation.slotCount ?? 0;
  return [
    for (final slot in template.slots)
      if (!taken.contains(slot.slot) && slot.slot <= capacity)
        Product(
          id: newId(),
          kind: slot.kind,
          name: slot.name,
          potency: slot.potency,
          ingredients: slot.ingredients,
          maker: slot.maker,
          form: slot.form,
          locationId: caseLocation.id,
          slot: slot.slot,
          createdAt: now,
          updatedAt: now,
        ),
  ];
}

/// Products to show for "Show the ones I have" or a duplicate warning:
/// the same remedy at the same potency (or the same combination or other
/// product by name), whatever its maker.
List<Product> sameProduct(
  Iterable<Product> products, {
  required ProductKind kind,
  required String name,
  Object? potency,
}) => [
  for (final product in products)
    if (product.kind == kind &&
        product.name.toLowerCase() == name.trim().toLowerCase() &&
        (kind != ProductKind.single || product.potency == potency))
      product,
];

/// Shopping list items, grouped by vendor; products without a vendor are
/// grouped under null, shown last.
Map<String?, List<Product>> shoppingListByVendor(Iterable<Product> products) {
  final groups = <String?, List<Product>>{};
  for (final product in products) {
    if (product.reorder == ReorderState.none) continue;
    final vendor = product.vendor?.trim();
    groups
        .putIfAbsent(vendor == null || vendor.isEmpty ? null : vendor, () => [])
        .add(product);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) {
      if (a == null) return 1;
      if (b == null) return -1;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
  return {
    for (final key in keys)
      key: groups[key]!
        ..sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        ),
  };
}

/// The shopping list as plain text for sharing.
String shoppingListText(Map<String?, List<Product>> byVendor) {
  final buffer = StringBuffer();
  for (final entry in byVendor.entries) {
    if (buffer.isNotEmpty) buffer.writeln();
    buffer.writeln(entry.key ?? 'Other');
    for (final product in entry.value) {
      final detail = [
        ?product.maker,
        ?product.form,
        ?product.sizeLabel,
      ].join(', ');
      final ordered = product.reorder == ReorderState.ordered
          ? ' (ordered)'
          : '';
      buffer.writeln(
        '• ${product.title}${detail.isEmpty ? '' : ' — $detail'}$ordered',
      );
    }
  }
  return buffer.toString().trimRight();
}
