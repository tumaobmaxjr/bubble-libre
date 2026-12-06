import 'package:flutter/rendering.dart';

/// A dashed 1 px outline with corners of [radius], painted over its child.
class DashedBorder extends CustomPainter {
  const DashedBorder(this.color, {required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    final box = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5), Radius.circular(radius)).scaleRadii();
    for (final line in (Path()..addRRect(box)).computeMetrics()) {
      for (var at = 0.0; at < line.length; at += 7) {
        canvas.drawPath(line.extractPath(at, at + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) => old.color != color || old.radius != radius;
}
