import 'dart:async';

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
  StockLevel? level,
  String? locationId,
  int? slot,
  String? barcode,
  DateTime? at,
}) {
  final time = at ?? DateTime.utc(2026, 1, 1);
  return Product(
    id: id,
    kind: ProductKind.single,
    name: name,
    potency: potency == null ? null : Potency.tryParse(potency),
    level: level,
    locationId: locationId,
    slot: slot,
    barcode: barcode,
    createdAt: time,
    updatedAt: time,
  );
}

class FakePurchases implements PurchaseService {
  FakePurchases({this.isPro = false});

  @override
  bool isPro;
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

/// An in-memory iCloud zone with real change-tag semantics: a save whose
/// tag is stale conflicts, as CloudKit's does.
class FakeCloud implements SyncTransport {
  final records = <String, SyncRecord>{};
  final _log = <(int, String, bool)>[]; // (sequence, name, deleted)
  var _seq = 0;
  CloudKitAccountStatus status = CloudKitAccountStatus.available;
  String accountId = 'account-1';
  bool failSaves = false;
  bool expireTokens = false;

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
    final current = records[record.recordName];
    if (current != null && current.changeTag != record.changeTag) {
      return SyncSaveConflicted(record.recordName, current);
    }
    final saved = SyncRecord(
      recordName: record.recordName,
      recordType: record.recordType,
      fields: record.fields,
      changeTag: 'tag${++_seq}',
    );
    records[record.recordName] = saved;
    _log.add((_seq, record.recordName, false));
    return SyncSaveSucceeded(record.recordName, saved);
  }

  @override
  Future<List<SyncDeleteOutcome>> deleteRecords(
    String zoneName,
    List<String> names,
  ) async => [for (final name in names) _delete(name)];

  SyncDeleteOutcome _delete(String name) {
    records.remove(name);
    _log.add((++_seq, name, true));
    return SyncDeleteSucceeded(name);
  }

  @override
  Future<SyncFetchResult> fetchChanges(
    String zoneName, {
    String? changeToken,
  }) async {
    if (expireTokens && changeToken != null) {
      throw StateError('CKError: Change Token Expired');
    }
    final since = int.tryParse(changeToken ?? '') ?? 0;
    final changed = <String>{};
    final deleted = <String>{};
    for (final (seq, name, isDelete) in _log) {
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
      changedRecords: [for (final name in changed) ?records[name]],
      deletedRecordNames: deleted.toList(),
      changeToken: '$_seq',
      hasMore: false,
    );
  }
}

/// A repository on its own in-memory database.
(InventoryRepository, AurumDatabase) memoryRepository(TestClock clock) {
  final db = memoryDatabase();
  return (InventoryRepository(db, clock: clock.call), db);
}
