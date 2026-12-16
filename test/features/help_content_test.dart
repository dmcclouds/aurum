import 'dart:io';

import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/guide.dart';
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

  test('states the real free limit', () {
    expect(text, contains('holds $freeProductLimit products'));
    expect(text, contains('$freeGuideLimit guide;'));
  });

  test('the guide limits and buttons it names are the real ones', () {
    expect(text, contains('add up to $maxAnswers'));
    final editor = [
      'lib/features/guides/guide_editor_screen.dart',
      'lib/features/protocols/line_editor.dart',
    ].map((f) => File(f).readAsStringSync()).join();
    for (final label in [
      'Same ending as…',
      'Copy from…',
      '+ Or instead…',
      '+ If…',
      '+ Next…',
      '+ Instructions',
      '+ Not sure',
      'Try it',
      'Unlink',
    ]) {
      expect(text, contains(label.replaceFirst('+ Not sure', 'Not sure')));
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
      'template',
      'Ordered',
      'as a view',
      'Swipe a product',
      'Located in',
      'Numbered slots',
      'Edit location',
      'stays where it was',
      "maker's kit",
      'Reorder',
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
}
