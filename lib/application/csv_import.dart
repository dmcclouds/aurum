import '../domain/csv_codec.dart';
import '../domain/inventory_rules.dart';
import '../domain/location.dart';
import '../domain/product.dart';
import 'inventory_service.dart';

/// Products ready to add, plus anything the user should know about.
class PreparedImport {
  PreparedImport(this.products, this.notes);

  final List<Product> products;
  final List<String> notes;
}

/// Turns spreadsheet rows into products, finding each row's place by name
/// path ("Office > Case B") and creating any place that does not exist yet.
/// A new place given slot numbers becomes a case big enough to hold them.
///
/// Places are created before the free limit is checked: a place is not a
/// product, and having them ready costs nothing if the import is cut short.
Future<PreparedImport> prepareImport(
  List<ImportedRow> rows, {
  required InventoryService service,
  required List<Location> existingLocations,
  required DateTime now,
}) async {
  final known = [...existingLocations];
  final cache = <String, String>{};
  final notes = <String>[];

  String keyOf(List<String> path) =>
      path.map((p) => p.toLowerCase()).join('\u0000');

  // The highest slot each place path is given, so a new case is created
  // with enough slots.
  final maxSlot = <String, int>{};
  for (final row in rows) {
    final slot = row.fields['slot'];
    if (slot is int && row.locationPath.isNotEmpty) {
      final key = keyOf(row.locationPath);
      if (slot > (maxSlot[key] ?? 0)) maxSlot[key] = slot;
    }
  }

  Future<String?> resolve(List<String> path) async {
    if (path.isEmpty) return null;
    String? parentId;
    for (var depth = 1; depth <= path.length; depth++) {
      final key = keyOf(path.sublist(0, depth));
      final cached = cache[key];
      if (cached != null) {
        parentId = cached;
        continue;
      }
      final name = path[depth - 1];
      final match = known
          .where(
            (l) =>
                l.parentId == parentId &&
                l.name.toLowerCase() == name.toLowerCase(),
          )
          .firstOrNull;
      final location =
          match ??
          await service.createLocation(
            name: name,
            parentId: parentId,
            slotCount: maxSlot[key],
          );
      if (match == null) known.add(location);
      cache[key] = location.id;
      parentId = location.id;
    }
    return parentId;
  }

  final products = <Product>[];
  for (final row in rows) {
    final locationId = await resolve(row.locationPath);
    var product = Product.fromJson({
      ...row.fields,
      'id': service.newId(),
      'locationId': locationId,
      'createdAt': now.toUtc().toIso8601String(),
      'updatedAt': now.toUtc().toIso8601String(),
    });
    final location = known.where((l) => l.id == locationId).firstOrNull;
    final slot = product.slot;
    if (slot != null &&
        (location == null || !location.isCase || slot > location.slotCount!)) {
      notes.add(
        'Row ${row.rowNumber}: ${location?.name ?? 'the location'} has no '
        'slot $slot; slot left blank.',
      );
      product = product.copyWith(slot: () => null);
    }
    products.add(product);
  }
  return PreparedImport(products, notes);
}

/// What an import would do: products that are new, and products already in
/// the inventory (the same thing in the same place and slot; see
/// sameStock), each paired with the one it matches.
class ImportPlan {
  ImportPlan(this.newProducts, this.matches);

  final List<Product> newProducts;
  final List<(Product incoming, Product existing)> matches;
}

/// Sorts [incoming] against [existing]. Identical rows in the file become
/// one product with their quantities added: two rows of the same bottle
/// are two bottles.
ImportPlan planImport(List<Product> incoming, List<Product> existing) {
  final combined = <Product>[];
  for (final product in incoming) {
    final twin = sameStock(combined, product);
    if (twin == null) {
      combined.add(product);
    } else {
      combined[combined.indexOf(twin)] = twin.copyWith(
        quantity: twin.quantity + product.quantity,
      );
    }
  }
  final newProducts = <Product>[];
  final matches = <(Product, Product)>[];
  for (final product in combined) {
    final match = sameStock(existing, product);
    if (match == null) {
      newProducts.add(product);
    } else {
      matches.add((product, match));
    }
  }
  return ImportPlan(newProducts, matches);
}
