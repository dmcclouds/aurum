import 'package:aurum/app/providers.dart';
import 'package:aurum/domain/protocol.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/file_picker_fake.dart';
import '../support/harness.dart';
import '../support/xlsx_builder.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

const _sheet =
    'Condition,Remedy,Potency,Frequency,Notes\n'
    'Sprains,Arnica,200,2D,Start at once\n'
    ',Rhus tox,30,3D,\n'
    'Cough,Bryonia + Phosphorus,30C,every 2 hours,\n'
    'Fever,Belladonna,200C,1D,\n'
    ',Brionia,30C,,\n';

Future<void> _open(WidgetTester tester, String csv) async {
  FilePickerPlatform.instance = FakePicker(FakeFile('protocols.csv', csv));
  await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
  await tapAndSettle(tester, find.byKey(const ValueKey('protocols-add-menu')));
  await tapAndSettle(tester, find.byKey(const ValueKey('import-protocols')));
  await tapAndSettle(
    tester,
    find.byKey(const ValueKey('choose-protocol-file')),
  );
  // Columns Aurum is sure of skip straight to the preview.
  if (find.byKey(const ValueKey('columns-next')).evaluate().isNotEmpty) {
    await tapAndSettle(tester, find.byKey(const ValueKey('columns-next')));
  }
}

Future<Protocol> _byCondition(TestApp app, String condition) async =>
    (await app.repo.protocols()).firstWhere(
      (p) => p.conditions.single == condition,
    );

void main() {
  testWidgets('import: every protocol is listed and ticked; untick one, '
      'settle the unsure name once, and each row keeps its text exactly', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, _sheet);

    await reveal(tester, sectionHeading('3 of 3 protocols'));
    expect(sectionHeading('3 of 3 protocols'), findsOneWidget);
    expect(
      find.text('2 potencies are a number alone ("30", "200").'),
      findsOneWidget,
    );
    // Untick Cough.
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
    final fever = await _byCondition(app, 'Fever');
    expect(fever.remedies.map((r) => r.label), [
      'Belladonna 200C',
      'Bryonia alba 30C',
    ]);
    expect(fever.lines.single.steps.last.text, 'Brionia 30C');
    final sprains = await _byCondition(app, 'Sprains');
    expect(sprains.lines.single.steps.first.text, 'Arnica 200\nFrequency: 2D');
    expect(sprains.notes, 'Start at once');

    // The protocol page: the text as written, then the chips, then Notes.
    await tapAndSettle(tester, find.byKey(ValueKey('protocol-${sprains.id}')));
    expect(find.textContaining('Frequency: 2D'), findsOneWidget);
    expect(find.text('Arnica montana 200C'), findsOneWidget);
    expect(find.text('Remedies'), findsOneWidget);
    expect(find.byKey(const ValueKey('protocol-notes-view')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Select none, then Select all; nothing ticked imports nothing', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(
      tester,
      'For,Remedy\nFever,Belladonna 30C\nCough,Bryonia 30C\n',
    );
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

  testWidgets('numbers alone: Read as X changes every one', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, 'For,Remedy\nSprains,Arnica 200\n');
    await tapAndSettle(tester, find.text('Read as X'));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    final remedy = (await app.repo.protocols()).single.remedies.single;
    expect(remedy.label, 'Arnica montana 200X');
    await app.close(tester);
  }, variant: ios);

  testWidgets('decide later leaves ?; on the protocol: choose another remedy '
      'by search, say one is not a remedy, and add one it missed', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(
      tester,
      'For,Remedy,How often\n'
      'Flu,Eupat 30,Rest. Bell 30C SOS if pain\n',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('import-later')));
    final flu = (await app.repo.protocols()).single;
    expect(flu.remedies.map((r) => r.label), ['Eupat 30C', 'Bell 30C']);

    await tapAndSettle(tester, find.byKey(ValueKey('protocol-${flu.id}')));
    expect(
      find.textContaining('How often: Rest. Bell 30C SOS if pain'),
      findsOneWidget,
    );

    // Eupat: search every remedy.
    await tapAndSettle(tester, find.text('Eupat 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('choose-other')));
    expect(find.text('Which remedy?'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('pick-Eupatorium perfoliatum')),
    );
    expect(find.text('Eupatorium perfoliatum 30C'), findsOneWidget);

    // Bell: not a remedy here; the text stays.
    await tapAndSettle(tester, find.text('Bell 30C'));
    await tapAndSettle(tester, find.byKey(const ValueKey('not-a-remedy')));
    expect(find.text('Bell 30C'), findsNothing);
    expect(find.textContaining('Bell 30C SOS'), findsOneWidget);

    // One the import missed.
    await tapAndSettle(tester, find.byKey(const ValueKey('add-remedy-line-0')));
    await enter(tester, find.byType(EditableText).last, 'Arnica 200C');
    await tapAndSettle(tester, find.text('Add').last);
    final saved = (await app.repo.protocols()).single;
    expect(saved.remedies.map((r) => r.label), [
      'Eupatorium perfoliatum 30C',
      'Arnica montana 200C',
    ]);
    expect(saved.lines.single.steps.first.text, contains('Bell 30C SOS'));
    await app.close(tester);
  }, variant: ios);

  testWidgets('editing an imported step: remedies are found again as you '
      'type, and choices already made stay', (tester) async {
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'w',
          conditions: const ['Flu'],
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep.written(
                  'Ars 200 daily',
                  remedies: [
                    StepRemedy.read('Ars 200').settle('Arsenicum album'),
                  ],
                ),
              ],
            ),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-w')));
    await tapAndSettle(tester, find.byKey(const ValueKey('edit-protocol')));
    await enter(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('step-text-0-0')),
        matching: find.byType(EditableText),
      ),
      'Ars 200 daily\nGelsemium 30C if weak',
    );
    expect(find.text('Arsenicum album 200C'), findsOneWidget);
    expect(find.text('Gelsemium sempervirens 30C'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    final step = (await app.repo.protocol('w'))!.lines.single.steps.single;
    expect(step.text, 'Ars 200 daily\nGelsemium 30C if weak');
    expect(step.remedies.map((r) => r.label), [
      'Arsenicum album 200C',
      'Gelsemium sempervirens 30C',
    ]);
    await app.close(tester);
  }, variant: ios);

  testWidgets('more than the free limit: the paywall, then the first two', (
    tester,
  ) async {
    final app = await launchWithProtocols(tester);
    await _open(
      tester,
      'For,Remedy\nA,Arnica 30C\nB,Bryonia 30C\nC,Belladonna 30C\n',
    );
    // Said on the preview, before anything is imported.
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

  testWidgets('a file with lines: one multi-line protocol, tried in order; no '
      'choice to make', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(
      tester,
      'Condition,1st Line,2nd Line\nFever,Belladonna 30C,Aconite 30C\n',
    );
    expect(find.text('Choose one'), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    final fever = (await app.repo.protocols()).single;
    expect(fever.isMultiLine, isTrue);
    expect(fever.lineHeading(1), '2nd line');
    await app.close(tester);
  }, variant: ios);

  testWidgets('importing again: word-for-word copies are left unticked; a '
      'changed one adds to your Fever beside the old one, never replacing '
      'it', (tester) async {
    const file =
        'Condition,1st Line,2nd Line,Notes\n'
        'Fever,Belladonna 30C 3D,Aconite 30C,\n'
        'Cough,Bryonia 30C,,\n';
    final app = await launchWithProtocols(tester, pro: true);
    await _open(tester, file);
    expect(
      find.text('Match your columns'),
      findsNothing,
      reason: 'clear columns go straight to the preview',
    );
    expect(find.text('Columns matched'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(await app.repo.protocolCount(), 2);
    // Edited in Aurum: a tag. Tags never make it a different protocol.
    final fever = await _byCondition(app, 'Fever');
    await app.repo.saveProtocol(fever.copyWith(tags: const ['kids']));

    await _open(tester, file.replaceFirst('3D', '4D'));
    expect(sectionHeading('1 of 2 protocols'), findsOneWidget);
    expect(find.text('already in Aurum'), findsOneWidget);
    expect(find.textContaining('Already in your Cough'), findsOneWidget);
    expect(find.textContaining('Adds to your Fever'), findsOneWidget);

    // The preview shows the new one beside yours.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('preview-protocol-0')),
    );
    expect(find.byKey(const ValueKey('import-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('preview-badge-New')), findsOneWidget);
    expect(find.text('Yours for Fever'), findsOneWidget);
    expect(find.textContaining('Belladonna 30C 4D'), findsOneWidget);
    expect(find.textContaining('Belladonna 30C 3D'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 1 protocol.'), findsOneWidget);
    final all = await app.repo.protocols();
    expect(all, hasLength(3));
    final fevers = all.where((p) => p.condition == 'Fever').toList();
    expect(
      fevers.map((p) => p.lines.first.steps.first.text),
      unorderedEquals(['Belladonna 30C 3D', 'Belladonna 30C 4D']),
    );
    expect(fevers.firstWhere((p) => p.id == fever.id).tags, [
      'kids',
    ], reason: 'yours is untouched');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Change on the preview opens the columns', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, 'Condition,1st Line,Rating\nFever,Belladonna 30C,5\n');
    await tapAndSettle(tester, find.byKey(const ValueKey('change-columns')));
    expect(find.text('Match your columns'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('paste text: blocks become protocols, each Option line a '
      'protocol of its own, and nothing needs a file', (tester) async {
    // Three protocols: past the free two.
    final app = await launchWithProtocols(tester, pro: true);
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('import-protocols')));
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-protocols')));
    await enter(
      tester,
      find.byKey(const ValueKey('paste-text')),
      'Cough – Dr Lee\nOption 1: Bryonia 30C\nOption 2: Drosera 30C\n\n'
      'Bruises: Arnica 200C 1D',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-next')));
    // Options: each its own protocol for Cough.
    expect(sectionHeading('3 of 3 protocols'), findsOneWidget);
    expect(find.byKey(const ValueKey('columns-summary')), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    final coughs = [
      for (final p in await app.repo.protocols())
        if (p.condition == 'Cough') p,
    ];
    expect(coughs.map((p) => p.name).toSet(), {'Dr Lee'});
    expect(coughs.map((p) => p.remedies.single.label).toSet(), {
      'Bryonia alba 30C',
      'Drosera rotundifolia 30C',
    });
    expect(coughs.every((p) => !p.isMultiLine), isTrue);
    final bruises = await _byCondition(app, 'Bruises');
    expect(bruises.lines.single.steps.single.text, 'Arnica 200C 1D');
    await app.close(tester);
  }, variant: ios);

  testWidgets('an Excel workbook imports like a CSV', (tester) async {
    final app = await launchWithProtocols(tester);
    FilePickerPlatform.instance = FakePicker(
      FakeFile.bytes(
        'protocols.xlsx',
        buildXlsx([
          ['Condition', '1st Line', '2nd Line', 'Notes'],
          ['Fever', 'Belladonna 30C 3D', 'Aconite 200C', 'From the book'],
        ]),
      ),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('tab-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('protocols-add-menu')),
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('import-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('choose-protocol-file')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    final fever = await _byCondition(app, 'Fever');
    expect(fever.lines, hasLength(2));
    expect(fever.notes, 'From the book');
    await app.close(tester);
  }, variant: ios);

  testWidgets('a name settled in one import is settled the same way in the '
      'next', (tester) async {
    final app = await launchWithProtocols(tester);
    await _open(tester, 'Condition,Remedy\nFever,Brionia 30C\n');
    await tapAndSettle(tester, find.byKey(const ValueKey('check-names')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('name-Brionia-Bryonia alba')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );

    await _open(tester, 'Condition,Remedy\nCough,Brionia 200C\n');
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
