import 'package:aurum/app/services.dart';
import 'package:aurum/domain/product.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

FakeReminderScheduler _scheduler(TestApp app) =>
    app.services.reminders as FakeReminderScheduler;

Future<void> _openSettings(WidgetTester tester) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('settings')));
  await reveal(tester, find.byKey(const ValueKey('expiry-reminders')));
}

bool _switchOn(WidgetTester tester) => tester
    .widget<Switch>(find.byKey(const ValueKey('expiry-reminders-switch')))
    .value;

void main() {
  // The test clock is 1 March 2026, 9:00.
  final arnica = testProduct(
    'a',
    'Arnica montana',
    potency: '30C',
  ).copyWith(expiresOn: () => const CalendarDate(2026, 6, 15));

  testWidgets('expiry reminders are off until turned on, then cover what '
      'expires', (tester) async {
    final app = TestApp.create();
    await app.repo.saveProduct(arnica);
    await app.launch(tester);
    await app.services.updateReminders();
    expect(_scheduler(app).scheduled, isEmpty, reason: 'off by default');

    await _openSettings(tester);
    expect(_switchOn(tester), isFalse);
    await tapAndSettle(tester, find.byKey(const ValueKey('expiry-reminders')));

    expect(_switchOn(tester), isTrue);
    final scheduled = _scheduler(app).scheduled!;
    expect(scheduled.single.id, 'expiry-2026-06');
    expect(scheduled.single.body, 'Arnica montana 30C expires in June.');
    expect(await app.repo.setting(AppServices.expiryRemindersKey), 'true');

    await tapAndSettle(tester, find.byKey(const ValueKey('expiry-reminders')));
    expect(_switchOn(tester), isFalse);
    expect(_scheduler(app).scheduled, isEmpty, reason: 'turning off cancels');
    await app.close(tester);
  }, variant: ios);

  testWidgets('if notifications are not allowed, reminders stay off and '
      'say where to allow them', (tester) async {
    final app = TestApp.create();
    _scheduler(app).allow = false;
    await app.launch(tester);
    await _openSettings(tester);

    await tapAndSettle(tester, find.byKey(const ValueKey('expiry-reminders')));
    expect(_switchOn(tester), isFalse);
    expect(
      find.text('Allow notifications for Aurum in the Settings app.'),
      findsOneWidget,
    );
    expect(await app.repo.setting(AppServices.expiryRemindersKey), isNull);
    await app.close(tester);
  }, variant: ios);

  testWidgets('a change to the inventory updates the reminders', (
    tester,
  ) async {
    final app = TestApp.create();
    await app.repo.setSetting(AppServices.expiryRemindersKey, 'true');
    await app.repo.saveProduct(arnica);
    await app.services.updateReminders();
    expect(_scheduler(app).scheduled!.single.id, 'expiry-2026-06');

    await app.repo.saveProduct(
      arnica.copyWith(expiresOn: () => const CalendarDate(2026, 9, 1)),
    );
    await app.services.updateReminders();
    expect(_scheduler(app).scheduled!.single.id, 'expiry-2026-09');
    await app.services.database.close();
  });
}
