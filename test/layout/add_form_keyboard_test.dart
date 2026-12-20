import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// iPhones in points: the screen, the status bar, and the keyboard with
/// its suggestion bar. The smallest still in use, a mini, and the common
/// size.
const _phones = [
  ('iPhone SE', Size(375, 667), 20.0, 260.0),
  ('iPhone mini', Size(375, 812), 50.0, 336.0),
  ('iPhone 16', Size(393, 852), 59.0, 336.0),
];

void main() {
  for (final (phone, size, statusBar, keyboard) in _phones) {
    testWidgets('$phone: Add opens with Name and Potency, and the potency '
        'chips, above the keyboard', (tester) async {
      final app = TestApp.create();
      await app.launch(tester);
      await tapAndSettle(tester, find.text('Add a remedy'));
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: statusBar * 3)
        ..viewInsets = FakeViewPadding(bottom: keyboard * 3);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('add-kit-tile')), findsOneWidget);
      final keyboardTop = size.height - keyboard;
      final name = tester.getRect(find.byKey(const ValueKey('name')));
      final potency = tester.getRect(find.byKey(const ValueKey('potency')));
      final chip = tester.getRect(find.widgetWithText(ChoiceChip, '6X'));
      expect(name.top, greaterThanOrEqualTo(statusBar));
      expect(potency.bottom, lessThanOrEqualTo(keyboardTop));
      expect(chip.bottom, lessThanOrEqualTo(keyboardTop), reason: phone);
      await app.close(tester);
    }, variant: ios);
  }
}
