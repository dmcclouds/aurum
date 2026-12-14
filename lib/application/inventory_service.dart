import 'package:uuid/uuid.dart';

import '../data/inventory_repository.dart';
import '../domain/barcode_entry.dart';
import '../domain/case_template.dart';
import '../domain/free_limit.dart';
import '../domain/inventory_rules.dart';
import '../domain/location.dart';
import '../domain/product.dart';
import '../domain/text_normalize.dart';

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
    await _repo.transaction(() async {
      for (final product in toAdd) {
        await _repo.saveProduct(product);
        await _learnBarcode(product);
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
  Future<void> updateProduct(Product product) async {
    final stamped = product.copyWith(updatedAt: _repo.now());
    await _repo.transaction(() async {
      await _repo.saveProduct(stamped);
      await _learnBarcode(stamped);
    });
  }

  Future<void> updateProducts(Iterable<Product> products) => _repo.saveProducts(
    products.map((p) => p.copyWith(updatedAt: _repo.now())),
  );

  Future<void> setLevel(Product product, StockLevel? level) =>
      _repo.saveProduct(withLevel(product, level, _repo.now()));

  Future<void> setReorder(Iterable<Product> products, ReorderState state) =>
      _repo.saveProducts(
        products.map((p) => p.copyWith(reorder: state, updatedAt: _repo.now())),
      );

  Future<void> receive(
    Iterable<Product> products, {
    String? locationId,
    int? slot,
  }) => _repo.saveProducts([
    for (final product in products)
      received(product, now: _repo.now(), locationId: locationId, slot: slot),
  ]);

  Future<void> deleteProducts(Iterable<String> ids) =>
      _repo.deleteProducts(ids);

  /// Starts over: deletes every product, location, template and saved view,
  /// here, in iCloud and on the other devices. Learned barcodes stay, so
  /// adding things again is still quick; so do settings and Pro.
  Future<void> deleteAllData() async {
    await _repo.deleteAllOf(const [
      RecordType.product,
      RecordType.location,
      RecordType.caseTemplate,
      RecordType.savedView,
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

  /// Deletes [location], the places inside it, and every product in any of
  /// them. Returns how many products were deleted.
  Future<int> deleteLocationWithContents(Location location) async {
    final ids = LocationTree(await _repo.locations()).subtreeIds(location.id);
    final productIds = [
      for (final product in await _repo.products())
        if (ids.contains(product.locationId)) product.id,
    ];
    await _repo.transaction(() async {
      await _repo.deleteProducts(productIds);
      for (final id in ids) {
        await _repo.deleteLocation(id);
      }
    });
    return productIds.length;
  }

  /// Moves everything directly in [from] into [to] (see
  /// contentsAfterMoving). Returns how many products moved.
  Future<int> moveContents(Location from, Location to) async {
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
    return moved.products.length;
  }

  // ------------------------------------------------------------ templates

  Future<CaseTemplate> saveCaseAsTemplate(
    Location caseLocation,
    String name,
  ) async {
    final template = templateFromCase(
      id: newId(),
      name: tidy(name),
      caseLocation: caseLocation,
      products: await _repo.products(),
      now: _repo.now(),
    );
    await _repo.saveTemplate(template);
    return template;
  }

  /// Fills the empty slots of [caseLocation] from [template].
  Future<AddOutcome> fillCaseFromTemplate(
    CaseTemplate template,
    Location caseLocation, {
    bool partial = false,
  }) async => addProducts(
    productsFromTemplate(
      template: template,
      caseLocation: caseLocation,
      existing: await _repo.products(),
      newId: newId,
      now: _repo.now(),
    ),
    partial: partial,
  );

  // ------------------------------------------------------------- barcodes

  /// Remembers what [product]'s barcode means. A later save of a product
  /// with the same barcode replaces the meaning, which is how a correction
  /// sticks.
  Future<void> _learnBarcode(Product product) async {
    final code = product.barcode;
    if (code == null || code.isEmpty) return;
    await _repo.saveBarcode(BarcodeEntry.fromProduct(product, _repo.now()));
  }

  Future<void> forgetBarcode(String code) => _repo.deleteBarcode(code);
}
