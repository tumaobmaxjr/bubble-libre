import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../sheet/layout.dart' show textMm;
import '../sheet/pdf.dart' show SheetInfo, panelTop, panelX, sheetMeta, sheetTicks;
import '../sheet/template.dart';
import '../theme.dart';

/// A small drawing of the printed sheet: markers, Name line, text and empty bubbles.
class SheetPreview extends StatelessWidget {
  const SheetPreview(this.template, {super.key, this.info = const SheetInfo()});

  final Template template;
  final SheetInfo info;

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
                child: CustomPaint(painter: _SheetPainter(template, Palette.light, info)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.t, this.p, this.info);
  final Palette p;
  final SheetInfo info;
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
      if (s.text == t.name && s.align == 'center' && s.size == 4.5) continue; // drawn left, in the header
      var w = s.text.length * s.size * 0.55 * k;
      final h = s.size * 0.6 * k;
      final x = switch (s.align) { 'center' => s.x * k - w / 2, 'right' => s.x * k - w, _ => s.x * k };
      canvas.drawRect(Rect.fromLTWH(x, s.y * k - h / 2, w, h), text);
    }
    // header: mark, meta line, quiz name, class, rule (as sheet/pdf.dart prints them)
    canvas.drawRect(Rect.fromLTWH(22 * k, 8.9 * k, 4.2 * k, 4.2 * k), ink);
    canvas.drawRect(Rect.fromLTWH(27.8 * k, 10 * k, sheetMeta(t, info).length * 1.5 * k, 2 * k), text);
    final classLeft = info.classes.isEmpty ? t.widthMm - 22 : t.widthMm - 22 - (info.classes.length == 1 ? 2.6 + 1.85 + math.min(info.classes.first.$1.length * 2.0, 62) : 33.5);
    if (info.classes.length == 1) {
      canvas.drawRect(Rect.fromLTWH(classLeft * k, 15.7 * k, 2.6 * k, 2.6 * k), Paint()..color = Color(0xFF000000 | info.classes.first.$2));
      canvas.drawRect(Rect.fromLTRB((classLeft + 4.45) * k, 15.5 * k, (t.widthMm - 22) * k, 18.5 * k), text);
    }
    canvas.drawRect(Rect.fromLTWH(22 * k, 15.5 * k, math.min(t.name.length * 2.2, classLeft - 26) * k, 3 * k), text);
    if (info.classes.length > 1) {
      canvas.drawLine(Offset((t.widthMm - 22 - 32) * k, 18.4 * k), Offset((t.widthMm - 22) * k, 18.4 * k), line);
    }
    for (final r in sheetTicks(t, (n) => textMm(n, 2.8))) {
      canvas.drawRect(Rect.fromLTWH(r.left * k, r.top * k, r.width * k, r.height * k), ink);
    }
    canvas.drawLine(Offset(20 * k, 22 * k), Offset((t.widthMm - 20) * k, 22 * k), line);
    // side panel: the teacher's note, then the mark legend
    final x0 = panelX(t), right = t.widthMm - 20;
    var y = panelTop(t);
    if (info.instructions.trim().isNotEmpty && t.perPage > 1) {
      canvas.drawRect(Rect.fromLTWH(x0 * k, y * k, .53 * k, 4.2 * k), ink);
      canvas.drawRect(Rect.fromLTWH((x0 + 2.65) * k, (y + 1) * k, (right - x0 - 2.65) * k, 2.2 * k), text);
      y += 5.5;
    } else if (info.instructions.trim().isNotEmpty) {
      final lines = (info.instructions.trim().length * 1.9 / (right - x0 - 2.65)).ceil();
      final h = 5.2 + lines * 4.8;
      canvas.drawRect(Rect.fromLTWH(x0 * k, y * k, .53 * k, h * k), ink);
      canvas.drawRect(Rect.fromLTWH((x0 + 2.65) * k, (y + 1) * k, 30 * k, 2 * k), text);
      canvas.drawRect(Rect.fromLTWH((x0 + 2.65) * k, (y + 5.5) * k, (right - x0 - 2.65) * k, (h - 6) * k), text);
      y += h + 3.5;
    }
    canvas.drawRect(Rect.fromLTWH(x0 * k, (y + 1) * k, 9 * k, 2 * k), text);
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(Offset((x0 + 12.2 + i * 12.2 + 2.25) * k, (y + 2.5) * k), 2.25 * k, line);
    }
    canvas.drawRect(Rect.fromLTWH(x0 * k, (y + 6.5) * k, 38 * k, 2 * k), text);

    final r = t.bubbleDiameterMm / 2 * k;
    for (final c in t.allCenters()) {
      canvas.drawCircle(c * k, r, line);
    }
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.t != t || old.p != p || old.info != info;
}
