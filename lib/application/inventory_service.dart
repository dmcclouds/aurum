import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../data/inventory_repository.dart';
import '../domain/barcode_entry.dart';
import '../domain/free_limit.dart';
import '../domain/inventory_rules.dart';
import '../domain/location.dart';
import '../domain/maker_kits.dart';
import '../domain/potency.dart';
import '../domain/product.dart';
import '../domain/product_merge.dart';
import '../domain/text_normalize.dart';
import '../domain/to_buy_item.dart';
import 'sharing.dart';

/// The outcome of an attempt to add products.
sealed class AddOutcome {
  const AddOutcome();
}

class Added extends AddOutcome {
  const Added(this.products);
  final List<Product> products;
}

/// The free limit stopped some or all of the products. [allowed] is how
/// many could still be added now, which may be zero.
class LimitReached extends AddOutcome {
  const LimitReached({required this.allowed, required this.requested});
  final int allowed;
  final int requested;
}

/// Inventory operations that span more than one record or carry a rule.
/// Screens call these rather than the repository, so every rule (the free
/// limit, learning barcodes, auto-reorder) holds wherever a change is made.
/// Where the Add screen keeps the last-used maker, form and location.
const entryDefaultsKey = 'entry.defaults';

class InventoryService {
  InventoryService(this._repo, {required this._isPro, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final InventoryRepository _repo;
  final bool Function() _isPro;
  final Uuid _uuid;

  String newId() => _uuid.v4();

  /// Adds [products] if the free limit allows all of them. With
  /// [partial], adds as many as it allows (for "import the first 20").
  Future<AddOutcome> addProducts(
    List<Product> products, {
    bool partial = false,
  }) async {
    final count = await _repo.productCount();
    final allowed = productsAllowedToAdd(
      currentCount: count,
      requested: products.length,
      isPro: _isPro(),
    );
    if (allowed < products.length && !(partial && allowed > 0)) {
      return LimitReached(allowed: allowed, requested: products.length);
    }
    final toAdd = products.take(allowed).toList();
    final wanted = await _repo.toBuyItems();
    await _repo.transaction(() async {
      for (final product in toAdd) {
        await _repo.saveProduct(product);
        await _learnBarcode(product);
      }
      // Bought: what was on To Buy for it comes off.
      for (final item in wanted) {
        if (toAdd.any(item.isMetBy)) await _repo.deleteToBuy(item.id);
      }
    });
    return Added(toAdd);
  }

  /// Whether one more product can be added right now.
  Future<bool> canAddOne() async =>
      productsAllowedToAdd(
        currentCount: await _repo.productCount(),
        requested: 1,
        isPro: _isPro(),
      ) ==
      1;

  /// Saves an edited product. Editing is never limited.
  /// Saves [product] as edited. With [openedAs], what the edit started
  /// from: when the product changed since (a sync, another screen), only
  /// what this edit changed is applied to it, field by field and counts
  /// combined, so the other change is not undone.
  Future<void> updateProduct(Product product, {Product? openedAs}) async {
    await _repo.transaction(() async {
      var edited = product;
      final current = openedAs == null ? null : await _repo.product(product.id);
      if (openedAs != null &&
          current != null &&
          !current.updatedAt.isAtSameMomentAs(openedAs.updatedAt)) {
        final merged = mergeProductPayloads(
          base: jsonEncode(openedAs.toJson()),
          local: jsonEncode(product.toJson()),
          remote: jsonEncode(current.toJson()),
          localIsNewer: true,
        );
        if (merged != null) {
          edited = Product.fromJson(
            (jsonDecode(merged) as Map).cast<String, Object?>(),
          );
        }
      }
      final stamped = edited.copyWith(updatedAt: _repo.now());
      await _repo.saveProduct(stamped);
      await _learnBarcode(stamped);
    });
  }

  Future<void> updateProducts(Iterable<Product> products) => _repo.saveProducts(
    products.map((p) => p.copyWith(updatedAt: _repo.now())),
  );

  /// Puts a remedy the user does not keep on To Buy, once, with [note]
  /// (the form a protocol says, "liquid"). Returns false when it was
  /// already there.
  Future<bool> addToBuy(String name, Potency? potency, {String? note}) async {
    final key = toBuyKey(name, potency);
    if ((await _repo.toBuyItems()).any((i) => i.key == key)) return false;
    final now = _repo.now().toUtc();
    await _repo.saveToBuy(
      ToBuyItem(
        id: newId(),
        name: tidy(name),
        potency: potency,
        note: note,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return true;
  }

  Future<void> removeToBuy(String id) => _repo.deleteToBuy(id);

  /// From To Buy's +: a product the user has at that potency goes on as
  /// itself, as Add to To Buy would put it; anything else as a remedy
  /// wanted. Returns false when it was on To Buy already.
  Future<bool> putOnToBuy(String name, Potency? potency) async {
    if (potency != null) {
      final key = compactKey(name);
      final owned = [
        for (final p in await _repo.products())
          if (p.kind == ProductKind.single &&
              p.potency == potency &&
              compactKey(p.name) == key)
            p,
      ];
      if (owned.isNotEmpty) {
        if (owned.any((p) => p.reorder == ReorderState.needed)) return false;
        await setReorder([owned.first], ReorderState.needed);
        return true;
      }
    }
    return addToBuy(name, potency);
  }

  /// A note on something on To Buy, or none; it goes when the entry does.
  Future<void> setToBuyNote(Product product, String? note) =>
      _repo.saveProducts([
        product.copyWith(toBuyNote: () => note, updatedAt: _repo.now()),
      ]);

  /// The same for a remedy not kept yet.
  Future<void> setToBuyItemNote(ToBuyItem item, String? note) =>
      _repo.saveToBuy(item.withNote(note, _repo.now().toUtc()));

  Future<void> setReorder(Iterable<Product> products, ReorderState state) =>
      _repo.saveProducts(
        products.map((p) => p.copyWith(reorder: state, updatedAt: _repo.now())),
      );

  /// Adds [places] to [existing], for adding something the user already
  /// has.
  Future<Product> addToExisting(Product existing, Iterable<Stock> places) =>
      _save(withPlaces(existing, [...existing.places, ...places], _repo.now()));

  /// One more at [at].
  Future<Product> addOne(Product product, Stock at) => _save(
    addedTo(
      product,
      locationId: at.locationId,
      slot: at.slot,
      now: _repo.now(),
    ),
  );

  /// Lets go of the place kept for an out product ([Product.keptPlace]):
  /// it is no longer shown there, and its slot is free.
  Future<Product> removeFromKeptPlace(Product product) =>
      _save(product.copyWith(lastPlace: () => null, updatedAt: _repo.now()));

  /// One fewer at [at]: Remove, or − on a place.
  Future<Product> removeOne(Product product, Stock at) =>
      _save(removedOne(product, at, _repo.now()));

  /// Moves [count] of what is at [from] to another place.
  Future<Product> move(
    Product product, {
    required Stock from,
    required int count,
    required String? toLocationId,
    int? toSlot,
  }) => _save(
    moved(
      product,
      from: from,
      count: count,
      toLocationId: toLocationId,
      toSlot: toSlot,
      now: _repo.now(),
    ),
  );

  /// An order arrived: [count] more in the given place, off the list.
  Future<Product> receive(
    Product product, {
    required String? locationId,
    int? slot,
    int count = 1,
  }) => _save(
    received(
      product,
      now: _repo.now(),
      locationId: locationId,
      slot: slot,
      count: count,
    ),
  );

  /// Select › Move: everything of each of [products] into [to] (no
  /// location when null). Into a case, what has no free slot stays where it
  /// was; returns how many stayed.
  Future<int> moveProducts(Iterable<Product> products, Location? to) async {
    final now = _repo.now();
    if (to == null) {
      await _repo.saveProducts([
        for (final p in products)
          withPlaces(p, [for (final s in p.places) Stock(count: s.count)], now),
      ]);
      return 0;
    }
    final placed = placeInto(
      to,
      [for (final p in products) (p, p.places)],
      await _repo.products(),
      now,
    );
    await _repo.saveProducts(placed.products);
    return placed.left;
  }

  /// What sits in [caseLocation] without a slot takes its free slots, in
  /// order. What does not fit stays as it is; returns how many.
  Future<int> slotLoose(Location caseLocation) async {
    final all = await _repo.products();
    final placed = placeInto(
      caseLocation,
      [
        for (final p in all)
          if (p.places.any(
            (s) => s.locationId == caseLocation.id && s.slot == null,
          ))
            (
              p,
              [
                for (final s in p.places)
                  if (s.locationId == caseLocation.id && s.slot == null) s,
              ],
            ),
      ],
      all,
      _repo.now(),
    );
    await _repo.saveProducts(placed.products);
    return placed.left;
  }

  Future<Product> _save(Product product) async {
    await _repo.saveProduct(product);
    return product;
  }

  Future<void> deleteProducts(Iterable<String> ids) =>
      _repo.deleteProducts(ids);

  /// Starts over: deletes every product, location, protocol and guide, here, in
  /// iCloud and
  /// on the other devices. Learned barcodes stay, so
  /// adding things again is still quick; so do settings and Pro.
  /// Only in the user's own inventory ([OwnInventoryOnly]): a member
  /// leaves a shared one instead.
  Future<void> deleteAllData() async {
    await requireOwnInventory(_repo);
    await _repo.deleteAllOf(const [
      RecordType.product,
      RecordType.location,
      RecordType.protocol,
      RecordType.toBuy,
      RecordType.guide,
    ]);
    // The last-used location and maker would point at deleted things.
    await _repo.setSetting(entryDefaultsKey, null);
  }

  /// Puts back products just deleted, for Undo. Undo restores what was
  /// there, so it is not held back by the free limit.
  Future<void> restoreProducts(Iterable<Product> products) =>
      _repo.saveProducts(products);

  // ------------------------------------------------------------ locations

  Future<Location> createLocation({
    required String name,
    String? parentId,
    int? slotCount,
    LocationType? type,
  }) async {
    final siblings = (await _repo.locations()).where(
      (l) => l.parentId == parentId,
    );
    final now = _repo.now();
    final location = Location(
      id: newId(),
      name: tidy(name),
      parentId: parentId,
      slotCount: slotCount,
      type: (slotCount ?? 0) > 0 ? null : type,
      sortOrder: siblings.isEmpty
          ? 0
          : siblings.map((l) => l.sortOrder).reduce((a, b) => a > b ? a : b) +
                1,
      createdAt: now,
      updatedAt: now,
    );
    await _repo.saveLocation(location);
    return location;
  }

  Future<void> updateLocation(Location location) =>
      _repo.saveLocation(location.copyWith(updatedAt: _repo.now()));

  /// Puts locations that share a parent in the order of [ids], first to
  /// last. Only those whose place changed are saved.
  Future<void> reorderLocations(List<String> ids) async {
    final byId = {for (final l in await _repo.locations()) l.id: l};
    final now = _repo.now();
    await _repo.transaction(() async {
      for (final (order, id) in ids.indexed) {
        final location = byId[id];
        if (location == null || location.sortOrder == order) continue;
        await _repo.saveLocation(
          location.copyWith(sortOrder: order, updatedAt: now),
        );
      }
    });
  }

  /// Deletes [location], moving what was in it up one level.
  Future<void> deleteLocation(Location location) async {
    final moved = contentsAfterDeleting(
      location,
      await _repo.locations(),
      await _repo.products(),
      _repo.now(),
    );
    await _repo.transaction(() async {
      for (final child in moved.locations) {
        await _repo.saveLocation(child);
      }
      await _repo.saveProducts(moved.products);
      await _repo.deleteLocation(location.id);
    });
  }

  /// Deletes [location], the places inside it, and what is in them. A
  /// product kept only there is deleted; one also kept elsewhere just loses
  /// those places. Returns how many products were deleted.
  Future<int> deleteLocationWithContents(Location location) async {
    final ids = LocationTree(await _repo.locations()).subtreeIds(location.id);
    final now = _repo.now();
    final deleted = <String>[];
    final kept = <Product>[];
    for (final product in await _repo.products()) {
      if (!product.places.any((s) => ids.contains(s.locationId))) continue;
      final rest = [
        for (final s in product.places)
          if (!ids.contains(s.locationId)) s,
      ];
      if (rest.isEmpty) {
        deleted.add(product.id);
      } else {
        kept.add(withPlaces(product, rest, now));
      }
    }
    await _repo.transaction(() async {
      await _repo.deleteProducts(deleted);
      await _repo.saveProducts(kept);
      for (final id in ids) {
        await _repo.deleteLocation(id);
      }
    });
    return deleted.length;
  }

  /// Moves everything directly in [from] into [to] (see
  /// contentsAfterMoving). Returns how many products moved, and how many
  /// did not fit in a full case.
  Future<({int moved, int left})> moveContents(
    Location from,
    Location to,
  ) async {
    final moved = contentsAfterMoving(
      from,
      to,
      await _repo.locations(),
      await _repo.products(),
      _repo.now(),
    );
    await _repo.transaction(() async {
      for (final child in moved.locations) {
        await _repo.saveLocation(child);
      }
      await _repo.saveProducts(moved.products);
    });
    return (moved: moved.products.length, left: moved.left);
  }

  // ----------------------------------------------------------------- kits

  /// Fills [caseLocation] with [kit], one slot per bottle. A bottle of
  /// something the user already has adds to that product instead of
  /// making a second one; only new products count against the free limit.
  /// Returns the products added or added to.
  Future<AddOutcome> addKit(
    MakerKit kit,
    Location caseLocation, {
    bool partial = false,
  }) async {
    final existing = await _repo.products();
    final now = _repo.now();
    final fresh = <Product>[];
    final extended = <String, Product>{};
    for (final bottle in kit.products(
      caseLocationId: caseLocation.id,
      newId: newId,
      now: now,
    )) {
      final mine = matchingProduct([
        for (final p in existing) extended[p.id] ?? p,
      ], bottle);
      if (mine != null) {
        extended[mine.id] = withPlaces(mine, [
          ...mine.places,
          ...bottle.places,
        ], now);
        continue;
      }
      final twin = matchingProduct(fresh, bottle);
      if (twin != null) {
        fresh[fresh.indexOf(twin)] = withPlaces(twin, [
          ...twin.places,
          ...bottle.places,
        ], now);
      } else {
        fresh.add(bottle);
      }
    }
    final outcome = await addProducts(fresh, partial: partial);
    if (outcome is LimitReached) return outcome;
    await _repo.saveProducts(extended.values);
    return Added([...(outcome as Added).products, ...extended.values]);
  }

  // ------------------------------------------------------------- barcodes

  /// Remembers what [product]'s barcode means. A later save of a product
  /// with the same barcode replaces the meaning, which is how a correction
  /// sticks.
  Future<void> _learnBarcode(Product product) async {
    final code = product.barcode;
    if (code == null || code.isEmpty) return;
    await _repo.saveBarcode(
      BarcodeEntry.fromProduct(
        product,
        _repo.now(),
        before: await _repo.barcode(code),
      ),
    );
  }

  Future<void> forgetBarcode(String code) => _repo.deleteBarcode(code);
}
