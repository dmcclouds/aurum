import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// Every synced entity, one row each, stored as the same JSON document that
/// travels to iCloud. Inventories are small (hundreds to a few thousand
/// items), so filtering happens in memory over decoded entities and the
/// database stays a simple, migration-friendly document store.
///
/// A deleted entity stays as a tombstone ([deleted]) until its deletion has
/// reached iCloud, so another device cannot bring it back.
@DataClassName('RecordRow')
class Records extends Table {
  TextColumn get recordType => text()();
  TextColumn get id => text()();
  TextColumn get payload => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// Changed here since the last successful upload.
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  /// iCloud's opaque version marker for this record, sent back with the next
  /// save so iCloud can detect a conflicting edit.
  TextColumn get changeTag => text().nullable()();

  /// The payload as iCloud last had it, to this device's knowledge: what
  /// was last uploaded or fetched. When an edit here meets another made
  /// elsewhere, each is compared with it to merge them (version 2). Null
  /// until the record first syncs.
  TextColumn get basePayload => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {recordType, id};
}

/// Device-local settings and sync bookkeeping. Never synced.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Records, Settings])
class AurumDatabase extends _$AurumDatabase {
  AurumDatabase(super.executor);

  /// The app's database file in Application Support, opened on a background
  /// isolate.
  factory AurumDatabase.open() => AurumDatabase(
    LazyDatabase(() async {
      final directory = await getApplicationSupportDirectory();
      final file = File(p.join(directory.path, 'aurum.sqlite'));
      return NativeDatabase.createInBackground(file);
    }),
  );

  /// Version 2 added [Records.basePayload]. Every version must migrate step
  /// by step in [migration] without losing a row, and gain a test in
  /// test/data/migration_test.dart.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(records, records.basePayload);
        // A row with nothing waiting to upload is what iCloud has.
        await customStatement(
          'UPDATE records SET base_payload = payload WHERE dirty = 0',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
