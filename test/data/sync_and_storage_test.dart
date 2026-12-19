import 'dart:convert';

import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/maker_kits.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veralume_domain/domain/sync/sync_transport.dart';

import '../support/fakes.dart';

void main() {
  group('repository', () {
    test('every field survives storage', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final product = testProduct('p1', 'Arnica montana', potency: '200C')
          .copyWith(
            maker: () => 'Boiron',
            tags: ['travel'],
            notes: () => 'Blue tube',
            pelletSize: () => '#10',
            places: const [
              Stock(locationId: 'kitchen', count: 2),
              Stock(locationId: 'case', slot: 3),
            ],
            lastPlace: () => const Stock(locationId: 'car'),
          );
      await repo.saveProduct(product);
      expect(await repo.product('p1'), product);
    });

    test('deleted products stop counting toward the limit at once', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      await repo.saveProducts([
        testProduct('a', 'Sepia', count: 0),
        testProduct('b', 'Sulphur'),
      ]);
      expect(await repo.productCount(), 2);
      await repo.deleteProducts(['a']);
      expect(await repo.productCount(), 1);
      expect(await repo.products(), hasLength(1));
    });

    test('a row that cannot be decoded is skipped, not fatal', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      await repo.saveProduct(testProduct('ok', 'Sepia'));
      await repo.applyRemote(
        type: RecordType.product,
        id: 'bad',
        payload: '{"id": 3}',
        updatedAt: DateTime.utc(2026),
        changeTag: 't',
      );
      expect((await repo.products()).map((p) => p.id), ['ok']);
    });
  });

  group('service rules', () {
    late InventoryRepository repo;
    late InventoryService service;
    var pro = false;

    setUp(() {
      final (r, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      repo = r;
      pro = false;
      service = InventoryService(repo, isPro: () => pro);
    });

    test('the 21st product is held back until Pro', () async {
      final twenty = [
        for (var i = 0; i < 20; i++) testProduct('$i', 'Remedy $i'),
      ];
      expect(await service.addProducts(twenty), isA<Added>());
      final outcome = await service.addProducts([testProduct('x', 'Sepia')]);
      expect(
        outcome,
        isA<LimitReached>().having((o) => o.allowed, 'allowed', 0),
      );
      pro = true;
      expect(
        await service.addProducts([testProduct('x', 'Sepia')]),
        isA<Added>(),
      );
    });

    test('an import past the limit can add the first ones that fit', () async {
      await service.addProducts([
        for (var i = 0; i < 18; i++) testProduct('$i', 'R$i'),
      ]);
      final five = [for (var i = 0; i < 5; i++) testProduct('n$i', 'N$i')];
      expect(await service.addProducts(five), isA<LimitReached>());
      final partial = await service.addProducts(five, partial: true);
      expect((partial as Added).products, hasLength(2));
    });

    test('over the limit, editing still works', () async {
      pro = true;
      await service.addProducts([
        for (var i = 0; i < 25; i++) testProduct('$i', 'R$i'),
      ]);
      pro = false;
      final p = (await repo.product('3'))!;
      final out = await service.removeOne(p, p.places.single);
      await service.setReorder([out], ReorderState.needed);
      final updated = (await repo.product('3'))!;
      expect(updated.isOut, isTrue);
      expect(updated.reorder, ReorderState.needed);
    });

    test(
      'saving a product with a barcode learns it; a correction replaces it',
      () async {
        await service.addProducts([
          testProduct(
            'a',
            'Arnica montana',
            potency: '30C',
            barcode: '306960105120',
          ),
        ]);
        expect((await repo.barcode('306960105120'))!.potency?.label, '30C');
        final p = (await repo.product('a'))!;
        await service.updateProduct(
          p.copyWith(potency: () => Potency.tryParse('200C')),
        );
        expect((await repo.barcode('306960105120'))!.potency?.label, '200C');
      },
    );

    test(
      'receiving an order restocks where asked and clears the list',
      () async {
        final p = testProduct(
          'a',
          'Sepia',
          count: 0,
        ).copyWith(reorder: ReorderState.needed);
        await repo.saveProduct(p);
        await service.receive(p, locationId: 'shelf', count: 2);
        final after = (await repo.product('a'))!;
        expect(after.reorder, ReorderState.none);
        expect(after.places, const [Stock(locationId: 'shelf', count: 2)]);
      },
    );

    test('deleting a place moves its contents up a level', () async {
      final home = await service.createLocation(name: 'Home');
      final caseB = await service.createLocation(
        name: 'Case B',
        parentId: home.id,
        slotCount: 10,
      );
      final inner = await service.createLocation(
        name: 'Drawer',
        parentId: caseB.id,
      );
      await repo.saveProduct(
        testProduct('a', 'Sepia', locationId: caseB.id, slot: 4),
      );
      await service.deleteLocation(caseB);
      final after = (await repo.product('a'))!;
      expect(after.places, [Stock(locationId: home.id)]);
      final locations = LocationTree(await repo.locations());
      expect(locations[inner.id]!.parentId, home.id);
      expect(locations[caseB.id], isNull);
    });

    test('deleting a place with its contents trims products kept elsewhere '
        'too', () async {
      final shelf = await service.createLocation(name: 'Shelf');
      await repo.saveProducts([
        testProduct('only', 'Sepia', locationId: shelf.id),
        testProduct('both', 'Sulphur', locationId: shelf.id).copyWith(
          places: [
            Stock(locationId: shelf.id),
            const Stock(locationId: 'car'),
          ],
        ),
      ]);
      await service.deleteLocationWithContents(shelf);
      expect(await repo.product('only'), isNull);
      expect((await repo.product('both'))!.places, const [
        Stock(locationId: 'car'),
      ]);
    });

    test(
      'a kit adds to a remedy already owned instead of a second one',
      () async {
        pro = true;
        await service.addProducts([
          testProduct(
            'mine',
            'Aconitum napellus',
            potency: '30C',
            locationId: 'k',
          ).copyWith(maker: () => 'Helios', form: () => 'Pellets'),
        ]);
        final kit = makerKits.firstWhere((k) => k.id == 'helios-basic-36');
        final caseA = await service.createLocation(name: 'Kit', slotCount: 36);
        final outcome = await service.addKit(kit, caseA);
        expect((outcome as Added).products, hasLength(36));
        expect(await repo.productCount(), 36);
        final mine = (await repo.product('mine'))!;
        expect(mine.places, [
          const Stock(locationId: 'k'),
          Stock(locationId: caseA.id, slot: 1),
        ]);
      },
    );
  });

  group('sync', () {
    test('with sync off, nothing goes to iCloud or comes back; on again, '
        'both catch up', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final phoneSync = SyncEngine(cloud, phone);
      final ipadSync = SyncEngine(cloud, ipad);

      await ipad.saveProduct(testProduct('i', 'Sepia'));
      await ipadSync.syncNow();

      await phoneSync.setOn(false);
      expect(await phoneSync.isOn(), isFalse);
      expect(phoneSync.state, isA<SyncOff>());
      await phone.saveProduct(testProduct('p', 'Arnica montana'));
      await phoneSync.syncNow();
      expect(cloud.records, hasLength(1), reason: 'only the iPad product');
      expect(await phone.product('i'), isNull);
      // Off keeps the upload mark: nothing is forgotten.
      expect(await phone.dirtyRecords(), isNotEmpty);

      await phoneSync.setOn(true);
      expect(await phone.product('i'), isNotNull);
      expect(await phone.dirtyRecords(), isEmpty);
      await ipadSync.syncNow();
      expect(await ipad.product('p'), isNotNull);
    });

    test('a product made on one device appears on another', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);

      await phone.saveProduct(
        testProduct('a', 'Arnica montana', potency: '1M'),
      );
      await SyncEngine(cloud, phone).syncNow();
      await SyncEngine(cloud, ipad).syncNow();

      expect((await ipad.product('a'))!.potency?.label, '1M');
      expect(await phone.dirtyRecords(), isEmpty);
    });

    test('a deletion reaches the other device', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final phoneSync = SyncEngine(cloud, phone);
      final ipadSync = SyncEngine(cloud, ipad);

      await phone.saveProduct(testProduct('a', 'Sepia'));
      await phoneSync.syncNow();
      await ipadSync.syncNow();
      await ipad.deleteProducts(['a']);
      await ipadSync.syncNow();
      await phoneSync.syncNow();

      expect(await phone.product('a'), isNull);
      expect(cloud.records, isEmpty);
      expect(await ipad.dirtyRecords(), isEmpty);
    });

    test('Undo after the deletion reached iCloud: the products stay, here '
        'and on the other device', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final phoneSync = SyncEngine(cloud, phone);
      final ipadSync = SyncEngine(cloud, ipad);
      final service = InventoryService(phone, isPro: () => false);

      await phone.saveProducts([
        testProduct('a', 'Sepia'),
        testProduct('b', 'Sulphur'),
      ]);
      await phoneSync.syncNow();
      await ipadSync.syncNow();
      final deleted = await phone.products();
      clock.advance();
      await service.deleteProducts(deleted.map((p) => p.id));
      await phoneSync.syncNow();
      expect(cloud.records, isEmpty);

      clock.advance();
      await service.restoreProducts(deleted);
      // The next sync fetches the deletion this device just uploaded.
      await phoneSync.syncNow();
      expect((await phone.products()).map((p) => p.id), ['a', 'b']);
      expect(cloud.records, hasLength(2));
      await ipadSync.syncNow();
      expect(await ipad.products(), hasLength(2));
    });

    test(
      'the most recent of two conflicting edits wins on both devices',
      () async {
        final cloud = FakeCloud();
        final clock = TestClock();
        final (phone, db1) = memoryRepository(clock);
        final (ipad, db2) = memoryRepository(clock);
        addTearDown(db1.close);
        addTearDown(db2.close);
        final phoneSync = SyncEngine(cloud, phone);
        final ipadSync = SyncEngine(cloud, ipad);

        await phone.saveProduct(testProduct('a', 'Sepia'));
        await phoneSync.syncNow();
        await ipadSync.syncNow();

        clock.advance();
        await phone.saveProduct(
          (await phone.product('a'))!.copyWith(notes: () => 'phone'),
        );
        clock.advance();
        await ipad.saveProduct(
          (await ipad.product('a'))!.copyWith(notes: () => 'ipad'),
        );

        await phoneSync.syncNow();
        await ipadSync.syncNow(); // conflicts; iPad's edit is newer, so it wins
        await phoneSync.syncNow();

        expect((await phone.product('a'))!.notes, 'ipad');
        expect((await ipad.product('a'))!.notes, 'ipad');
        expect(await ipad.dirtyRecords(), isEmpty);
      },
    );

    test('an older conflicting edit gives way to the newer one', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final phoneSync = SyncEngine(cloud, phone);
      final ipadSync = SyncEngine(cloud, ipad);

      await phone.saveProduct(testProduct('a', 'Sepia'));
      await phoneSync.syncNow();
      await ipadSync.syncNow();

      clock.advance();
      await ipad.saveProduct(
        (await ipad.product('a'))!.copyWith(notes: () => 'older'),
      );
      clock.advance();
      await phone.saveProduct(
        (await phone.product('a'))!.copyWith(notes: () => 'newer'),
      );
      await phoneSync.syncNow();
      await ipadSync.syncNow();

      expect((await ipad.product('a'))!.notes, 'newer');
    });

    test('failed uploads stay queued and go on the next sync', () async {
      final cloud = FakeCloud()..failSaves = true;
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final engine = SyncEngine(cloud, repo);
      await repo.saveProduct(testProduct('a', 'Sepia'));
      await engine.syncNow();
      expect(engine.state, isA<SyncFailed>());
      expect(await repo.dirtyRecords(), hasLength(1));

      cloud.failSaves = false;
      await engine.syncNow();
      expect(engine.state, isA<SyncIdle>());
      expect(cloud.records, hasLength(1));
    });

    test('an expired change token falls back to a full fetch', () async {
      final cloud = FakeCloud();
      final clock = TestClock();
      final (phone, db1) = memoryRepository(clock);
      final (ipad, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      final ipadSync = SyncEngine(cloud, ipad);
      await ipadSync.syncNow();
      await phone.saveProduct(testProduct('a', 'Sepia'));
      await SyncEngine(cloud, phone).syncNow();

      cloud.expireTokens = true;
      await ipadSync.syncNow();
      expect(await ipad.product('a'), isNotNull);
      expect(ipadSync.state, isA<SyncIdle>());
    });

    test('without iCloud, nothing is lost and the reason is shown', () async {
      final cloud = FakeCloud()..status = CloudKitAccountStatus.noAccount;
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      final engine = SyncEngine(cloud, repo);
      await repo.saveProduct(testProduct('a', 'Sepia'));
      await engine.syncNow();
      expect(engine.state, isA<SyncUnavailable>());
      expect(await repo.dirtyRecords(), hasLength(1));
    });

    test(
      'a different iCloud account receives everything from this device',
      () async {
        final first = FakeCloud();
        final (repo, db) = memoryRepository(TestClock());
        addTearDown(db.close);
        await repo.saveProduct(testProduct('a', 'Sepia'));
        await SyncEngine(first, repo).syncNow();

        final second = FakeCloud()..accountId = 'account-2';
        await SyncEngine(second, repo).syncNow();
        expect(second.records.keys, ['Product:a']);
      },
    );
  });

  group('two people (or devices) editing one product before syncing', () {
    late TestClock clock;
    late FakeCloud cloud;
    late InventoryRepository phone;
    late InventoryRepository ipad;
    late SyncEngine phoneSync;
    late SyncEngine ipadSync;
    late InventoryService onPhone;
    late InventoryService onIpad;

    setUp(() async {
      clock = TestClock();
      cloud = FakeCloud();
      final (p, db1) = memoryRepository(clock);
      final (i, db2) = memoryRepository(clock);
      addTearDown(db1.close);
      addTearDown(db2.close);
      phone = p;
      ipad = i;
      phoneSync = SyncEngine(cloud, phone);
      ipadSync = SyncEngine(cloud, ipad);
      onPhone = InventoryService(phone, isPro: () => true);
      onIpad = InventoryService(ipad, isPro: () => true);
      await phone.saveProduct(
        testProduct('a', 'Arnica montana', potency: '30C').copyWith(
          places: const [
            Stock(locationId: 'kitchen', count: 3),
            Stock(locationId: 'case', slot: 4),
          ],
        ),
      );
      await phoneSync.syncNow();
      await ipadSync.syncNow();
    });

    Future<void> syncAll() async {
      await phoneSync.syncNow();
      await ipadSync.syncNow();
      await phoneSync.syncNow();
    }

    int kitchen(Product? p) =>
        p!.places.firstWhere((s) => s.locationId == 'kitchen').count;

    test(
      'one taken on each: two fewer on both, nothing left to upload',
      () async {
        clock.advance();
        await onPhone.removeOne(
          (await phone.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        clock.advance();
        await onIpad.removeOne(
          (await ipad.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        await syncAll();

        expect(kitchen(await phone.product('a')), 1);
        expect(kitchen(await ipad.product('a')), 1);
        expect(await phone.dirtyRecords(), isEmpty);
        expect(await ipad.dirtyRecords(), isEmpty);
      },
    );

    test('the same, in the other order of syncing', () async {
      clock.advance();
      await onIpad.removeOne(
        (await ipad.product('a'))!,
        const Stock(locationId: 'kitchen'),
      );
      clock.advance();
      await onPhone.removeOne(
        (await phone.product('a'))!,
        const Stock(locationId: 'kitchen'),
      );
      await ipadSync.syncNow();
      await phoneSync.syncNow();
      await ipadSync.syncNow();

      expect(kitchen(await phone.product('a')), 1);
      expect(kitchen(await ipad.product('a')), 1);
    });

    test(
      'a note on one and a count on the other: both kept, on both',
      () async {
        clock.advance();
        await onPhone.updateProduct(
          (await phone.product('a'))!.copyWith(notes: () => 'Blue tube'),
        );
        clock.advance();
        await onIpad.addOne(
          (await ipad.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        await syncAll();

        for (final device in [phone, ipad]) {
          final p = await device.product('a');
          expect(p!.notes, 'Blue tube');
          expect(kitchen(p), 4);
        }
      },
    );

    test('three rounds of edits on both, syncing between: the counts add '
        'up every time', () async {
      for (var round = 0; round < 3; round++) {
        clock.advance();
        await onPhone.removeOne(
          (await phone.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        clock.advance();
        await onIpad.addOne(
          (await ipad.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        clock.advance();
        await onIpad.addOne(
          (await ipad.product('a'))!,
          const Stock(locationId: 'kitchen'),
        );
        await syncAll();
      }
      expect(kitchen(await phone.product('a')), 6);
      expect(kitchen(await ipad.product('a')), 6);
    });

    test('a deletion still wins over an edit made elsewhere', () async {
      clock.advance();
      await ipad.deleteProducts(['a']);
      clock.advance();
      await onPhone.updateProduct(
        (await phone.product('a'))!.copyWith(notes: () => 'late edit'),
      );
      await ipadSync.syncNow();
      await phoneSync.syncNow();
      await ipadSync.syncNow();
      expect(await phone.product('a'), isNull);
      expect(await ipad.product('a'), isNull);
    });

    test(
      'a location is still the newer edit whole (only products merge)',
      () async {
        final kit = Location(
          id: 'k',
          name: 'Kitchen',
          createdAt: clock.now,
          updatedAt: clock.now,
        );
        await phone.saveLocation(kit);
        await phoneSync.syncNow();
        await ipadSync.syncNow();

        clock.advance();
        await phone.saveLocation(kit.copyWith(name: 'Galley'));
        clock.advance();
        await ipad.saveLocation(kit.copyWith(type: () => LocationType.place));
        await syncAll();

        final onBoth = [
          (await phone.locations()).single,
          (await ipad.locations()).single,
        ];
        for (final l in onBoth) {
          expect((l.name, l.type), ('Kitchen', LocationType.place));
        }
      },
    );
  });

  group('repository: what iCloud last had', () {
    test('an edit never uploaded meets one from iCloud: the newer wins whole, '
        'as there is nothing to merge from', () async {
      final clock = TestClock();
      final (repo, db) = memoryRepository(clock);
      addTearDown(db.close);
      final mine = testProduct('a', 'Sepia').copyWith(notes: () => 'mine');
      await repo.saveProduct(mine);
      final theirs = testProduct('a', 'Sepia').copyWith(maker: () => 'Boiron');
      await repo.applyRemote(
        type: RecordType.product,
        id: 'a',
        payload: jsonEncode(theirs.toJson()),
        updatedAt: clock.now.add(const Duration(minutes: 1)),
        changeTag: 't1',
      );
      expect(await repo.product('a'), theirs);
      expect(await repo.dirtyRecords(), isEmpty);
    });

    test('this device’s own upload come back while marked for upload (its '
        'reply lost) is taken as is: nothing counted twice', () async {
      final clock = TestClock();
      final (repo, db) = memoryRepository(clock);
      addTearDown(db.close);
      final synced = testProduct('a', 'Sepia', count: 3);
      await repo.applyRemote(
        type: RecordType.product,
        id: 'a',
        payload: jsonEncode(synced.toJson()),
        updatedAt: clock.now,
        changeTag: 't1',
      );
      clock.advance();
      final mine = synced.copyWith(
        places: const [Stock(count: 2)],
        updatedAt: clock.now,
      );
      await repo.saveProduct(mine);
      // The upload landed but its reply never came: the row is still marked,
      // and the next fetch brings back exactly what was sent.
      await repo.applyRemote(
        type: RecordType.product,
        id: 'a',
        payload: (await repo.dirtyRecords()).single.payload,
        updatedAt: clock.now,
        changeTag: 't2',
      );
      expect((await repo.product('a'))!.places.single.count, 2);
      expect(await repo.dirtyRecords(), isEmpty);
    });

    test(
      'saving here keeps what iCloud last had; an upload replaces it',
      () async {
        final cloud = FakeCloud();
        final clock = TestClock();
        final (repo, db) = memoryRepository(clock);
        addTearDown(db.close);
        final engine = SyncEngine(cloud, repo);
        final v1 = testProduct('a', 'Sepia', count: 3);
        await repo.saveProduct(v1);
        await engine.syncNow();
        clock.advance();
        await repo.saveProduct(
          v1.copyWith(places: const [Stock(count: 2)], updatedAt: clock.now),
        );
        // iCloud is told of a third edit made elsewhere: one more.
        clock.advance();
        final elsewhere = v1.copyWith(
          places: const [Stock(count: 4)],
          updatedAt: clock.now,
        );
        await repo.applyRemote(
          type: RecordType.product,
          id: 'a',
          payload: jsonEncode(elsewhere.toJson()),
          updatedAt: clock.now,
          changeTag: cloud.records['Product:a']!.changeTag,
        );
        expect(
          (await repo.product('a'))!.places.single.count,
          3,
          reason: '3, one fewer here, one more there',
        );
        expect(await repo.dirtyRecords(), hasLength(1));
        await engine.syncNow();
        expect(await repo.dirtyRecords(), isEmpty);
      },
    );
  });
}
