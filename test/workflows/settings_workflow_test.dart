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
    final help = tester.getTopLeft(find.text('Help')).dy;
    expect(tester.getTopLeft(idRow).dy, greaterThan(help));
    expect(find.text(r'$RCAnonymousID:test-customer'), findsOneWidget);

    await tapAndSettle(tester, idRow);
    expect(copied, r'$RCAnonymousID:test-customer');
    expect(find.text('Customer ID copied'), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
