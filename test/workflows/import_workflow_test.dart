import 'dart:convert';
import 'dart:typed_data';

import 'package:aurum/application/csv_import.dart';
import 'package:aurum/domain/csv_codec.dart';
import 'package:aurum/domain/location.dart';
import 'package:aurum/domain/product.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Hands the import screen a file, as the iOS picker would.
final class _FakeFile extends PlatformFile {
  _FakeFile(this.name, this.text);

  @override
  final String name;
  final String text;

  Uint8List get _bytes => Uint8List.fromList(utf8.encode(text));

  @override
  Uri get uri => Uri.file('/tmp/$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => _bytes.length;
  @override
  Future<int> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.file);

  final PlatformFile file;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [file];
}

Future<void> _import(WidgetTester tester, TestApp app, String csv) async {
  FilePickerPlatform.instance = _FakePicker(_FakeFile('stock.csv', csv));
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

    test('reads dates as spreadsheets and labels write them', () {
      String? iso(String text) => parseSpreadsheetDate(text)?.toIso();
      expect(iso('2027-12-31'), '2027-12-31');
      expect(iso('2027/12'), '2027-12-01');
      expect(iso('12/31/2027'), '2027-12-31');
      expect(iso('31/12/2027'), '2027-12-31', reason: '31 is not a month');
      expect(
        iso('03/04/2027'),
        '2027-03-04',
        reason: 'month first, as in the US',
      );
      expect(iso('12/2027'), '2027-12-01');
      expect(iso('12/27'), '2027-12-01');
      expect(iso('Dec 2027'), '2027-12-01');
      expect(iso('December 31, 2027'), '2027-12-31');
      expect(iso('31 Dec 2027'), '2027-12-31');
      expect(iso('EXP 2027-06'), isNull);
      expect(iso('Dec-27'), '2027-12-01');
      expect(iso('2/30/2027'), isNull, reason: 'no 30th of February');
      expect(iso('soon'), isNull);
    });

    test('a date it cannot read is left blank, with a note', () {
      final result = parseProductsCsv(
        'Name,Expires\nArnica montana,next spring\nSepia,06/2028\n',
      );
      expect(result.rows[0].fields['expiresOn'], isNull);
      expect(result.rows[1].fields['expiresOn'], '2028-06-01');
      expect(
        result.skipped.single,
        'Row 2: expires date "next spring" was not recognised and was left '
        'blank.',
      );
    });
  });

  group('planImport', () {
    test('identical rows in one file are one product with both quantities', () {
      final plan = planImport([
        testProduct('1', 'Arnica montana', potency: '30C'),
        testProduct('2', 'Arnica montana', potency: '30C'),
        testProduct('3', 'Sepia', potency: '30C'),
      ], const []);
      expect(plan.newProducts, hasLength(2));
      expect(plan.newProducts.first.quantity, 2);
      expect(plan.matches, isEmpty);
    });

    test('what is already in the inventory is matched, not added', () {
      final existing = testProduct('old', 'Arnica montana', potency: '30C');
      final plan = planImport(
        [
          testProduct('1', 'Arnica montana', potency: '30C'),
          testProduct('2', 'Arnica montana', potency: '200C'),
        ],
        [existing],
      );
      expect(plan.newProducts.single.potency?.label, '200C');
      expect(plan.matches.single.$2.id, 'old');
    });
  });

  testWidgets('importing a semicolon file with US dates, then the same file '
      'again: Skip leaves it as it was', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);

    await _import(tester, app, _file);
    var products = await app.repo.products();
    expect(products, hasLength(2));
    final arnica = products.firstWhere((p) => p.name == 'Arnica montana');
    expect(arnica.quantity, 2);
    expect(arnica.expiresOn, const CalendarDate(2027, 12, 1));
    expect(
      products.firstWhere((p) => p.name == 'Sepia').expiresOn,
      const CalendarDate(2028, 12, 31),
    );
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
