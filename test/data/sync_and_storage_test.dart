import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/location.dart';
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
            price: () => 7.5,
          );
      await repo.saveProduct(product);
      expect(await repo.product('p1'), product);
    });

    test('deleted products stop counting toward the limit at once', () async {
      final (repo, db) = memoryRepository(TestClock());
      addTearDown(db.close);
      await repo.saveProducts([
        testProduct('a', 'Sepia', level: StockLevel.empty),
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
      await service.setLevel(p, StockLevel.low);
      final updated = (await repo.product('3'))!;
      expect(updated.level, StockLevel.low);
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

    test('receiving an order restocks and moves the product', () async {
      final p = testProduct(
        'a',
        'Sepia',
        level: StockLevel.empty,
      ).copyWith(reorder: ReorderState.ordered);
      await repo.saveProduct(p);
      await service.receive([p], locationId: 'shelf');
      final after = (await repo.product('a'))!;
      // A new one replaces the empty one; nobody has said how full it is.
      expect(after.level, null);
      expect(after.reorder, ReorderState.none);
      expect(after.locationId, 'shelf');
    });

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
      expect(after.locationId, home.id);
      expect(after.slot, isNull);
      final locations = LocationTree(await repo.locations());
      expect(locations[inner.id]!.parentId, home.id);
      expect(locations[caseB.id], isNull);
    });

    test('a template fills only the empty slots of a case', () async {
      pro = true;
      final caseA = await service.createLocation(name: 'Case A', slotCount: 5);
      await service.addProducts([
        testProduct(
          '1',
          'Arnica montana',
          potency: '30C',
          locationId: caseA.id,
          slot: 1,
        ),
        testProduct(
          '2',
          'Belladonna',
          potency: '30C',
          locationId: caseA.id,
          slot: 2,
        ),
      ]);
      final template = await service.saveCaseAsTemplate(caseA, 'Travel');
      final caseB = await service.createLocation(name: 'Case B', slotCount: 5);
      await repo.saveProduct(
        testProduct('x', 'Sepia', locationId: caseB.id, slot: 2),
      );
      final outcome = await service.fillCaseFromTemplate(template, caseB);
      final added = (outcome as Added).products;
      expect(added.single.slot, 1);
      expect(added.single.name, 'Arnica montana');
    });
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
}
