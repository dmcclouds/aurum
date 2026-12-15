import 'package:aurum/application/sharing.dart';
import 'package:aurum/application/sync_engine.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

/// One iPhone: its own database, its own iCloud account, one shared iCloud.
class _Device {
  factory _Device(FakeICloud world, String account, TestClock clock) {
    final cloud = FakeCloud(world: world, accountId: account);
    final (repo, _) = memoryRepository(clock);
    return _Device._(cloud, repo, SyncEngine(cloud, repo, sharing: cloud));
  }

  _Device._(this.cloud, this.repo, this.sync);

  final FakeCloud cloud;
  final InventoryRepository repo;
  final SyncEngine sync;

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
    owner.cloud.invite(member.cloud, SharePermission.readWrite);
    await member.sync.join(await member.accepted(), bringMine: false);

    member.cloud.accountId = 'other';
    await member.sync.syncNow();

    expect(await member.sync.membership(), isNull);
    expect(world.zones['other']?.records ?? const {}, isEmpty);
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
}
