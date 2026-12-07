/// The corner squares the camera has read, drawn on the sheet's own markers (camera-live spec, C).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../engine/capture.dart';
import '../engine/phone/capture_gate.dart';
import '../sheet/template.dart' show markerBlock;
import 'frame_to_view.dart';

/// Corner (0 TL, 1 TR, 2 BR, 3 BL) to its marker's four points, in [frame] pixels.
class CornerReadings extends ValueNotifier<Map<int, List<Offset>>> {
  CornerReadings() : super(const {});

  /// The board's "1 s", plus the reading cadence (about 0.53 s), so that one missed read never blinks a square.
  static const hold = Duration(milliseconds: 1200);

  Size frame = Size.zero;
  final _timers = <int, Timer>{};

  void add(FrameInfo info) {
    final found = <int, List<Offset>>{};
    for (final (id, points) in info.markers) {
      final corner = id ~/ markerBlock;
      if (corner > 3) continue; // not a corner marker
      if (found.containsKey(corner)) return clear(); // two sheets: the hint says what to do
      found[corner] = points;
    }
    if (found.isEmpty) return;
    frame = info.size;
    for (final corner in found.keys) {
      _timers[corner]?.cancel();
      _timers[corner] = Timer(hold, () => value = {...value}..remove(corner));
    }
    value = {...value, ...found};
  }

  void clear() {
    for (final t in _timers.values) {
      t.cancel();
    }
    value = const {};
  }

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }
}

/// Paints [readings] over the preview of [source]; it must be laid out in the preview's own box.
class FoundCorners extends StatelessWidget {
  const FoundCorners(this.readings, this.source, {super.key});
  final CornerReadings readings;
  final CaptureSource source;

  @override
  Widget build(BuildContext context) {
    final glide = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 400);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) => ValueListenableBuilder(
            valueListenable: readings,
            // nothing read, nothing built: an animation would run on every rebuild of the screen
            builder: (context, found, _) => found.isEmpty
                ? const SizedBox.shrink()
                : TweenAnimationBuilder(
                    tween: _Quads({
                      for (final MapEntry(key: corner, value: points) in found.entries)
                        corner: [for (final p in points) frameToView(p, readings.frame, source.frameTurns, source.previewSize, box.biggest)]
                    }),
                    duration: glide,
                    builder: (context, quads, _) => CustomPaint(size: box.biggest, painter: FoundPainter(quads)),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Each square moves from where it was; a new one appears in place, a gone one goes.
class _Quads extends Tween<Map<int, List<Offset>>> {
  _Quads(Map<int, List<Offset>> end) : super(end: end);

  // not Tween's own, which gives `begin` at 0: a square just read, or just gone, shows at once
  @override
  Map<int, List<Offset>> transform(double t) => lerp(t);

  @override
  Map<int, List<Offset>> lerp(double t) => {
        for (final MapEntry(key: corner, value: to) in end!.entries)
          corner: [for (var i = 0; i < to.length; i++) Offset.lerp(begin?[corner]?[i] ?? to[i], to[i], t)!]
      };
}

/// A filled square with a white edge and a white tick on each read marker: the shape is the sign, green only adds to
/// it. With all four, an outline joins their outer corners.
class FoundPainter extends CustomPainter {
  const FoundPainter(this.quads);

  /// In this canvas's coordinates.
  final Map<int, List<Offset>> quads;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    if (quads.length == 4) {
      // a marker's point of the same index as its corner is the one nearest the sheet's corner
      canvas.drawPath(Path()..addPolygon([for (var c = 0; c < 4; c++) quads[c]![c]], true),
          stroke..color = const Color(0xFF5EE39A)..strokeWidth = 3);
    }
    for (final q in quads.values) {
      final centre = (q[0] + q[1] + q[2] + q[3]) / 4;
      final grown = [for (final p in q) p + (p - centre) / ((p - centre).distance + 1e-9) * 4];
      final square = Path()..addPolygon(grown, true);
      canvas.drawPath(square, Paint()..color = const Color(0xFF178F55));
      canvas.drawPath(square, stroke..color = Colors.white..strokeWidth = 2);
      final k = ((grown[1] - grown[0]).distance * 0.24).clamp(4.0, double.infinity);
      canvas.drawPath(
          Path()
            ..moveTo(centre.dx - k, centre.dy + 0.1 * k)
            ..lineTo(centre.dx - 0.3 * k, centre.dy + 0.75 * k)
            ..lineTo(centre.dx + k, centre.dy - 0.7 * k),
          stroke..strokeWidth = 2.6);
    }
  }

  @override
  bool shouldRepaint(FoundPainter old) => old.quads != quads;
}
