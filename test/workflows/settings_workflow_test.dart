import 'package:aurum/app/providers.dart';
import 'package:aurum/features/help/help_content.dart';
import 'package:aurum/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../support/harness.dart';

void main() {
  testWidgets('the version and build show at the foot of Settings', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Aurum',
      packageName: 'app.aurum',
      version: '1.0.0',
      buildNumber: '42',
      buildSignature: '',
    );
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    final version = find.byKey(const ValueKey('app-version'));
    await reveal(tester, version);
    expect(find.text('Aurum 1.0.0 (42)'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('Copy ID, under Aurum Pro, copies the purchase ID without '
      'showing it', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    final app = TestApp.create();
    await app.launch(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    final idRow = find.byKey(const ValueKey('copy-id'));
    await reveal(tester, idRow);

    // With the other purchase rows, above Display; the ID is never shown.
    expect(
      tester.getTopLeft(idRow).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('appearance'))).dy),
    );
    expect(find.text(r'$RCAnonymousID:test-customer'), findsNothing);
    expect(find.text('Copy ID'), findsOneWidget);

    await tapAndSettle(tester, idRow);
    expect(copied, r'$RCAnonymousID:test-customer');
    expect(find.text('ID copied'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Display is Automatic on a fresh install: a dark iPhone shows '
      'dark, and nothing is stored', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('appearance')));

    final control = tester.widget<PasSegmentedControl<ThemeMode>>(
      find.byKey(const ValueKey('appearance')),
    );
    expect(control.groupValue, ThemeMode.system);
    expect(
      Theme.of(
        tester.element(find.byKey(const ValueKey('appearance'))),
      ).brightness,
      Brightness.dark,
    );
    expect(await app.repo.setting(appearanceKey), isNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Display: Light or Dark whatever the iPhone uses, and '
      'Automatic follows it again', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('appearance')));
    Brightness shown() => Theme.of(
      tester.element(find.byKey(const ValueKey('appearance'))),
    ).brightness;

    // Automatic until chosen: the iPhone is light.
    expect(shown(), Brightness.light);

    await tapAndSettle(tester, find.byKey(const ValueKey('appearance-dark')));
    expect(shown(), Brightness.dark);
    expect(await app.repo.setting(appearanceKey), 'dark');

    // Automatic again follows the iPhone, and stores nothing.
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('appearance-automatic')),
    );
    expect(shown(), Brightness.light);
    expect(await app.repo.setting(appearanceKey), isNull);

    // Light stays light when the iPhone turns dark.
    await tapAndSettle(tester, find.byKey(const ValueKey('appearance-light')));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await settle(tester);
    expect(shown(), Brightness.light);
    await app.close(tester);
  }, variant: ios);

  testWidgets('Help is first in Settings: topics in groups, each on its '
      'own page with Related; search finds a paragraph', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));

    final help = tester.getTopLeft(find.byKey(const ValueKey('help-row'))).dy;
    final pro = tester.getTopLeft(find.text('Unlock Pro')).dy;
    expect(help, lessThan(pro));
    // The privacy policy, under Help, as Apple asks: Aurum's own page.
    final privacy = tester
        .getTopLeft(find.byKey(const ValueKey('privacy-row')))
        .dy;
    expect(privacy, greaterThan(help));
    expect(privacy, lessThan(pro));
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect('$privacyPolicyUrl', 'https://xaleth.com/aurum-privacy');

    await tapAndSettle(tester, find.byKey(const ValueKey('help-row')));
    // Every topic is listed, under its group.
    for (final (group, titles) in helpGroups) {
      await reveal(tester, find.byKey(ValueKey('help-topic-${titles.last}')));
      expect(find.text(group.toUpperCase()), findsOneWidget);
      for (final title in titles) {
        expect(find.byKey(ValueKey('help-topic-$title')), findsOneWidget);
      }
    }
    // A topic opens on a page of its own: its paragraphs, then Related.
    await reveal(tester, find.byKey(const ValueKey('help-topic-Kits')));
    await tapAndSettle(tester, find.byKey(const ValueKey('help-topic-Kits')));
    final kits = helpSection('Kits')!;
    expect(find.text(kits.paragraphs.first), findsOneWidget);
    expect(find.text(helpSection('Guides')!.paragraphs.first), findsNothing);
    await reveal(
      tester,
      find.byKey(const ValueKey('help-related-Locations and cases')),
    );
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('help-related-Locations and cases')),
    );
    expect(
      find.text(helpSection('Locations and cases')!.paragraphs.first),
      findsOneWidget,
    );
    await goBack(tester);
    await goBack(tester);

    // Search: every word, in any paragraph; a result opens its topic.
    await enter(tester, find.byKey(const ValueKey('help-search')), 'erase');
    final results = find.byKey(const ValueKey('help-results'));
    final hit = searchHelp('erase').first;
    expect(
      find.descendant(of: results, matching: find.text(hit.$1.title)),
      findsOneWidget,
    );
    await tapAndSettle(
      tester,
      find.descendant(of: results, matching: find.text(hit.$1.title)),
    );
    await reveal(tester, find.text(hit.$2));
    expect(find.text(hit.$2), findsOneWidget);
    await goBack(tester);
    await enter(
      tester,
      find.byKey(const ValueKey('help-search')),
      'zzqx nothing',
    );
    expect(find.text('No results for “zzqx nothing”'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);

  testWidgets('iCloud sync is on by default; turning it off asks first and '
      'stays off', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
    await reveal(tester, find.byKey(const ValueKey('sync-switch')));
    Switch toggle() =>
        tester.widget<Switch>(find.byKey(const ValueKey('sync-switch')));
    expect(toggle().value, isTrue);

    // Cancelling keeps it on.
    await tapAndSettle(tester, find.byKey(const ValueKey('sync-switch')));
    expect(find.text('Turn off iCloud sync?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(toggle().value, isTrue);

    await tapAndSettle(tester, find.byKey(const ValueKey('sync-switch')));
    await tapAndSettle(tester, find.text('Turn off'));
    expect(toggle().value, isFalse);
    expect(find.byKey(const ValueKey('sync-row')), findsNothing);
    expect(await app.services.sync.isOn(), isFalse);

    // On again needs no question.
    await tapAndSettle(tester, find.byKey(const ValueKey('sync-switch')));
    expect(toggle().value, isTrue);
    expect(await app.services.sync.isOn(), isTrue);
    await app.close(tester);
  }, variant: ios);

  for (final pro in [false, true]) {
    testWidgets('Settings › Aurum Pro reads '
        '${pro ? 'Pro unlocked' : 'Unlock Pro'}', (tester) async {
      final app = TestApp.create(pro: pro);
      await app.launch(tester);
      await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
      await reveal(
        tester,
        pro
            ? find.text('Pro unlocked')
            : find.byKey(const ValueKey('unlock-pro')),
      );
      if (pro) {
        expect(find.text('Pro unlocked'), findsOneWidget);
        expect(find.byKey(const ValueKey('unlock-pro')), findsNothing);
      } else {
        expect(find.byKey(const ValueKey('unlock-pro')), findsOneWidget);
        expect(find.text('0 of 20 free products used'), findsOneWidget);
        expect(find.text('Pro unlocked'), findsNothing);
      }
      await app.close(tester);
    }, variant: ios);
  }
}
