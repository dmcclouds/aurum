import 'dart:convert';

import 'package:aurum/data/database.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fakes.dart';

/// Version 1, exactly as Drift created it: the fixture every later version
/// must migrate from.
const _version1 = [
  'CREATE TABLE "records" ("record_type" TEXT NOT NULL, "id" TEXT NOT NULL, '
      '"payload" TEXT NOT NULL, "updated_at" INTEGER NOT NULL, "deleted" '
      'INTEGER NOT NULL DEFAULT 0 CHECK ("deleted" IN (0, 1)), "dirty" INTEGER '
      'NOT NULL DEFAULT 1 CHECK ("dirty" IN (0, 1)), "change_tag" TEXT NULL, '
      'PRIMARY KEY ("record_type", "id"))',
  'CREATE TABLE "settings" ("key" TEXT NOT NULL, "value" TEXT NOT NULL, '
      'PRIMARY KEY ("key"))',
  'PRAGMA user_version = 1',
];

/// Schema baseline. Version 1 is the first shipped schema; every later
/// version adds a fixture here that builds a database exactly as version N
/// left it, opens it with the current code, and proves nothing was lost
/// (see CLAUDE.md, "Schema migrations never lose data").
void main() {
  test('the current schema (version 2) creates both tables with the expected '
      'columns', () async {
    final raw = sqlite3.openInMemory();
    final db = AurumDatabase(NativeDatabase.opened(raw));
    addTearDown(db.close);
    await db.customSelect('SELECT 1').get(); // opens and creates

    expect(db.schemaVersion, 2);
    expect(raw.userVersion, 2);
    List<String> columns(String table) => raw
        .select('PRAGMA table_info($table)')
        .map((r) => r['name'] as String)
        .toList();
    expect(columns('records'), [
      'record_type',
      'id',
      'payload',
      'updated_at',
      'deleted',
      'dirty',
      'change_tag',
      'base_payload',
    ]);
    expect(columns('settings'), ['key', 'value']);
  });

  test('a version 1 file reopened keeps every row', () async {
    final raw = sqlite3.openInMemory();
    final first = AurumDatabase(
      NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
    );
    await InventoryRepository(
      first,
    ).saveProduct(testProduct('a', 'Sepia', potency: '30C'));
    await first.close();

    final reopened = AurumDatabase(NativeDatabase.opened(raw));
    addTearDown(reopened.close);
    final product = await InventoryRepository(reopened).product('a');
    expect(product?.title, 'Sepia 30C');
  });

  test('version 1 to 2: every row and setting survives unchanged; a synced '
      'row (nothing waiting to upload) remembers its payload as what iCloud '
      'has; a row waiting to upload, or a tombstone, does not', () async {
    final raw = sqlite3.openInMemory();
    _version1.forEach(raw.execute);
    final clean = testProduct('a', 'Sepia', potency: '30C');
    final edited = testProduct('b', 'Arnica montana');
    final cleanJson = jsonEncode(clean.toJson());
    final editedJson = jsonEncode(edited.toJson());
    raw
      ..execute('INSERT INTO records VALUES (?, ?, ?, ?, ?, ?, ?)', [
        'product',
        'a',
        cleanJson,
        1767225600,
        0,
        0,
        'tag-a',
      ])
      ..execute('INSERT INTO records VALUES (?, ?, ?, ?, ?, ?, ?)', [
        'product',
        'b',
        editedJson,
        1767225601,
        0,
        1,
        'tag-b',
      ])
      ..execute('INSERT INTO records VALUES (?, ?, ?, ?, ?, ?, ?)', [
        'location',
        'gone',
        '{"id":"gone"}',
        1767225602,
        1,
        1,
        null,
      ])
      ..execute("INSERT INTO settings VALUES ('sync.on', 'true')");
    final before = raw.select(
      'SELECT record_type, id, payload, updated_at, deleted, dirty, '
      'change_tag FROM records ORDER BY id',
    );

    final db = AurumDatabase(NativeDatabase.opened(raw));
    addTearDown(db.close);
    final repo = InventoryRepository(db);
    expect(await repo.product('a'), clean);
    expect(await repo.product('b'), edited);
    expect(await repo.setting('sync.on'), 'true');
    expect(raw.userVersion, 2);

    final after = raw.select(
      'SELECT record_type, id, payload, updated_at, deleted, dirty, '
      'change_tag, base_payload FROM records ORDER BY id',
    );
    expect(after, hasLength(3));
    for (final (i, row) in after.indexed) {
      for (final column in before[i].keys) {
        expect(row[column], before[i][column], reason: column);
      }
    }
    final base = {for (final row in after) row['id']: row['base_payload']};
    expect(base['a'], cleanJson);
    expect(base['b'], isNull, reason: 'its edit has not reached iCloud');
    expect(base['gone'], isNull);
    // The edit still waits to upload, and the tombstone too.
    expect((await repo.dirtyRecords()).map((r) => r.id).toSet(), {'b', 'gone'});
  });
}
