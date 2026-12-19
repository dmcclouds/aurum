import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../domain/barcode_entry.dart';
import '../domain/guide.dart';
import '../domain/location.dart';
import '../domain/product.dart';
import '../domain/product_merge.dart';
import '../domain/protocol.dart';
import '../domain/to_buy_item.dart';
import 'database.dart';

/// The kinds of synced record. [cloudName] is the record type in iCloud and
/// must never change once shipped.
enum RecordType {
  product('Product'),
  location('Location'),
  barcode('Barcode'),
  protocol('Protocol'),
  toBuy('ToBuyItem'),
  guide('Guide'),

  /// Whether the inventory's owner has Pro: one record, [planId], written
  /// by the owner's devices only, so the people they share it with follow
  /// the owner's limits. Not the user's data: never backed up, carried
  /// into a shared inventory or counted.
  plan('Plan');

  const RecordType(this.cloudName);

  final String cloudName;

  /// The user's own data: everything but [plan].
  static const content = [product, location, barcode, protocol, toBuy, guide];

  static RecordType? fromCloudName(String name) {
    for (final type in values) {
      if (type.cloudName == name) return type;
    }
    return null;
  }
}

/// The one [RecordType.plan] record's id.
const planId = 'owner';

/// A write refused because this device shows a shared inventory as View
/// only. The screens hide editing for view-only members; this is the last
/// line, so nothing missed there can change the owner's data.
class ViewOnlyException implements Exception {
  const ViewOnlyException();

  @override
  String toString() => 'View only';
}

/// One row as the sync engine sees it.
class StoredRecord {
  StoredRecord({
    required this.type,
    required this.id,
    required this.payload,
    required this.updatedAt,
    required this.deleted,
    required this.dirty,
    this.changeTag,
  });

  factory StoredRecord._fromRow(RecordRow row) => StoredRecord(
    type: RecordType.values.byName(row.recordType),
    id: row.id,
    payload: row.payload,
    updatedAt: row.updatedAt,
    deleted: row.deleted,
    dirty: row.dirty,
    changeTag: row.changeTag,
  );

  final RecordType type;
  final String id;
  final String payload;
  final DateTime updatedAt;
  final bool deleted;
  final bool dirty;
  final String? changeTag;
}

/// Reads and writes every entity. All writes mark the row for upload; the
/// sync engine is the only caller of the methods below "Sync support".
class InventoryRepository {
  InventoryRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AurumDatabase _db;
  final DateTime Function() _clock;

  /// True while this device shows a shared inventory as View only. Every
  /// user write then throws [ViewOnlyException]; the sync engine's own
  /// writes (applying iCloud's records) are unaffected. Set by the sync
  /// engine.
  bool viewOnly = false;

  DateTime now() => _clock();

  // ---------------------------------------------------------------- reads

  Stream<List<Product>> watchProducts() =>
      _watch(RecordType.product, Product.fromJson);
  Stream<List<Location>> watchLocations() =>
      _watch(RecordType.location, Location.fromJson);
  Stream<List<BarcodeEntry>> watchBarcodes() =>
      _watch(RecordType.barcode, BarcodeEntry.fromJson);

  Future<List<Product>> products() =>
      _all(RecordType.product, Product.fromJson);
  Future<List<Location>> locations() =>
      _all(RecordType.location, Location.fromJson);
  Future<List<BarcodeEntry>> barcodes() =>
      _all(RecordType.barcode, BarcodeEntry.fromJson);

  Stream<List<Protocol>> watchProtocols() =>
      _watch(RecordType.protocol, Protocol.fromJson);
  Future<List<Protocol>> protocols() =>
      _all(RecordType.protocol, Protocol.fromJson);
  Future<Protocol?> protocol(String id) =>
      _one(RecordType.protocol, id, Protocol.fromJson);

  Stream<List<Guide>> watchGuides() => _watch(RecordType.guide, Guide.fromJson);
  Future<List<Guide>> guides() => _all(RecordType.guide, Guide.fromJson);
  Future<Guide?> guide(String id) => _one(RecordType.guide, id, Guide.fromJson);

  Stream<List<ToBuyItem>> watchToBuy() =>
      _watch(RecordType.toBuy, ToBuyItem.fromJson);
  Future<List<ToBuyItem>> toBuyItems() =>
      _all(RecordType.toBuy, ToBuyItem.fromJson);

  Future<Product?> product(String id) =>
      _one(RecordType.product, id, Product.fromJson);
  Future<BarcodeEntry?> barcode(String code) =>
      _one(RecordType.barcode, code, BarcodeEntry.fromJson);

  /// Products that count toward the free limit: every one not deleted,
  /// empty ones included.
  Future<int> productCount() => _count(RecordType.product);

  /// Protocols that count toward the free limit.
  Future<int> protocolCount() => _count(RecordType.protocol);

  /// Guides that count toward the free limit.
  Future<int> guideCount() => _count(RecordType.guide);

  Future<int> _count(RecordType type) async {
    final count = _db.records.id.count();
    final query = _db.selectOnly(_db.records)
      ..addColumns([count])
      ..where(
        _db.records.recordType.equals(type.name) &
            _db.records.deleted.equals(false),
      );
    return (await query.getSingle()).read(count) ?? 0;
  }

  // --------------------------------------------------------------- writes

  Future<void> saveProduct(Product product) =>
      _put(RecordType.product, product.id, product.toJson());
  Future<void> saveProducts(Iterable<Product> products) =>
      _db.transaction(() async {
        for (final product in products) {
          await saveProduct(product);
        }
      });
  Future<void> deleteProducts(Iterable<String> ids) =>
      _db.transaction(() async {
        for (final id in ids) {
          await _delete(RecordType.product, id);
        }
      });

  /// Deletes every record of [types], each with a tombstone so iCloud and
  /// the other devices delete it too. One transaction: all or nothing.
  Future<int> deleteAllOf(Iterable<RecordType> types) =>
      _db.transaction(() async {
        var count = 0;
        for (final type in types) {
          for (final row in await _liveQuery(type).get()) {
            await _delete(type, row.id);
            count++;
          }
        }
        return count;
      });

  Future<void> saveLocation(Location location) =>
      _put(RecordType.location, location.id, location.toJson());
  Future<void> deleteLocation(String id) => _delete(RecordType.location, id);

  Future<void> saveProtocol(Protocol protocol) =>
      _put(RecordType.protocol, protocol.id, protocol.toJson());
  Future<void> deleteProtocol(String id) => _delete(RecordType.protocol, id);

  Future<void> saveGuide(Guide guide) =>
      _put(RecordType.guide, guide.id, guide.toJson());
  Future<void> deleteGuide(String id) => _delete(RecordType.guide, id);

  Future<void> saveToBuy(ToBuyItem item) =>
      _put(RecordType.toBuy, item.id, item.toJson());
  Future<void> deleteToBuy(String id) => _delete(RecordType.toBuy, id);

  Future<void> saveBarcode(BarcodeEntry entry) =>
      _put(RecordType.barcode, entry.code, entry.toJson());
  Future<void> deleteBarcode(String code) => _delete(RecordType.barcode, code);

  /// Every live record of [type] as stored: (id, saved form), for a
  /// backup.
  Future<List<(String, Map<String, Object?>)>> payloads(RecordType type) async {
    final rows = await _liveQuery(type).get();
    return [
      for (final row in rows)
        if (jsonDecode(row.payload) case final Map<String, Object?> json)
          (row.id, json),
    ];
  }

  /// Replaces every record with [records] (a backup's): each one there now
  /// deleted with a tombstone, so iCloud and the other devices follow, and
  /// each restored one saved as stored. One transaction: all or nothing.
  Future<void> replaceAll(
    Map<RecordType, List<(String, Map<String, Object?>)>> records,
  ) => _db.transaction(() async {
    await deleteAllOf(RecordType.content);
    for (final MapEntry(key: type, value: rows) in records.entries) {
      for (final (id, payload) in rows) {
        await _put(type, id, payload);
      }
    }
  });

  /// Runs [action] as one transaction, so a multi-step change (moving a
  /// place's contents, then deleting it) is never half applied.
  Future<T> transaction<T>(Future<T> Function() action) =>
      _db.transaction(action);

  /// Fires after any change to synced records, local or from iCloud.
  Stream<void> get changes =>
      _db.tableUpdates(TableUpdateQuery.onTable(_db.records)).map((_) {});

  // ----------------------------------------------------------------- plan

  /// Whether the owner of the inventory held here has Pro, as their
  /// devices last wrote it; null when none has (yet, or an older version).
  Future<bool?> ownerPro() async =>
      _planPro(await _liveQuery(RecordType.plan).get());

  Stream<bool?> watchOwnerPro() =>
      _liveQuery(RecordType.plan).watch().map(_planPro);

  static bool? _planPro(List<RecordRow> rows) {
    final row = rows.firstWhereOrNull((r) => r.id == planId);
    if (row == null) return null;
    try {
      final pro = (jsonDecode(row.payload) as Map)['pro'];
      return pro is bool ? pro : null;
    } on Object {
      return null;
    }
  }

  /// Records whether the user, as owner of this inventory, has Pro. Only
  /// written when it changes, so syncing uploads nothing new otherwise.
  Future<void> setOwnerPro(bool pro) async {
    if (await ownerPro() == pro) return;
    await _put(RecordType.plan, planId, {'pro': pro});
  }

  // ------------------------------------------------------------- settings

  Future<String?> setting(String key) async {
    final row = await (_db.select(
      _db.settings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await (_db.delete(_db.settings)..where((s) => s.key.equals(key))).go();
    } else {
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(SettingRow(key: key, value: value));
    }
  }

  Stream<String?> watchSetting(String key) =>
      (_db.select(_db.settings)..where((s) => s.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  // --------------------------------------------------------- sync support

  /// Rows of a type this version still keeps. Case templates and saved
  /// views were dropped; any left on a device are ignored.
  Expression<bool> get _knownType =>
      _db.records.recordType.isIn([for (final t in RecordType.values) t.name]);

  Future<List<StoredRecord>> dirtyRecords() async {
    final rows = await (_db.select(
      _db.records,
    )..where((r) => r.dirty.equals(true) & _knownType)).get();
    return rows.map(StoredRecord._fromRow).toList();
  }

  Future<StoredRecord?> stored(RecordType type, String id) async {
    final row = await _row(type, id);
    return row == null ? null : StoredRecord._fromRow(row);
  }

  /// Records a successful upload of [sent]: stores iCloud's new change tag
  /// and clears the dirty mark, unless the row changed again while the
  /// upload was in flight, in which case it stays dirty for the next pass.
  Future<void> markUploaded(StoredRecord sent, String? changeTag) =>
      _db.transaction(() async {
        final row = await _row(sent.type, sent.id);
        if (row == null) return;
        final unchanged =
            row.payload == sent.payload && row.deleted == sent.deleted;
        if (unchanged && row.deleted) {
          await _deleteRow(sent.type, sent.id);
          return;
        }
        await (_db.update(_db.records)..where(
              (r) => r.recordType.equals(sent.type.name) & r.id.equals(sent.id),
            ))
            .write(
              RecordsCompanion(
                changeTag: Value(changeTag),
                dirty: unchanged ? const Value(false) : const Value.absent(),
                // iCloud now has what was sent, even if the row has
                // changed again since.
                basePayload: sent.deleted
                    ? const Value.absent()
                    : Value(sent.payload),
              ),
            );
      });

  /// Applies a record fetched from iCloud. With no edit waiting here, it
  /// replaces the row. With one, the two meet:
  ///
  /// * a product that both sides changed since the version both had is
  ///   merged field by field ([mergeProductPayloads]): each side keeps what
  ///   it changed, counts are combined, and the newer edit wins a field
  ///   both changed. The result stays marked for upload, unless it is
  ///   just what iCloud has;
  /// * otherwise the most recent edit wins whole: a newer local edit is
  ///   kept (and stays marked, so it is uploaded next).
  ///
  /// Either way the row takes iCloud's change tag, so the next upload is
  /// accepted, and remembers [payload] as what iCloud has.
  Future<void> applyRemote({
    required RecordType type,
    required String id,
    required String payload,
    required DateTime updatedAt,
    required String? changeTag,
  }) => _db.transaction(() async {
    final local = await _row(type, id);
    final pending = local != null && local.dirty;
    final localIsNewer = pending && local.updatedAt.isAfter(updatedAt);
    final base = local?.basePayload;
    final merged =
        pending && !local.deleted && type == RecordType.product && base != null
        ? mergeProductPayloads(
            base: base,
            local: local.payload,
            remote: payload,
            localIsNewer: localIsNewer,
          )
        : null;
    if (merged != null && !_sameJson(merged, payload)) {
      await (_db.update(
        _db.records,
      )..where((r) => r.recordType.equals(type.name) & r.id.equals(id))).write(
        RecordsCompanion(
          payload: Value(merged),
          updatedAt: Value(localIsNewer ? local.updatedAt : updatedAt),
          changeTag: Value(changeTag),
          basePayload: Value(payload),
        ),
      );
      return;
    }
    if (merged == null && localIsNewer) {
      await (_db.update(
        _db.records,
      )..where((r) => r.recordType.equals(type.name) & r.id.equals(id))).write(
        RecordsCompanion(
          changeTag: Value(changeTag),
          basePayload: Value(payload),
        ),
      );
      return;
    }
    await _db
        .into(_db.records)
        .insertOnConflictUpdate(
          RecordsCompanion.insert(
            recordType: type.name,
            id: id,
            payload: payload,
            updatedAt: updatedAt,
            deleted: const Value(false),
            dirty: const Value(false),
            changeTag: Value(changeTag),
            basePayload: Value(payload),
          ),
        );
  });

  static bool _sameJson(String a, String b) {
    if (a == b) return true;
    try {
      return const DeepCollectionEquality().equals(
        jsonDecode(a),
        jsonDecode(b),
      );
    } on FormatException {
      return false;
    }
  }

  /// Applies a deletion fetched from iCloud. A deletion wins over an edit
  /// here, except a row put back after its deletion reached iCloud (Undo):
  /// it holds no change tag, so it is new to iCloud, and the deletion
  /// coming back from that very upload must not take it again.
  Future<void> applyRemoteDelete(RecordType type, String id) =>
      _db.transaction(() async {
        final row = await _row(type, id);
        if (row != null && row.dirty && !row.deleted && row.changeTag == null) {
          return;
        }
        await _deleteRow(type, id);
      });

  /// Clears every change tag and marks every live row for upload, for when
  /// iCloud's data was reset or this device signed into another account.
  Future<void> markAllForReupload() async {
    await (_db.delete(_db.records)..where((r) => r.deleted.equals(true))).go();
    await _db
        .update(_db.records)
        .write(
          // What iCloud had is unknown now: a meeting edit wins whole.
          const RecordsCompanion(
            changeTag: Value(null),
            dirty: Value(true),
            basePayload: Value(null),
          ),
        );
  }

  /// Every live record, for carrying into a shared inventory.
  /// The user's own data held here, to carry into a shared inventory. Not
  /// the [RecordType.plan]: that is about whose inventory this is.
  Future<List<StoredRecord>> liveRecords() async {
    final rows = await (_db.select(
      _db.records,
    )..where((r) => r.deleted.equals(false) & _knownType)).get();
    return [
      for (final row in rows)
        if (row.recordType != RecordType.plan.name) StoredRecord._fromRow(row),
    ];
  }

  /// Replaces every record on this device with [keep], each marked for
  /// upload as new. For switching between the user's own inventory and a
  /// shared one: what is replaced is safe in iCloud, which the sync engine
  /// checks before calling this. No tombstones: nothing is deleted in
  /// iCloud.
  Future<void> replaceLocal(List<StoredRecord> keep) =>
      _db.transaction(() async {
        await _db.delete(_db.records).go();
        for (final r in keep) {
          await _db
              .into(_db.records)
              .insert(
                RecordsCompanion.insert(
                  recordType: r.type.name,
                  id: r.id,
                  payload: r.payload,
                  updatedAt: r.updatedAt,
                  deleted: const Value(false),
                  dirty: const Value(true),
                  changeTag: const Value(null),
                ),
              );
        }
      });

  // ------------------------------------------------------------ internals

  Stream<List<T>> _watch<T>(
    RecordType type,
    T Function(Map<String, Object?>) decode,
  ) => _liveQuery(type).watch().map((rows) => _decodeAll(rows, decode));

  Future<List<T>> _all<T>(
    RecordType type,
    T Function(Map<String, Object?>) decode,
  ) async => _decodeAll(await _liveQuery(type).get(), decode);

  Future<T?> _one<T>(
    RecordType type,
    String id,
    T Function(Map<String, Object?>) decode,
  ) async {
    final row = await _row(type, id);
    if (row == null || row.deleted) return null;
    return _decodeAll([row], decode).firstOrNull;
  }

  SimpleSelectStatement<$RecordsTable, RecordRow> _liveQuery(RecordType type) =>
      _db.select(
        _db.records,
      )..where((r) => r.recordType.equals(type.name) & r.deleted.equals(false));

  /// Decodes rows, skipping any that cannot be read (a record a newer app
  /// version wrote in a shape this one cannot parse) rather than failing the
  /// whole list. Skipped rows are kept untouched in the database.
  List<T> _decodeAll<T>(
    List<RecordRow> rows,
    T Function(Map<String, Object?>) decode,
  ) {
    final result = <T>[];
    for (final row in rows) {
      try {
        result.add(
          decode((jsonDecode(row.payload) as Map).cast<String, Object?>()),
        );
      } on Object {
        continue;
      }
    }
    return result;
  }

  Future<RecordRow?> _row(RecordType type, String id) =>
      (_db.select(_db.records)
            ..where((r) => r.recordType.equals(type.name) & r.id.equals(id)))
          .getSingleOrNull();

  void _checkWritable() {
    if (viewOnly) throw const ViewOnlyException();
  }

  Future<void> _put(RecordType type, String id, Map<String, Object?> json) =>
      _db.transaction(() async {
        _checkWritable();
        final existing = await _row(type, id);
        await _db
            .into(_db.records)
            .insertOnConflictUpdate(
              RecordsCompanion.insert(
                recordType: type.name,
                id: id,
                payload: jsonEncode(json),
                updatedAt: _clock().toUtc(),
                deleted: const Value(false),
                dirty: const Value(true),
                changeTag: Value(existing?.changeTag),
              ),
            );
      });

  Future<void> _delete(RecordType type, String id) => _db.transaction(() async {
    _checkWritable();
    // Always a tombstone, even for a row that seems never to have reached
    // iCloud: its first upload may be in flight right now, and the
    // tombstone is what makes sure iCloud ends up without it.
    final existing = await _row(type, id);
    if (existing == null) return;
    await (_db.update(
      _db.records,
    )..where((r) => r.recordType.equals(type.name) & r.id.equals(id))).write(
      RecordsCompanion(
        deleted: const Value(true),
        dirty: const Value(true),
        updatedAt: Value(_clock().toUtc()),
      ),
    );
  });

  Future<void> _deleteRow(RecordType type, String id) => (_db.delete(
    _db.records,
  )..where((r) => r.recordType.equals(type.name) & r.id.equals(id))).go();
}
