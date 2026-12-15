import 'location.dart';
import 'product.dart';

/// The summary Aurum shares with VeraLume through their common App Group.
///
/// This is a contract between two apps that ship separately, so it is
/// versioned: a reader must check [inventorySummaryVersion] and ignore a
/// version it does not know rather than guess. Add fields freely within a
/// version; rename or remove one only with a version bump.
///
/// It holds what the user owns and where, and nothing else. No health data
/// travels this way, and nothing travels the other way.
const inventorySummaryVersion = 1;

/// The file name inside the App Group container.
const inventorySummaryFileName = 'aurum_inventory_summary.json';

Map<String, Object?> buildInventorySummary({
  required Iterable<Product> products,
  required LocationTree locations,
  required DateTime generatedAt,
}) => {
  'version': inventorySummaryVersion,
  'generatedAt': generatedAt.toUtc().toIso8601String(),
  'items': [
    for (final product in products)
      if (product.kind != ProductKind.other)
        {
          'kind': product.kind.name,
          'name': product.name,
          'potency': product.potency?.label,
          'ingredients': [
            for (final ingredient in product.ingredients)
              {'name': ingredient.name, 'potency': ingredient.potency?.label},
          ],
          'form': product.form,
          'quantity': product.quantity,
          // Version 1 had one location per item: the first place is kept
          // there, and every place is listed in places.
          'location': product.places.isEmpty
              ? ''
              : locations.label(
                  product.places.first.locationId,
                  slot: product.places.first.slot,
                ),
          'places': [
            for (final stock in product.places)
              {
                'location': locations.label(stock.locationId, slot: stock.slot),
                'quantity': stock.count,
              },
          ],
        },
  ],
};
