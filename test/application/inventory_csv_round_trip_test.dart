import 'dart:convert';

import 'package:aurum/application/csv_import.dart';
import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

/// Everything about the places, by path: what each is, its slots and its
/// place among its siblings.
Future<List<String>> _places(InventoryRepository repo) async {
  final tree = LocationTree(await repo.locations());
  final out = <String>[];
  void visit(Location l, String parent) {
    final path = parent.isEmpty ? l.name : '$parent > ${l.name}';
    out.add('$path|${tree.typeOf(l).name}|${l.slotCount}');
    for (final child in tree.childrenOf(l.id)) {
      visit(child, path);
    }
  }

  for (final root in tree.roots) {
    visit(root, '');
  }
  return out;
}

/// Every product as saved, with places named by path, not id.
Future<List<String>> _products(InventoryRepository repo) async {
  final tree = LocationTree(await repo.locations());
  String path(String? id) =>
      id == null ? '-' : tree.pathTo(id).map((l) => l.name).join(' > ');
  Object? stock(Object? s) =>
      s is Map ? {...s, 'locationId': path(s['locationId'] as String?)} : s;
  final products = await repo.products()
    ..sort((a, b) => a.name.compareTo(b.name));
  return [
    for (final p in products)
      jsonEncode({
        ...p.toJson()
          ..remove('id')
          ..remove('updatedAt'),
        'places': [for (final s in p.toJson()['places']! as List) stock(s)],
        'lastPlace': stock(p.toJson()['lastPlace']),
      }),
  ];
}

void main() {
  test('an inventory comes back exactly: every product, every place', () async {
    final clock = TestClock(DateTime.utc(2026, 5, 6, 7, 8, 9));
    final (from, fromDb) = memoryRepository(clock);
    addTearDown(fromDb.close);
    final service = InventoryService(from, isPro: () => true);

    final home = await service.createLocation(
      name: 'Home',
      type: LocationType.place,
    );
    final cabinet = await service.createLocation(
      name: 'Cabinet',
      parentId: home.id,
      type: LocationType.container,
    );
    final caseB = await service.createLocation(
      name: 'Case B',
      parentId: home.id,
      slotCount: 24,
    );
    // Empty, and a container at the top level: both must come back.
    await service.createLocation(name: 'Car', type: LocationType.container);
    await service.createLocation(name: 'Attic', parentId: home.id);

    Product product(Map<String, Object?> json) => Product.fromJson({
      'id': service.newId(),
      'createdAt': clock.now.toIso8601String(),
      'updatedAt': clock.now.toIso8601String(),
      ...json,
    });
    await from.saveProducts([
      product({
        'kind': 'single',
        'name': 'Arnica montana',
        'potency': '30C',
        'maker': 'Boiron',
        'form': 'Pellets',
        'sizeAmount': 4.5,
        'sizeUnit': 'g',
        'pelletSize': '#40',
        'barcode': '306960111111',
        'tags': ['First aid', 'Kids'],
        'notes': 'Bought in Lyon, "the good one",\nkeep dry.',
        'reorder': 'needed',
        'toBuyNote': 'Two tubes',
        'places': [
          {'locationId': caseB.id, 'slot': 14, 'count': 2},
          {'locationId': cabinet.id, 'count': 1},
        ],
      }),
      product({
        'kind': 'combination',
        'name': 'Cold Calm',
        'ingredients': [
          {'name': 'Allium cepa', 'potency': '3C'},
          {'name': 'Vitamin D3'},
        ],
        'strength': '1 tablet',
        'places': [
          {'locationId': home.id, 'count': 1},
        ],
      }),
      product({
        'kind': 'other',
        'name': 'Zinc',
        'createdAt': DateTime.utc(2025, 1, 2, 3, 4, 5).toIso8601String(),
        // Out: where it was is kept.
        'places': <Object?>[],
        'lastPlace': {'locationId': caseB.id, 'slot': 3, 'count': 1},
      }),
      product({'kind': 'single', 'name': 'Sepia', 'potency': '200C'}),
    ]);

    final csv = exportProductsCsv(
      await from.products(),
      LocationTree(await from.locations()),
    );

    final (to, toDb) = memoryRepository(clock);
    addTearDown(toDb.close);
    final into = InventoryService(to, isPro: () => true);
    final parsed = parseProductsCsv(csv);
    expect(parsed.skipped, isEmpty);
    final prepared = await prepareImport(
      parsed.rows,
      locations: parsed.locations,
      service: into,
      existingLocations: const [],
      now: clock.now,
    );
    expect(prepared.notes, isEmpty);
    final plan = planImport(prepared.products, const []);
    await into.addProducts(plan.newProducts);

    expect(await _places(to), await _places(from));
    expect(await _products(to), await _products(from));
  });

  test('an older export, without places on rows of their own, still reads', () {
    final result = parseProductsCsv(
      'Type,Name,Ingredients,Quantity,Location\n'
      'Combination,Cold Calm,Allium cepa 3C; Belladonna 6C,1,Home\n',
    );
    expect(result.locations, isEmpty);
    expect(result.rows.single.fields['ingredients'], [
      {'name': 'Allium cepa', 'potency': '3C'},
      {'name': 'Belladonna', 'potency': '6C'},
    ]);
  });

  test('the brand column is headed Brand; files headed Maker, as Aurum '
      'wrote before, still read', () {
    expect(csvColumns, contains('Brand'));
    expect(csvColumns, isNot(contains('Maker')));
    for (final header in ['Brand', 'Maker', 'Manufacturer']) {
      final row = parseProductsCsv(
        'Name,Potency,$header\nArnica montana,30C,Boiron\n',
      ).rows.single;
      expect(row.fields['name'], 'Arnica montana', reason: header);
      expect(row.fields['maker'], 'Boiron', reason: header);
    }
  });
}
