import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:aurum/app/providers.dart';
import 'package:aurum/application/backup_service.dart';
import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/backup.dart';
import 'package:aurum/domain/barcode_entry.dart';
import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/name_choices.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/to_buy_item.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

/// Every live record, by kind and id, exactly as stored.
Future<Map<String, String>> _everything(InventoryRepository repo) async => {
  for (final type in RecordType.content)
    for (final (id, payload) in await repo.payloads(type))
      '${type.name}/$id': jsonEncode(payload),
};

Future<void> _fill(
  InventoryRepository repo,
  TestClock clock,
  String tag,
) async {
  final now = clock.now;
  await repo.saveProduct(testProduct('$tag-product', 'Arnica $tag'));
  await repo.saveLocation(
    Location(
      id: '$tag-place',
      name: 'Shelf $tag',
      createdAt: now,
      updatedAt: now,
    ),
  );
  await repo.saveBarcode(
    BarcodeEntry.fromJson({
      'code': '$tag-0001',
      'name': 'Arnica $tag',
      'updatedAt': now.toIso8601String(),
    }),
  );
  await repo.saveProtocol(
    Protocol(
      id: '$tag-protocol',
      conditions: ['Fever $tag'],
      lines: const [ProtocolLine(steps: [])],
      createdAt: now,
      updatedAt: now,
    ),
  );
  await repo.saveGuide(
    Guide.start(
      id: '$tag-guide',
      title: 'Cough $tag',
      newId: () => '$tag-node',
      now: now,
    ),
  );
  await repo.saveToBuy(
    ToBuyItem(
      id: '$tag-buy',
      name: 'Sepia $tag',
      createdAt: now,
      updatedAt: now,
    ),
  );
}

void main() {
  test(
    'backs up every kind of record and the settings worth keeping',
    () async {
      final clock = TestClock();
      final (repo, db) = memoryRepository(clock);
      addTearDown(db.close);
      await _fill(repo, clock, 'a');
      await repo.setSetting(appearanceKey, 'dark');
      await repo.setSetting(protocolsOnKey, 'true');
      await repo.setSetting(nameChoicesKey, '{"arsenicum":"Arsenicum album"}');
      await repo.setSetting(entryDefaultsKey, '{"maker":"Boiron"}');
      // The device's own: never in a backup.
      await repo.setSetting('sync.changeToken', 'abc');
      await repo.setSetting('sharing.member', '{}');
      await repo.setSetting(viewsTipKey, 'seen');
      await repo.setOwnerPro(true);

      final service = BackupService(repo);
      final backup = service.decode(service.encode(await service.current()));

      for (final type in RecordType.content) {
        expect(backup.count(type.name), 1, reason: type.name);
      }
      // Whether the owner has Pro is about this inventory, not the data.
      expect(backup.count(RecordType.plan.name), 0);
      expect(backup.settings, {
        appearanceKey: 'dark',
        protocolsOnKey: 'true',
        nameChoicesKey: '{"arsenicum":"Arsenicum album"}',
        entryDefaultsKey: '{"maker":"Boiron"}',
      });
    },
  );

  test('keeps exactly the settings the app names', () {
    expect(
      backupSettings,
      containsAll([
        appearanceKey,
        protocolsOnKey,
        caseAsListKey,
        entryDefaultsKey,
        nameChoicesKey,
      ]),
    );
    expect(backupSettings, isNot(contains(openLocationsKey)));
    expect(backupSettings, isNot(contains(openConditionsKey)));
    expect(backupSettings, isNot(contains(viewsTipKey)));
    expect(backupSettings.where((k) => k.startsWith('sync.')), isEmpty);
    expect(backupSettings.where((k) => k.startsWith('sharing.')), isEmpty);
  });

  test('restoring replaces everything, exactly as it was', () async {
    final clock = TestClock();
    final (from, fromDb) = memoryRepository(clock);
    addTearDown(fromDb.close);
    await _fill(from, clock, 'a');
    await from.setSetting(appearanceKey, 'dark');
    final saved = BackupService(from);
    final bytes = saved.encode(await saved.current());

    final (to, toDb) = memoryRepository(clock);
    addTearDown(toDb.close);
    await _fill(to, clock, 'b');
    await to.setSetting(appearanceKey, 'light');
    await to.setSetting(protocolsOnKey, 'true');
    await to.setSetting('sync.changeToken', 'keep me');

    final restore = BackupService(to);
    await restore.restore(restore.decode(bytes));

    expect(await _everything(to), await _everything(from));
    expect(await to.setting(appearanceKey), 'dark');
    // Not in the backup: as the backup had it, off.
    expect(await to.setting(protocolsOnKey), isNull);
    // The device's own is left alone.
    expect(await to.setting('sync.changeToken'), 'keep me');
  });

  test(
    'what was there is deleted with tombstones, so every device follows',
    () async {
      final clock = TestClock();
      final (repo, db) = memoryRepository(clock);
      addTearDown(db.close);
      await _fill(repo, clock, 'b');
      await repo.setOwnerPro(true);
      await repo.markUploaded(
        (await repo.dirtyRecords()).firstWhere(
          (r) => r.type == RecordType.plan,
        ),
        'tag',
      );
      final service = BackupService(repo);
      await service.restore(
        Backup(created: clock.now, records: const {}, settings: const {}),
      );
      final dirty = await repo.dirtyRecords();
      expect(dirty, hasLength(RecordType.content.length));
      expect(dirty.every((r) => r.deleted), isTrue);
      // A backup leaves whether the owner has Pro as it is.
      expect(await repo.ownerPro(), isTrue);
    },
  );

  test('is not held back by the free limits', () async {
    final clock = TestClock();
    final (from, fromDb) = memoryRepository(clock);
    addTearDown(fromDb.close);
    final pro = InventoryService(from, isPro: () => true);
    for (var i = 0; i < 25; i++) {
      await pro.addProducts([testProduct('p$i', 'Remedy $i')]);
    }
    final saved = BackupService(from);
    final bytes = saved.encode(await saved.current());

    final (to, toDb) = memoryRepository(clock);
    addTearDown(toDb.close);
    await BackupService(to).restore(BackupService(to).decode(bytes));
    expect(await to.productCount(), 25);
  });

  test('an older backup still restores: format 1 as first written', () async {
    final clock = TestClock();
    final (repo, db) = memoryRepository(clock);
    addTearDown(db.close);
    // Written by hand as format 1 was, and must always be read.
    const json =
        '{"format":1,"created":"2026-12-18T09:00:00.000Z",'
        '"records":{"product":[{"id":"p1","payload":{"id":"p1",'
        '"kind":"single","name":"Sepia","potency":"30C","places":[],'
        '"createdAt":"2026-12-01T00:00:00.000Z",'
        '"updatedAt":"2026-12-01T00:00:00.000Z"}}],'
        '"someLaterKind":[{"id":"x","payload":{}}]},'
        '"settings":{"display.appearance":"dark"}}';
    final zip = ZipEncoder().encode(
      Archive()..add(ArchiveFile.bytes(backupDataFile, utf8.encode(json))),
    );
    final service = BackupService(repo);
    final backup = service.decode(zip);
    expect(backup.created, DateTime.utc(2026, 12, 18, 9));
    await service.restore(backup);
    expect((await repo.products()).single.name, 'Sepia');
    expect(await repo.setting(appearanceKey), 'dark');
  });

  test('refuses what is not a backup, and one from a later version', () {
    final service = BackupService(memoryRepository(TestClock()).$1);
    expect(
      () => service.decode(utf8.encode('Name\nSepia\n')),
      throwsA(isA<BackupUnreadable>()),
    );
    final later = ZipEncoder().encode(
      Archive()..add(
        ArchiveFile.bytes(
          backupDataFile,
          utf8.encode('{"format":99,"created":"2027-01-01","records":{}}'),
        ),
      ),
    );
    expect(() => service.decode(later), throwsA(isA<BackupTooNew>()));
  });
}
