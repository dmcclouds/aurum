import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/inventory_filter.dart';
import 'package:aurum/domain/inventory_summary.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/to_buy_item.dart';
import 'package:flutter_test/flutter_test.dart';

final _t = DateTime.utc(2026, 1, 1);

Product _p(
  String id,
  String name, {
  String? potency,
  String? locationId,
  int? slot,
  int count = 1,
  String? maker,
  ReorderState reorder = ReorderState.none,
  ProductKind kind = ProductKind.single,
  List<Ingredient> ingredients = const [],
  List<String> tags = const [],
}) => Product(
  id: id,
  kind: kind,
  name: name,
  potency: potency == null ? null : Potency.tryParse(potency),
  ingredients: ingredients,
  places: count < 1
      ? const []
      : [Stock(locationId: locationId, slot: slot, count: count)],
  maker: maker,
  reorder: reorder,
  tags: tags,
  createdAt: _t,
  updatedAt: _t,
);

Location _l(String id, String name, {String? parent, int? slots}) => Location(
  id: id,
  name: name,
  parentId: parent,
  slotCount: slots,
  createdAt: _t,
  updatedAt: _t,
);

void main() {
  final tree = LocationTree([
    _l('home', 'Home'),
    _l('office', 'Office', parent: 'home'),
    _l('caseB', 'Case B', parent: 'office', slots: 50),
    _l('kitchen', 'Kitchen'),
  ]);
  final products = [
    _p(
      '1',
      'Arnica montana',
      potency: '30C',
      locationId: 'kitchen',
      maker: 'Boiron',
    ),
    _p('2', 'Arnica montana', potency: '1M', locationId: 'caseB', slot: 14),
    _p('3', 'Nux vomica', potency: '200C', locationId: 'caseB', slot: 2),
    _p(
      '4',
      'Belladonna',
      potency: '6X',
      reorder: ReorderState.needed,
      count: 0,
    ),
    _p(
      '5',
      'Traumeel',
      kind: ProductKind.combination,
      ingredients: [
        Ingredient(name: 'Arnica montana', potency: Potency.tryParse('2X')),
      ],
      tags: ['travel'],
    ),
  ];

  List<String> ids(InventoryFilter filter) => applyInventoryFilter(
    products,
    filter: filter,
    locations: tree,
  ).map((p) => p.id).toList();

  group('location tree', () {
    test('labels a full path with the slot', () {
      expect(tree.label('caseB', slot: 14), 'Home › Office › Case B › Slot 14');
    });

    test('a subtree includes everything nested', () {
      expect(tree.subtreeIds('home'), {'home', 'office', 'caseB'});
    });

    test('refuses to move a place inside itself', () {
      expect(tree.wouldCreateCycle('home', 'caseB'), isTrue);
      expect(tree.wouldCreateCycle('caseB', 'kitchen'), isFalse);
    });

    test('survives a parent that has not synced yet, and a cycle', () {
      final odd = LocationTree([
        _l('a', 'A', parent: 'missing'),
        _l('b', 'B', parent: 'c'),
        _l('c', 'C', parent: 'b'),
      ]);
      expect(odd.roots.map((l) => l.id), ['a']);
      expect(odd.pathTo('b').length, 2);
    });
  });

  group('misspelled search: close matches', () {
    List<String> close(String query) => closeInventoryMatches(
      products,
      filter: InventoryFilter.empty.copyWith(query: query),
      locations: tree,
    ).map((p) => p.id).toList();

    test('a typo in a name, or in its start, finds it as a close match', () {
      expect(close('arnika'), ['1', '2', '5']);
      expect(close('belladona'), ['4']);
      expect(close('vomic'), isEmpty, reason: 'matches as typed: not close');
      expect(close('nux vomika'), ['3']);
      expect(close('bellad'), isEmpty, reason: 'matches as typed');
      expect(close('belad'), ['4']);
    });

    test('a potency must be typed right; short words too', () {
      expect(close('arnika 1m'), ['2']);
      expect(close('arnika 2m'), isEmpty);
      expect(close('nix'), isEmpty, reason: 'too short to guess at');
    });

    test('filters still apply', () {
      final filter = InventoryFilter.empty.copyWith(
        query: 'arnika',
        tags: {'travel'},
      );
      expect(
        closeInventoryMatches(
          products,
          filter: filter,
          locations: tree,
        ).map((p) => p.id),
        ['5'],
      );
    });
  });

  group('search and filters', () {
    test('a potency word must match a potency', () {
      expect(ids(const InventoryFilter(query: 'arnica 1m')), ['2']);
    });

    test('an abbreviation finds the remedy, including inside combinations', () {
      expect(ids(const InventoryFilter(query: 'arn')), ['1', '2', '5']);
    });

    test('words can match the location, the maker and "out"', () {
      expect(ids(const InventoryFilter(query: 'office 1m')), ['2']);
      expect(ids(const InventoryFilter(query: 'kitchen boiron')), ['1']);
      expect(ids(const InventoryFilter(query: 'out')), ['4']);
    });

    test('a location filter includes nested places', () {
      expect(ids(const InventoryFilter(locationId: 'home')), ['2', '3']);
    });

    test('status filters', () {
      expect(ids(const InventoryFilter(statuses: {StatusFacet.out})), ['4']);
      expect(ids(const InventoryFilter(statuses: {StatusFacet.toBuy})), ['4']);
    });

    test('a potency range compares across scales', () {
      final filter = InventoryFilter(
        minPotency: Potency.tryParse('30C'),
        maxPotency: Potency.tryParse('200C'),
      );
      expect(ids(filter), ['1', '3']);
    });

    test('the list is A to Z', () {
      expect(ids(InventoryFilter.empty), ['1', '2', '4', '3', '5']);
    });

    test('a filter survives a save and reload', () {
      final filter = InventoryFilter(
        query: 'x',
        statuses: const {StatusFacet.out},
        minPotency: Potency.tryParse('6C'),
        tags: const {'travel'},
      );
      expect(InventoryFilter.fromJson(filter.toJson()), filter);
    });
  });

  test('groups by remedy and counts bottles at each potency held', () {
    final group = groupByRemedy([
      ...products,
      products.first.copyWith(
        id: 'more',
        places: const [Stock(locationId: 'kitchen', count: 4)],
      ),
    ]).firstWhere((g) => g.name == 'Arnica montana');
    // Only potencies held: no outlines for the ones missing.
    expect(group.potencyCounts.keys.map((p) => p.label), ['30C', '1M']);
    expect(group.potencyCounts[Potency.tryParse('30C')], 5);
    expect(group.quantity, 6);
  });

  test('Remedies: single remedies only, each with the combinations that '
      'contain it; combinations and other products listed on their own', () {
    final t = DateTime.utc(2026);
    Product make(
      String id,
      ProductKind kind,
      String name, [
      List<Ingredient> ingredients = const [],
    ]) => Product(
      id: id,
      kind: kind,
      name: name,
      ingredients: ingredients,
      places: const [Stock()],
      createdAt: t,
      updatedAt: t,
    );
    final combo = make('c', ProductKind.combination, 'Mix', [
      Ingredient(name: 'arnica montana', potency: Potency.tryParse('6C')),
      Ingredient(name: 'Arnica montana', potency: Potency.tryParse('30C')),
      const Ingredient(name: 'Hypericum'),
    ]);
    final index = remedyIndex([
      make(
        'a',
        ProductKind.single,
        'Arnica montana',
      ).copyWith(potency: () => Potency.tryParse('30C')),
      combo,
      make('v', ProductKind.other, 'Fish oil'),
    ]);
    expect(index.remedies.map((g) => g.name), ['Arnica montana', 'Hypericum']);
    expect(index.combinations, [combo]);
    expect(index.others.map((p) => p.id), ['v']);
    final arnica = index.remedies.first;
    expect(arnica.quantity, 1);
    expect(arnica.combinations, [combo]);
    // 30C is a bottle of its own, so only 6C is in the combination alone.
    expect(arnica.inCombinationsOnly, [Potency.tryParse('6C')]);
    // Held only in a combination that gives no potency.
    final hypericum = index.remedies.last;
    expect(hypericum.quantity, 0);
    expect(hypericum.inCombinationsOnly, [null]);
  });

  test('a To Buy entry is met by a single remedy at its potency, or by '
      'a combination or other product of its name when it gives none', () {
    final t = DateTime.utc(2026);
    ToBuyItem item(String name, [String? potency]) => ToBuyItem(
      id: name,
      name: name,
      potency: potency == null ? null : Potency.tryParse(potency),
      createdAt: t,
      updatedAt: t,
    );
    Product of(ProductKind kind, String name, [String? potency]) => Product(
      id: name,
      kind: kind,
      name: name,
      potency: potency == null ? null : Potency.tryParse(potency),
      createdAt: t,
      updatedAt: t,
    );
    final sepia = of(ProductKind.single, 'Sepia', '30C');
    expect(item('Sepia', '30C').isMetBy(sepia), isTrue);
    expect(item('Sepia', '200C').isMetBy(sepia), isFalse);
    expect(item('Sepia').isMetBy(sepia), isTrue);
    final fishOil = of(ProductKind.other, 'Fish oil');
    expect(item('Fish oil').isMetBy(fishOil), isTrue);
    expect(item('Fish oil', '30C').isMetBy(fishOil), isFalse);
    expect(
      item('ColdCalm').isMetBy(of(ProductKind.combination, 'ColdCalm')),
      isTrue,
    );
    expect(item('Sepia').isMetBy(of(ProductKind.other, 'Fish oil')), isFalse);
  });

  group('Remedies view in a search', () {
    // Arnica and Bellis share a Boiron combination kept in the Kitchen; its
    // name holds Arnica too. Bellis has a bottle of its own at the office.
    final mix = _p(
      'mix',
      'Arnica Complex',
      kind: ProductKind.combination,
      maker: 'Boiron',
      locationId: 'kitchen',
      ingredients: [
        Ingredient(name: 'Arnica montana', potency: Potency.tryParse('6X')),
        Ingredient(name: 'Bellis perennis', potency: Potency.tryParse('30C')),
      ],
    );
    final arnica = _p('a', 'Arnica montana', potency: '30C');
    final bellis = _p(
      'b',
      'Bellis perennis',
      potency: '6C',
      locationId: 'office',
    );
    final all = [mix, arnica, bellis];
    RemedyIndex search(String query, [InventoryFilter? base]) {
      final filter = (base ?? const InventoryFilter()).copyWith(query: query);
      return filteredRemedyIndex(
        applyInventoryFilter(all, filter: filter, locations: tree),
        filter: filter,
        locations: tree,
      );
    }

    List<String> remedies(RemedyIndex index) =>
        index.remedies.map((g) => g.name).toList();

    test('a remedy: only it, with the combinations it is in; not the other '
        'remedies of those combinations', () {
      final index = search('arnica');
      expect(remedies(index), ['Arnica montana']);
      expect(index.remedies.single.combinations, [mix]);
      expect(index.combinations, [mix]);
      expect(remedies(search('bellis')), ['Bellis perennis']);
    });

    test("the product's name does not bring in its other remedies", () {
      // "Arnica Complex" names Arnica, but Bellis is not Arnica.
      expect(remedies(search('complex')), isEmpty);
      expect(search('complex').combinations, [mix]);
    });

    test('a maker or a location: every remedy in the bottles it finds', () {
      expect(remedies(search('boiron')), ['Arnica montana', 'Bellis perennis']);
      expect(remedies(search('kitchen')), [
        'Arnica montana',
        'Bellis perennis',
      ]);
      // Bellis is in the kitchen only in the combination.
      expect(search('kitchen').remedies.last.products, isEmpty);
    });

    test('a remedy and a place together: that remedy there', () {
      expect(remedies(search('arnica kitchen')), ['Arnica montana']);
      expect(remedies(search('bellis office')), ['Bellis perennis']);
    });

    test("a potency is the remedy's own in the combination", () {
      // 30C is Bellis's in the combination, and the Arnica bottle's own.
      expect(remedies(search('30C')), ['Arnica montana', 'Bellis perennis']);
      expect(search('30C').remedies.first.combinations, isEmpty);
      expect(remedies(search('arnica 6X')), ['Arnica montana']);
      expect(remedies(search('bellis 6X')), isEmpty);
    });

    test('abbreviations and other names find only that remedy', () {
      expect(remedies(search('arn')), ['Arnica montana']);
    });

    test('potency filters apply to each remedy of a combination', () {
      final x = search(
        '',
        const InventoryFilter(potencyScales: {PotencyScale.decimal}),
      );
      expect(remedies(x), ['Arnica montana']);
      expect(x.remedies.single.products, isEmpty);
      final high = search(
        '',
        InventoryFilter(minPotency: Potency.tryParse('30C')),
      );
      expect(remedies(high), ['Arnica montana', 'Bellis perennis']);
      expect(high.remedies.first.combinations, isEmpty);
      expect(high.remedies.last.combinations, [mix]);
    });

    test('with no search or filter, every remedy shows as before', () {
      final index = search('');
      expect(remedies(index), ['Arnica montana', 'Bellis perennis']);
      expect(index.remedies.first.combinations, [mix]);
      expect(index.remedies.last.combinations, [mix]);
    });
  });

  group('free limit', () {
    test('allows up to 20, then nothing, and everything with Pro', () {
      expect(
        productsAllowedToAdd(currentCount: 0, requested: 5, isPro: false),
        5,
      );
      expect(
        productsAllowedToAdd(currentCount: 18, requested: 5, isPro: false),
        2,
      );
      expect(
        productsAllowedToAdd(currentCount: 25, requested: 1, isPro: false),
        0,
      );
      expect(
        productsAllowedToAdd(currentCount: 25, requested: 9, isPro: true),
        9,
      );
    });
  });

  group('spreadsheet', () {
    test('a slot over $maxCaseSlots is left blank and said, so a typo '
        'cannot make a case of thousands', () {
      final result = parseProductsCsv(
        'Name,Location,Slot\nSepia,Case B,14000\nThuja,Case B,12\n',
      );
      expect(result.rows, hasLength(2));
      expect(result.rows[0].fields['slot'], isNull);
      expect(result.rows[1].fields['slot'], 12);
      expect(result.skipped, [
        'Row 2: slot 14000 is outside 1 to 500 and was left blank.',
      ]);
    });

    test('round-trips through export and import', () {
      final csv = exportProductsCsv(products, tree);
      final result = parseProductsCsv(csv);
      expect(result.skipped, isEmpty);
      expect(result.rows, hasLength(products.length));
      final arnica = result.rows[1];
      expect(arnica.fields['potency'], '1M');
      expect(arnica.fields['slot'], 14);
      // Out: one row, with none.
      expect(result.rows[3].fields['quantity'], 0);
      expect(result.rows[3].fields['reorder'], 'needed');
      expect(arnica.locationPath, ['Home', 'Office', 'Case B']);
      final combo = result.rows[4];
      expect(combo.fields['kind'], 'combination');
      expect(combo.fields['ingredients'], [
        {'name': 'Arnica montana', 'potency': '2X'},
      ]);
    });

    test('reads a hand-made sheet with other column names', () {
      final result = parseProductsCsv(
        'Remedy,Potency,Manufacturer,Shelf\n'
        'Sepia,30c,Hylands,Bathroom\n'
        ',,,,\n'
        'Sulphur,banana,,,\n',
      );
      expect(result.rows, hasLength(2));
      expect(result.rows.first.fields['maker'], 'Hylands');
      expect(result.rows.first.locationPath, ['Bathroom']);
      expect(result.skipped.single, contains('banana'));
    });

    test('exports a To Buy column, and still reads an older Reorder one', () {
      final header = exportProductsCsv(products, tree).split('\n').first;
      expect(header, contains('To Buy'));
      final older = parseProductsCsv('Name,Reorder\nSepia,Needed\n');
      expect(older.rows.single.fields['reorder'], 'needed');
      final newer = parseProductsCsv('Name,To Buy\nSepia,Yes\n');
      expect(newer.rows.single.fields['reorder'], 'needed');
    });

    test('explains a sheet with no name column', () {
      final result = parseProductsCsv('Potency\n30C\n');
      expect(result.rows, isEmpty);
      expect(result.skipped.single, contains('Name'));
    });
  });

  test('the VeraLume summary holds remedies only, with version and place', () {
    final summary = buildInventorySummary(
      products: [
        ...products,
        _p('6', 'Vitamin D3', kind: ProductKind.other),
      ],
      locations: tree,
      generatedAt: _t,
    );
    expect(summary['version'], 1);
    final items = summary['items']! as List;
    expect(items, hasLength(5));
    expect((items[1] as Map)['location'], 'Home › Office › Case B › Slot 14');
  });
}
