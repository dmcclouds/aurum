import 'package:aurum/app/providers.dart';
import 'package:aurum/application/backup_service.dart';
import 'package:aurum/domain/backup.dart';
import 'package:aurum/infrastructure/opened_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show protocol;

/// A backup made on another phone: Sepia, a Fever protocol, and protocols
/// turned on.
Future<List<int>> _backupFrom(WidgetTester tester) async {
  late List<int> bytes;
  await tester.runAsync(() async {
    final other = TestApp.create();
    await other.repo.saveProduct(testProduct('s', 'Sepia'));
    await other.repo.saveProtocol(
      protocol('f', 'Fever', [
        ['Belladonna 30C'],
      ]),
    );
    await other.repo.setSetting(protocolsOnKey, 'true');
    final service = BackupService(other.repo);
    bytes = service.encode(await service.current());
  });
  return bytes;
}

void main() {
  testWidgets('opening a backup asks first, then replaces everything with '
      'it, settings it keeps included', (tester) async {
    final bytes = await _backupFrom(tester);
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Arnica montana'));
    await app.launch(tester);

    (app.services.openedFiles as FakeOpenedFiles).openFile(
      OpenedFile(backupExtension, bytes),
    );
    await settle(tester);
    expect(find.text('Replace everything?'), findsOneWidget);
    expect(find.textContaining('1 product, 1 protocol.'), findsOneWidget);
    expect(
      find.textContaining(
        'Everything in Aurum now is deleted, on every device.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Replace'));

    expect(find.text('Backup restored'), findsOneWidget);
    expect([for (final p in await app.repo.products()) p.name], ['Sepia']);
    expect((await app.repo.protocols()).single.conditions, ['Fever']);
    expect(await app.repo.setting(protocolsOnKey), 'true');
    await showProducts(tester);
    expect(find.text('Sepia'), findsOneWidget);
    expect(find.text('Arnica montana'), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Cancel keeps everything as it was', (tester) async {
    final bytes = await _backupFrom(tester);
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Arnica montana'));
    (app.services.openedFiles as FakeOpenedFiles).openFile(
      OpenedFile(backupExtension, bytes),
    );
    await app.launch(tester);
    await settle(tester);

    await tapAndSettle(tester, find.text('Cancel'));
    expect(
      [for (final p in await app.repo.products()) p.name],
      ['Arnica montana'],
    );
    expect(await app.repo.protocols(), isEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a file that is not a backup says so, and changes nothing', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.saveProduct(testProduct('a', 'Arnica montana'));
    await app.launch(tester);

    (app.services.openedFiles as FakeOpenedFiles).openFile(
      const OpenedFile(backupExtension, [1, 2, 3]),
    );
    await settle(tester);
    expect(
      find.text("That file isn't a backup Aurum can read."),
      findsOneWidget,
    );
    expect(find.text('Replace everything?'), findsNothing);
    expect((await app.repo.products()).single.name, 'Arnica montana');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Settings › Backup & Export offers a backup, the inventory '
      'as CSV and the protocols as text', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('backup-export-row')));
    expect(
      find.text('Everything, or your inventory or protocols'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('backup-export-row')));

    expect(find.text('Everything in Aurum, in one file'), findsOneWidget);
    expect(find.byKey(const ValueKey('back-up')), findsOneWidget);
    expect(find.text('To restore it, choose it in Import.'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-inventory')), findsOneWidget);
    expect(find.text('CSV, for spreadsheets'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-protocols')), findsOneWidget);
    expect(find.text('Text, to read or change anywhere'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
