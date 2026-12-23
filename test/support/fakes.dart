import 'dart:async';

import 'package:aurum/application/sharing.dart';
import 'package:aurum/data/database.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:aurum/domain/potency.dart';
import 'package:aurum/domain/product.dart';
import 'package:aurum/infrastructure/purchases.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:veralume_domain/domain/sync/sync_transport.dart';

/// Each test opens its own in-memory database, so several AurumDatabase
/// instances existing at once is intended here, not the shared-file race
/// Drift's warning is about.
AurumDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AurumDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

/// A clock tests can move forward by hand.
class TestClock {
  TestClock([DateTime? start]) : now = start ?? DateTime.utc(2026, 3, 1, 9);
  DateTime now;
  DateTime call() => now;
  void advance([Duration by = const Duration(minutes: 1)]) => now = now.add(by);
}

Product testProduct(
  String id,
  String name, {
  String? potency,
  String? locationId,
  int? slot,
  int count = 1,
  String? barcode,
  DateTime? at,
}) {
  final time = at ?? DateTime.utc(2026, 1, 1);
  return Product(
    id: id,
    kind: ProductKind.single,
    name: name,
    potency: potency == null ? null : Potency.tryParse(potency),
    places: count < 1
        ? const []
        : [Stock(locationId: locationId, slot: slot, count: count)],
    barcode: barcode,
    createdAt: time,
    updatedAt: time,
  );
}

class FakePurchases implements PurchaseService {
  FakePurchases({this.isPro = false, this.settled = true});

  @override
  bool isPro;

  @override
  bool settled;

  /// A purchase from another device that [findPurchase] finds.
  bool purchasedElsewhere = false;
  int findCalls = 0;

  @override
  Future<void> findPurchase() async {
    findCalls++;
    settled = true;
    if (purchasedElsewhere && !isPro) {
      isPro = true;
      _changes.add(true);
    }
  }

  final _changes = StreamController<bool>.broadcast();
  bool failNext = false;

  @override
  Stream<bool> get proChanges => _changes.stream;

  @override
  Future<String?> priceLabel() async => r'$9.99';

  @override
  Future<void> buyPro() async {
    if (failNext) throw const PurchaseUnavailable('Store unavailable');
    isPro = true;
    _changes.add(true);
  }

  @override
  Future<bool> restore() async => isPro;

  @override
  Future<String?> customerId() async => r'$RCAnonymousID:test-customer';

  @override
  Future<void> dispose() => _changes.close();
}

/// One account's iCloud zone: records with real change-tag semantics.
class FakeZone {
  final records = <String, SyncRecord>{};
  final log = <(int, String, bool)>[]; // (sequence, name, deleted)
  var seq = 0;
}

/// iCloud itself, shared by every device in a test: each account's zone,
/// and who each owner shares theirs with.
class FakeICloud {
  final zones = <String, FakeZone>{};

  /// Owner account -> member account -> permission.
  final shares = <String, Map<String, SharePermission>>{};
}

/// One device's view of iCloud: a zone with real change-tag semantics (a
/// save whose tag is stale conflicts, as CloudKit's does), and sharing.
/// Devices built on the same [FakeICloud] see each other's changes.
class FakeCloud implements SyncTransport, SharingPlatform {
  FakeCloud({FakeICloud? world, this.accountId = 'account-1'})
    : world = world ?? FakeICloud();

  final FakeICloud world;
  CloudKitAccountStatus status = CloudKitAccountStatus.available;
  String accountId;
  bool failSaves = false;
  bool expireTokens = false;

  /// Record types iCloud refuses, as Production does for a type whose
  /// schema was never deployed.
  final refusedTypes = <String>{};

  /// The owner whose shared zone sync reaches, or null for this account's.
  String? target;
  AcceptedShare? _accepted;
  int presented = 0;
  // Lives as long as the test's device.
  // ignore: close_sinks
  final _events = StreamController<SharingEvent>.broadcast();

  FakeZone get _zone =>
      world.zones.putIfAbsent(target ?? accountId, FakeZone.new);

  /// The records in the zone this device currently syncs.
  Map<String, SyncRecord> get records => _zone.records;

  SharePermission? get _permission =>
      target == null ? null : world.shares[target]?[accountId];

  bool get _gone => target != null && _permission == null;

  @override
  Future<CloudKitAccountStatus> accountStatus() async => status;

  @override
  Future<String?> fetchStableAccountId() async => accountId;

  @override
  Future<List<SyncSaveOutcome>> saveRecords(
    String zoneName,
    List<SyncRecord> incoming,
  ) async => [for (final record in incoming) _save(record)];

  SyncSaveOutcome _save(SyncRecord record) {
    if (failSaves) return SyncSaveFailed(record.recordName, 'offline');
    if (refusedTypes.contains(record.recordType)) {
      return SyncSaveFailed(record.recordName, 'Cannot create new type');
    }
    if (_gone || _permission == SharePermission.readOnly) {
      return SyncSaveFailed(record.recordName, 'permission failure');
    }
    final zone = _zone;
    final current = zone.records[record.recordName];
    if (current != null && current.changeTag != record.changeTag) {
      return SyncSaveConflicted(record.recordName, current);
    }
    final saved = SyncRecord(
      recordName: record.recordName,
      recordType: record.recordType,
      fields: record.fields,
      changeTag: 'tag${++zone.seq}',
    );
    zone.records[record.recordName] = saved;
    zone.log.add((zone.seq, record.recordName, false));
    return SyncSaveSucceeded(record.recordName, saved);
  }

  @override
  Future<List<SyncDeleteOutcome>> deleteRecords(
    String zoneName,
    List<String> names,
  ) async => [for (final name in names) _delete(name)];

  SyncDeleteOutcome _delete(String name) {
    // Offline fails deletions too.
    if (failSaves) return SyncDeleteFailed(name, 'offline');
    if (_gone || _permission == SharePermission.readOnly) {
      return SyncDeleteFailed(name, 'permission failure');
    }
    final zone = _zone;
    zone.records.remove(name);
    zone.log.add((++zone.seq, name, true));
    return SyncDeleteSucceeded(name);
  }

  @override
  Future<SyncFetchResult> fetchChanges(
    String zoneName, {
    String? changeToken,
  }) async {
    if (_gone) throw const ShareGoneException();
    if (expireTokens && changeToken != null) {
      throw StateError('CKError: Change Token Expired');
    }
    final zone = _zone;
    final since = int.tryParse(changeToken ?? '') ?? 0;
    final changed = <String>{};
    final deleted = <String>{};
    for (final (seq, name, isDelete) in zone.log) {
      if (seq <= since) continue;
      if (isDelete) {
        changed.remove(name);
        deleted.add(name);
      } else {
        deleted.remove(name);
        changed.add(name);
      }
    }
    return SyncFetchResult(
      changedRecords: [for (final name in changed) ?zone.records[name]],
      deletedRecordNames: deleted.toList(),
      changeToken: '${zone.seq}',
      hasMore: false,
    );
  }

  // -------------------------------------------------------------- sharing

  @override
  Stream<SharingEvent> get events => _events.stream;

  @override
  Future<void> setTarget(String? ownerName) async => target = ownerName;

  @override
  Future<ShareStatus> shareStatus(String zoneName) async {
    if (target == null) {
      return OwnerShareStatus(world.shares[accountId]?.length ?? 0);
    }
    final permission = _permission;
    if (permission == null) throw const ShareGoneException();
    return MemberShareStatus(permission, 'Alex');
  }

  @override
  Future<void> present(String zoneName, String title) async => presented++;

  @override
  Future<void> leave(String zoneName) async =>
      world.shares[target]?.remove(accountId);

  @override
  Future<AcceptedShare?> takeAccepted() async {
    final accepted = _accepted;
    _accepted = null;
    return accepted;
  }

  /// The owner (this device's account) invites [member], who accepts: as
  /// tapping the invitation on their iPhone would.
  void invite(FakeCloud member, SharePermission permission) {
    world.shares.putIfAbsent(accountId, () => {})[member.accountId] =
        permission;
    member._accepted = AcceptedShare(
      zoneName: 'AurumZone',
      ownerName: accountId,
      permission: permission,
      ownerDisplayName: 'Alex',
    );
    member._events.add(SharingEvent.accepted);
  }

  /// The owner changes [member]'s permission on Apple's sharing screen.
  void setPermission(FakeCloud member, SharePermission permission) =>
      world.shares[accountId]![member.accountId] = permission;

  /// The owner stops sharing.
  void stopSharing() => world.shares.remove(accountId);
}

/// A repository on its own in-memory database.
(InventoryRepository, AurumDatabase) memoryRepository(TestClock clock) {
  final db = memoryDatabase();
  return (InventoryRepository(db, clock: clock.call), db);
}

/// Where a product kept in one place is, for tests of one place. Fails if
/// it is in more than one, so a test cannot read past a second place.
extension SinglePlace on Product {
  String? get locationId => places.isEmpty ? null : places.single.locationId;
  int? get slot => places.isEmpty ? null : places.single.slot;
}
