import 'package:collection/collection.dart';

import 'location.dart';
import 'product.dart';
import 'to_buy_item.dart';

/// [places] tidied: counts below one dropped, and the same spot outside a
/// slot merged into one entry, first place first.
List<Stock> tidyPlaces(Iterable<Stock> places) {
  final out = <Stock>[];
  for (final stock in places) {
    if (stock.count < 1) continue;
    final index = stock.slot == null
        ? out.indexWhere((s) => s.sameSpot(stock))
        : -1;
    if (index < 0) {
      out.add(stock);
    } else {
      out[index] = out[index].withCount(out[index].count + stock.count);
    }
  }
  return out;
}

/// [product] with its places set to [places]. When the last one goes,
/// where it was is kept as [Product.lastPlace], so Received can put the
/// next one back there.
Product withPlaces(Product product, Iterable<Stock> places, DateTime now) {
  final tidy = tidyPlaces(places);
  return product.copyWith(
    places: tidy,
    lastPlace: () => tidy.isEmpty
        ? (product.places.isEmpty
              ? product.lastPlace
              : product.places.last.withCount(1))
        : null,
    updatedAt: now,
  );
}

/// [product] with [count] more in [locationId] (and [slot]).
Product addedTo(
  Product product, {
  required String? locationId,
  int? slot,
  int count = 1,
  required DateTime now,
}) => withPlaces(product, [
  ...product.places,
  Stock(locationId: locationId, slot: slot, count: count),
], now);

/// [product] with one fewer at [at]: that place goes when none are left
/// there, which frees a slot.
Product removedOne(Product product, Stock at, DateTime now) =>
    withPlaces(product, [
      for (final stock in product.places)
        if (stock.sameSpot(at)) stock.withCount(stock.count - 1) else stock,
    ], now);

/// [product] with [count] of what is at [from] moved to [toLocationId] (and
/// [toSlot]).
Product moved(
  Product product, {
  required Stock from,
  required int count,
  required String? toLocationId,
  int? toSlot,
  required DateTime now,
}) {
  final moving = count.clamp(0, from.count);
  return withPlaces(product, [
    for (final stock in product.places)
      if (stock.sameSpot(from))
        stock.withCount(stock.count - moving)
      else
        stock,
    Stock(locationId: toLocationId, slot: toSlot, count: moving),
  ], now);
}

/// The product as it is after an order of it arrives: [count] more in the
/// given place, and off the reorder list.
Product received(
  Product product, {
  required DateTime now,
  required String? locationId,
  int? slot,
  int count = 1,
}) => addedTo(
  product,
  locationId: locationId,
  slot: slot,
  count: count,
  now: now,
).copyWith(reorder: ReorderState.none);

/// Where Received suggests putting a product: where it is now, or where the
/// last one was.
Stock? receivingPlace(Product product) =>
    product.places.firstOrNull ?? product.lastPlace;

/// Every bottle across [products].
int totalQuantity(Iterable<Product> products) =>
    products.fold(0, (sum, p) => sum + p.quantity);

/// [product]'s places, the most first: for showing the biggest one and how
/// many more.
List<Stock> placesByCount(Product product) {
  final byLocation = <String?, int>{};
  for (final stock in product.places) {
    byLocation[stock.locationId] =
        (byLocation[stock.locationId] ?? 0) + stock.count;
  }
  final entries = byLocation.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in entries) Stock(locationId: e.key, count: e.value)];
}

/// The product the user already has that [candidate] is: the same kind,
/// name, potency and strength, and no detail set on both that differs
/// (maker, form, size, pellet size). A detail left blank never tells two
/// apart. Adding [candidate] adds to it, unless the user says otherwise.
Product? matchingProduct(Iterable<Product> products, Product candidate) {
  String? norm(String? text) {
    final t = text?.trim().toLowerCase();
    return t == null || t.isEmpty ? null : t;
  }

  bool agree(Object? a, Object? b) => a == null || b == null || a == b;
  bool same(Product p) =>
      p.id != candidate.id &&
      p.kind == candidate.kind &&
      norm(p.name) == norm(candidate.name) &&
      p.potency == candidate.potency &&
      norm(p.strength) == norm(candidate.strength) &&
      agree(norm(p.maker), norm(candidate.maker)) &&
      agree(norm(p.form), norm(candidate.form)) &&
      agree(p.sizeAmount, candidate.sizeAmount) &&
      agree(
        p.sizeAmount == null ? null : p.sizeUnit,
        candidate.sizeAmount == null ? null : candidate.sizeUnit,
      ) &&
      agree(norm(p.pelletSize), norm(candidate.pelletSize));
  return products.firstWhereOrNull(same);
}

/// What sits in each slot of [caseLocation]. A slot can hold more than one.
/// A slot kept for an out product ([Product.keptPlace]) is taken by it.
Map<int, List<Product>> slotOccupancy(
  Location caseLocation,
  Iterable<Product> products,
) {
  final out = <int, List<Product>>{};
  for (final product in products) {
    for (final stock in [...product.places, ?product.keptPlace]) {
      if (stock.locationId == caseLocation.id && stock.slot != null) {
        out.putIfAbsent(stock.slot!, () => []).add(product);
      }
    }
  }
  return out;
}

/// Whether [stock] in [caseLocation] has no slot the case shows: none at
/// all (from an older version, or a place deleted around it), or one past
/// its last (when the case was made smaller on one device while another
/// put something in a high slot). Listed as Not in a slot, so it is never
/// hidden.
bool outsideSlots(Location caseLocation, Stock stock) =>
    stock.locationId == caseLocation.id &&
    (stock.slot == null || stock.slot! > (caseLocation.slotCount ?? 0));

/// The empty slots of [caseLocation], lowest first.
List<int> freeSlots(Location caseLocation, Iterable<Product> products) {
  final taken = slotOccupancy(caseLocation, products).keys.toSet();
  return [
    for (var slot = 1; slot <= (caseLocation.slotCount ?? 0); slot++)
      if (!taken.contains(slot)) slot,
  ];
}

/// The lowest empty slot of [caseLocation], or null when it is full or is
/// not a case.
int? nextFreeSlot(Location caseLocation, Iterable<Product> products) =>
    freeSlots(caseLocation, products).firstOrNull;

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
      if (product.locationIds.contains(location.id))
        withPlaces(product, [
          for (final stock in product.places)
            stock.locationId == location.id
                ? Stock(locationId: location.parentId, count: stock.count)
                : stock,
        ], now)
      // Out, its place kept here: kept a level up instead, or let go at
      // the top.
      else if (product.keptPlace?.locationId == location.id)
        product.copyWith(
          lastPlace: () => location.parentId == null
              ? null
              : Stock(locationId: location.parentId),
          updatedAt: now,
        ),
  ],
);

/// Whether everything in [moving] fits in [to]: into a case, each bottle
/// needs an empty slot of its own (a slot holding anything is not counted,
/// though a slot can be shared). Anywhere else, everything fits. Checked
/// before a move, so a move into a case too small changes nothing.
({int needed, int free}) roomFor(
  Location to,
  Iterable<(Product, Iterable<Stock>)> moving,
  Iterable<Product> allProducts,
) {
  if (!to.isCase) return (needed: 0, free: 0);
  var needed = 0;
  for (final (_, stocks) in moving) {
    for (final stock in stocks) {
      // Already in a slot there: it stays where it is.
      if (stock.locationId == to.id && stock.slot != null) continue;
      needed += stock.count;
    }
  }
  return (needed: needed, free: freeSlots(to, allProducts).length);
}

/// What Move contents would move out of [from]: each product held there,
/// with its places there, in slot order.
List<(Product, List<Stock>)> contentsOf(
  Location from,
  Iterable<Product> allProducts,
) => [
  for (final product in allProducts)
    if (product.locationIds.contains(from.id))
      (
        product,
        [
          for (final s in product.places)
            if (s.locationId == from.id) s,
        ]..sort((a, b) => (a.slot ?? 1 << 30).compareTo(b.slot ?? 1 << 30)),
      ),
];

/// Products moved into [to]: every one of [moving] goes there. Into a case
/// each one needs a slot: a slot number that is free there is kept, then
/// the free slots are used in order. What does not fit stays where it was,
/// and is counted in [left].
({List<Product> products, int left}) placeInto(
  Location to,
  Iterable<(Product, Iterable<Stock>)> moving,
  Iterable<Product> allProducts,
  DateTime now,
) {
  final free = to.isCase ? freeSlots(to, allProducts) : <int>[];
  final out = <Product>[];
  var left = 0;
  final wanted = [
    for (final (_, stocks) in moving)
      for (final s in stocks)
        if (s.slot != null && s.locationId != to.id) s.slot!,
  ];
  final reserved = {
    for (final slot in wanted)
      if (free.contains(slot)) slot,
  };
  int? takeSlot(int? preferred) {
    if (preferred != null && reserved.remove(preferred)) {
      free.remove(preferred);
      return preferred;
    }
    final next = free.firstWhereOrNull((s) => !reserved.contains(s));
    if (next != null) free.remove(next);
    return next;
  }

  for (final (product, stocks) in moving) {
    final keep = <Stock>[
      for (final s in product.places)
        if (!stocks.any((m) => m.sameSpot(s))) s,
    ];
    final added = <Stock>[];
    for (final stock in stocks) {
      // Already there: stays, unless it is in the case without a slot.
      if (stock.locationId == to.id && (stock.slot != null || !to.isCase)) {
        keep.add(stock);
        continue;
      }
      if (!to.isCase) {
        added.add(Stock(locationId: to.id, count: stock.count));
        continue;
      }
      var unplaced = 0;
      for (var i = 0; i < stock.count; i++) {
        final slot = takeSlot(i == 0 ? stock.slot : null);
        if (slot == null) {
          unplaced++;
        } else {
          added.add(Stock(locationId: to.id, slot: slot));
        }
      }
      if (unplaced > 0) {
        keep.add(stock.withCount(unplaced));
        left += unplaced;
      }
    }
    out.add(withPlaces(product, [...keep, ...added], now));
  }
  return (products: out, left: left);
}

/// What "Move contents" does: everything directly in [from], products and
/// the places inside it, moves into [to]. [to] must not be [from] or inside
/// it. Into a case, see [placeInto].
({List<Location> locations, List<Product> products, int left})
contentsAfterMoving(
  Location from,
  Location to,
  Iterable<Location> allLocations,
  Iterable<Product> allProducts,
  DateTime now,
) {
  final placed = placeInto(to, contentsOf(from, allProducts), allProducts, now);
  // Out products whose place is kept in [from] keep it in [to]: in the
  // same slot where it is free there, else in the next free one.
  final after = {
    for (final p in allProducts) p.id: p,
    for (final p in placed.products) p.id: p,
  };
  final free = to.isCase ? freeSlots(to, after.values) : <int>[];
  final kept = <Product>[];
  for (final product in allProducts) {
    final place = product.keptPlace;
    if (place == null || place.locationId != from.id) continue;
    int? slot;
    if (to.isCase) {
      slot = free.contains(place.slot) ? place.slot : free.firstOrNull;
      free.remove(slot);
    }
    kept.add(
      product.copyWith(
        lastPlace: () => Stock(locationId: to.id, slot: slot),
        updatedAt: now,
      ),
    );
  }
  return (
    locations: [
      for (final child in allLocations)
        if (child.parentId == from.id && child.id != to.id)
          child.copyWith(parentId: () => to.id, updatedAt: now),
    ],
    products: [...placed.products, ...kept],
    left: placed.left,
  );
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

/// The Reorder list, A to Z.
List<Product> shoppingList(Iterable<Product> products) => [
  for (final product in products)
    if (product.reorder == ReorderState.needed) product,
]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

/// The To Buy list as plain text for sharing: products, then remedies not
/// kept yet.
String shoppingListText(
  List<Product> list, [
  List<ToBuyItem> items = const [],
]) => [
  for (final product in list)
    () {
      final detail = [
        ?product.maker,
        ?product.form,
        ?product.sizeLabel,
      ].join(', ');
      final note = product.toBuyNote == null ? '' : ' (${product.toBuyNote})';
      return '• ${product.title}${detail.isEmpty ? '' : ' — $detail'}$note';
    }(),
  for (final item in items)
    '• ${item.label}${item.note == null ? '' : ' (${item.note})'}',
].join('\n');
