import 'package:aurum/application/backup_service.dart';
import 'package:aurum/application/inventory_service.dart';
import 'package:aurum/application/sharing.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/inventory_rules.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

/// One iPhone: its own database, its own iCloud account, one shared iCloud.
class _Device {
  _Device(FakeICloud world, String account, TestClock clock)
    : cloud = FakeCloud(world: world, accountId: account),
      repo = memoryRepository(clock).$1 {
    sync = SyncEngine(cloud, repo, sharing: cloud, ownPro: () => pro);
  }

  final FakeCloud cloud;
  final InventoryRepository repo;
  late final SyncEngine sync;

  /// Whether this user bought Pro; null while this device does not know
  /// yet (a new install before the store answers).
  bool? pro = false;

  Future<List<String>> names() async =>
      [for (final p in await repo.products()) p.name]..sort();

  Future<AcceptedShare> accepted() async => (await sync.takeAcceptedShare())!;
}

void main() {
  late FakeICloud world;
  late TestClock clock;
  late _Device owner;
  late _Device member;

  setUp(() async {
    world = FakeICloud();
    clock = TestClock(DateTime(2026, 3, 1, 9));
    owner = _Device(world, 'alex', clock);
    member = _Device(world, 'sam', clock);
    await owner.repo.saveProduct(testProduct('a', 'Arnica montana'));
    await owner.sync.syncNow();
    await member.repo.saveProduct(testProduct('s', 'Sepia'));
    await member.sync.syncNow();
  });

  test("joining shows the owner's inventory; leaving brings the member's "
      'own back, untouched', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    expect(await member.names(), ['Arnica montana']);
    expect((await member.sync.membership())?.ownerName, 'alex');
    // The member's own inventory is still in their iCloud.
    expect(world.zones['sam']!.records.keys, contains('Product:s'));

    await member.sync.leave();
    expect(await member.sync.membership(), isNull);
    expect(await member.names(), ['Sepia']);
    // The owner's inventory is untouched, and the member is no longer in it.
    expect(await owner.names(), ['Arnica montana']);
    expect(world.shares['alex'], isEmpty);
  });

  test('joining with "add mine" puts the member\'s products in the shared '
      'inventory', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: true);
    expect(await member.names(), ['Arnica montana', 'Sepia']);

    await owner.sync.syncNow();
    expect(await owner.names(), ['Arnica montana', 'Sepia']);
  });

  test("the owner's Pro reaches the people they share with, and so does "
      "losing it; a member's own never goes into the owner's", () async {
    owner.pro = true;
    await owner.sync.syncNow();
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    member.pro = true;
    await member.sync.syncNow();
    // The member's own inventory says the member has Pro.
    expect(world.zones['sam']!.records.keys, contains('Plan:owner'));
    await member.sync.join(await member.accepted(), bringMine: true);
    expect(await member.repo.ownerPro(), isTrue);

    owner.pro = false;
    await owner.sync.syncNow();
    member.pro = true;
    await member.sync.syncNow();
    // Joining carried the member's products, not their Pro, and their
    // devices never write it into the owner's inventory.
    expect(await member.repo.ownerPro(), isFalse);
    expect(await member.names(), ['Arnica montana', 'Sepia']);
    await owner.sync.syncNow();
    expect(await owner.repo.ownerPro(), isFalse);

    // Back in their own inventory, their own Pro again.
    await member.sync.leave();
    expect(await member.repo.ownerPro(), isTrue);
  });

  test("a new install of the owner's, before the store answers, never "
      "tells the people they share with that the owner has no Pro", () async {
    owner.pro = true;
    await owner.sync.syncNow();
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);
    expect(await member.repo.ownerPro(), isTrue);

    // The owner's iPad: same iCloud account, Pro not known yet.
    final iPad = _Device(world, 'alex', clock)..pro = null;
    await iPad.sync.syncNow();
    expect(await iPad.repo.ownerPro(), isTrue);
    await member.sync.syncNow();
    expect(await member.repo.ownerPro(), isTrue);

    // Once its store answers, it says what it knows.
    iPad.pro = true;
    await iPad.sync.syncNow();
    await member.sync.syncNow();
    expect(await member.repo.ownerPro(), isTrue);
  });

  test('iCloud refusing the Pro record (its type not set up yet) never '
      'fails a sync: everything else still goes up', () async {
    owner.cloud.refusedTypes.add('Plan');
    owner.pro = true;
    await owner.repo.saveProduct(testProduct('b', 'Bryonia alba'));
    await owner.sync.syncNow();
    expect(owner.sync.state, isA<SyncIdle>());
    expect(world.zones['alex']!.records.keys, contains('Product:b'));
    // Kept, and sent once iCloud takes it.
    owner.cloud.refusedTypes.clear();
    await owner.sync.syncNow();
    expect(world.zones['alex']!.records.keys, contains('Plan:owner'));
  });

  test('with Can make changes, edits go both ways', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    await member.repo.saveProduct(testProduct('b', 'Belladonna'));
    await member.sync.syncNow();
    await owner.sync.syncNow();
    expect(await owner.names(), ['Arnica montana', 'Belladonna']);

    await owner.repo.deleteProducts(['a']);
    await owner.sync.syncNow();
    await member.sync.syncNow();
    expect(await member.names(), ['Belladonna']);
  });

  test(
    'View only: every write is refused, and owner changes still arrive',
    () async {
      owner.cloud.invite(member.cloud, SharePermission.readOnly);
      await member.sync.join(await member.accepted(), bringMine: true);
      // "Add mine" does not apply to View only.
      expect(await member.names(), ['Arnica montana']);
      expect(member.repo.viewOnly, isTrue);

      expect(
        () => member.repo.saveProduct(testProduct('x', 'Sulphur')),
        throwsA(isA<ViewOnlyException>()),
      );
      expect(
        () => member.repo.deleteProducts(['a']),
        throwsA(isA<ViewOnlyException>()),
      );

      await owner.repo.saveProduct(testProduct('b', 'Belladonna'));
      await owner.sync.syncNow();
      await member.sync.syncNow();
      expect(await member.names(), ['Arnica montana', 'Belladonna']);
      expect(member.sync.state, isA<SyncIdle>());
    },
  );

  test('made View only with edits not yet uploaded: the owner\'s version '
      'comes back', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);
    // An edit that has not reached iCloud yet.
    member.cloud.failSaves = true;
    await member.repo.saveProduct(testProduct('b', 'Belladonna'));
    await member.repo.deleteProducts(['a']);
    await member.sync.syncNow();
    member.cloud.failSaves = false;

    owner.cloud.setPermission(member.cloud, SharePermission.readOnly);
    await member.sync.syncNow();

    expect(await member.names(), ['Arnica montana']);
    expect((await member.sync.membership())!.viewOnly, isTrue);
    expect(member.repo.viewOnly, isTrue);
    expect(await member.repo.dirtyRecords(), isEmpty);
  });

  test("when the owner stops sharing, the member's own inventory comes back "
      'and Settings can say why', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    owner.cloud.stopSharing();
    await member.sync.syncNow();

    expect(await member.sync.membership(), isNull);
    expect(await member.names(), ['Sepia']);
    expect(await member.repo.setting(shareEndedKey), 'true');
    expect(await owner.names(), ['Arnica montana']);
  });

  test("joining is refused, changing nothing, while the member's own "
      'inventory cannot be saved to iCloud', () async {
    await member.repo.saveProduct(testProduct('t', 'Thuja'));
    member.cloud.failSaves = true;
    owner.cloud.invite(member.cloud, SharePermission.readWrite);

    await expectLater(
      member.sync.join(await member.accepted(), bringMine: false),
      throwsA(isA<JoinRefused>()),
    );
    expect(await member.sync.membership(), isNull);
    expect(await member.names(), ['Sepia', 'Thuja']);
  });

  test('joining a second shared inventory is refused until leaving the '
      'first', () async {
    final third = _Device(world, 'kim', clock);
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    third.cloud.invite(member.cloud, SharePermission.readWrite);
    await expectLater(
      member.sync.join(await member.accepted(), bringMine: false),
      throwsA(isA<JoinRefused>()),
    );
    expect((await member.sync.membership())!.ownerName, 'alex');
  });

  test("signing into another iCloud account leaves the shared inventory "
      "without uploading the owner's data to it", () async {
    owner.pro = true;
    await owner.sync.syncNow();
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    member.cloud.accountId = 'other';
    await member.sync.syncNow();

    expect(await member.sync.membership(), isNull);
    // Only the new account's own Pro record: it has not bought Pro, though
    // the owner whose inventory this device showed has.
    final records = world.zones['other']?.records ?? const {};
    expect(records.keys, ['Plan:owner']);
    expect(records['Plan:owner']!.fields['data'], '{"pro":false}');
  });

  test("the owner's status counts the people it is shared with", () async {
    expect(await owner.sync.shareStatus(), isA<OwnerShareStatus>());
    owner.cloud.invite(member.cloud, SharePermission.readOnly);
    final status = await owner.sync.shareStatus();
    expect((status! as OwnerShareStatus).people, 1);
  });

  test('a stored membership this version cannot read means the own '
      'inventory', () {
    expect(Membership.decode(null), isNull);
    expect(Membership.decode('not json'), isNull);
    expect(Membership.decode('{"ownerName":"a","permission":"admin"}'), isNull);
    final m = Membership.decode(
      '{"ownerName":"a","permission":"readOnly","ownerDisplayName":"Alex"}',
    )!;
    expect((m.ownerName, m.viewOnly, m.ownerDisplayName), ('a', true, 'Alex'));
  });

  test("a member can never restore a backup or delete everything: that "
      "would delete the owner's records, so both are refused from what is "
      'stored, whatever a screen has loaded', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);
    final backups = BackupService(member.repo);
    final backup = await backups.current();
    await expectLater(
      backups.restore(backup),
      throwsA(isA<OwnInventoryOnly>()),
    );
    await expectLater(
      InventoryService(member.repo, isPro: () => true).deleteAllData(),
      throwsA(isA<OwnInventoryOnly>()),
    );
    await member.sync.syncNow();
    await owner.sync.syncNow();
    expect(await owner.names(), ['Arnica montana']);
    expect(await member.names(), ['Arnica montana']);
  });

  test("an edit saved after a sync keeps the other person's change: only "
      'what the edit changed is applied, and counts combine', () async {
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);
    final service = InventoryService(member.repo, isPro: () => true);
    // Sam opens Arnica's form…
    final opened = (await member.repo.product('a'))!;
    // …while Alex adds a bottle and a note, and it syncs to Sam.
    clock.advance();
    final alexs = (await owner.repo.product('a'))!;
    await owner.repo.saveProduct(
      withPlaces(alexs.copyWith(notes: () => 'From Alex', updatedAt: clock()), [
        Stock(count: alexs.quantity + 1),
      ], clock()),
    );
    await owner.sync.syncNow();
    await member.sync.syncNow();
    // Sam saves the form, having changed only the brand.
    clock.advance();
    await service.updateProduct(
      opened.copyWith(maker: () => 'Boiron'),
      openedAs: opened,
    );
    final saved = (await member.repo.product('a'))!;
    expect(saved.maker, 'Boiron');
    expect(saved.notes, 'From Alex');
    expect(saved.quantity, opened.quantity + 1);
  });
}
