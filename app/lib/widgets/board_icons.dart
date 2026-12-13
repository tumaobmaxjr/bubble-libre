import 'package:flutter/material.dart';

/// The canvas's one icon set: 24 box, 2 stroke, round caps. Paths are copied from the boards' SVG.
/// No SVG package is installed, so [_parse] reads the few path commands the boards use.
class BoardIcons {
  BoardIcons._();

  static String _circle(double cx, double cy, double r) => 'M${cx - r} ${cy}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0z';
  static String _rect(double x, double y, double w, double h, double r) =>
      'M${x + r} ${y}h${w - 2 * r}a$r $r 0 0 1 $r ${r}v${h - 2 * r}a$r $r 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a$r $r 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a$r $r 0 0 1 $r ${-r}z';

  static final chevronLeft = BoardIcon._(['M15 5l-7 7 7 7']);
  static final chevronRight = BoardIcon._(['M9 5l7 7-7 7']);
  static final close = BoardIcon._(['M6 6l12 12M18 6L6 18']);
  static final scan = BoardIcon._([
    'M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16',
    'M7 12h10',
  ]);
  static final key = BoardIcon._([_circle(8, 15, 4), 'M11 12l8-8M16 7l3 3M14 9l2 2']);
  static final choices = BoardIcon._([_circle(6, 12, 2.5), _circle(18, 12, 2.5)], filled: [_circle(12, 12, 2.5)]);
  static final gear = BoardIcon._([
    _circle(12, 12, 3),
    'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z',
  ]);
  static final cameraOff = BoardIcon._([
    'M3 3l18 18',
    'M7 7H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h13',
    'M9.5 5H15l2 2h2a2 2 0 0 1 2 2v8.5',
    'M14.1 14.1a3 3 0 0 1-4.2-4.2',
  ]);
  static final flag = BoardIcon._(['M5 21V4M5 4h11l-2 4 2 4H5']);
  static final info = BoardIcon._([_circle(12, 12, 9), 'M12 11v5.5M12 7.6v.1']);
  static final circleCheck = BoardIcon._([_circle(12, 12, 9), 'M8 12.5l2.8 2.8L16.5 9.5']);
  static final doc = BoardIcon._([_rect(4, 3, 16, 18, 2), 'M8 8h8M8 12h8M8 16h4']);
  static final people = BoardIcon._([
    _circle(9, 8, 3.2),
    'M3 19c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5',
    _circle(17, 9, 2.4),
    'M16 13.6c2.9.2 5 2.2 5 5.4',
  ]);
  static final list = BoardIcon._(['M9 7h11M9 12h11M9 17h11'], filled: [_circle(4.5, 7, 1), _circle(4.5, 12, 1), _circle(4.5, 17, 1)]);
  static final search = BoardIcon._([_circle(11, 11, 6.5), 'M16 16l4.5 4.5']);
  static final pencil = BoardIcon._(['M4 20h4L19.5 8.5a2.1 2.1 0 0 0-3-3L5 17v3z']);
  static final trash = BoardIcon._(['M4 7h16', 'M9 7V4h6v3', 'M6 7l1 13h10l1-13']);
  static final tree = BoardIcon._(['M12 3l6 8h-3l4 6H5l4-6H6z', 'M12 17v4']);
  static final plus = BoardIcon._(['M12 5v14M5 12h14']);
  static final check = BoardIcon._(['M5 12.5l4.5 4.5L19 7.5']);
  static final arrowDown = BoardIcon._(['M12 5v14M6 13l6 6 6-6']);
  static final arrowUp = BoardIcon._(['M12 19V5M6 11l6-6 6 6']);
  static final arrowUpDown = BoardIcon._(['M7 20V4M3 8l4-4 4 4', 'M17 4v16M13 16l4 4 4-4']);
  static final arrowRight = BoardIcon._(['M4 12h15M13 6l6 6-6 6']);
  static final halfCircle = BoardIcon._([_circle(12, 12, 8)], filled: ['M12 4a8 8 0 0 1 0 16z']);
  static final dash = BoardIcon._(['M7 12h10']);
  static final clock = BoardIcon._([_circle(12, 12, 9), 'M12 7v5l3 2']);
  static final dashedCircle = BoardIcon._([_circle(12, 12, 8)], dash: true);
  static final calendar = BoardIcon._([_rect(4, 5, 16, 15, 2), 'M4 10h16M9 3v4M15 3v4']);
  static final bars = BoardIcon._(['M5 20V11M12 20V5M19 20v-6']);
  static final more = BoardIcon._([], filled: [_circle(5, 12, 1.6), _circle(12, 12, 1.6), _circle(19, 12, 1.6)]);
  static final export = BoardIcon._(['M12 3v12', 'M8 7l4-4 4 4', 'M5 13v6a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-6']);
  static final eyeOff = BoardIcon._([
    'M3 3l18 18',
    'M10.6 6.2A9.8 9.8 0 0 1 12 6c5 0 8.5 4.5 9.5 6-.4.7-1.3 1.9-2.6 3.1M6.6 7.6C4.6 9 3.2 10.8 2.5 12c1 1.5 4.5 6 9.5 6 1.6 0 3-.4 4.2-1',
    'M9.9 10a3 3 0 0 0 4.1 4.1',
  ]);
  static final warning = BoardIcon._(['M12 3.5l9.5 16.5h-19z', 'M12 10v4.5M12 17.5h.01']);
  static final person = BoardIcon._([_circle(12, 8, 3.6), 'M5 20c0-3.8 3.1-6.3 7-6.3s7 2.5 7 6.3']);
  static final copy = BoardIcon._([_rect(9, 9, 11, 11, 2), 'M15 5.5A1.5 1.5 0 0 0 13.5 4H6a2 2 0 0 0-2 2v7.5A1.5 1.5 0 0 0 5.5 15']);
  static final retake = BoardIcon._(['M20 12a8 8 0 1 1-2.3-5.7', 'M20 4v5h-5']);
  static final shield = BoardIcon._(['M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6l8-3z']);
  static final image = BoardIcon._([_rect(3, 5, 18, 14, 2), _circle(9, 10, 1.8), 'M21 16l-5-5-8 8']);
  static final chevronUp = BoardIcon._(['M6 15l6-6 6 6']);
  static final chevronDown = BoardIcon._(['M6 9l6 6 6-6']);
  static final sort = BoardIcon._(['M7 4v16M3.5 16.5L7 20l3.5-3.5M17 20V4M13.5 7.5L17 4l3.5 3.5']);
  static final passMark = BoardIcon._(const [], filled: ['M12 5l8 14H4z']);
  static final speaker = BoardIcon._(['M4 9v6h4l5 4V5L8 9H4z', 'M16.5 8.5a5 5 0 0 1 0 7']);
  static final printer = BoardIcon._(['M7 8V3h10v5', _rect(4, 8, 16, 7, 1.5), 'M7 15h10v6H7z']);
  static final sun = BoardIcon._([_circle(12, 12, 4), 'M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4']);
  static final moon = BoardIcon._(['M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z']);
  static final vibrate = BoardIcon._([_rect(8, 4, 8, 16, 2), 'M4 9v6M20 9v6']);
  static final paper = BoardIcon._(['M6 3h12v18H6z', 'M9 7h6M9 11h6M9 15h3']);
  static final folder = BoardIcon._(['M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z']);
  static final phone = BoardIcon._([_rect(7, 3, 10, 18, 2), 'M11 17.5h2']);
  static final cloud = BoardIcon._(['M7 18a4 4 0 0 1-.6-8A6 6 0 0 1 18 9a4.5 4.5 0 0 1-.5 9z']);
  static final sync = BoardIcon._(['M4 12a8 8 0 0 1 13.5-5.8L20 8.5', 'M20 4v4.5h-4.5', 'M20 12a8 8 0 0 1-13.5 5.8L4 15.5', 'M4 20v-4.5h4.5']);
  static final restore = BoardIcon._(['M4 12a8 8 0 1 0 2.4-5.7', 'M4 4v4h4']);
  static final arrowLeft = BoardIcon._(['M20 12H6M10 8l-4 4 4 4']);
  static final palette = BoardIcon._([
    'M12 3a9 9 0 1 0 0 18c1.2 0 1.6-1 1.1-1.9-.6-1-.2-2.3 1.1-2.3H17a4 4 0 0 0 4-4C21 7 17 3 12 3z',
  ], filled: [_circle(7.5, 11, 1.2), _circle(10.5, 7.5, 1.2), _circle(15, 7.5, 1.2)]);
  static final lock = BoardIcon._([_rect(5, 11, 14, 10, 2), 'M8 11V8a4 4 0 0 1 8 0v3']);
  static final heart = BoardIcon._(['M12 20s-7.5-4.6-7.5-10.2A4.2 4.2 0 0 1 12 7.3a4.2 4.2 0 0 1 7.5 2.5C19.5 15.4 12 20 12 20z']);
  static final chat = BoardIcon._(['M4 5.5A1.5 1.5 0 0 1 5.5 4h13A1.5 1.5 0 0 1 20 5.5v9a1.5 1.5 0 0 1-1.5 1.5H10l-6 4z']);
  static final book = BoardIcon._(['M5 4.5A1.5 1.5 0 0 1 6.5 3H19v15H6.5A1.5 1.5 0 0 0 5 19.5zM5 19.5A1.5 1.5 0 0 0 6.5 21H19']);
  static final globe = BoardIcon._([_circle(12, 12, 9), 'M3 12h18M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18']);
  static final wrench = BoardIcon._([
    'M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94z',
  ]);
  static final bug = BoardIcon._([_rect(8, 7, 8, 13, 4), 'M9.5 7a2.5 2.5 0 0 1 5 0M12 11v9M4 13h4M16 13h4M5 8l3 2M19 8l-3 2M5 19l3-2M19 19l-3-2']);
  static final sparkle = BoardIcon._(['M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9zM19 16v4M17 18h4']);
  static final coffee = BoardIcon._(['M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM17 10h1.5a2.5 2.5 0 0 1 0 5H17M8 3v3M12 3v3']);
  static final external = BoardIcon._(['M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5']);
}

class BoardIcon extends StatelessWidget {
  const BoardIcon._(this._paths, {this.filled = const [], this.dash = false}) : size = null, color = null, strokeWidth = 2;
  const BoardIcon._with(this._paths, this.filled, this.dash, this.size, this.color, this.strokeWidth);

  final List<String> _paths, filled;
  final bool dash;
  final double? size;

  /// The drawing, so a test can tell one icon from another.
  List<String> get paths => _paths;

  final double strokeWidth;
  final Color? color;

  /// The same icon at [size], in [color] (else the surrounding icon colour).
  BoardIcon call({double? size, Color? color, double? stroke}) =>
      BoardIcon._with(_paths, filled, dash, size ?? this.size, color ?? this.color, stroke ?? strokeWidth);

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final c = color ?? iconTheme.color ?? const Color(0xFF000000);
    final s = size ?? iconTheme.size ?? 24;
    return ExcludeSemantics(
      child: SizedBox(width: s, height: s, child: CustomPaint(painter: _IconPainter(_paths, filled, dash, c, strokeWidth))),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.paths, this.filled, this.dash, this.color, this.stroke);
  final List<String> paths, filled;
  final bool dash;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final d in paths) {
      final path = _parse(d);
      if (!dash) {
        canvas.drawPath(path, line);
        continue;
      }
      // dasharray 2.6 3, as the Not started pill draws it
      for (final m in path.computeMetrics()) {
        for (var at = 0.0; at < m.length; at += 5.6) {
          canvas.drawPath(m.extractPath(at, (at + 2.6).clamp(0, m.length)), line);
        }
      }
    }
    final fill = Paint()..color = color;
    for (final d in filled) {
      canvas.drawPath(_parse(d), fill);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.color != color || old.stroke != stroke || old.paths != paths;
}

final _token = RegExp(r'[MmLlHhVvCcSsAaZz]|-?(?:\d+\.?\d*|\.\d+)');

/// SVG path data with M L H V C A Z, absolute and relative: all the boards draw.
Path _parse(String d) {
  final t = _token.allMatches(d).map((m) => m[0]!).toList();
  final path = Path();
  var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, qx = 0.0, qy = 0.0; // q: the last cubic's second control point, for S
  var lastCubic = false;
  var cmd = 'M';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp(r'[A-Za-z]').hasMatch(t[i])) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    final cubic = cmd.toUpperCase() == 'C' || cmd.toUpperCase() == 'S';
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        sx = x;
        sy = y;
        path.moveTo(x, y);
        cmd = rel ? 'l' : 'L'; // extra pairs after M are lines
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
      case 'H':
        x = ox + n();
        path.lineTo(x, y);
      case 'V':
        y = oy + n();
        path.lineTo(x, y);
      case 'C':
        final x1 = ox + n(), y1 = oy + n(), x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        qx = x2;
        qy = y2;
      case 'S':
        final x1 = lastCubic ? 2 * x - qx : x, y1 = lastCubic ? 2 * y - qy : y;
        final x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        qx = x2;
        qy = y2;
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n() != 0, sweep = n() != 0;
        x = ox + n();
        y = oy + n();
        path.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large, clockwise: sweep);
      case 'Z':
        path.close();
        x = sx;
        y = sy;
    }
    lastCubic = cubic;
  }
  return path;
}
