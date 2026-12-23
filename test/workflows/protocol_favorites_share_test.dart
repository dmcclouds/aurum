import 'dart:io';

import 'package:aurum/domain/protocol_share.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols, protocol;

void main() {
  testWidgets('a star on a protocol lists it under Favorites, titled with '
      'what it is for; searching shows the usual list', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ], source: 'Banerji'),
        protocol('c', 'Cough', [
          ['Bryonia 30C'],
        ]),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    expect(find.byKey(const ValueKey('favorites')), findsNothing);

    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('favorite-protocol')));
    expect((await app.repo.protocol('f'))!.favorite, isTrue);
    await tapAndSettle(tester, find.byType(BackButton).first);

    expect(find.byKey(const ValueKey('favorites')), findsOneWidget);
    // What it is for, its source under it, as on every row.
    final favorite = find.byKey(const ValueKey('favorite-f'));
    expect(
      find.descendant(of: favorite, matching: find.text('Fever')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: favorite, matching: find.text('Banerji')),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('favorite-f')));
    expect(find.byKey(const ValueKey('favorite-protocol')), findsOneWidget);
    await tapAndSettle(tester, find.byType(BackButton).first);

    await tester.enterText(
      find.byKey(const ValueKey('protocol-search')),
      'fever',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('favorites')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Share sends the protocol as an Aurum file', (tester) async {
    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        sent.add(call.arguments as Map<Object?, Object?>);
        return 'dev.fluttercommunity.plus/share/unavailable';
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'),
        null,
      ),
    );
    final app = await launchWithProtocols(
      tester,
      protocols: [
        protocol('f', 'Fever', [
          ['Belladonna 30C'],
        ], source: 'Banerji').copyWith(tags: const ['kids']),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-f')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-menu')));
    await tapAndSettle(tester, find.byKey(const ValueKey('share-protocol')));

    final path = (sent.single['paths']! as List).single as String;
    expect(path, endsWith('Fever.aurum'));
    final got = decodeSharedProtocols(
      File(path).readAsStringSync(),
      newId: () => 'x',
      now: DateTime.utc(2026),
    )!;
    expect(got.single.source, 'Banerji');
    expect(got.single.tags, isEmpty, reason: 'tags are the sender\'s own');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a file someone sent opens the import with its protocols: one '
      'you have word for word is unticked; Import adds the rest beside '
      'yours', (tester) async {
    final mine = protocol('f', 'Fever', [
      ['Belladonna 30C'],
    ]);
    final file = encodeSharedProtocols([
      mine,
      protocol('x', 'Fever', [
        ['Aconite 30C'],
      ], source: 'Dr Lee'),
    ]);
    final app = TestApp.create();
    await app.repo.saveProtocol(mine);
    (app.services.openedFiles as FakeOpenedFiles).waitAtLaunch(file);
    await app.launch(tester);

    expect(sectionHeading('1 of 2 protocols'), findsOneWidget);
    expect(find.textContaining('Already in your Fever'), findsOneWidget);
    expect(find.textContaining('Adds to your Fever'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 1 protocol.'), findsOneWidget);
    final all = await app.repo.protocols();
    expect(all.map((p) => p.source), unorderedEquals([null, 'Dr Lee']));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a file opened while Aurum is open opens the import too; one '
      'that is not protocols says so', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    final files = app.services.openedFiles as FakeOpenedFiles;

    files.open('not ours');
    await tester.pumpAndSettle();
    expect(find.text('That file has nothing Aurum can read.'), findsOneWidget);

    files.open(
      encodeSharedProtocols([
        protocol('c', 'Cough', [
          ['Bryonia 30C'],
        ]),
      ]),
    );
    await tester.pumpAndSettle();
    expect(sectionHeading('1 of 1 protocols'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(await app.repo.protocolCount(), 1);
    await app.close(tester);
  }, variant: ios);
}
