import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/location.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/file_picker_fake.dart';
import '../support/harness.dart';

Future<void> _import(WidgetTester tester, TestApp app, String csv) async {
  FilePickerPlatform.instance = FakePicker(FakeFile('stock.csv', csv));
  await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
  await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
  await tapAndSettle(tester, find.byKey(const ValueKey('choose-file')));
  await tapAndSettle(tester, find.byKey(const ValueKey('import')));
}

const _file =
    'Name;Potency;Location;Quantity;Expires\n'
    'Arnica montana;30C;Kitchen;2;12/2027\n'
    'Sepia;200C;Kitchen;1;Dec 31, 2028\n';

void main() {
  group('reading the file', () {
    test('finds the separator: comma, semicolon or tab', () {
      expect(csvDelimiterOf('Name,Potency\nA,1'), ',');
      expect(csvDelimiterOf('Name;Potency;Maker\nA;1;B'), ';');
      expect(csvDelimiterOf('Name\tPotency\nA\t1'), '\t');
      // A comma inside a quoted heading does not count.
      expect(csvDelimiterOf('"Name, full";Potency\nA;1'), ';');
      expect(csvDelimiterOf('Name\nArnica'), ',');
    });

    test('a semicolon file reads like a comma file', () {
      final result = parseProductsCsv(_file);
      expect(result.rows, hasLength(2));
      expect(result.rows.first.fields['name'], 'Arnica montana');
      expect(result.rows.first.fields['quantity'], 2);
    });
  });

  testWidgets('the import screen says the free limit before a file is '
      'chosen; with Pro it does not', (tester) async {
    for (final pro in [false, true]) {
      final app = TestApp.create(pro: pro);
      await app.launch(tester);
      await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
      await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
      expect(
        find.text(
          'The free version holds $freeProductLimit products. Pro removes '
          'the limit.',
        ),
        pro ? findsNothing : findsOneWidget,
      );
      await app.close(tester);
    }
  }, variant: ios);

  testWidgets('importing a semicolon file, then the same file '
      'again: Skip leaves it as it was', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    await _import(tester, app, _file);
    var products = await app.repo.products();
    expect(products, hasLength(2));
    final arnica = products.firstWhere((p) => p.name == 'Arnica montana');
    expect(arnica.quantity, 2);
    expect(await app.repo.locations(), hasLength(1));

    await tapAndSettle(tester, find.byTooltip('Back'));
    await _import(tester, app, _file);
    expect(find.text('2 are already in inventory'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-skip-existing')),
    );
    products = await app.repo.products();
    expect(products, hasLength(2), reason: 'nothing doubled');
    expect(products.firstWhere((p) => p.name == 'Arnica montana').quantity, 2);
    expect(await app.repo.locations(), hasLength(1));
    await app.close(tester);
  }, variant: ios);

  testWidgets('new stock of things already there: Add quantities adds to '
      'them instead of making second entries', (tester) async {
    final app = TestApp.create();
    final t = DateTime.utc(2026);
    await app.repo.saveLocation(
      Location(id: 'k', name: 'Kitchen', createdAt: t, updatedAt: t),
    );
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '30C', locationId: 'k'),
    ]);
    await app.launch(tester);

    await _import(
      tester,
      app,
      'Name,Potency,Location,Quantity\n'
      'Arnica montana,30C,kitchen,3\n'
      'Belladonna,30C,Kitchen,1\n',
    );
    expect(find.text('1 is already in inventory'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-add-existing')),
    );

    final products = await app.repo.products();
    expect(products, hasLength(2));
    expect(products.firstWhere((p) => p.id == 'a').quantity, 4);
    expect(products.firstWhere((p) => p.name == 'Belladonna').locationId, 'k');
    await app.close(tester);
  }, variant: ios);
}
