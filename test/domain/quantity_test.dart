import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/inventory_summary.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';

final _t = DateTime.utc(2026, 1, 1);
final _now = DateTime.utc(2026, 2, 1);

Product _arnica({
  String id = 'a',
  int quantity = 1,
  StockLevel? level,
  String? locationId = 'kitchen',
  int? slot,
  String? lot,
}) => Product(
  id: id,
  kind: ProductKind.single,
  name: 'Arnica montana',
  potency: Potency.tryParse('30C'),
  maker: 'Boiron',
  form: 'Pellets',
  sizeAmount: 4,
  sizeUnit: 'g',
  quantity: quantity,
  level: level,
  locationId: locationId,
  slot: slot,
  lot: lot,
  createdAt: _t,
  updatedAt: _t,
);

void main() {
  group('level', () {
    test('is not set unless the user sets it, and can be cleared', () {
      final p = _arnica();
      expect(p.level, null);
      expect(Product.fromJson(p.toJson()).level, null);
      final low = withLevel(p, StockLevel.low, _now);
      expect(Product.fromJson(low.toJson()).level, StockLevel.low);
      expect(withLevel(low, null, _now).level, null);
    });

    test('a blank Level column imports as not set', () {
      final row = parseProductsCsv('Name,Level\nSepia,\n').rows.single;
      expect(row.fields['level'], null);
    });
  });

  group('stored quantity', () {
    test('travels in the JSON payload', () {
      final p = _arnica(quantity: 7);
      expect(Product.fromJson(p.toJson()).quantity, 7);
    });

    test('reads as 1 from data written before quantities existed', () {
      final json = _arnica().toJson()..remove('quantity');
      expect(Product.fromJson(json).quantity, 1);
    });

    test('never reads below 1', () {
      final json = _arnica().toJson()..['quantity'] = 0;
      expect(Product.fromJson(json).quantity, 1);
    });
  });

  group('levels with spares', () {
    test('Empty with spares opens the next one', () {
      final next = withLevel(_arnica(quantity: 3), StockLevel.empty, _now);
      expect(next.quantity, 2);
      expect(next.level, null, reason: 'the new one has no level set yet');
      expect(next.reorder, ReorderState.none);
    });

    test('Low with spares needs nothing yet', () {
      final low = withLevel(_arnica(quantity: 2), StockLevel.low, _now);
      expect(low.quantity, 2);
      expect(low.level, StockLevel.low);
      expect(low.reorder, ReorderState.none);
    });

    test('the last one going Low or Empty goes on the list', () {
      for (final level in [StockLevel.low, StockLevel.empty]) {
        final last = withLevel(_arnica(), level, _now);
        expect(last.quantity, 1);
        expect(last.level, level);
        expect(last.reorder, ReorderState.needed);
      }
    });
  });

  group('receiving an order', () {
    test('replaces an empty one', () {
      final p = received(_arnica(level: StockLevel.empty), now: _now);
      expect(p.level, null);
      expect(p.quantity, 1);
      expect(p.reorder, ReorderState.none);
    });

    test('adds to one not yet empty', () {
      final p = received(_arnica(level: StockLevel.low), now: _now);
      expect(p.level, StockLevel.low);
      expect(p.quantity, 2);
    });
  });

  group('the same stock', () {
    final existing = _arnica(quantity: 2);

    test('is the same thing in the same place', () {
      final candidate = _arnica(id: 'new');
      expect(sameStock([existing], candidate), existing);
      // Case and spacing in typed text do not make it different.
      expect(
        sameStock([existing], candidate.copyWith(maker: () => ' boiron')),
        existing,
      );
    });

    test('is not the same remedy kept somewhere else', () {
      expect(sameStock([existing], _arnica(id: 'n', locationId: 'car')), null);
      expect(sameStock([existing], _arnica(id: 'n', slot: 4)), null);
    });

    test('is not another maker of the same remedy and potency', () {
      expect(
        sameStock([existing], _arnica(id: 'n').copyWith(maker: () => 'Helios')),
        null,
      );
    });

    test('is not a different lot, size or potency', () {
      expect(sameStock([existing], _arnica(id: 'n', lot: 'L22')), null);
      expect(
        sameStock([existing], _arnica(id: 'n').copyWith(sizeAmount: () => 80)),
        null,
      );
      expect(
        sameStock([
          existing,
        ], _arnica(id: 'n').copyWith(potency: () => Potency.tryParse('200C'))),
        null,
      );
    });

    test('totals count every bottle', () {
      expect(totalQuantity([existing, _arnica(id: 'b', quantity: 5)]), 7);
    });
  });

  group('spreadsheets and VeraLume', () {
    final tree = LocationTree(const []);

    test('export and import keep the quantity', () {
      final csv = exportProductsCsv([_arnica(quantity: 6)], tree);
      expect(csv.split('\r\n').first, contains('Quantity'));
      final row = parseProductsCsv(csv).rows.single;
      expect(row.fields['quantity'], 6);
    });

    test('a "Qty" column is the quantity, not the size', () {
      final row = parseProductsCsv(
        'Name,Qty,Size\r\nSepia,3,4\r\n',
      ).rows.single;
      expect(row.fields['quantity'], 3);
      expect(row.fields['sizeAmount'], 4);
    });

    test('the VeraLume summary carries the quantity', () {
      final summary = buildInventorySummary(
        products: [_arnica(quantity: 4)],
        locations: tree,
        generatedAt: _now,
      );
      expect(((summary['items']! as List).single as Map)['quantity'], 4);
    });
  });
}
