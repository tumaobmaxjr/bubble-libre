import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// The BubbleLibre mark (assets/brand/mark.svg) in ink. Drawn, since the app has no SVG package.
/// Keep it at 32 or larger: the spec thickens the strokes below that.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(context.palette.ink));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    canvas.drawCircle(const Offset(24, 24), 8, Paint()..color = color);
    final corner = Path()
      ..moveTo(6, 17.5)
      ..lineTo(6, 10.5)
      ..arcToPoint(const Offset(10.5, 6), radius: const Radius.circular(4.5))
      ..lineTo(17.5, 6);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round;
    // The same corner, a quarter turn at a time around the centre.
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(corner, stroke);
      canvas
        ..translate(24, 24)
        ..rotate(pi / 2)
        ..translate(-24, -24);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
