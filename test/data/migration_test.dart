import 'package:aurum/data/database.dart';
import 'package:aurum/data/inventory_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fakes.dart';

/// Schema baseline. Version 1 is the first shipped schema; every later
/// version adds a fixture here that builds a database exactly as version N
/// left it, opens it with the current code, and proves nothing was lost
/// (see CLAUDE.md, "Schema migrations never lose data").
void main() {
  test(
    'schema version 1 creates both tables with the expected columns',
    () async {
      final raw = sqlite3.openInMemory();
      final db = AurumDatabase(NativeDatabase.opened(raw));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get(); // opens and creates

      expect(db.schemaVersion, 1);
      expect(raw.userVersion, 1);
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
      ]);
      expect(columns('settings'), ['key', 'value']);
    },
  );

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
}
