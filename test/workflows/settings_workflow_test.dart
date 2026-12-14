import 'package:aurum/features/help/help_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

    await tapAndSettle(tester, idRow);
    expect(copied, r'$RCAnonymousID:test-customer');
    expect(find.text('Customer ID copied'), findsOneWidget);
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
}
