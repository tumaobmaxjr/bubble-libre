import 'package:flutter/material.dart';

/// The BubbleLibre mark, "Bubble grid" (assets/brand/mark.svg): a graphite tile in either theme, four answer
/// bubbles, one marked yellow. Drawn, since the app has no SVG package. Up to 32 the spec thickens it
/// (mark-small.svg).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarkPainter(size <= 32));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.small);

  final bool small;

  static const _graphite = Color(0xFF1B1E21), _paper = Color(0xFFFBFBF8), _yellow = Color(0xFFFFE14D);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 44);
    canvas.drawRRect(RRect.fromRectXY(const Rect.fromLTWH(0, 0, 44, 44), 11, 11), Paint()..color = _graphite);
    final filled = small ? 4.9 : 4.6, ring = small ? 4.8 : 4.4;
    final stroke = Paint()
      ..color = _paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = small ? 3 : 2;
    canvas
      ..drawCircle(const Offset(14, 15), filled, Paint()..color = _yellow)
      ..drawCircle(const Offset(30, 15), ring, stroke)
      ..drawCircle(const Offset(14, 30), ring, stroke)
      ..drawCircle(const Offset(30, 30), filled, Paint()..color = _paper);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.small != small;
}
