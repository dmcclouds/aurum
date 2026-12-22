import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_share.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

/// A protocol for [condition]: one line, each remedy a step taken 3D.
Protocol _p(String condition, List<String> remedies, {String? source}) =>
    Protocol(
      id: 'x-$condition-${remedies.join()}',
      conditions: [condition],
      source: source,
      lines: [
        ProtocolLine(
          steps: [
            for (final r in remedies)
              ProtocolStep(remedies: [StepRemedy.read(r)], frequency: '3D'),
          ],
        ),
      ],
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

/// Opens an Aurum file of [protocols], as from Messages: the import.
Future<void> _open(
  WidgetTester tester,
  TestApp app,
  List<Protocol> protocols,
) async {
  (app.services.openedFiles as FakeOpenedFiles).open(
    encodeSharedProtocols(protocols),
  );
  await settle(tester);
}

Future<Protocol> _byCondition(TestApp app, String condition) async =>
    (await app.repo.protocols()).firstWhere(
      (p) => p.conditions.single == condition,
    );

void main() {
  testWidgets('every protocol is listed and ticked; untick one, settle the '
      'unsure name, and the rest are added as sent', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('Sprains', ['Arnica 200C']),
      _p('Cough', ['Bryonia 30C']),
      _p('Fever', ['Belladonna 200C', 'Brionia 30C']),
    ]);

    expect(sectionHeading('3 of 3 protocols'), findsOneWidget);
    expect(find.text('remedy to confirm'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('pick-protocol-1')));
    expect(sectionHeading('2 of 3 protocols'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('check-names')));
    expect(sectionHeading('"Brionia" · 1 time'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Brionia-Bryonia alba')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 2 protocols.'), findsOneWidget);
    final saved = await app.repo.protocols();
    expect(saved.map((p) => p.condition).toSet(), {'Sprains', 'Fever'});
    expect((await _byCondition(app, 'Fever')).remedies.map((r) => r.label), [
      'Belladonna 200C',
      'Bryonia alba 30C',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a protocol to import says no on-hand count: an If… may '
      'never be needed', (tester) async {
    final app = await launchWithProtocols(tester);
    await app.repo.saveProducts([
      testProduct('a', 'Arnica montana', potency: '200C'),
    ]);
    await _open(tester, app, [
      _p('Sprains', ['Arnica 200C', 'Ruta 30C']),
    ]);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('pick-protocol-0')),
        matching: find.textContaining('on hand', findRichText: true),
      ),
      findsNothing,
    );
    await app.close(tester);
  }, variant: ios);

  testWidgets('nothing is added with a name unsettled: Import waits for each, '
      'and Keep as written settles it as written', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('Flu', ['Eupat 30C']),
    ]);
    expect(find.byKey(const ValueKey('import-protocols-go')), findsNothing);
    await tapAndSettle(tester, find.byKey(const ValueKey('check-names')));
    final go = find.byKey(const ValueKey('import-protocols-go'));
    expect(tester.widget<MainButton>(go).onPressed, isNull);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Eupat-as-written')),
    );
    await tapAndSettle(tester, go);
    final flu = (await app.repo.protocols()).single;
    expect(flu.remedies.single.isSettled, isTrue);
    expect(flu.remedies.single.label, 'Eupat 30C');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a name to confirm lists the protocols it is in, the first 3 '
      'then Show all; each opens to read, and the choice is kept', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester, pro: true);
    await _open(tester, app, [
      for (final c in ['Flu', 'Colds', 'Aches', 'Chills', 'Fever'])
        _p(c, ['Eupat 30C'], source: 'My notes'),
      _p('Cough', ['Bryonia 30C']),
    ]);
    await tapAndSettle(tester, find.byKey(const ValueKey('check-names')));
    expect(sectionHeading('"Eupat" · 5 times'), findsOneWidget);
    Finder inRow(int i) => find.byKey(ValueKey('name-Eupat-in-$i'));
    for (final i in [0, 1, 2]) {
      expect(inRow(i), findsOneWidget);
    }
    expect(inRow(3), findsNothing);
    // Not one without the name.
    expect(inRow(5), findsNothing);
    expect(find.text('My notes'), findsNWidgets(3));

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Eupat-show-all')),
    );
    for (final i in [3, 4]) {
      expect(inRow(i), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('name-Eupat-show-all')), findsNothing);

    // Chosen first, then read: the choice stays.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Eupat-as-written')),
    );
    await tapAndSettle(tester, inRow(1));
    expect(find.byKey(const ValueKey('import-preview')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    final go = find.byKey(const ValueKey('import-protocols-go'));
    expect(tester.widget<MainButton>(go).onPressed, isNotNull);
    await tapAndSettle(tester, go);
    expect((await app.repo.protocols()).length, 6);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select none, then Select all; nothing ticked imports nothing', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('Fever', ['Belladonna 30C']),
      _p('Cough', ['Bryonia 30C']),
    ]);
    await tapAndSettle(tester, find.byKey(const ValueKey('select-none')));
    expect(sectionHeading('0 of 2 protocols'), findsOneWidget);
    final go = find.byKey(const ValueKey('import-protocols-go'));
    expect(tester.widget<MainButton>(go).onPressed, isNull);
    await tapAndSettle(tester, find.byKey(const ValueKey('select-all')));
    expect(sectionHeading('2 of 2 protocols'), findsOneWidget);
    await tapAndSettle(tester, go);
    expect(await app.repo.protocols(), hasLength(2));
    await app.close(tester);
  }, variant: ios);

  testWidgets('a long list can be searched: only those found are shown, '
      'Select none and all are for them, and ticks stay through a search', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    const conditions = [
      'Fever',
      'Cough',
      'Colds',
      'Sprained ankle',
      'Bruising',
      'Burns',
      'Stings',
      'Teething',
      'Travel sickness',
      'Insomnia',
    ];
    await _open(tester, app, [
      for (final c in conditions) _p(c, ['Arnica 30C']),
    ]);
    final search = find.byKey(const ValueKey('import-search'));
    expect(search, findsOneWidget);
    expect(sectionHeading('10 of 10 protocols'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey('select-none')));
    await enter(tester, search, 'ankle');
    expect(find.text('Sprained ankle'), findsOneWidget);
    expect(find.text('Fever'), findsNothing);
    // Select all: those found only.
    await tapAndSettle(tester, find.byKey(const ValueKey('select-all')));
    expect(sectionHeading('1 of 10 protocols'), findsOneWidget);

    await enter(tester, search, 'zzzz');
    expect(find.byKey(const ValueKey('import-no-match')), findsOneWidget);
    await enter(tester, search, '');
    expect(find.text('Fever'), findsOneWidget);
    expect(sectionHeading('1 of 10 protocols'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a short list has no search', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('Fever', ['Belladonna 30C']),
      _p('Cough', ['Bryonia 30C']),
    ]);
    expect(find.byKey(const ValueKey('import-search')), findsNothing);
    await app.close(tester);
  }, variant: ios);

  testWidgets('more than the free limit: the paywall, then the first two', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('A', ['Arnica 30C']),
      _p('B', ['Bryonia 30C']),
      _p('C', ['Belladonna 30C']),
    ]);
    expect(
      find.text('The free version keeps 2 protocols: 2 of 3 will import.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('import-unlock')));
    await tapAndSettle(tester, find.text('Not now'));
    expect(find.byKey(const ValueKey('import-free-limit')), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    await tapAndSettle(tester, find.text('Not now'));
    expect(
      find.text('Imported 2 protocols. Unlock Pro to import the other 1.'),
      findsOneWidget,
    );
    expect(await app.repo.protocols(), hasLength(2));
    expect(await app.repo.setting(protocolsOnKey), 'true');
    await app.close(tester);
  }, variant: ios);

  testWidgets('again: word-for-word copies are left unticked; a changed one '
      'adds to your Fever beside yours, never replacing it', (tester) async {
    final fever = _p('Fever', ['Belladonna 30C']);
    final app = await launchWithProtocols(
      tester,
      pro: true,
      protocols: [
        fever.copyWith(tags: const ['kids']),
        _p('Cough', ['Bryonia 30C']),
      ],
    );
    await _open(tester, app, [
      _p('Fever', ['Belladonna 30C', 'Aconite 30C']),
      _p('Cough', ['Bryonia 30C']),
    ]);
    expect(sectionHeading('1 of 2 protocols'), findsOneWidget);
    expect(find.text('already in Aurum'), findsOneWidget);
    expect(find.textContaining('Already in your Cough'), findsOneWidget);
    expect(find.textContaining('Adds to your Fever'), findsOneWidget);

    // The preview shows the new one beside yours.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('preview-protocol-0')),
    );
    expect(find.byKey(const ValueKey('preview-badge-New')), findsOneWidget);
    expect(find.text('Yours for Fever'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 1 protocol.'), findsOneWidget);
    final fevers = [
      for (final p in await app.repo.protocols())
        if (p.condition == 'Fever') p,
    ];
    expect(fevers, hasLength(2));
    expect(fevers.firstWhere((p) => p.id == fever.id).tags, [
      'kids',
    ], reason: 'yours is untouched');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a name settled in one import is settled the same way in the '
      'next', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, app, [
      _p('Fever', ['Brionia 30C']),
    ]);
    await tapAndSettle(tester, find.byKey(const ValueKey('check-names')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Brionia-Bryonia alba')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );

    await _open(tester, app, [
      _p('Cough', ['Brionia 200C']),
    ]);
    expect(find.text('name settled as before'), findsOneWidget);
    expect(find.byKey(const ValueKey('check-names')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    final cough = await _byCondition(app, 'Cough');
    expect(cough.remedies.single.label, 'Bryonia alba 200C');
    await app.close(tester);
  }, variant: ios);
}
