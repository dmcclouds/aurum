import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/inventory_filter.dart';
import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/inventory_summary.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

final _t = DateTime.utc(2026, 1, 1);
final _now = DateTime.utc(2026, 2, 1);

Product _arnica({
  String id = 'a',
  List<Stock> places = const [Stock(locationId: 'kitchen')],
  String? maker = 'Boiron',
  String potency = '30C',
}) => Product(
  id: id,
  kind: ProductKind.single,
  name: 'Arnica montana',
  potency: Potency.tryParse(potency),
  maker: maker,
  form: 'Pellets',
  sizeAmount: 4,
  sizeUnit: 'g',
  places: places,
  createdAt: _t,
  updatedAt: _t,
);

Location _place(String id, {int? slots}) => Location(
  id: id,
  name: id[0].toUpperCase() + id.substring(1),
  slotCount: slots,
  createdAt: _t,
  updatedAt: _t,
);

void main() {
  group('stored places', () {
    test('travel in the JSON payload, with where the last one was', () {
      final p = _arnica(
        places: const [
          Stock(locationId: 'kitchen', count: 3),
          Stock(locationId: 'case', slot: 4),
        ],
      ).copyWith(lastPlace: () => const Stock(locationId: 'car'));
      final back = Product.fromJson(p.toJson());
      expect(back.places, p.places);
      expect(back.lastPlace, const Stock(locationId: 'car'));
      expect(back.quantity, 4);
    });

    test('a record from before places reads as one place', () {
      final json = _arnica().toJson()
        ..remove('places')
        ..['locationId'] = 'kitchen'
        ..['slot'] = 2
        ..['quantity'] = 3;
      final p = Product.fromJson(json);
      expect(p.places, const [Stock(locationId: 'kitchen', slot: 2, count: 3)]);
    });

    test('a product with no places is out, and kept', () {
      final p = _arnica(places: const []);
      expect(p.isOut, isTrue);
      expect(p.quantity, 0);
      expect(Product.fromJson(p.toJson()).isOut, isTrue);
    });
  });

  group('changing counts', () {
    test('adding to a plain place adds to its count', () {
      final p = addedTo(_arnica(), locationId: 'kitchen', now: _now);
      expect(p.places, const [Stock(locationId: 'kitchen', count: 2)]);
    });

    test('removing the last one in a slot frees it and remembers it', () {
      final p = removedOne(
        _arnica(places: const [Stock(locationId: 'case', slot: 3)]),
        const Stock(locationId: 'case', slot: 3),
        _now,
      );
      expect(p.isOut, isTrue);
      expect(p.lastPlace, const Stock(locationId: 'case', slot: 3));
    });

    test('removing one of several leaves the rest', () {
      final p = removedOne(
        _arnica(places: const [Stock(locationId: 'kitchen', count: 3)]),
        const Stock(locationId: 'kitchen'),
        _now,
      );
      expect(p.quantity, 2);
      expect(p.lastPlace, isNull);
    });

    test('moving some of a place leaves the others there', () {
      final p = moved(
        _arnica(places: const [Stock(locationId: 'kitchen', count: 3)]),
        from: const Stock(locationId: 'kitchen', count: 3),
        count: 2,
        toLocationId: 'car',
        now: _now,
      );
      expect(p.places, const [
        Stock(locationId: 'kitchen'),
        Stock(locationId: 'car', count: 2),
      ]);
    });

    test('Received puts them where the last one was and clears the list', () {
      final out = removedOne(
        _arnica().copyWith(reorder: ReorderState.needed),
        const Stock(locationId: 'kitchen'),
        _now,
      );
      final at = receivingPlace(out)!;
      final back = received(
        out,
        now: _now,
        locationId: at.locationId,
        slot: at.slot,
        count: 2,
      );
      expect(back.places, const [Stock(locationId: 'kitchen', count: 2)]);
      expect(back.reorder, ReorderState.none);
      expect(back.lastPlace, isNull);
    });

    test('the biggest place comes first, a case counting as one place', () {
      final p = _arnica(
        places: const [
          Stock(locationId: 'car'),
          Stock(locationId: 'case', slot: 1),
          Stock(locationId: 'case', slot: 2),
          Stock(locationId: 'kitchen', count: 4),
        ],
      );
      expect(placesByCount(p), const [
        Stock(locationId: 'kitchen', count: 4),
        Stock(locationId: 'case', count: 2),
        Stock(locationId: 'car'),
      ]);
    });

    test('totals count every one', () {
      expect(
        totalQuantity([
          _arnica(places: const [Stock(locationId: 'k', count: 2)]),
          _arnica(id: 'b', places: const [Stock(count: 5)]),
        ]),
        7,
      );
    });
  });

  group('the same product', () {
    final existing = _arnica();

    test('is the same remedy, potency and details, wherever it is', () {
      expect(
        matchingProduct([existing], _arnica(id: 'n', places: const [])),
        existing,
      );
      expect(
        matchingProduct([
          existing,
        ], _arnica(id: 'n').copyWith(maker: () => ' boiron')),
        existing,
      );
    });

    test('a detail left blank matches anything', () {
      expect(
        matchingProduct([existing], _arnica(id: 'n', maker: null)),
        existing,
      );
    });

    test('is not another maker, size or potency', () {
      expect(
        matchingProduct([existing], _arnica(id: 'n', maker: 'Helios')),
        null,
      );
      expect(
        matchingProduct([
          existing,
        ], _arnica(id: 'n').copyWith(sizeAmount: () => 80)),
        null,
      );
      expect(
        matchingProduct([existing], _arnica(id: 'n', potency: '200C')),
        null,
      );
    });
  });

  group('cases', () {
    final travel = _place('travel', slots: 3);

    test('a slot can hold more than one product', () {
      final a = _arnica(places: const [Stock(locationId: 'travel', slot: 1)]);
      final b = _arnica(
        id: 'b',
        potency: '200C',
        places: const [Stock(locationId: 'travel', slot: 1)],
      );
      expect(slotOccupancy(travel, [a, b])[1], [a, b]);
      expect(nextFreeSlot(travel, [a, b]), 2);
    });

    test('moving in fills free slots; what does not fit stays', () {
      final taken = _arnica(
        id: 't',
        places: const [Stock(locationId: 'travel', slot: 1)],
      );
      final moving = _arnica(
        id: 'm',
        potency: '6C',
        places: const [Stock(locationId: 'kitchen', count: 4)],
      );
      final result = placeInto(
        travel,
        [(moving, moving.places)],
        [taken, moving],
        _now,
      );
      expect(result.left, 2);
      expect(result.products.single.places, const [
        Stock(locationId: 'kitchen', count: 2),
        Stock(locationId: 'travel', slot: 2),
        Stock(locationId: 'travel', slot: 3),
      ]);
    });

    test('loose things in a case are given slots', () {
      final loose = _arnica(
        places: const [Stock(locationId: 'travel', count: 2)],
      );
      final result = placeInto(travel, [(loose, loose.places)], [loose], _now);
      expect(result.left, 0);
      expect(result.products.single.places, const [
        Stock(locationId: 'travel', slot: 1),
        Stock(locationId: 'travel', slot: 2),
      ]);
    });

    test('a slot shows the repertory abbreviation, with a period', () {
      expect(remedyShortForm('Arnica montana'), 'Arn.');
      expect(remedyShortForm('Natrum muriaticum'), 'Nat-m.');
      expect(remedyShortForm('ColdCalm'), isNull);
    });
  });

  group('filters', () {
    test('Out and To buy', () {
      final out = _arnica(places: const []);
      final toBuy = _arnica(id: 'b').copyWith(reorder: ReorderState.needed);
      expect(statusesOf(out), {StatusFacet.out});
      expect(statusesOf(toBuy), {StatusFacet.toBuy});
    });

    test('a location matches any place the product is in', () {
      final tree = LocationTree([_place('kitchen'), _place('car')]);
      final p = _arnica(
        places: const [
          Stock(locationId: 'kitchen'),
          Stock(locationId: 'car'),
        ],
      );
      expect(
        applyInventoryFilter(
          [p],
          filter: const InventoryFilter(locationId: 'car'),
          locations: tree,
        ),
        [p],
      );
      expect(
        applyInventoryFilter(
          [p],
          filter: const InventoryFilter(query: 'car arnica'),
          locations: tree,
        ),
        [p],
      );
    });
  });

  group('an out product keeps its place', () {
    final travel = _place('travel', slots: 3);
    final car = _place('car', slots: 3);

    test('the last one going keeps its slot, taken, until one is back', () {
      final had = _arnica(places: const [Stock(locationId: 'travel', slot: 2)]);
      final out = removedOne(had, had.places.single, _now);
      expect(out.isOut, isTrue);
      expect(out.keptPlace, const Stock(locationId: 'travel', slot: 2));
      expect(out.shownLocationIds, {'travel'});
      expect(slotOccupancy(travel, [out])[2], [out]);
      expect(freeSlots(travel, [out]), [1, 3]);
      // Restocked anywhere: in stock again, nothing kept.
      final back = addedTo(out, locationId: 'travel', slot: 2, now: _now);
      expect((back.isOut, back.keptPlace), (false, null));
      // A place with no location keeps nothing.
      final loose = _arnica(places: const [Stock()]);
      expect(removedOne(loose, loose.places.single, _now).keptPlace, isNull);
    });

    test('found by its location, as Out', () {
      final tree = LocationTree([travel]);
      final out = _arnica(
        places: const [],
      ).copyWith(lastPlace: () => const Stock(locationId: 'travel', slot: 1));
      expect(
        applyInventoryFilter(
          [out],
          filter: const InventoryFilter(locationId: 'travel'),
          locations: tree,
        ),
        [out],
      );
    });

    test("moving a location's contents takes the kept place along; "
        'deleting the location keeps it a level up', () {
      final out = _arnica(
        places: const [],
      ).copyWith(lastPlace: () => const Stock(locationId: 'travel', slot: 2));
      final inCar = _arnica(
        id: 'b',
        potency: '200C',
        places: const [Stock(locationId: 'car', slot: 2)],
      );
      final moved = contentsAfterMoving(
        travel,
        car,
        [travel, car],
        [out, inCar],
        _now,
      );
      final kept = moved.products.singleWhere((p) => p.id == 'a').keptPlace;
      // Slot 2 is taken there: the next free one.
      expect(kept, const Stock(locationId: 'car', slot: 1));

      final inside = Location(
        id: 'pouch',
        name: 'Pouch',
        parentId: 'car',
        createdAt: _t,
        updatedAt: _t,
      );
      final keptInPouch = out.copyWith(
        lastPlace: () => const Stock(locationId: 'pouch'),
      );
      final deleted = contentsAfterDeleting(
        inside,
        [car, inside],
        [keptInPouch],
        _now,
      );
      expect(deleted.products.single.keptPlace, const Stock(locationId: 'car'));
    });
  });

  group('the To Buy list', () {
    test('is A to Z', () {
      final list = shoppingList([
        _arnica(id: 's').copyWith(name: 'Sepia', reorder: ReorderState.needed),
        _arnica().copyWith(reorder: ReorderState.needed),
        _arnica(id: 'n').copyWith(name: 'Nux vomica'),
      ]);
      expect(list.map((p) => p.name), ['Arnica montana', 'Sepia']);
    });
  });

  group('spreadsheets and VeraLume', () {
    final tree = LocationTree([_place('kitchen'), _place('car')]);
    final p = _arnica(
      places: const [
        Stock(locationId: 'kitchen', count: 6),
        Stock(locationId: 'car'),
      ],
    );

    test('export has one row per place; import keeps each', () {
      final csv = exportProductsCsv([p], tree);
      final rows = parseProductsCsv(csv).rows;
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.fields['quantity']), [6, 1]);
      expect(rows.map((r) => r.locationPath.single), ['Kitchen', 'Car']);
    });

    test('a "Qty" column is the quantity, not the size', () {
      final row = parseProductsCsv(
        'Name,Qty,Size\r\nSepia,3,4\r\n',
      ).rows.single;
      expect(row.fields['quantity'], 3);
      expect(row.fields['sizeAmount'], 4);
    });

    test('the VeraLume summary carries the quantity and every place', () {
      final summary = buildInventorySummary(
        products: [p],
        locations: tree,
        generatedAt: _now,
      );
      final item = (summary['items']! as List).single as Map;
      expect(item['quantity'], 7);
      expect(item['location'], 'Kitchen');
      expect(item['places'], [
        {'location': 'Kitchen', 'quantity': 6},
        {'location': 'Car', 'quantity': 1},
      ]);
      expect(item.containsKey('level'), isFalse);
    });
  });
}
