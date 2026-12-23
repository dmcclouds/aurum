import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/application/protocol_service.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_check.dart';
import 'package:aurum/domain/to_buy_item.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../workflows/protocols_workflow_test.dart' show protocol;

Protocol fever({String id = 'fever', List<ProtocolLine>? lines}) => Protocol(
  id: id,
  conditions: const ['Fever'],
  source: 'Banerji',
  reference: 'The Banerji Protocols, p. 60',
  tags: const ['Kids'],
  notes: 'From the clinic',
  lines:
      lines ??
      [
        ProtocolLine(
          note: 'Next line if no change in 2 days',
          steps: [
            ProtocolStep(
              remedies: [StepRemedy.read('Belladonna 30C')],
              frequency: 'Every 2 hours',
            ),
            ProtocolStep(
              remedies: [StepRemedy.read('Aconite 200C')],
              frequency: 'Every 30 minutes, up to 3 doses',
              onlyIf: 'Restless and anxious',
            ),
          ],
        ),
        ProtocolLine(
          steps: [
            ProtocolStep(
              remedies: [
                StepRemedy.read('Bryonia 30C'),
                StepRemedy.read('Rhus tox 30C'),
              ],
              taken: Taken.alternately,
              frequency: 'Every 3 hours, 2 pellets',
            ),
          ],
        ),
      ],
  createdAt: DateTime.utc(2026, 12, 16),
  updatedAt: DateTime.utc(2026, 12, 16),
);

void main() {
  group('reading a remedy as written', () {
    test('fills in a clear name and the potency', () {
      final remedy = StepRemedy.read('bry 30');
      expect(remedy.name, 'Bryonia alba');
      expect(remedy.potency, Potency.tryParse('30C'));
      expect(remedy.label, 'Bryonia alba 30C');
      expect(StepRemedy.read('Rhus tox 1M').name, 'Rhus toxicodendron');
      expect(StepRemedy.read('Nat mur 6X').name, 'Natrum muriaticum');
    });

    test('leaves a name that could be several remedies unsettled, with '
        'its choices, most likely first', () {
      final remedy = StepRemedy.read('Arsenicum 30C');
      expect(remedy.isSettled, isFalse);
      expect(remedy.label, 'Arsenicum 30C');
      expect(remedy.writtenName, 'Arsenicum');
      final choices = remedy.choices();
      expect(choices.first, 'Arsenicum album');
      expect(choices, contains('Arsenicum iodatum'));
    });

    test('keeps a name it does not know, unsettled and with no choices', () {
      final remedy = StepRemedy.read('Zqxw 6C');
      expect(remedy.isSettled, isFalse);
      expect(remedy.choices(), isEmpty);
      expect(remedy.label, 'Zqxw 6C');
    });

    test('never corrects a spelling or ignores extra words: it asks', () {
      final misspelt = StepRemedy.read('Brionia 30C');
      expect(misspelt.isSettled, isFalse);
      expect(misspelt.choices(), ['Bryonia alba']);
      final extra = StepRemedy.read('Arnica montana pellets 30C');
      expect(extra.isSettled, isFalse);
      // Plain names, starts of words, abbreviations and other names are sure.
      expect(StepRemedy.read('Aconite 30C').name, 'Aconitum napellus');
      expect(StepRemedy.read('Nat-m 6X').name, 'Natrum muriaticum');
      expect(StepRemedy.read('arnica montana').name, 'Arnica montana');
    });

    test('potencies joined by "or" or a slash: either will do, no asking', () {
      for (final text in ['Arnica 30C or 200C', 'Arnica 30/200']) {
        final remedy = StepRemedy.read(text);
        expect(remedy.name, 'Arnica montana', reason: text);
        expect(remedy.potencyToConfirm, isFalse, reason: text);
        expect(remedy.eitherPotency, isTrue, reason: text);
        expect(remedy.needsConfirming, isFalse, reason: text);
        expect(remedy.label, 'Arnica montana 30C or 200C', reason: text);
      }
      final either = StepRemedy.read('Arnica 30C or 200C');
      for (final (held, holding) in [
        ('30C', Holding.onHand),
        ('200C', Holding.onHand),
        ('1M', Holding.otherPotency),
      ]) {
        expect(
          checkRemedy(either, [
            testProduct('a', 'Arnica montana', potency: held),
          ]).holding,
          holding,
          reason: held,
        );
      }
      expect(
        protocolsUsing(testProduct('a', 'Arnica montana', potency: '200C'), [
          protocol('s', 'Sprains', [
            ['Arnica 30C or 200C'],
          ]),
        ]).single.anyPotency,
        isFalse,
      );
      final reread = StepRemedy.fromJson(either.toJson());
      expect(reread.eitherPotency, isTrue);
      expect(reread.label, 'Arnica montana 30C or 200C');
      expect(
        StepRemedy.fromJson(
          StepRemedy.read('Arnica 30C').toJson(),
        ).toJson().containsKey('eitherPotency'),
        isFalse,
        reason: 'older records are unchanged',
      );
    });

    test('a list of potencies is not chosen between: it asks', () {
      for (final text in ['Arnica 30C, 200C', 'Arnica 6C, 30C or 200C']) {
        final remedy = StepRemedy.read(text);
        expect(remedy.name, 'Arnica montana', reason: text);
        expect(remedy.potency, isNull, reason: text);
        expect(remedy.potencyToConfirm, isTrue, reason: text);
        expect(remedy.eitherPotency, isFalse, reason: text);
        expect(
          remedy.potencyChoices.map((p) => p.label),
          containsAllInOrder(['30C', '200C']),
          reason: text,
        );
      }
      final either = StepRemedy.read('Arnica 30C, 200C');
      expect(either.label, 'Arnica montana 30C / 200C');
      expect(
        checkRemedy(either, [
          testProduct('a', 'Arnica montana', potency: '30C'),
        ]).holding,
        Holding.unclear,
        reason: 'not checked until the potency is chosen',
      );
      final chosen = either.withPotency(Potency.tryParse('200C'));
      expect(chosen.potencyToConfirm, isFalse);
      expect(chosen.label, 'Arnica montana 200C');
      expect(
        Protocol.fromJson(
          fever(
            lines: [
              ProtocolLine(
                steps: [
                  ProtocolStep(remedies: [either]),
                ],
              ),
            ],
          ).toJson(),
        ).lines.single.steps.single.remedies.single.potencyToConfirm,
        isTrue,
      );
    });

    test('settling keeps what was written and the potency', () {
      final settled = StepRemedy.read(
        'Arsenicum 30C',
      ).settle('Arsenicum album');
      expect(settled.name, 'Arsenicum album');
      expect(settled.written, 'Arsenicum 30C');
      expect(settled.label, 'Arsenicum album 30C');
      // Keep as written settles on the name as typed.
      expect(StepRemedy.read('Zqxw 6C').settle('Zqxw').label, 'Zqxw 6C');
    });
  });

  test('3, 6 and 12 alone are asked, X or C; 30 and 200 read as C; M is '
      'its own scale', () {
    for (final text in ['Apis 6', 'Kali sulph 3', 'Nat mur 12']) {
      final r = StepRemedy.read(text);
      expect(r.potencyToConfirm, isTrue, reason: text);
      expect(r.potency, isNull, reason: text);
      expect(r.potencyChoices.map((p) => p.label), hasLength(2), reason: text);
    }
    expect(StepRemedy.read('Apis 6').potencyChoices.map((p) => p.label), [
      '6C',
      '6X',
    ]);
    expect(StepRemedy.read('Arnica 30').label, 'Arnica montana 30C');
    expect(StepRemedy.read('Arnica 200').label, 'Arnica montana 200C');
    expect(StepRemedy.read('Arnica 1M').label, 'Arnica montana 1M');
    expect(StepRemedy.read('Apis 6X').potencyToConfirm, isFalse);
  });

  test('a number alone reads as C, is marked, and its potency can change', () {
    final bare = StepRemedy.read('Arnica 200');
    expect(bare.label, 'Arnica montana 200C');
    expect(bare.potencyFromNumber, isTrue);
    expect(StepRemedy.read('Arnica 200C').potencyFromNumber, isFalse);
    final x = bare.withPotency(Potency.tryParse('200X'));
    expect(x.label, 'Arnica montana 200X');
    expect(x.written, 'Arnica 200', reason: 'what was written is kept');

    final p = fever(
      lines: [
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [bare]),
            ProtocolStep(remedies: [bare, StepRemedy.read('Bryonia 30C')]),
          ],
        ),
      ],
    );
    final changed = p.replaceRemedy(bare, x);
    expect(
      changed.lines.single.steps.expand((s) => s.remedies).map((r) => r.label),
      ['Arnica montana 200X', 'Arnica montana 200X', 'Bryonia alba 30C'],
    );
  });

  group('the form a remedy is to be taken in', () {
    test('never read from the words of a remedy: those are its name and '
        'potency; a form is set apart (FORM:, Form)', () {
      final r = StepRemedy.read('Arnica montana 200C, liquid');
      expect(r.form, isNull);
      expect(r.isSettled, isFalse);
      expect(StepRemedy.read('Arnica montana 200C').form, isNull);
      expect(formNamed('liquid'), 'Liquid');
      expect(formNamed('Pellet'), 'Pellets');
      expect(formNamed('tincture'), isNull);
    });

    test('shown after the name; kept through changes and storage', () {
      final r = StepRemedy.read('Arnica montana 200C').withForm('Liquid');
      expect(r.label, 'Arnica montana 200C');
      expect(r.labelWithForm, 'Arnica montana 200C, liquid');
      expect(r.withPotency(Potency.tryParse('30C')).form, 'Liquid');
      expect(r.withFrequency('3D').form, 'Liquid');
      expect(r.withForm(null).form, isNull);
      expect(StepRemedy.fromJson(r.toJson()).form, 'Liquid');
      // The same remedy and potency, whatever its form.
      expect(r.key, r.withForm(null).key);
    });

    test('not part of whether it is on hand: the remedy at the potency is '
        'enough', () {
      final shelf = [
        testProduct(
          'a',
          'Arnica montana',
          potency: '200C',
        ).copyWith(form: () => 'Pellets'),
      ];
      final liquid = StepRemedy.read('Arnica montana 200C').withForm('Liquid');
      expect(checkRemedy(liquid, shelf).holding, Holding.onHand);
    });

    test('a topical (cream, ointment, gel, lotion, oil, spray) is on hand '
        'only in that form, and stands in for nothing else', () {
      final pellets = testProduct(
        'p',
        'Calendula officinalis',
        potency: '30C',
      ).copyWith(form: () => 'Pellets');
      final cream = testProduct(
        'c',
        'Calendula officinalis',
      ).copyWith(form: () => 'Cream');
      final asCream = StepRemedy.read(
        'Calendula officinalis',
      ).withForm('Cream');

      // Pellets do not make a cream on hand.
      expect(checkRemedy(asCream, [pellets]).holding, Holding.notOnHand);
      expect(checkRemedy(asCream, [pellets, cream]).holding, Holding.onHand);
      expect(
        checkRemedy(asCream.withForm('Ointment'), [cream]).holding,
        Holding.notOnHand,
      );
      expect(
        checkRemedy(asCream.withForm('cream'), [cream]).holding,
        Holding.onHand,
      );

      // A cream is not the remedy to take: not for 30C, nor for any form.
      final taken = StepRemedy.read('Calendula officinalis');
      expect(checkRemedy(taken, [cream]).holding, Holding.notOnHand);
      expect(checkRemedy(taken, [cream, pellets]).holding, Holding.onHand);
      expect(checkRemedy(taken, [cream, pellets]).products, [pellets]);

      // The product pages agree.
      final protocols = [
        Protocol(
          id: 'cut',
          conditions: const ['Cut'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(remedies: [asCream]),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ];
      expect(protocolsUsing(pellets, protocols), isEmpty);
      expect(protocolsUsing(cream, protocols), hasLength(1));
    });
  });

  group('storing a protocol', () {
    test('every field survives JSON', () {
      final original = fever();
      final back = Protocol.fromJson(original.toJson());
      expect(back.toJson(), original.toJson());
      expect(back.lines[1].steps.single.taken, Taken.alternately);
    });

    test('other names survive JSON; one stored before them reads with '
        'none', () {
      final named = fever().copyWith(alsoCalled: ['Pyrexia']);
      expect(Protocol.fromJson(named.toJson()).alsoCalled, ['Pyrexia']);
      expect(fever().toJson().containsKey('alsoCalled'), isFalse);
      expect(Protocol.fromJson(fever().toJson()).alsoCalled, isEmpty);
    });

    test('a favorite survives JSON; one stored before favorites reads as '
        'not a favorite and writes back unchanged', () {
      final starred = fever().copyWith(favorite: true);
      expect(Protocol.fromJson(starred.toJson()).favorite, isTrue);
      final older = fever().toJson();
      expect(older.containsKey('favorite'), isFalse);
      final read = Protocol.fromJson(older);
      expect(read.favorite, isFalse);
      expect(read.toJson(), older);
    });

    test('a remedy’s own How often, Or, and when a Later starts survive '
        'JSON; one stored before them writes back unchanged', () {
      final graphites = StepRemedy.read('Graphites 200C');
      final ars = StepRemedy.read('Arsenicum album 200C').withFrequency('e3D');
      final p = fever(
        lines: [
          ProtocolLine(
            steps: [
              ProtocolStep(remedies: [graphites, ars], frequency: '2D'),
              ProtocolStep(
                remedies: [
                  StepRemedy.read('Apis 30C'),
                  StepRemedy.read('Urtica urens 30C'),
                ],
                taken: Taken.either,
                after: 'After 6 weeks',
              ),
            ],
          ),
        ],
      );
      final back = Protocol.fromJson(p.toJson());
      final steps = back.lines.single.steps;
      expect(steps[0].frequencyOf(steps[0].remedies[0]), '2D');
      expect(steps[0].frequencyOf(steps[0].remedies[1]), 'e3D');
      expect(steps[0].hasOwnFrequencies, isTrue);
      expect(steps[1].taken, Taken.either);
      expect(steps[1].after, 'After 6 weeks');
      expect(back.toJson(), p.toJson());
      // Changing the potency keeps its own How often.
      expect(ars.withPotency(Potency.tryParse('30C')).frequency, 'e3D');

      // Stored before these: no new keys appear, so it writes back as it was.
      final older = fever().toJson();
      final again = Protocol.fromJson(older).toJson();
      expect(again, older);
      for (final step in [
        for (final line in again['lines']! as List) ...(line as Map)['steps'],
      ]) {
        expect((step as Map).containsKey('after'), isFalse);
        for (final r in step['remedies'] as List) {
          expect((r as Map).containsKey('frequency'), isFalse);
        }
      }
    });

    test('reads leniently: unknown fields ignored, missing ones defaulted', () {
      final read = Protocol.fromJson({
        'id': 'p',
        'conditions': ['Vertigo', '', 3],
        'lines': [
          {
            'steps': [
              {
                'remedies': [
                  {
                    'written': 'Lyc 30C',
                    'name': 'Lycopodium clavatum',
                    'potency': '30C',
                    'future': true,
                  },
                  'not a map',
                ],
                'taken': 'some new way',
              },
            ],
          },
        ],
        'aFieldFromLater': 1,
      });
      expect(read.conditions, ['Vertigo']);
      expect(read.tags, isEmpty);
      final step = read.lines.single.steps.single;
      expect(step.taken, Taken.together);
      expect(step.remedies.single.label, 'Lycopodium clavatum 30C');
      expect(Protocol.fromJson({'id': 'q'}).lines, hasLength(1));
    });
  });

  test('lines are headed 1st, 2nd… only when there is more than one', () {
    final two = fever();
    expect(two.lineHeading(0), '1st line');
    expect(two.lineHeading(1), '2nd line');
    final one = fever(lines: [two.lines.first]);
    expect(one.lineHeading(0), isNull);
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22].map(ordinal), [
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
    ]);
  });

  test('another potency that will do: "30C or 200C", read back the same '
      'as the text format reads it; one potency again with withPotency', () {
    final r = StepRemedy.read('Hypericum 30C').withFrequency('e4H');
    final either = r.orPotency(Potency.tryParse('200C')!);
    expect(either.potencyText, '30C or 200C');
    expect(either.label, 'Hypericum perforatum 30C or 200C');
    expect(either.frequency, 'e4H');
    final read = StepRemedy.read(either.written);
    expect(
      (read.name, read.eitherPotency, read.potencyText),
      ('Hypericum perforatum', true, '30C or 200C'),
    );
    expect(
      either.orPotency(Potency.tryParse('1M')!).potencyText,
      '30C or 200C or 1M',
    );
    expect(either.orPotency(Potency.tryParse('30C')!), same(either));
    expect(either.withPotency(Potency.tryParse('1M')).potencyText, '1M');
  });

  test('the potencies that would do, and whether any is on To Buy', () {
    final either = StepRemedy.read('Arnica 30C or 200C');
    expect(either.potenciesThatDo.map((p) => p?.label), ['30C', '200C']);
    expect(StepRemedy.read('Arnica 6C').potenciesThatDo.single?.label, '6C');
    expect(StepRemedy.read('Arnica').potenciesThatDo, [null]);
    final item = ToBuyItem(
      id: 'b',
      name: 'Arnica montana',
      potency: Potency.tryParse('200C'),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(
      anyOnToBuy([item], 'Arnica montana', either.potenciesThatDo),
      isTrue,
    );
    expect(
      anyOnToBuy([item], 'Arnica montana', [Potency.tryParse('30C')]),
      isFalse,
    );
  });

  test('a group without one of its remedies, or with one changed; one '
      'left is no group, and keeps the How often', () {
    StepRemedy r(String t) => StepRemedy.read(t);
    final g = r('Rhus tox 30C')
        .groupWith([r('Ruta 30C'), r('Bryonia 30C')], Taken.mixed)
        .withFrequency('e3H');
    final less = g.withoutPart(0);
    expect(less.label, 'Ruta graveolens 30C + Bryonia alba 30C');
    expect((less.frequency, less.groupTaken), ('e3H', Taken.mixed));
    final one = less.withoutPart(1);
    expect(
      (one.isGroup, one.label, one.frequency),
      (false, 'Ruta graveolens 30C', 'e3H'),
    );
    final changed = g.withPart(2, r('Bryonia 200C').withFrequency('2D'));
    expect(changed.parts.last.label, 'Bryonia alba 200C');
    expect(changed.parts.last.frequency, isNull, reason: 'none of its own');
    expect(changed.frequency, 'e3H');
  });

  group('checking against the inventory', () {
    final shelf = [
      testProduct('bell', 'Belladonna', potency: '30C'),
      testProduct('acon', 'Aconitum napellus', potency: '30C'),
      testProduct('bry', 'Bryonia alba', potency: '30C', count: 0),
      Product(
        id: 'combo',
        kind: ProductKind.combination,
        name: 'ColdCalm',
        ingredients: [
          Ingredient(
            name: 'Rhus toxicodendron',
            potency: Potency.tryParse('30C'),
          ),
        ],
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    ];

    test('on hand, other potency, not on hand, and to confirm', () {
      Holding of(String text) =>
          checkRemedy(StepRemedy.read(text), shelf).holding;
      expect(of('Belladonna 30C'), Holding.onHand);
      expect(of('Belladonna'), Holding.onHand, reason: 'no potency: any');
      expect(of('Aconite 200C'), Holding.otherPotency);
      expect(checkRemedy(StepRemedy.read('Aconite 200C'), shelf).held, [
        Potency.tryParse('30C'),
      ]);
      expect(
        of('Bryonia 30C'),
        Holding.notOnHand,
        reason: 'out counts as none',
      );
      expect(
        of('Rhus tox 30C'),
        Holding.notOnHand,
        reason: 'inside a combination is not the remedy',
      );
      // Nor is it "another potency": only a single remedy is partly there.
      expect(
        of('Rhus tox 200C'),
        Holding.notOnHand,
        reason: 'a combination is never another potency of its remedies',
      );
      expect(
        checkRemedy(StepRemedy.read('Rhus tox 200C'), shelf).held,
        isEmpty,
      );
      expect(of('Arsenicum 30C'), Holding.unclear);
    });

    test('a combination Aurum knows is named, owned or not: by its name or '
        'after its maker, never with a potency read out of it', () {
      final t = DateTime.utc(2026);
      for (final (text, name) in [
        ('ColdCalm', 'ColdCalm'),
        ('Boiron ColdCalm', 'ColdCalm'),
        ('allergy calm', 'AllergyCalm'),
        ("Hyland's Leg Cramps", 'Leg Cramps'),
        ("Cold 'n Cough 4 Kids", "Cold 'n Cough 4 Kids"),
      ]) {
        final r = StepRemedy.read(text);
        expect(
          (r.name, r.potency, r.isCombination),
          (name, null, true),
          reason: text,
        );
      }
      expect(StepRemedy.read('Arnica 30C').isCombination, isFalse);
      expect(StepRemedy.read('ColdCalm tablets').isCombination, isFalse);
      // Checked against the shelf like any remedy: missing until owned.
      final cold = StepRemedy.read('ColdCalm');
      expect(checkRemedy(cold, shelf).holding, Holding.notOnHand);
      final owned = Product(
        id: 'cc',
        kind: ProductKind.combination,
        name: 'ColdCalm',
        places: const [Stock()],
        createdAt: t,
        updatedAt: t,
      );
      expect(checkRemedy(cold, [owned]).holding, Holding.onHand);
      expect(checkRemedy(cold, [owned]).products, [owned]);
      // Kept by name, as it is stored.
      expect(StepRemedy.fromJson(cold.toJson()).isCombination, isTrue);
    });

    test('a combination or other product named by itself counts', () {
      final t = DateTime.utc(2026);
      final vitamin = Product(
        id: 'vit',
        kind: ProductKind.other,
        name: 'Fish oil',
        places: const [Stock()],
        createdAt: t,
        updatedAt: t,
      );
      final combo = shelf
          .firstWhere((p) => p.id == 'combo')
          .copyWith(places: const [Stock()]);
      final both = [...shelf.where((p) => p.id != 'combo'), combo, vitamin];
      // The app reads names against what the user owns (ownNamesProvider).
      const owned = ['ColdCalm', 'Fish oil'];
      RemedyCheck of(String text) =>
          checkRemedy(StepRemedy.read(text, owned: owned), both);
      expect(of('ColdCalm').holding, Holding.onHand);
      expect(of('ColdCalm').products, [combo]);
      expect(of('Fish oil').holding, Holding.onHand);
      // A name that looks like it ends in a potency is read whole when it is
      // exactly something the user owns.
      final d3 = StepRemedy.read('vitamin d3', owned: ['Vitamin D3']);
      expect((d3.name, d3.potency), ('Vitamin D3', null));
      expect(
        StepRemedy.read('Sepia 30C', owned: ['Sepia']).potency,
        Potency.tryParse('30C'),
      );
      expect(
        of('Fish oil 30C').holding,
        isNot(Holding.onHand),
        reason: 'a potency means the remedy, not the product',
      );
      expect(
        checkRemedy(StepRemedy.read('Fish oil', owned: owned), [
          vitamin.copyWith(places: const []),
        ]).holding,
        Holding.notOnHand,
        reason: 'out counts as none',
      );
    });

    test('a protocol counts each remedy once, and says how many you have, '
        'never that one is missing', () {
      final check = checkProtocol(fever(), shelf);
      expect(check.total, 4);
      expect(check.onHand, 1);
      expect(check.allOnHand, isFalse);
      expect(check.summary, '1 of 4 on hand');
      expect(check.heading, '1 of 4 remedies on hand');
      expect(check.toConfirm, isNull);
      expect(
        checkProtocol(
          fever(
            lines: [
              ProtocolLine(
                steps: [
                  ProtocolStep(remedies: [StepRemedy.read('Calc 6X')]),
                ],
              ),
            ],
          ),
          shelf,
        ).toConfirm,
        '1 to confirm',
      );
    });
  });

  group('the free limit', () {
    test('two protocols free; the unlock removes the limit', () {
      expect(freeProtocolLimit, 2);
      expect(
        protocolsAllowedToAdd(currentCount: 1, requested: 3, unlocked: false),
        1,
      );
      expect(
        protocolsAllowedToAdd(currentCount: 5, requested: 3, unlocked: true),
        3,
      );
    });

    test(
      'the service holds back a third new protocol, never an edit',
      () async {
        final (repo, db) = memoryRepository(TestClock());
        addTearDown(db.close);
        var unlocked = false;
        final service = ProtocolService(repo, unlocked: () => unlocked);
        await service.save(fever(id: 'a'));
        await service.save(fever(id: 'b'));
        await expectLater(
          service.save(fever(id: 'c')),
          throwsA(isA<ProtocolLimitReached>()),
        );
        // Editing one already kept is never limited.
        await service.save(fever(id: 'a').copyWith(source: () => 'Edited'));
        expect((await repo.protocol('a'))!.source, 'Edited');
        unlocked = true;
        await service.save(fever(id: 'c'));
        expect(await repo.protocolCount(), 3);
      },
    );

    test('adding several is all or none, or as many as fit', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final service = ProtocolService(repo, unlocked: () => false);
      final three = [
        for (final id in ['a', 'b', 'c']) fever(id: id),
      ];
      await expectLater(
        service.addAll(three),
        throwsA(isA<ProtocolLimitReached>()),
      );
      expect(await repo.protocolCount(), 0);
      expect(await service.addAll(three, partial: true), hasLength(2));
      expect(await repo.protocolCount(), 2);
    });
  });

  test(
    'a protocol syncs to the other device, and deleting it syncs too',
    () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final phoneSync = SyncEngine(cloud, phone);
      final ipadSync = SyncEngine(cloud, ipad);

      await phone.saveProtocol(fever());
      await phoneSync.syncNow();
      expect(
        cloud.records.keys,
        contains(recordNameFor(RecordType.protocol, 'fever')),
      );
      await ipadSync.syncNow();
      expect((await ipad.protocol('fever'))!.toJson(), fever().toJson());

      await ipad.deleteProtocol('fever');
      await ipadSync.syncNow();
      await phoneSync.syncNow();
      expect(await phone.protocol('fever'), isNull);
    },
  );

  test('Delete all data deletes protocols too', () async {
    final (repo, db) = memoryRepository(TestClock());
    addTearDown(db.close);
    await repo.saveProtocol(fever());
    await InventoryService(repo, isPro: () => false).deleteAllData();
    expect(await repo.protocols(), isEmpty);
  });

  group('To Buy entries for remedies not kept', () {
    test('listed once; adding the product at that potency takes it off, '
        'another potency does not', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final service = InventoryService(repo, isPro: () => true);
      final c30 = Potency.tryParse('30C');
      expect(await service.addToBuy('Rhus toxicodendron', c30), isTrue);
      expect(await service.addToBuy('Rhus toxicodendron', c30), isFalse);
      expect(await repo.toBuyItems(), hasLength(1));

      await service.addProducts([
        testProduct('x', 'Rhus toxicodendron', potency: '200C'),
      ]);
      expect(await repo.toBuyItems(), hasLength(1));
      await service.addProducts([
        testProduct('y', 'Rhus toxicodendron', potency: '30C'),
      ]);
      expect(await repo.toBuyItems(), isEmpty);
    });

    test('shared in the list text, and deleted by Delete all data', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final service = InventoryService(repo, isPro: () => true);
      await service.addToBuy('Arnica montana', Potency.tryParse('200C'));
      expect(
        shoppingListText(const [], await repo.toBuyItems()),
        '• Arnica montana 200C',
      );
      await service.deleteAllData();
      expect(await repo.toBuyItems(), isEmpty);
    });
  });

  test('Multi-line: headed 1st line even with one line, stored only when '
      'on; two lines or more always are; one line off has no heading', () {
    final one = fever(
      lines: [
        ProtocolLine(
          steps: [
            ProtocolStep(remedies: [StepRemedy.read('Belladonna 30C')]),
          ],
        ),
      ],
    );
    expect(one.isMultiLine, isFalse);
    expect(one.lineHeading(0), isNull);
    expect(one.toJson().containsKey('multiLine'), isFalse);
    final on = one.copyWith(multiLine: true);
    expect(on.lineHeading(0), '1st line');
    expect(Protocol.fromJson(on.toJson()).isMultiLine, isTrue);
    final two = one.copyWith(lines: [...one.lines, ...one.lines]);
    expect(two.isMultiLine, isTrue);
    expect(two.lineHeading(1), '2nd line');
  });

  group('groups, one level', () {
    final thuja = StepRemedy.read('Thuja 30C');
    final canth = StepRemedy.read('Cantharis 200C');
    final ars = StepRemedy.read('Arsenicum album 200C');

    test('a group is one item of its step, with its parts each once in the '
        'protocol; a mix (the default) joins them with +', () {
      final mix = canth.groupWith([ars]).withFrequency('e3H');
      expect(mix.isGroup, isTrue);
      expect(mix.label, 'Cantharis 200C + Arsenicum album 200C');
      expect(mix.parts.map((r) => r.frequency), [null, null]);
      final step = ProtocolStep(
        taken: Taken.alternately,
        remedies: [thuja, mix],
      );
      expect(step.allRemedies.map((r) => r.written), [
        'Thuja 30C',
        'Cantharis 200C',
        'Arsenicum album 200C',
      ]);
      final p = fever(
        lines: [
          ProtocolLine(steps: [step]),
        ],
      );
      expect(p.remedies, hasLength(3));
    });

    test('grouping a group in adds its parts: never a group inside a '
        'group', () {
      final mix = thuja.groupWith([
        canth.groupWith([ars]),
      ]);
      expect(mix.grouped.map((r) => r.written), [
        'Cantharis 200C',
        'Arsenicum album 200C',
      ]);
      expect(mix.grouped.every((r) => !r.isGroup), isTrue);
    });

    test('separating gives the remedies back, each keeping the How often '
        'of the group, or its own', () {
      final apart = canth.groupWith([ars]).withFrequency('e3H').ungroup();
      expect(apart.map((r) => r.written), [
        'Cantharis 200C',
        'Arsenicum album 200C',
      ]);
      expect(apart.map((r) => r.frequency), ['e3H', 'e3H']);
      final own = StepRemedy.group([
        canth.withFrequency('2D'),
        ars,
      ], Taken.either).ungroup();
      expect(own.map((r) => r.frequency), ['2D', null]);
    });

    test('a group taken together or either: each remedy may have its own '
        'How often, kept, stored and read back; never beside the group\'s '
        'own; a mix or an alternation keeps one for the group', () {
      final either = StepRemedy.group([
        canth.withFrequency('e2H'),
        ars.withFrequency('e4H'),
      ], Taken.either);
      expect(either.timesEach, isTrue);
      expect(either.partsTimed, isTrue);
      expect(either.hasOwnFrequency, isTrue);
      expect(either.frequency, isNull);
      expect(either.parts.map((r) => r.frequency), ['e2H', 'e4H']);
      expect(either.ownFrequencies, ['e2H', 'e4H']);
      final back = StepRemedy.fromJson(either.toJson());
      expect(back.parts.map((r) => r.frequency), ['e2H', 'e4H']);
      expect(back.groupTaken, Taken.either);

      // One with its own beside the group's: the others take the group's.
      final some = StepRemedy.group(
        [canth.withFrequency('e2H'), ars],
        Taken.together,
        frequency: '3D',
      );
      expect(some.frequency, isNull);
      expect(some.parts.map((r) => r.frequency), ['e2H', '3D']);

      for (final taken in [Taken.mixed, Taken.alternately]) {
        final one = StepRemedy.group(
          [canth.withFrequency('e2H'), ars.withFrequency('e4H')],
          taken,
          frequency: '3D',
        );
        expect(one.timesEach, isFalse);
        expect(one.frequency, '3D');
        expect(one.parts.map((r) => r.frequency), [null, null]);
        // Stored with its remedies' own anyway: read as the group's only.
        final stored = either.toJson()..['groupTaken'] = taken.name;
        expect(StepRemedy.fromJson(stored).parts.map((r) => r.frequency), [
          null,
          null,
        ]);
      }

      // Changing one keeps its own; removing one leaves the other with its
      // own; the group's own back to one.
      final changed = either.withPart(1, ars.withFrequency('e6H'));
      expect(changed.parts.map((r) => r.frequency), ['e2H', 'e6H']);
      expect(either.withoutPart(0).frequency, 'e4H');
      expect(either.withoutFrequencies().hasOwnFrequency, isFalse);
      expect(
        either
            .replacing(ars, ars.settle('Arsenicum album'))
            .parts
            .map((r) => r.frequency),
        ['e2H', 'e4H'],
      );

      // The step: each its own; a remedy of the group, its own, else the
      // group's, else the step's.
      final step = ProtocolStep(remedies: [thuja, either], frequency: '1D');
      expect(step.hasOwnFrequencies, isTrue);
      expect(step.frequencyOfPart(either, either.parts.first), 'e2H');
      final plain = StepRemedy.group([canth, ars], Taken.either);
      expect(step.frequencyOfPart(plain, plain.parts.first), '1D');
      // Grouping anew keeps no How often of their own.
      expect(
        canth.groupWith([ars.withFrequency('e4H')], Taken.either).partsTimed,
        isFalse,
      );
    });

    test('tidied: a mix alone is its remedies taken mixed; in a step taken '
        'mixed, a mix joins the rest', () {
      // And the same for And and Or; never for Alternate.
      final andInAnd = ProtocolStep(
        remedies: [
          thuja,
          canth.groupWith([ars], Taken.together),
        ],
      ).tidied;
      expect(andInAnd.remedies, hasLength(3));
      final orAlone = ProtocolStep(
        remedies: [
          canth.groupWith([ars], Taken.either),
        ],
      ).tidied;
      expect(orAlone.taken, Taken.either);
      expect(orAlone.remedies, hasLength(2));
      final alone = ProtocolStep(
        remedies: [
          canth.groupWith([ars]),
        ],
      ).tidied;
      expect(alone.taken, Taken.mixed);
      expect(alone.remedies, hasLength(2));
      final inMixed = ProtocolStep(
        taken: Taken.mixed,
        remedies: [
          thuja,
          canth.groupWith([ars]),
        ],
      ).tidied;
      expect(inMixed.remedies.map((r) => r.isGroup), [false, false, false]);
      final kept = ProtocolStep(
        taken: Taken.either,
        remedies: [
          thuja,
          canth.groupWith([ars]),
        ],
      );
      expect(identical(kept.tidied, kept), isTrue);
    });

    test('a group is taken its own way: its label, its key and its stored '
        'form say how', () {
      for (final (taken, label) in [
        (Taken.together, 'Cantharis 200C and Arsenicum album 200C'),
        (Taken.either, 'Cantharis 200C or Arsenicum album 200C'),
        (Taken.alternately, 'Cantharis 200C ⇄ Arsenicum album 200C'),
        (Taken.mixed, 'Cantharis 200C + Arsenicum album 200C'),
      ]) {
        final group = canth.groupWith([ars], taken);
        expect(group.groupTaken, taken);
        expect(group.label, label);
        final back = StepRemedy.fromJson(group.toJson());
        expect(back.groupTaken, taken);
        expect(back.label, label);
      }
      expect(
        canth.groupWith([ars], Taken.together).key,
        isNot(canth.groupWith([ars], Taken.either).key),
      );
      // More than two, one way.
      final three = canth.groupWith([ars, thuja], Taken.together);
      expect(three.parts, hasLength(3));
      expect(three.label, contains(' and Thuja occidentalis 30C'));
    });

    test('a step is never taken as one of its groups is', () {
      final step = ProtocolStep(
        remedies: [
          thuja,
          canth.groupWith([ars], Taken.alternately),
        ],
      );
      expect(step.takenChoices, {Taken.together, Taken.mixed, Taken.either});
      expect(ProtocolStep(remedies: [thuja, ars]).takenChoices, hasLength(4));
    });

    test('replacing a remedy reaches inside a group', () {
      final settled = StepRemedy.read(
        'Arsenicum album 200C',
      ).settle('Arsenicum iodatum');
      final p = fever(
        lines: [
          ProtocolLine(
            steps: [
              ProtocolStep(
                remedies: [
                  canth.groupWith([ars]),
                ],
              ),
            ],
          ),
        ],
      ).replaceRemedy(ars, settled);
      expect(
        p.lines.single.steps.single.remedies.single.grouped.single.name,
        'Arsenicum iodatum',
      );
    });
  });
}
