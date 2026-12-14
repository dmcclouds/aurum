import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:veralume_ui/design_system/design_system.dart';

/// Where the frame sits in a camera view of [view] size: centred, a little
/// above the middle so the thumb-reach controls below stay clear.
///
/// A barcode frame is wide and short; a label frame is taller, to fit a
/// name, potency and maker.
Rect frameRect(Size view, {required bool forLabel}) {
  final width = math.min(view.width * 0.86, 420.0);
  final height = forLabel ? width * 0.66 : width * 0.5;
  final top = (view.height - height) * 0.42;
  return Rect.fromLTWH((view.width - width) / 2, top, width, height);
}

/// Converts [frame], drawn over a camera preview that fills [view] the way
/// [BoxFit.cover] does, into the matching part of the photo: fractions of
/// its width and height, from the top left of the upright image.
///
/// [imageAspect] is the photo's width over height as held (portrait is
/// under 1). The result is widened by [margin] on every side, so a label
/// a little outside the lines is still read, and kept inside the photo.
Rect regionInPhoto(
  Size view,
  Rect frame,
  double imageAspect, {
  double margin = 0.04,
}) {
  final viewAspect = view.width / view.height;
  final Size shown = viewAspect > imageAspect
      ? Size(view.width, view.width / imageAspect)
      : Size(view.height * imageAspect, view.height);
  final dx = (view.width - shown.width) / 2;
  final dy = (view.height - shown.height) / 2;
  final left = (frame.left - dx) / shown.width - margin;
  final top = (frame.top - dy) / shown.height - margin;
  final right = (frame.right - dx) / shown.width + margin;
  final bottom = (frame.bottom - dy) / shown.height + margin;
  return Rect.fromLTRB(
    left.clamp(0.0, 1.0),
    top.clamp(0.0, 1.0),
    right.clamp(0.0, 1.0),
    bottom.clamp(0.0, 1.0),
  );
}

/// Dims the camera view outside [frame] and outlines it, with [hint] below,
/// so it is clear where to hold the label or barcode.
class CameraFrame extends StatelessWidget {
  const CameraFrame({super.key, required this.frame, required this.hint});

  final Rect frame;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _FramePainter(frame)),
          ),
        ),
        Positioned(
          left: PasSpacing.page,
          right: PasSpacing.page,
          top: frame.bottom + PasSpacing.comfortable,
          child: Text(
            hint,
            key: const ValueKey('camera-hint'),
            textAlign: TextAlign.center,
            style: PasTypography.bodyStandard.copyWith(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.frame);

  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final window = RRect.fromRectAndRadius(frame, const Radius.circular(16));
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(window);
    canvas.drawPath(outside, Paint()..color = Colors.black54);

    // Corner marks rather than a full box: they read as "aim here" and
    // stay visible on a white label.
    final corner = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const arm = 28.0;
    final r = frame;
    for (final (x, y, sx, sy) in [
      (r.left, r.top, 1.0, 1.0),
      (r.right, r.top, -1.0, 1.0),
      (r.left, r.bottom, 1.0, -1.0),
      (r.right, r.bottom, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + sy * arm)
          ..lineTo(x, y + sy * 8)
          ..quadraticBezierTo(x, y, x + sx * 8, y)
          ..lineTo(x + sx * arm, y),
        corner,
      );
    }
    canvas.drawRRect(
      window,
      Paint()
        ..color = Colors.white38
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame;
}
