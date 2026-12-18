import 'dart:convert';

import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/product_merge.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

final _base = testProduct('a', 'Arnica montana', potency: '30C').copyWith(
  places: const [
    Stock(locationId: 'kitchen', count: 3),
    Stock(locationId: 'case', slot: 4),
  ],
);

String _json(Product p) => jsonEncode(p.toJson());

/// Merges [local] and [remote] edits of [_base]; local newer unless said.
Product _merge(Product local, Product remote, {bool localIsNewer = true}) =>
    Product.fromJson(
      jsonDecode(
            mergeProductPayloads(
              base: _json(_base),
              local: _json(local),
              remote: _json(remote),
              localIsNewer: localIsNewer,
            )!,
          )
          as Map<String, Object?>,
    );

/// Two separate edits never share a timestamp.
Product _here(Product p) => p.copyWith(updatedAt: DateTime.utc(2027, 1, 1));
Product _there(Product p) => p.copyWith(updatedAt: DateTime.utc(2027, 1, 2));

Product _withKitchen(Product p, int count) => p.copyWith(
  places: [
    for (final s in p.places)
      if (s.locationId != 'kitchen') s,
    if (count > 0) Stock(locationId: 'kitchen', count: count),
  ],
);

int _kitchen(Product p) =>
    p.places.where((s) => s.locationId == 'kitchen').firstOrNull?.count ?? 0;

void main() {
  test('each side keeps the field it changed', () {
    final merged = _merge(
      _base.copyWith(notes: () => 'Blue tube'),
      _base.copyWith(maker: () => 'Boiron'),
    );
    expect(merged.notes, 'Blue tube');
    expect(merged.maker, 'Boiron');
  });

  test('a field both changed goes to the newer edit, either way', () {
    final local = _base.copyWith(notes: () => 'mine');
    final remote = _base.copyWith(notes: () => 'theirs');
    expect(_merge(local, remote).notes, 'mine');
    expect(_merge(local, remote, localIsNewer: false).notes, 'theirs');
  });

  test('one taken on each side is two fewer, not one', () {
    final merged = _merge(
      _here(_withKitchen(_base, 2)),
      _there(_withKitchen(_base, 2)),
    );
    expect(_kitchen(merged), 1);
  });

  test('this device’s own edit come back (its upload landed, the reply was '
      'lost) is not counted twice', () {
    final mine = _here(_withKitchen(_base, 2));
    expect(_merge(mine, mine), mine);
  });

  test('one added here and one taken there cancel out', () {
    final merged = _merge(_withKitchen(_base, 4), _withKitchen(_base, 2));
    expect(_kitchen(merged), 3);
  });

  test('taking the last on both sides leaves none, never fewer than none; '
      'the spot goes', () {
    final merged = _merge(
      _here(_withKitchen(_base, 0)),
      _there(_withKitchen(_base, 1)),
    );
    expect(_kitchen(merged), 0);
    expect(merged.places.any((s) => s.locationId == 'kitchen'), isFalse);
    expect(merged.places, contains(const Stock(locationId: 'case', slot: 4)));
  });

  test('a new place on one side and a count change on the other both '
      'stay', () {
    final local = _base.copyWith(
      places: [
        ..._base.places,
        const Stock(locationId: 'car'),
      ],
    );
    final merged = _merge(local, _withKitchen(_base, 1));
    expect(_kitchen(merged), 1);
    expect(merged.places, contains(const Stock(locationId: 'car')));
    expect(merged.places, contains(const Stock(locationId: 'case', slot: 4)));
  });

  test('the same product put in the same slot on both sides is one, as a '
      'slot holds one', () {
    final both = _base.copyWith(
      places: [
        ..._base.places,
        const Stock(locationId: 'case', slot: 9),
      ],
    );
    final merged = _merge(_here(both), _there(both));
    expect(merged.places.where((s) => s.slot == 9), [
      const Stock(locationId: 'case', slot: 9),
    ]);
  });

  test('a slot emptied on one side while the count elsewhere changes on the '
      'other: both happen', () {
    final local = _base.copyWith(
      places: const [Stock(locationId: 'kitchen', count: 3)],
    );
    final merged = _merge(local, _withKitchen(_base, 2));
    expect(merged.places, [const Stock(locationId: 'kitchen', count: 2)]);
  });

  test('what it is moves as one: a name from one side never meets a '
      'potency from the other', () {
    final local = _base.copyWith(name: 'Arnica', potency: () => null);
    final remote = _base.copyWith(potency: () => Potency.tryParse('200C'));
    final mine = _merge(local, remote);
    expect((mine.name, mine.potency), ('Arnica', null));
    final theirs = _merge(local, remote, localIsNewer: false);
    expect((theirs.name, theirs.potency?.label), ('Arnica montana', '200C'));
  });

  test('To Buy and its note move as one', () {
    final local = _base.copyWith(reorder: ReorderState.needed);
    final remote = _base.copyWith(
      reorder: ReorderState.needed,
      toBuyNote: () => 'for eczema',
    );
    final merged = _merge(local, remote);
    expect(merged.reorder, ReorderState.needed);
    expect(merged.toBuyNote, 'for eczema', reason: 'only that side wrote one');
  });

  test('off To Buy on one side, a note added on the other: the note goes '
      'with it', () {
    final onList = _base.copyWith(reorder: ReorderState.needed);
    final local = onList.copyWith(reorder: ReorderState.none);
    final remote = onList.copyWith(toBuyNote: () => 'for eczema');
    final merged =
        jsonDecode(
              mergeProductPayloads(
                base: _json(onList),
                local: _json(_here(local)),
                remote: _json(_there(remote)),
                localIsNewer: false,
              )!,
            )
            as Map<String, Object?>;
    expect(merged['reorder'], 'none');
    expect(merged, isNot(contains('toBuyNote')));
  });

  test('updatedAt is the later of the two', () {
    final later = DateTime.utc(2027, 3);
    final merged = _merge(
      _base.copyWith(notes: () => 'x', updatedAt: DateTime.utc(2027)),
      _base.copyWith(maker: () => 'Boiron', updatedAt: later),
    );
    expect(merged.updatedAt, later);
  });

  test('a field this version does not know (from a later one) is kept', () {
    final remote = {..._base.toJson(), 'futureField': 'kept'};
    final merged =
        jsonDecode(
              mergeProductPayloads(
                base: _json(_base),
                local: _json(_base.copyWith(notes: () => 'n')),
                remote: jsonEncode(remote),
                localIsNewer: true,
              )!,
            )
            as Map<String, Object?>;
    expect(merged['futureField'], 'kept');
    expect(merged['notes'], 'n');
  });

  test('unchanged on one side: the other side exactly', () {
    final remote = _withKitchen(_base.copyWith(notes: () => 'n'), 1);
    expect(_merge(_base, remote), remote);
    expect(_merge(remote, _base), remote);
  });

  test('a record from before places (location and quantity fields) still '
      'merges, its places whole', () {
    const old = {
      'id': 'a',
      'kind': 'single',
      'name': 'Sepia',
      'locationId': 'caseB',
      'slot': 4,
      'quantity': 3,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    };
    final local = {...old, 'notes': 'n'};
    final remote = {...old, 'quantity': 2};
    final merged =
        jsonDecode(
              mergeProductPayloads(
                base: jsonEncode(old),
                local: jsonEncode(local),
                remote: jsonEncode(remote),
                localIsNewer: true,
              )!,
            )
            as Map<String, Object?>;
    expect(merged['notes'], 'n');
    expect(merged['quantity'], 2);
  });

  test('anything unreadable: null, so the caller falls back to the newer '
      'edit winning whole', () {
    for (final bad in ['not json', '[1, 2]', '"text"']) {
      expect(
        mergeProductPayloads(
          base: bad,
          local: _json(_base),
          remote: _json(_base),
          localIsNewer: true,
        ),
        isNull,
      );
    }
  });

  test('unreadable places on one side: places go to the newer edit whole', () {
    final remote = {
      ..._base.toJson(),
      'places': [
        {'locationId': 3},
      ],
    };
    final merged =
        jsonDecode(
              mergeProductPayloads(
                base: _json(_base),
                local: _json(_withKitchen(_base, 1)),
                remote: jsonEncode(remote),
                localIsNewer: true,
              )!,
            )
            as Map<String, Object?>;
    expect(merged['places'], _withKitchen(_base, 1).toJson()['places']);
  });
}
