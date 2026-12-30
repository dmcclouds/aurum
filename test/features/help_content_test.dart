import 'dart:io';

import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/guide.dart';
import 'package:aurum/domain/protocol_text.dart';
import 'package:aurum/domain/remedy_catalog.dart';
import 'package:aurum/features/help/help_content.dart';
import 'package:flutter_test/flutter_test.dart';

/// The guide must stay true to the app. These check the facts it states
/// against the code that decides them.
void main() {
  final text = helpSections
      .expand((s) => [s.title, ...s.paragraphs])
      .join('\n');

  test('covers every main feature', () {
    for (final topic in [
      'Adding a remedy',
      'Combinations',
      'Potencies',
      'How many, and where',
      'To Buy',
      'Locations and cases',
      'Kits',
      'Finding things',
      'Changing and deleting',
      'iCloud',
      'Sharing with family',
      'Protocols',
      'Guides',
      'Free and Pro',
      'Import and export',
      'Privacy',
    ]) {
      expect(helpSections.map((s) => s.title), contains(topic));
    }
  });

  test('every topic is in exactly one group; Related names real topics', () {
    final grouped = [for (final (_, titles) in helpGroups) ...titles];
    expect(grouped.toSet(), hasLength(grouped.length));
    expect(grouped.toSet(), helpSections.map((s) => s.title).toSet());
    for (final MapEntry(:key, :value) in helpRelated.entries) {
      expect(helpSection(key), isNotNull, reason: key);
      for (final other in value) {
        expect(helpSection(other), isNotNull, reason: other);
        expect(other, isNot(key));
      }
    }
  });

  test('search: every word, any order, any case; a title counts', () {
    final hits = searchHelp('BARCODE scan');
    expect(hits, isNotEmpty);
    for (final (_, paragraph) in hits) {
      final lower = paragraph.toLowerCase();
      expect(lower, contains('barcode'));
      expect(lower, contains('scan'));
    }
    final titled = searchHelp('kits');
    expect(titled.first.$1.title, 'Kits');
    expect(searchHelp('   '), isEmpty);
    expect(searchHelp('zzqx'), isEmpty);
  });

  test('Help on editing before importing, and on protocols that cannot '
      'be read, names what the import screen shows', () {
    expect(text, contains('Edit there changes it first'));
    expect(text, contains('where it shows Edited'));
    expect(text, contains('Nothing is saved until you tap Import'));
    expect(text, contains('the others can be imported now'));
    final code = [
      'lib/features/protocols/protocol_preview.dart',
      'lib/features/protocols/protocol_editor.dart',
      'lib/features/protocols/protocol_import_screen.dart',
    ].map((f) => File(f).readAsStringSync()).join();
    for (final label in [
      "const Text('Edit')",
      "'Done'",
      "'Edited · '",
      'can be imported now',
    ]) {
      expect(code, contains(label), reason: label);
    }
  });

  test('states the real free limit', () {
    expect(
      text,
      contains(
        'holds $freeProductLimit products, $freeProtocolLimit '
        'protocols and $freeGuideLimit guide',
      ),
    );
  });

  test('the guide limits and buttons it names are the real ones', () {
    expect(text, contains('add up to $maxAnswers'));
    final editor = [
      'lib/features/guides/guide_editor_screen.dart',
      'lib/features/protocols/line_editor.dart',
      'lib/features/protocols/protocol_screen.dart',
      'lib/features/protocols/protocol_widgets.dart',
    ].map((f) => File(f).readAsStringSync()).join();
    for (final label in [
      'Go to a step in this guide',
      'Go to another guide',
      'Add a follow-up',
      'Starts with',
      'Remove the first step',
      'Choose one',
      'No better',
      'Copy from',
      '+ Or',
      'Add',
      'If',
      'Later',
      'Note for these remedies',
      'Or another potency',
      'Which potency to buy?',
      'One potency only',
      'Note for this step',
      'Group',
      'Try it',
      'Unlink',
    ]) {
      expect(text, contains(label));
      expect(editor, contains("'$label"), reason: label);
    }
  });

  test('the abbreviations it says a case shows are the real ones', () {
    expect(text, contains('Arn. or Nat-m.'));
    expect(remedyShortForm('Arnica montana'), 'Arn.');
    expect(remedyShortForm('Natrum muriaticum'), 'Nat-m.');
  });

  test('says nothing of what was removed', () {
    for (final gone in [
      'Level',
      'Expir',
      // Case templates; the protocol template is another thing.
      'as a template',
      'from a template',
      'Ordered',
      'as a view',
      'Swipe a product',
      'Located in',
      'Numbered slots',
      'Edit location',
      'stays where it was',
      "maker's kit",
      'Reorder',
      'Share several',
      'One How often for the group',
      'Comes with the guide',
    ]) {
      expect(text, isNot(contains(gone)), reason: gone);
    }
  });

  test('the name examples it gives really work', () {
    expect(text, contains('"arn"'));
    expect(searchRemedyNames('arn').first, 'Arnica montana');
    expect(text, contains('"nat-m" finds Natrum muriaticum'));
    expect(searchRemedyNames('nat-m').first, 'Natrum muriaticum');
  });

  test('names the sharing permissions Apple shows and Settings uses', () {
    // Apple's sharing screen offers these two; Settings shows the same.
    for (final words in ['Can make changes', 'View only']) {
      expect(text, contains(words));
    }
    expect(text, contains('Settings › Share with family'));
  });

  test('never strays into medical advice', () {
    final lower = text.toLowerCase();
    for (final word in [
      'treat',
      'cure',
      'symptom',
      'dose ',
      'dosage',
      'diagnos',
    ]) {
      expect(lower, isNot(contains(word)), reason: word);
    }
  });

  test('Help describes backups as the app makes them', () {
    final text = helpSection('Import and export')!.paragraphs.join(' ');
    // The page, its button and the warning, by the names on screen.
    expect(text, contains('Settings › Backup & Export › Back up'));
    expect(
      text,
      contains('everything in Aurum now is replaced, on every device'),
    );
    expect(text, contains('only in your own inventory'));
    for (final kept in [
      'products',
      // Locations, as the app names them.
      'locations',
      'learned barcodes',
      'protocols',
      'guides',
      'To Buy',
    ]) {
      expect(text, contains(kept));
    }
  });

  test('Help describes mixes, numbered lines and Reference as the editor '
      'has them', () {
    final text = helpSection('Protocols')!.paragraphs.join(' ');
    expect(text, contains('Group with'));
    expect(text, contains('never the same as its step'));
    expect(text, contains('Separate'));
    expect(text, contains('Reference says exactly where'));
    expect(text, contains('Lines are numbered'));
    expect(text, isNot(contains('renames')));
    expect(text, isNot(contains('spreadsheet')));
    expect(text, isNot(contains('decide later')));
    expect(
      helpSection('Guides')!.paragraphs.join(' '),
      contains('Source, Reference and Tags'),
    );
  });

  test('every example in Protocols as text reads cleanly, as written', () {
    final section = helpSection('Protocols as text')!;
    final examples = [for (final p in section.paragraphs) ?helpExample(p)];
    expect(examples, hasLength(12));
    for (final example in examples) {
      final text = example.startsWith('CONDITION:')
          ? '$example\nArnica 30C'
          : 'CONDITION: X\n$example';
      final read = readProtocolText(
        text,
        newId: () => 'x',
        now: DateTime.utc(2026),
      );
      expect(read.issues, isEmpty, reason: '$example\n${read.issues}');
      // The FLAG: example is left out, as Help says; every other reads.
      expect(
        read.flagged,
        example.contains('FLAG:') ? hasLength(1) : isEmpty,
        reason: example,
      );
    }
    // What it says is what the parser and the screens do.
    final words = section.paragraphs.join(' ');
    for (final keyword in [
      'CONDITION:',
      'AKA:',
      'SOURCE:',
      'REFERENCE:',
      'TAGS:',
      'NOTE:',
      'FAVORITE: yes',
      'FLAG:',
      'FREQUENCY:',
      'IF',
      'LATER',
      'LINE 1',
      'NOTE:',
      '---',
    ]) {
      expect(words, contains(keyword), reason: keyword);
    }
    expect(words, contains('Settings › Import › Protocols as text'));
    expect(words, contains('Export › Protocols'));
    expect(
      readProtocolText(
        'CONDITION: X\nArnica 200',
        newId: () => 'x',
        now: DateTime.utc(2026),
      ).numbersAlone,
      1,
      reason: 'a number alone is asked, as Help says',
    );
  });

  test('Help says how to paste protocols and copy the instructions for AI, '
      'as Import has them', () {
    final text = helpSection('Protocols as text')!.paragraphs.join(' ');
    final import = File(
      'lib/features/settings/import_export.dart',
    ).readAsStringSync();
    for (final label in ['Copy instructions for AI', 'Paste protocols']) {
      expect(text, contains(label));
      expect(import, contains("'$label'"), reason: label);
    }
    expect(text, contains('Aurum sends nothing anywhere'));
    expect(
      helpSection('Import and export')!.paragraphs.join(' '),
      contains('Paste protocols'),
    );
    final inventory =
        helpSection('Remedies')?.paragraphs.join(' ') ??
        helpSections.expand((s) => s.paragraphs).join(' ');
    expect(inventory, contains('says Out, with a red dot'));
  });
}
