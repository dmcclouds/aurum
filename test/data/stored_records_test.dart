import 'package:aurum/domain/barcode_entry.dart';
import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/to_buy_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// Records exactly as earlier versions stored them (and synced them through
/// iCloud). Every later change must still read them, show them and save
/// them back without losing or changing anything the user entered.
final _olderRecords = <Map<String, Object?>>[
  {
    // A form since dropped from the built-in list, and Korsakovian written
    // the old way, "200K".
    'id': 'p1',
    'kind': 'single',
    'name': 'Sepia',
    'potency': '200K',
    'form': 'Dilution',
    'quantity': 2,
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    'id': 'p2',
    'kind': 'single',
    'name': 'Calendula officinalis',
    'potency': 'MT',
    'form': 'Mother tincture',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    // A combination from a barcode lookup before FDA names were mapped:
    // its ingredient names stay as the user saved them.
    'id': 'p3',
    'kind': 'combination',
    'name': 'Coldcalm',
    'ingredients': [
      {'name': 'Onion', 'potency': '3C'},
      {'name': 'Atropa belladonna', 'potency': '6C'},
    ],
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  {
    // Before places (2026-12): one location, a slot, a quantity, and the
    // per-bottle details since removed.
    'id': 'p4',
    'kind': 'single',
    'name': 'Nux vomica',
    'potency': '30C',
    'locationId': 'caseB',
    'slot': 4,
    'quantity': 3,
    'level': 'low',
    'expiresOn': '2027-03-01',
    'lot': 'L22',
    'price': 7.5,
    'vendor': 'Shop',
    'reorder': 'ordered',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
];

void main() {
  test('records stored by earlier versions read back with every value', () {
    final products = _olderRecords.map(Product.fromJson).toList();

    expect(products[0].form, 'Dilution');
    expect(products[0].potency, const Potency(PotencyScale.korsakovian, 200));
    expect(products[0].potency!.label, '200CK');
    expect(products[0].quantity, 2);
    expect(products[1].form, 'Mother tincture');
    expect(products[1].potency, Potency.motherTincture);
    expect(products[2].ingredients.map((i) => i.label), [
      'Onion 3C',
      'Atropa belladonna 6C',
    ]);
    expect(products[3].places, const [
      Stock(locationId: 'caseB', slot: 4, count: 3),
    ]);
    expect(products[3].reorder, ReorderState.needed);

    // Written and read again, nothing changes.
    for (final product in products) {
      expect(Product.fromJson(product.toJson()), product);
    }
  });

  test('a saved barcode from before pellet sizes reads with none and '
      'writes back unchanged; one with a pellet size keeps it', () {
    final older = {
      'code': '306960105120',
      'kind': 'single',
      'name': 'Arnica montana',
      'potency': '30C',
      'ingredients': <Object?>[],
      'strength': null,
      'maker': 'Boiron',
      'form': 'Pellets',
      'sizeAmount': null,
      'sizeUnit': null,
      'updatedAt': '2026-01-01T00:00:00.000Z',
    };
    final entry = BarcodeEntry.fromJson(older);
    expect(entry.pelletSize, isNull);
    expect(entry.toJson(), older);
    final withPellet = BarcodeEntry.fromJson({...older, 'pelletSize': '#35'});
    expect(withPellet.pelletSize, '#35');
    expect(BarcodeEntry.fromJson(withPellet.toJson()), withPellet);
  });

  test('a To Buy note is written only while on To Buy, goes when the '
      'product leaves the list, and leaves older records unchanged', () {
    final older = Product.fromJson(_olderRecords[3]);
    expect(older.toBuyNote, isNull);
    expect(older.toJson().containsKey('toBuyNote'), isFalse);

    final noted = older.copyWith(toBuyNote: () => 'For eczema');
    expect(Product.fromJson(noted.toJson()).toBuyNote, 'For eczema');
    expect(shoppingListText([noted]), contains('(For eczema)'));
    // Off the list, by Remove or Received: the note goes.
    expect(noted.copyWith(reorder: ReorderState.none).toBuyNote, isNull);
    expect(
      received(noted, now: DateTime.utc(2027), locationId: null).toBuyNote,
      isNull,
    );
    // A note stored beside a product not on the list is not read.
    expect(
      Product.fromJson({...noted.toJson(), 'reorder': 'none'}).toBuyNote,
      isNull,
    );

    final item = ToBuyItem(
      id: 't',
      name: 'Hypericum perforatum',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(item.toJson().containsKey('note'), isFalse);
    final withNote = item.withNote('For the kit', DateTime.utc(2027));
    expect(ToBuyItem.fromJson(withNote.toJson()).note, 'For the kit');
    expect(shoppingListText(const [], [withNote]), contains('(For the kit)'));
  });

  // The protocol and guide formats below are those of 2026-12-18, when
  // the user allowed one break (no data had been entered): earlier ones
  // are not read. Every later change must keep these reading.
  test('a protocol: Source, Reference, a mix and line notes are stored and '
      'read back; multiLine is written only when on', () {
    final json = <String, Object?>{
      'id': 'p',
      'conditions': ['Burns'],
      'source': 'Banerji',
      'reference': 'p. 60',
      'lines': [
        {
          'note': 'Next line if no change in 2 days',
          'steps': [
            {
              'taken': 'alternately',
              'frequency': 'e3H',
              'remedies': [
                {
                  'written': 'Thuja 30C',
                  'name': 'Thuja occidentalis',
                  'potency': '30C',
                },
                {
                  'written': 'Cantharis 200C',
                  'name': 'Cantharis',
                  'potency': '200C',
                  'groupTaken': 'mixed',
                  'group': [
                    {
                      'written': 'Ars 200C',
                      'name': 'Arsenicum album',
                      'potency': '200C',
                    },
                  ],
                },
              ],
            },
          ],
        },
        {
          'steps': [
            {
              'onlyIf': 'restless',
              'remedies': [
                {
                  'written': 'Chamomilla 30C',
                  'name': 'Chamomilla',
                  'potency': '30C',
                },
              ],
            },
          ],
        },
      ],
      'createdAt': '2026-12-18T00:00:00.000Z',
      'updatedAt': '2026-12-18T00:00:00.000Z',
    };
    final p = Protocol.fromJson(json);
    expect(p.source, 'Banerji');
    expect(p.reference, 'p. 60');
    expect(p.lineHeading(1), '2nd line');
    expect(p.lines.first.note, 'Next line if no change in 2 days');
    final step = p.lines.first.steps.single;
    expect(step.taken, Taken.alternately);
    expect(step.remedies.last.label, 'Cantharis 200C + Arsenicum album 200C');
    expect(step.remedies.last.grouped.single.written, 'Ars 200C');
    expect(p.remedies.map((r) => r.name), [
      'Thuja occidentalis',
      'Cantharis',
      'Arsenicum album',
      'Chamomilla',
    ]);
    expect(p.lines.last.steps.single.onlyIf, 'restless');
    // Stored before a remedy had a form: none, and written without one.
    expect(p.remedies.every((r) => r.form == null), isTrue);
    expect(p.toJson().toString(), isNot(contains('form')));
    // Nor a dose.
    expect(p.remedies.every((r) => r.dose == null), isTrue);
    expect(p.toJson().toString(), isNot(contains('dose')));
    expect(Protocol.fromJson(p.toJson()).toJson(), p.toJson());
    expect(p.toJson()['multiLine'], isTrue);
    final one = Protocol.fromJson({
      ...json,
      'lines': [(json['lines']! as List).first],
    });
    expect(one.toJson().containsKey('multiLine'), isFalse);
  });

  test('a mix inside a group is kept, one level deep; any other group '
      'inside is taken apart with every remedy kept; a group says how it is '
      'taken', () {
    final r = StepRemedy.fromJson({
      'written': 'A 30C',
      'groupTaken': 'either',
      'group': [
        {
          'written': 'B 30C',
          'group': [
            {'written': 'C 30C'},
          ],
        },
      ],
    });
    expect(r.groupTaken, Taken.either);
    final mix = r.grouped.single;
    expect(mix.written, 'B 30C');
    expect(mix.isMix, isTrue);
    expect(mix.grouped.single.written, 'C 30C');
    expect(r.leaves.map((x) => x.written), ['A 30C', 'B 30C', 'C 30C']);
    // Read back as written.
    expect(StepRemedy.fromJson(r.toJson()).label, r.label);

    final alternating = StepRemedy.fromJson({
      'written': 'A 30C',
      'groupTaken': 'either',
      'group': [
        {
          'written': 'B 30C',
          'groupTaken': 'alternately',
          'group': [
            {'written': 'C 30C'},
          ],
        },
      ],
    });
    expect(alternating.grouped.map((x) => x.isGroup), [false, false]);
    expect(alternating.leaves.map((x) => x.written), [
      'A 30C',
      'B 30C',
      'C 30C',
    ]);
  });

  test('a guide: Source and Reference, and an ending opening conditions and '
      'protocols one by one, are stored and read back', () {
    final t = DateTime.utc(2026, 12, 18);
    Protocol p(String id, String condition) => Protocol(
      id: id,
      conditions: [condition],
      lines: const [],
      createdAt: t,
      updatedAt: t,
    );
    final all = [p('a', 'Croup'), p('b', 'Croup'), p('c', 'Fever')];
    final ending =
        GuideNode.fromJson({
              'type': 'ending',
              'id': 'e',
              'conditions': ['Croup'],
              'protocols': ['c'],
            })!
            as GuideEnding;
    expect(endingProtocols(ending, all).map((x) => x.id), ['a', 'b', 'c']);
    expect(ending.toJson().containsKey('condition'), isFalse);
    expect((GuideNode.fromJson(ending.toJson())! as GuideEnding).protocolIds, [
      'c',
    ]);

    // A remedies ending stays one.
    final remedies =
        GuideNode.fromJson({'type': 'ending', 'id': 'r', 'groups': <Object>[]})!
            as GuideEnding;
    expect(remedies.leadsToProtocols, isFalse);
    expect(remedies.toJson().containsKey('conditions'), isFalse);

    final guide = Guide.fromJson({
      'id': 'g',
      'title': 'Cough',
      'source': 'The Cough Book',
      'reference': 'https://example.com/cough',
      'rootId': 'q',
      'nodes': [
        {'type': 'question', 'id': 'q', 'text': 'Dry?', 'answers': <Object>[]},
      ],
      'createdAt': '2026-12-18T00:00:00.000Z',
      'updatedAt': '2026-12-18T00:00:00.000Z',
    });
    expect(guide.source, 'The Cough Book');
    expect(guide.reference, 'https://example.com/cough');
    expect(Guide.fromJson(guide.toJson()).toJson(), guide.toJson());
  });

  test('a location stored before types reads with a default type and '
      'saves back unchanged; a type the older version does not know is '
      'ignored, as the older version ignores the field', () {
    final stored = {
      'id': 'k',
      'name': 'Kitchen',
      'parentId': 'home',
      'slotCount': null,
      'sortOrder': 0,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    };
    final kitchen = Location.fromJson(stored);
    expect(kitchen.type, isNull);
    expect(kitchen.toJson(), stored, reason: 'no type written back');
    final home = Location.fromJson({
      ...stored,
      'id': 'home',
      'name': 'Home',
      'parentId': null,
    });
    final tree = LocationTree([home, kitchen]);
    expect(tree.typeOf(home), LocationType.place, reason: 'top level');
    expect(tree.typeOf(kitchen), LocationType.container, reason: 'inside');

    // Chosen: written, and read back.
    final chosen = kitchen.copyWith(type: () => LocationType.place);
    expect(chosen.toJson()['type'], 'place');
    expect(Location.fromJson(chosen.toJson()).type, LocationType.place);
    expect(LocationTree([home, chosen]).typeOf(chosen), LocationType.place);
    // From a later version: an unknown type falls back to the default.
    expect(Location.fromJson({...stored, 'type': 'drawer'}).type, isNull);
    // A case is a case by its slots, whatever else it says.
    final kit = Location.fromJson({
      ...stored,
      'slotCount': 10,
      'type': 'place',
    });
    expect(LocationTree([home, kit]).typeOf(kit), LocationType.slotCase);
  });

  test('a potency the new version writes reads in the way the older one '
      'parsed it', () {
    // "200CK" is what this version now stores; older versions parsed it
    // with the same rule, so devices on either version agree.
    expect(Potency.tryParse('200CK'), Potency.tryParse('200K'));
  });

  testWidgets('editing an older product keeps a form no longer in the list', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(Product.fromJson(_olderRecords[0]));
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('view-products')));
    await tapAndSettle(tester, find.byKey(const ValueKey('product-p1')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit')));
    final form = find.byKey(const ValueKey('form-more'));
    await reveal(tester, form);
    expect(
      find.descendant(of: form, matching: find.text('Dilution')),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));

    final saved = (await app.repo.product('p1'))!;
    expect(saved.form, 'Dilution');
    expect(saved.potency, const Potency(PotencyScale.korsakovian, 200));
    expect(saved.quantity, 2);
    await app.close(tester);
  }, variant: ios);
}
