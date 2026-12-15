import 'package:aurum/domain/free_limit.dart';
import 'package:aurum/domain/product.dart';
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
      'Quantity',
      'Levels and the Reorder list',
      'Locations and cases',
      'Kits',
      'Finding things',
      'Changing and deleting',
      'iCloud',
      'Sharing with family',
      'Free and Pro',
      'Import and export',
      'Privacy',
    ]) {
      expect(helpSections.map((s) => s.title), contains(topic));
    }
  });

  test('states the real free limit and expiry window', () {
    expect(text, contains('holds $freeProductLimit products'));
    expect(expiringSoonDays, 90, reason: 'help says "within three months"');
    expect(text, contains('within three months'));
  });

  test('the name examples it gives really work', () {
    expect(text, contains('"arn"'));
    expect(searchRemedyNames('arn').first, 'Arnica montana');
    expect(text, contains('"nat-m" or "Natrium chloratum"'));
    expect(searchRemedyNames('nat-m').first, 'Natrum muriaticum');
    expect(searchRemedyNames('Natrium chloratum').first, 'Natrum muriaticum');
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
