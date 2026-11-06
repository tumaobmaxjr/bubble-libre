import 'package:flutter/material.dart';

import '../sheet/template.dart';
import '../theme.dart';

/// A small drawing of the printed sheet: markers, Name line, text and empty bubbles.
class SheetPreview extends StatelessWidget {
  const SheetPreview(this.template, {super.key});

  final Template template;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Preview of the sheet',
      image: true,
      // A tone step behind the page, so the white sheet has an edge in both themes without an outline.
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.palette.soft, borderRadius: BorderRadius.circular(8)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AspectRatio(
            aspectRatio: template.widthMm / template.heightMm,
            // Still a white page in dark mode, but dimmed: at this size it would glare.
            child: Opacity(
              opacity: Theme.of(context).brightness == Brightness.dark ? .8 : 1,
              child: ColoredBox(
                color: Palette.light.paper,
                child: CustomPaint(painter: _SheetPainter(template, Palette.light)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.t, this.p);
  final Palette p;
  final Template t;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / t.widthMm; // px per mm
    final ink = Paint()..color = p.ink;
    for (final square in t.markerSquaresMm().values) {
      canvas.drawRect(Rect.fromPoints(square[0] * k, square[2] * k), ink);
    }
    final line = Paint()
      ..color = p.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = (0.25 * k).clamp(0.5, 2);
    final name = t.nameBox;
    if (name != null) {
      canvas.drawLine(Offset(name.x, name.y + name.h) * k, Offset(name.x + name.w, name.y + name.h) * k, line);
    }
    for (final b in t.boxes) {
      canvas.drawRect(Rect.fromLTWH(b.x * k, b.y * k, b.w * k, b.h * k), line);
    }
    // A printed page stays white in dark mode: always the light palette.
    // Text as grey bars: at this size letters would be unreadable noise.
    final text = Paint()..color = p.faint;
    for (final s in t.texts) {
      var w = s.text.length * s.size * 0.55 * k;
      final h = s.size * 0.6 * k;
      // the quiz name is capped between the markers on the printed sheet; so is its bar
      if (s.text == t.name && s.align == 'center') {
        final room = (t.widthMm - 2 * (t.markerMarginMm + t.markerSizeMm + 2)) * k;
        if (w > room) w = room;
      }
      final x = switch (s.align) { 'center' => s.x * k - w / 2, 'right' => s.x * k - w, _ => s.x * k };
      canvas.drawRect(Rect.fromLTWH(x, s.y * k - h / 2, w, h), text);
    }
    final r = t.bubbleDiameterMm / 2 * k;
    for (final c in t.allCenters()) {
      canvas.drawCircle(c * k, r, line);
    }
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.t != t || old.p != p;
}
