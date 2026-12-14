import 'dart:async';

import 'package:aurum/features/capture/camera_frame.dart';
import 'package:aurum/features/capture/capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void main() {
  const phone = Size(393, 760);

  group('frameRect', () {
    test('is centred across the view and inside it', () {
      for (final forLabel in [true, false]) {
        final frame = frameRect(phone, forLabel: forLabel);
        expect(frame.center.dx, closeTo(phone.width / 2, 0.01));
        expect((Offset.zero & phone).contains(frame.topLeft), isTrue);
        expect((Offset.zero & phone).contains(frame.bottomRight), isTrue);
      }
    });

    test('a label frame is taller than a barcode frame', () {
      expect(
        frameRect(phone, forLabel: true).height,
        greaterThan(frameRect(phone, forLabel: false).height),
      );
    });
  });

  group('regionInPhoto', () {
    test('a photo the same shape as the view maps straight across', () {
      const view = Size(300, 600);
      const frame = Rect.fromLTWH(30, 150, 240, 120);
      final region = regionInPhoto(view, frame, 0.5, margin: 0);
      expect(region.left, closeTo(0.1, 1e-9));
      expect(region.top, closeTo(0.25, 1e-9));
      expect(region.width, closeTo(0.8, 1e-9));
      expect(region.height, closeTo(0.2, 1e-9));
    });

    test('allows for the part of a taller photo cropped off screen', () {
      // A 9:16 photo filling a 300 x 400 view is shown 300 x 533, with
      // 66.7 points cut off above and below.
      const view = Size(300, 400);
      const frame = Rect.fromLTWH(0, 100, 300, 200);
      final region = regionInPhoto(view, frame, 9 / 16, margin: 0);
      final shownHeight = 300 / (9 / 16);
      final cut = (shownHeight - 400) / 2;
      expect(region.left, closeTo(0, 1e-9));
      expect(region.width, closeTo(1, 1e-9));
      expect(region.top, closeTo((100 + cut) / shownHeight, 1e-9));
      expect(region.height, closeTo(200 / shownHeight, 1e-9));
    });

    test('widens by the margin but never leaves the photo', () {
      const view = Size(300, 600);
      final region = regionInPhoto(
        view,
        const Rect.fromLTWH(0, 10, 300, 100),
        0.5,
      );
      expect(region.left, 0);
      expect(region.right, 1);
      expect(region.top, 0, reason: 'clamped: the margin reaches above');
      expect(region.bottom, closeTo(110 / 600 + 0.04, 1e-9));
    });
  });

  testWidgets('the label camera explains itself when there is no camera, '
      'and still offers Photos', (tester) async {
    final app = TestApp.create();
    await app.launch(tester);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const LabelCameraScreen()),
      ),
    );
    await settle(tester);

    expect(find.text('Read label'), findsOneWidget);
    expect(find.byKey(const ValueKey('camera-unavailable')), findsOneWidget);
    expect(find.byKey(const ValueKey('label-from-photos')), findsOneWidget);
    await app.close(tester);
  }, variant: ios);
}
