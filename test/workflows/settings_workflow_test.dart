import 'package:aurum/app/providers.dart';
import 'package:aurum/features/help/help_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veralume_ui/design_system/design_system.dart';

import '../support/harness.dart';

void main() {
  testWidgets('the customer ID is at the bottom of Settings and copies on '
      'tap, for help with a purchase', (tester) async {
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
    final idRow = find.byKey(const ValueKey('customer-id'));
    await reveal(tester, idRow);

    // Below everything else, out of the way.
    final export = tester.getTopLeft(find.text('Export')).dy;
    expect(tester.getTopLeft(idRow).dy, greaterThan(export));
    expect(find.text(r'$RCAnonymousID:test-customer'), findsOneWidget);
    expect(
      find.descendant(of: idRow, matching: find.text('ID')),
      findsOneWidget,
    );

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

  testWidgets('Help is first in Settings, and its contents jump to each '
      'section', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('settings')));

    final help = tester.getTopLeft(find.byKey(const ValueKey('help-row'))).dy;
    final pro = tester.getTopLeft(find.text('Unlock Pro')).dy;
    expect(help, lessThan(pro));

    await tapAndSettle(tester, find.byKey(const ValueKey('help-row')));
    // A section far down: tapping it brings its heading to the top.
    final index = helpSections.indexWhere(
      (section) => section.title == 'Changing and deleting',
    );
    final heading = find.text('Changing and deleting').last;
    expect(tester.getTopLeft(heading).dy, greaterThan(852));
    await tapAndSettle(tester, find.byKey(ValueKey('help-contents-$index')));
    expect(tester.getTopLeft(heading).dy, lessThan(200));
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
