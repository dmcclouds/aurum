import 'dart:io';

import 'package:aurum/domain/protocol.dart';
import 'package:aurum/domain/protocol_text.dart';
import 'package:aurum/features/common/widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/file_picker_fake.dart';
import '../support/harness.dart';
import 'protocols_workflow_test.dart' show launchWithProtocols;

/// Records what is shared; returns the paths of the files.
List<Map<Object?, Object?>> _recordShares(WidgetTester tester) {
  final sent = <Map<Object?, Object?>>[];
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    sent.add(call.arguments as Map<Object?, Object?>);
    return 'dev.fluttercommunity.plus/share/unavailable';
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    ),
  );
  return sent;
}

String _sharedText(Map<Object?, Object?> share) =>
    File((share['paths']! as List).single as String).readAsStringSync();

Future<void> _openImport(WidgetTester tester) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
  await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
}

Future<void> _choose(WidgetTester tester, String name, String text) async {
  FilePickerPlatform.instance = FakePicker(FakeFile(name, text));
  await tapAndSettle(tester, find.byKey(const ValueKey('choose-file')));
}

void main() {
  testWidgets('protocols as text: every line to fix is listed and nothing '
      'is added; numbers alone read as C when the user says; a clean file '
      'goes on to choosing, and Import adds them', (tester) async {
    final app = TestApp.create(pro: true);
    await app.launch(tester);
    await _openImport(tester);

    await _choose(
      tester,
      'Protocols.txt',
      'CONDITION: Burns\n'
          'Thuja 30C # (Cantharis 200 + Arsenicum album 200)\n'
          '  FREQUENCY: e3H\n'
          'IF\n'
          '  Urtica urens 30C\n'
          '---\n'
          'CONDITION: Cough\n'
          'Drosera 30C and Bryonia 30C\n',
    );
    final issues = find.byKey(const ValueKey('protocol-issues'));
    expect(find.text('3 TO FIX'), findsOneWidget);
    for (final line in ['Line 2', 'Line 4', 'Line 8']) {
      expect(
        find.descendant(of: issues, matching: find.text(line)),
        findsOneWidget,
      );
    }
    expect(find.text('Say when, after IF: e.g. IF pain.'), findsOneWidget);
    expect(find.textContaining('Nothing has been added'), findsOneWidget);
    expect(await app.repo.protocols(), isEmpty);

    // Numbers alone: the user says they are C; that line reads now.
    await tapAndSettle(tester, find.byKey(const ValueKey('numbers-are-c')));
    expect(find.text('2 TO FIX'), findsOneWidget);
    expect(
      find.descendant(of: issues, matching: find.text('Line 2')),
      findsNothing,
    );

    // Fixed in the file and chosen again, numbers still read as C: on to
    // choosing which to add.
    FilePickerPlatform.instance = FakePicker(
      FakeFile(
        'Protocols.txt',
        'CONDITION: Burns\n'
            'Thuja 30C # (Cantharis 200 + Arsenicum album 200)\n'
            '  FREQUENCY: e3H\n'
            'IF blisters\n'
            '  Urtica urens 30C\n'
            '---\n'
            'CONDITION: Cough\n'
            'Drosera 30C AND Bryonia 30C\n',
      ),
    );
    await tapAndSettle(tester, find.text('Choose again'));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 2 protocols.'), findsOneWidget);
    final saved = await app.repo.protocols();
    final burns = saved.firstWhere((p) => p.condition == 'Burns');
    final step = burns.lines.single.steps.first;
    expect(step.taken, Taken.alternately);
    expect(step.remedies.last.groupTaken, Taken.mixed);
    expect(step.remedies.last.label, 'Cantharis 200C + Arsenicum album 200C');
    expect(burns.lines.single.steps.last.onlyIf, 'blisters');
    await app.close(tester);
  }, variant: ios);

  testWidgets('Export › Protocols writes every protocol as text that reads '
      'back the same; Import offers the template, which reads cleanly', (
    tester,
  ) async {
    final sent = _recordShares(tester);
    final app = await launchWithProtocols(
      tester,
      protocols: [
        Protocol(
          id: 'b',
          conditions: const ['Burns'],
          source: 'My notes',
          reference: 'p. 12',
          lines: [
            ProtocolLine(
              steps: [
                ProtocolStep(
                  taken: Taken.alternately,
                  frequency: 'e3H',
                  remedies: [
                    StepRemedy.read('Thuja 30C'),
                    StepRemedy.read(
                      'Cantharis 200C',
                    ).groupWith([StepRemedy.read('Ledum 30C')], Taken.either),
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
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await tapAndSettle(tester, find.byKey(const ValueKey('backup-export-row')));
    await tapAndSettle(tester, find.byKey(const ValueKey('export-protocols')));
    final path = (sent.single['paths']! as List).single as String;
    expect(path, endsWith('.txt'));
    final text = _sharedText(sent.single);
    expect(
      text,
      contains(
        'Thuja occidentalis 30C ALTERNATE (Cantharis 200C OR Ledum palustre '
        '30C)',
      ),
    );
    final back = readProtocolText(text, newId: () => 'n', now: DateTime.now());
    expect(back.issues, isEmpty);
    expect(back.protocols.single.reference, 'p. 12');

    await tapAndSettle(tester, find.byType(BackButton).first);
    await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-template')));
    await tapAndSettle(tester, find.byKey(const ValueKey('get-template')));
    expect(sent, hasLength(2));
    expect(_sharedText(sent.last), protocolTextTemplate);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Copy instructions for AI copies them; Paste protocols reads '
      'an AI reply from the clipboard like a file, lists what to fix, and '
      'Paste again goes on to choosing', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String?;
          case 'Clipboard.getData':
            return clipboard == null ? null : {'text': clipboard};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final app = TestApp.create(pro: true);
    await app.launch(tester);
    await _openImport(tester);

    // Nothing copied yet.
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-protocols')));
    expect(
      find.text('Nothing to paste. Copy your protocols first.'),
      findsOneWidget,
    );

    await tapAndSettle(tester, find.byKey(const ValueKey('protocol-template')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('copy-ai-instructions')),
    );
    expect(clipboard, protocolAiInstructions);
    expect(find.textContaining('Instructions copied'), findsOneWidget);

    // The chat's reply, with a line to fix.
    clipboard =
        'Here you go:\n```\nCONDITION: Cough\n\nDrosera rotundifolia 30C\n'
        'IF\n  Bryonia alba 30C\n```\nAnything else?';
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-protocols')));
    expect(find.text('Pasted text'), findsOneWidget);
    expect(find.text('1 TO FIX'), findsOneWidget);
    expect(find.textContaining('paste again'), findsOneWidget);
    expect(await app.repo.protocols(), isEmpty);

    clipboard =
        '```\nCONDITION: Cough\n\nDrosera rotundifolia 30C\n'
        'IF dry\n  Bryonia alba 30C\n---\nCONDITION: Fever\n\n'
        'Belladonna 30C\n```';
    await tapAndSettle(tester, find.text('Paste again'));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 2 protocols.'), findsOneWidget);
    final saved = await app.repo.protocols();
    expect(saved.map((p) => p.condition).toSet(), {'Cough', 'Fever'});
    await app.close(tester);
  }, variant: ios);

  testWidgets('what reads cleanly can be imported while the rest is listed '
      'to fix; Edit in Preview changes a protocol before importing it, '
      'saving nothing until Import', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return clipboard == null ? null : {'text': clipboard};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final app = TestApp.create(pro: true);
    await app.launch(tester);
    await _openImport(tester);
    const fever = 'CONDITION: Fever\nSOURCE: Dr. Lee\n\nBelladonna 30C\n';
    clipboard = fever;
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-protocols')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(await app.repo.protocols(), hasLength(1));

    // The same Fever again, and a Cough with an IF that says no when.
    // Importing went back to Settings.
    await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
    clipboard =
        '$fever---\nCONDITION: Cough\nSOURCE: My notes\n\n'
        'Drosera rotundifolia 30C\nIF\n  Bryonia alba 30C\n';
    await tapAndSettle(tester, find.byKey(const ValueKey('paste-protocols')));
    final bad = find.byKey(const ValueKey('import-unreadable'));
    expect(find.text('1 CAN’T BE READ'), findsOneWidget);
    expect(
      find.descendant(of: bad, matching: find.text('Cough · My notes')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bad,
        matching: find.text('Line 10: Say when, after IF: e.g. IF pain.'),
      ),
      findsOneWidget,
    );
    // The Fever is the user's word for word: left unticked, nothing to
    // import yet. Only it can be ticked; the Cough has no row of its own.
    expect(find.textContaining('Already in your Fever'), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-protocol-1')), findsNothing);
    expect(
      tester
          .widget<MainButton>(find.byKey(const ValueKey('import-protocols-go')))
          .onPressed,
      isNull,
    );

    // Edit from Preview: the editor, before importing, with Done.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('preview-protocol-0')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-preview-edit')),
    );
    expect(find.text('Edit before importing'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('protocol-name')),
        matching: find.byType(EditableText),
      ),
      'Dr. Lee, 2nd ed.',
    );
    await tapAndSettle(tester, find.byKey(const ValueKey('save')));
    // Back on the list: edited, now new, so ticked; nothing saved yet.
    expect(find.text('Edit before importing'), findsNothing);
    expect(find.textContaining('Edited · '), findsOneWidget);
    expect(find.text('Fever · Dr. Lee, 2nd ed.'), findsOneWidget);
    expect(find.textContaining('Already in your Fever'), findsNothing);
    expect((await app.repo.protocols()).single.source, 'Dr. Lee');

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect(find.text('Imported 1 protocol.'), findsOneWidget);
    final saved = await app.repo.protocols();
    expect(saved.map((p) => p.source).toSet(), {'Dr. Lee', 'Dr. Lee, 2nd ed.'});
    expect(saved.where((p) => p.condition == 'Cough'), isEmpty);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a protocol marked FLAG: is left out and only counted; a file '
      'of flagged ones alone says there is nothing to import', (tester) async {
    final app = TestApp.create(pro: true);
    await app.launch(tester);
    await _openImport(tester);
    await _choose(
      tester,
      'Book.txt',
      'CONDITION: Fever\n\nBelladonna 30C\n'
          '---\n'
          'CONDITION: Abscess\n'
          'FLAG: # has nothing after it.\n\n'
          'Hypericum 200C MIXED Arsenicum album 200C #\n'
          '---\n'
          'CONDITION: Cough\n\nDrosera rotundifolia 30C\n',
    );
    // On to choosing, with no problem listed: Abscess has no row.
    expect(find.byKey(const ValueKey('import-unreadable')), findsNothing);
    expect(find.text('2 of 2 protocols'.toUpperCase()), findsOneWidget);
    expect(find.textContaining('Abscess'), findsNothing);
    final counts = find.byKey(const ValueKey('import-counts'));
    expect(
      find.descendant(of: counts, matching: find.text('flagged, left out')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: counts,
        matching: find.text('Marked FLAG: in the file'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('import-protocols-go')),
    );
    expect((await app.repo.protocols()).map((p) => p.condition).toSet(), {
      'Fever',
      'Cough',
    });

    await tapAndSettle(tester, find.byKey(const ValueKey('import-row')));
    await _choose(
      tester,
      'Flagged.txt',
      'CONDITION: Abscess\nFLAG: unclear\n\nHepar sulph 6C\n',
    );
    expect(
      find.text(
        'That file has only flagged protocols (FLAG:), so there is nothing '
        'to import.',
      ),
      findsOneWidget,
    );
    expect(await app.repo.protocols(), hasLength(2));
    await app.close(tester);
  }, variant: ios);
}
