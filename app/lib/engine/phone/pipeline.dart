/// Image pipeline of the phone engine: markers, alignment, darkness, local shifts, fill scores.
///
/// Port of the same-named functions in engine/bubblelibre/scan.py, held to it by
/// test/engine/photo_parity_test.dart. Constants are copied from scan.py; change them there first
/// (ADR-0002). Per-pixel steps run on Float32List copies with float32 rounding, like numpy.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart';
import '../engine.dart';
import 'read.dart' show blackInk, clipLevels, maxClipped, midTone, overshoot, pxPerMm, whiteMargin;

const int detectMaxSide = 2400;
const double searchMm = 3.0;

/// OpenCV's morphologyDefaultBorderValue(): the border never wins a min or max.
final _morphBorder = cv.Scalar.all(1.7976931348623157e308);

/// Python's round(): half to even.
int pyRound(double x) {
  final f = x.floorToDouble(), d = x - f;
  if (d != 0.5) return x.round();
  return f % 2 == 0 ? f.toInt() : f.toInt() + 1;
}

/// numpy float32 rounding of a double result.
final _f32 = Float32List(1);
double f32(double x) => (_f32..[0] = x)[0];

/// A view (no copy) of a continuous single-channel CV_32F Mat, row-major; valid while the Mat lives.
Float32List _floats(cv.Mat m) {
  final bytes = m.data;
  return bytes.buffer.asFloat32List(bytes.offsetInBytes, m.rows * m.cols);
}

/// (marker id, 4 corners in photo pixels) for every marker found.
List<(int, List<Offset>)> detectMarkers(cv.Mat gray) {
  final scale = math.min(1.0, detectMaxSide / math.max(gray.rows, gray.cols));
  final small = scale < 1 ? cv.resize(gray, (0, 0), fx: scale, fy: scale, interpolation: cv.INTER_AREA) : gray;
  final params = cv.ArucoDetectorParameters.empty()..cornerRefinementMethod = 1; // CORNER_REFINE_SUBPIX
  final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000);
  final det = cv.ArucoDetector.create(dict, params);
  final (corners, ids, rejected) = det.detectMarkers(small);
  final out = [
    for (var i = 0; i < ids.length; i++)
      (ids[i], [for (final p in corners[i]) Offset(p.x / scale, p.y / scale)])
  ];
  for (final d in [corners, ids, rejected, det, dict, params]) {
    (d as dynamic).dispose();
  }
  if (!identical(small, gray)) small.dispose();
  return out;
}

Template identifyTemplate(List<(int, List<Offset>)> markers, Map<int, Template> templates) {
  // Templates in the same block of 250 ids share their top markers, so the same marker seen twice
  // means two sheets in the photo; align could pick either copy and misread silently.
  final ids = [for (final (mid, _) in markers) mid];
  // corners 0, 1 carry the high value of the template id, corners 2, 3 the low value
  final high = <int>{}, low = <int>{};
  for (final mid in ids) {
    final corner = mid ~/ markerBlock, value = mid % markerBlock;
    (corner < 2 ? high : low).add(value);
  }
  if (ids.length != ids.toSet().length) {
    // an uncut multi-up page repeats every marker once per copy
    if (high.length == 1 && low.length == 1) {
      final t = templates[high.single * markerBlock + low.single];
      if (t != null && t.perPage > 1) {
        throw UncutSheet(t.perPage == 4 ? 'Cut the page into 4 first' : 'Cut the sheet in half first');
      }
    }
    throw ScanFailure('markers disagree: the same marker appears twice (two sheets in the photo?)');
  }
  if (high.length > 1 || low.length > 1) {
    throw ScanFailure('markers disagree: top markers say ${high.toList()..sort()}, '
        'bottom markers say ${low.toList()..sort()}');
  }
  if (high.isEmpty || low.isEmpty) {
    throw ScanFailure(
        'only ${markers.length} of 4 corner squares found; retake with all four corner squares in view');
  }
  final tid = high.single * markerBlock + low.single;
  if (templates.containsKey(tid)) return templates[tid]!;
  final hi = tid ~/ markerBlock, lo = tid % markerBlock;
  if (templates.keys.any((k) => k ~/ markerBlock == hi) && templates.keys.any((k) => k % markerBlock == lo)) {
    // each pair matches a known template, but not the same one: two sheets in one photo
    throw ScanFailure('markers disagree: top markers match one known template, bottom markers another '
        '(combined template id $tid is unknown)');
  }
  throw QuizNotOnPhone('no known template found (marker template id seen: $tid)');
}

// Every mix of copies misses by > 3.4 mm; real read frames reach 1.84 mm (half) and 1.49 mm (full) (ADR-0009).
const maxMarkerFitMm = 2.0;

/// Photo px -> template px ([pxPerMm]) from the template's 4 markers, and the markers used.
/// Needs all 4 markers (ADR-0001). The caller disposes the homography.
(cv.Mat, List<(int, List<Offset>)>) markerHomography(Template t, List<(int, List<Offset>)> markers) {
  final wanted = {for (final MapEntry(key: c, value: mid) in t.markerIds().entries) mid: c};
  final squares = t.markerSquaresMm();
  final src = <double>[], dst = <double>[], used = <(int, List<Offset>)>[], found = <int>{};
  for (final (mid, pts) in markers) {
    final c = wanted[mid];
    if (c != null && found.add(c)) {
      used.add((mid, pts));
      for (final p in pts) {
        src.addAll([p.dx, p.dy]);
      }
      for (final p in squares[c]!) {
        dst.addAll([p.dx * pxPerMm, p.dy * pxPerMm]);
      }
    }
  }
  if (found.length < 4) {
    throw ScanFailure(
        'only ${found.length} of 4 corner squares found; retake with all four corner squares in view');
  }
  final srcM = cv.Mat.fromList(src.length ~/ 2, 2, cv.MatType.CV_64FC1, src);
  final dstM = cv.Mat.fromList(dst.length ~/ 2, 2, cv.MatType.CV_64FC1, dst);
  // least squares over all 16 corners: RANSAC's 0.5 mm inlier bound is under the corner noise of a small
  // frame, so it dropped a whole marker and extrapolated its corner mm off (ADR-0009, marker-fit refusals)
  final h = cv.findHomography(srcM, dstM, method: 0);
  srcM.dispose();
  dstM.dispose();
  if (h.isEmpty) {
    h.dispose();
    throw ScanFailure('could not compute alignment');
  }
  return (h, used);
}

/// Largest distance in mm of the markers' 16 corners, mapped by [h], from their template positions.
/// The fit uses every corner, so a marker from another copy always shows.
double markerFitMm(Template t, List<(int, List<Offset>)> markers, cv.Mat h) {
  final wanted = {for (final MapEntry(key: c, value: mid) in t.markerIds().entries) mid: c};
  final squares = t.markerSquaresMm();
  final m = [for (var r = 0; r < 3; r++) for (var c = 0; c < 3; c++) h.at<double>(r, c)];
  var worst = 0.0;
  for (final (mid, pts) in markers) {
    final want = squares[wanted[mid]]!;
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i], w = m[6] * p.dx + m[7] * p.dy + m[8];
      final x = (m[0] * p.dx + m[1] * p.dy + m[2]) / w / pxPerMm, y = (m[3] * p.dx + m[4] * p.dy + m[5]) / w / pxPerMm;
      worst = math.max(worst, (Offset(x, y) - want[i]).distance);
    }
  }
  return worst;
}

/// Warp the photo into template space at [pxPerMm]. Refuse markers that no flat single copy could show: an uncut
/// page with some markers lost, or one bad corner, which the least-squares fit would spread over the whole page.
cv.Mat align(cv.Mat gray, Template t, List<(int, List<Offset>)> markers) {
  final (h, used) = markerHomography(t, markers);
  try {
    final fit = markerFitMm(t, used, h);
    if (fit > maxMarkerFitMm) {
      throw MarkerFit("the corner squares don't fit one sheet (${fit.toStringAsFixed(1)} mm off); "
          'retake with all four corner squares in view');
    }
    final size = (pyRound(t.widthMm * pxPerMm), pyRound(t.heightMm * pxPerMm));
    return cv.warpPerspective(gray, h, size, flags: cv.INTER_LINEAR, borderValue: cv.Scalar.all(255));
  } finally {
    h.dispose();
  }
}

/// 0 = paper, 1 = black, independent of uneven lighting and shadows. A CV_32F Mat.
cv.Mat darknessMap(cv.Mat aligned, double bubbleDiameterMm) {
  final g = aligned.convertTo(cv.MatType.CV_32FC1);
  final k = (bubbleDiameterMm * 1.8 * pxPerMm).toInt() | 1;
  final kernel = cv.getStructuringElement(cv.MORPH_RECT, (k, k));
  final closed = cv.morphologyEx(g, cv.MORPH_CLOSE, kernel, borderValue: _morphBorder);
  final background = cv.gaussianBlur(closed, (0, 0), pxPerMm * 1.5);
  final dark = cv.Mat.zeros(g.rows, g.cols, cv.MatType.CV_32FC1);
  final gv = _floats(g), bv = _floats(background), out = _floats(dark);
  for (var i = 0; i < gv.length; i++) {
    // float32 division then subtraction, as numpy (a double result rounded to float32 is the same)
    out[i] = gv[i] / math.max(bv[i], 1.0);
    out[i] = 1.0 - out[i].clamp(0.0, 1.0);
  }
  for (final m in [g, kernel, closed, background]) {
    m.dispose();
  }
  return dark;
}

/// Zero-mean kernel that responds to a printed bubble outline of radius [r]: the ring against the paper just
/// outside it. The inside weighs nothing: it is the student's, and a shaded row once snapped onto paper (ADR-0005).
cv.Mat _ringKernel(double r) {
  final big = (r + 0.8 * pxPerMm).ceil(), n = 2 * big + 1;
  final ring = List.filled(n * n, false), outside = List.filled(n * n, false);
  var nRing = 0, nOut = 0;
  for (var y = -big; y <= big; y++) {
    for (var x = -big; x <= big; x++) {
      final i = (y + big) * n + x + big, rr = math.sqrt(x * x + y * y);
      ring[i] = (rr - r).abs() <= 0.3 * pxPerMm;
      outside[i] = rr > r + 0.3 * pxPerMm && rr <= big;
      if (ring[i]) nRing++;
      if (outside[i]) nOut++;
    }
  }
  final rest = -nRing / nOut;
  return cv.Mat.fromList(
      n, n, cv.MatType.CV_32FC1, [for (var i = 0; i < n * n; i++) ring[i] ? 1.0 : (outside[i] ? rest : 0.0)]);
}

Float32List _ringResponse(cv.Mat dark, Template t) {
  final kernel = _ringKernel(t.bubbleDiameterMm / 2 * pxPerMm);
  final respM = cv.filter2D(dark, cv.MatType.CV_32F, kernel);
  final response = _floats(respM);
  kernel.dispose();
  respM.dispose();
  return response;
}

/// The (dx, dy) within ±[s] px that puts the printed outlines best on these bubble centres (px).
(double, double) _bestShift(Float32List response, int w, int h, Iterable<(double, double)> points, int s) {
  final n = 2 * s + 1;
  final acc = Float32List(n * n);
  for (final (px, py) in points) {
    final cx = pyRound(px), cy = pyRound(py);
    if (s <= cx && cx < w - s && s <= cy && cy < h - s) {
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          acc[y * n + x] += response[(cy - s + y) * w + cx - s + x];
        }
      }
    }
  }
  var best = 0;
  for (var i = 1; i < acc.length; i++) {
    if (acc[i] > acc[best]) best = i;
  }
  // only trust a shift that is clearly better than staying put
  // numpy 2: Python floats are cast to float32 here (NEP 50)
  final staying = f32(f32(f32(1.15) * acc[s * n + s]) + f32(1e-3));
  return acc[best] > staying ? ((best % n - s).toDouble(), (best ~/ n - s).toDouble()) : (0.0, 0.0);
}

/// For each question, the small (dx, dy) in px that best matches the printed outlines.
Map<String, (double, double)> localShifts(cv.Mat dark, Template t) {
  final response = _ringResponse(dark, t);
  final s = pyRound(searchMm * pxPerMm);
  return {
    for (final q in t.questions)
      q.id: _bestShift(response, dark.cols, dark.rows,
          [for (final row in q.centers) for (final p in row) (p.dx * pxPerMm, p.dy * pxPerMm)], s)
  };
}

const double gridReachMm = 1.0; // under half the bubble pitch, so a line of a grid cannot take the next digit's outlines

/// A code grid is too tall and wide for one shift on a curled page: search each of its rows, then each of its
/// columns where the rows put them, around the grid's shift, and move those bubble centres (ADR-0005, 2026-12-08).
Template fitGrids(cv.Mat dark, Template t, Map<String, (double, double)> shifts) {
  final response = _ringResponse(dark, t);
  final s = pyRound(gridReachMm * pxPerMm);
  Question fit(Question q) {
    if (q.readRule != 'digit_columns' || q.centers.length < 2 || q.centers.first.length < 2) return q;
    final (dx, dy) = shifts[q.id]!;
    final at = [for (final row in q.centers) [for (final p in row) (p.dx * pxPerMm + dx, p.dy * pxPerMm + dy)]];
    (double, double) best(Iterable<(double, double)> line) => _bestShift(response, dark.cols, dark.rows, line, s);
    final rows = [for (final row in at) best(row)];
    // on the row-fitted centres: a residual of the whole grid is counted once
    final cols = [
      for (var c = 0; c < at.first.length; c++)
        best([for (var r = 0; r < at.length; r++) (at[r][c].$1 + rows[r].$1, at[r][c].$2 + rows[r].$2)])
    ];
    return Question(q.id, q.label, q.answerType, q.readRule, q.rowLabels, q.colLabels, [
      for (var r = 0; r < q.centers.length; r++)
        [
          for (var c = 0; c < q.centers[r].length; c++)
            q.centers[r][c] + Offset(rows[r].$1 + cols[c].$1, rows[r].$2 + cols[c].$2) / pxPerMm
        ]
    ], q.required);
  }

  return t.withQuestions([for (final q in t.questions) fit(q)]);
}

/// Pixel offsets (x, y) within [-big, big]² where [inside] holds, row-major like a numpy mask.
List<(int, int)> _offsets(int big, bool Function(int x, int y) inside) =>
    [for (var y = -big; y <= big; y++) for (var x = -big; x <= big; x++) if (inside(x, y)) (x, y)];

double _meanAt(Float32List img, int w, int cx, int cy, List<(int, int)> offsets) {
  var sum = 0.0;
  for (final (x, y) in offsets) {
    sum += img[(cy + y) * w + cx + x];
  }
  return sum / offsets.length;
}

/// The darkness a quarter of each bubble's inside stays under: scan.py `fill_scores(..., stat=quarter)`.
Map<String, List<List<double>>> quarterScores(cv.Mat dark, Template t, Map<String, (double, double)> shifts) =>
    fillScores(dark, t, shifts, stat: (v) => _percentile(v, 25));

/// The darkness a tenth of each bubble's inside reaches, the ink's own: scan.py `fill_scores(..., stat=top)`.
Map<String, List<List<double>>> topScores(cv.Mat dark, Template t, Map<String, (double, double)> shifts) =>
    fillScores(dark, t, shifts, stat: (v) => _percentile(v, 90));

const int sectors = 12; // sectorScores splits a band round each bubble into this many (scan.py SECTORS)
const outsideBand = (1.13, 1.42); // just outside the printed outline, in radii (scan.py OUTSIDE)
const int openSectors = 3; // a loop round the outside darkens all but at most this many sectors (scan.py OPEN)
const crossBand = (0.25, 0.6); // inside the bubble: its sectors tell lines from shading (scan.py CROSS)

/// Mean darkness of each of [sectors] sectors of a band round each bubble (radii [band]), sorted lightest first:
/// scan.py `sector_scores`. Shading or a drawn loop darkens every sector; a tick, an X or a label only some.
Map<String, List<List<List<double>>>> sectorScores(
    cv.Mat dark, Template t, Map<String, (double, double)> shifts, (double, double) band) {
  final rb = t.bubbleDiameterMm / 2 * pxPerMm;
  final big = (band.$2 * rb).ceil();
  final offsets = <(int, int, int)>[];
  for (var y = -big; y <= big; y++) {
    for (var x = -big; x <= big; x++) {
      final rr = math.sqrt(x * x + y * y);
      if (rr > band.$1 * rb && rr <= band.$2 * rb) {
        offsets.add((x, y, ((math.atan2(y, x) + math.pi) / (2 * math.pi) * sectors).toInt() % sectors));
      }
    }
  }
  final n = List.filled(sectors, 0);
  for (final (_, _, k) in offsets) {
    n[k]++;
  }
  final w = dark.cols, h = dark.rows, px = _floats(dark);
  return {
    for (final q in t.questions)
      q.id: [
        for (final row in q.centers)
          [
            for (final p in row)
              () {
                final (dx, dy) = shifts[q.id] ?? (0.0, 0.0);
                final cx = pyRound(p.dx * pxPerMm + dx), cy = pyRound(p.dy * pxPerMm + dy);
                if (!(big <= cx && cx < w - big && big <= cy && cy < h - big)) return List.filled(sectors, 0.0);
                final sum = List.filled(sectors, 0.0);
                for (final (x, y, k) in offsets) {
                  sum[k] += px[(cy + y) * w + cx + x];
                }
                return [for (var k = 0; k < sectors; k++) sum[k] / n[k]]..sort();
              }()
          ]
      ]
  };
}

const double core = 0.6; // fill scores sample this share of the radius: the printed outline stays out
const double ringEdge = 0.9; // ring scores sample core..ringEdge of the radius (scan.py RING)

/// Mean darkness inside each bubble, ignoring the printed outline (or another [stat] of those pixels).
/// With [ring], of the band between that inside and the outline instead.
Map<String, List<List<double>>> fillScores(cv.Mat dark, Template t, Map<String, (double, double)> shifts,
    {double Function(List<num>)? stat, bool ring = false}) {
  final inner = t.bubbleDiameterMm / 2 * (ring ? ringEdge : core) * pxPerMm;
  final hole = ring ? t.bubbleDiameterMm / 2 * core * pxPerMm : -1.0;
  final big = inner.ceil();
  final mask = _offsets(big, (x, y) => x * x + y * y <= inner * inner && x * x + y * y > hole * hole);
  final w = dark.cols, h = dark.rows, px = _floats(dark);
  return {
    for (final q in t.questions)
      q.id: [
        for (final row in q.centers)
          [
            for (final p in row)
              () {
                final (dx, dy) = shifts[q.id] ?? (0.0, 0.0);
                final cx = pyRound(p.dx * pxPerMm + dx), cy = pyRound(p.dy * pxPerMm + dy);
                if (!(big <= cx && cx < w - big && big <= cy && cy < h - big)) return 0.0;
                return stat == null
                    ? _meanAt(px, w, cx, cy, mask)
                    : stat([for (final (x, y) in mask) px[(cy + y) * w + cx + x]]);
              }()
          ]
      ]
  };
}

/// Per pixel, the brightest of B, G, R: a clipped highlight pins at least one channel at the sensor's ceiling
/// whatever the white balance does to the others. A CV_8UC1 Mat.
cv.Mat brightestChannel(cv.Mat color) {
  final ch = cv.split(color);
  final bg = cv.max(ch[0], ch[1]);
  final out = cv.max(bg, ch[2]);
  bg.dispose();
  ch.dispose();
  return out;
}

/// The clipped level: the most common of the photo's top [overshoot] + 1 values. A blown highlight piles up at
/// one level; JPEG overshoot scatters a few pixels above it (grey of a tinted photo: plateau 250, max 255).
int plateau(cv.Mat bright) {
  final hist = List<int>.filled(256, 0);
  var top = 0;
  for (final v in bright.data) {
    hist[v]++;
    if (v > top) top = v;
  }
  final lo = math.max(top - overshoot, 0);
  var best = lo;
  for (var v = lo + 1; v <= top; v++) {
    if (hist[v] > hist[best]) best = v;
  }
  return best;
}

/// numpy's default (linear) percentile of [v], 0 <= [q] <= 100.
double _percentile(List<num> v, double q) {
  final s = [...v]..sort();
  final pos = q / 100 * (s.length - 1), lo = pos.floor(), hi = math.min(lo + 1, s.length - 1);
  return (s[lo] + (s[hi] - s[lo]) * (pos - lo)).toDouble();
}

/// Paper at the ceiling all over with black markers (a scan, a clean render): marks keep their darkness, so the
/// ceiling is not a glare highlight. Glare over the whole sheet lifts the markers; a spot leaves the margins;
/// overexposure (a gain: black stays black) lifts the outlines' grey edges toward the clip.
bool whiteSheet(cv.Mat bright, int ceiling, Template t) {
  const p = pxPerMm;
  final w = bright.cols, h = bright.rows, px = bright.data;
  final paper = Uint8List(w * h)..fillRange(0, w * h, 1);
  void clear(int x0, int y0, int x1, int y1) {
    for (var y = math.max(y0, 0); y < math.min(y1, h); y++) {
      paper.fillRange(y * w + math.max(x0, 0), y * w + math.max(math.min(x1, w), math.max(x0, 0)), 0);
    }
  }

  final inks = <double>[];
  for (final sq in t.markerSquaresMm().values) {
    final x0 = sq.map((o) => o.dx).reduce(math.min), y0 = sq.map((o) => o.dy).reduce(math.min);
    final x1 = sq.map((o) => o.dx).reduce(math.max), y1 = sq.map((o) => o.dy).reduce(math.max);
    final (ax, ay, bx, by) = ((x0 * p).toInt(), (y0 * p).toInt(), (x1 * p).toInt(), (y1 * p).toInt());
    inks.add(_percentile([for (var y = ay; y < by; y++) for (var x = ax; x < bx; x++) px[y * w + x]], 10));
    clear((x0 * p - 5).toInt(), (y0 * p - 5).toInt(), (x1 * p + 5).toInt(), (y1 * p + 5).toInt());
  }
  final r = t.bubbleDiameterMm * p;
  for (final q in t.questions) {
    final pts = q.centers.expand((row) => row);
    final x0 = pts.map((o) => o.dx).reduce(math.min) * p - r, y0 = pts.map((o) => o.dy).reduce(math.min) * p - r;
    final x1 = pts.map((o) => o.dx).reduce(math.max) * p + r, y1 = pts.map((o) => o.dy).reduce(math.max) * p + r;
    clear(x0.toInt(), y0.toInt(), x1.toInt(), y1.toInt());
  }
  final rb = t.bubbleDiameterMm / 2 * p;
  final ring = _offsets((rb + 0.4 * p).ceil(), (x, y) => (math.sqrt(x * x + y * y) - rb).abs() <= 0.25 * p);
  final tones = <double>[];
  for (final q in t.questions) {
    for (final c in q.centers.expand((row) => row)) {
      final cx = (c.dx * p).toInt(), cy = (c.dy * p).toInt();
      var sum = 0;
      for (final (x, y) in ring) {
        sum += px[(cy + y) * w + cx + x];
      }
      tones.add(sum / ring.length);
    }
  }
  if (_median(tones) > midTone) return false;
  var n = 0, hits = 0;
  for (var i = 0; i < w * h; i++) {
    if (paper[i] == 1) {
      n++;
      if (px[i] >= ceiling - clipLevels) hits++;
    }
  }
  return _median(inks) <= blackInk && hits / n >= whiteMargin;
}

/// Questions on a highlight blown to the photo's ceiling ([bright] = the aligned brightest channel, [ceiling] =
/// its clipped [plateau]): over [maxClipped] of the bubble-inside pixels at [clipLevels] or less below it. A faint mark
/// there is clipped to paper white while the black outlines keep their contrast (ADR-0005).
Map<String, bool> clipped(cv.Mat bright, int ceiling, Template t, Map<String, (double, double)> shifts) {
  if (whiteSheet(bright, ceiling, t)) return {for (final q in t.questions) q.id: false};
  final inner = t.bubbleDiameterMm / 2 * 0.6 * pxPerMm;
  final big = inner.ceil();
  final mask = _offsets(big, (x, y) => x * x + y * y <= inner * inner);
  final w = bright.cols, h = bright.rows, px = bright.data; // CV_8UC1, continuous (warpPerspective output)
  final out = <String, bool>{};
  for (final q in t.questions) {
    final (dx, dy) = shifts[q.id] ?? (0.0, 0.0);
    var sum = 0.0, n = 0;
    for (final p in q.centers.expand((row) => row)) {
      n++;
      final cx = pyRound(p.dx * pxPerMm + dx), cy = pyRound(p.dy * pxPerMm + dy);
      if (!(big <= cx && cx < w - big && big <= cy && cy < h - big)) continue;
      var hits = 0;
      for (final (x, y) in mask) {
        if (px[(cy + y) * w + cx + x] >= ceiling - clipLevels) hits++;
      }
      sum += hits / mask.length;
    }
    out[q.id] = sum / n > maxClipped;
  }
  return out;
}

double _median(List<double> v) {
  final s = [...v]..sort();
  final n = s.length, m = n ~/ 2;
  return n.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Darkness of the sheet's printed black: median over the 4 markers of the darkest tenth (90th percentile of
/// [dark]) inside each square. A photocopy or overexposure lightens it ([washedInk]).
double markerInk(cv.Mat dark, Template t) {
  const p = pxPerMm;
  final w = dark.cols, px = _floats(dark);
  final inks = <double>[];
  for (final sq in t.markerSquaresMm().values) {
    final x0 = sq.map((o) => o.dx).reduce(math.min), y0 = sq.map((o) => o.dy).reduce(math.min);
    final x1 = sq.map((o) => o.dx).reduce(math.max), y1 = sq.map((o) => o.dy).reduce(math.max);
    final (ax, ay, bx, by) = ((x0 * p).toInt(), (y0 * p).toInt(), (x1 * p).toInt(), (y1 * p).toInt());
    inks.add(_percentile([for (var y = ay; y < by; y++) for (var x = ax; x < bx; x++) px[y * w + x]], 90));
  }
  return _median(inks);
}

/// Darkness of each question's printed outlines relative to the sheet's typical outline (~1.0 normal).
Map<String, double> outlineContrast(cv.Mat dark, Template t, Map<String, (double, double)> shifts) {
  final r = t.bubbleDiameterMm / 2 * pxPerMm;
  final big = (r + 0.4 * pxPerMm).ceil();
  final ring = _offsets(big, (x, y) => (math.sqrt(x * x + y * y) - r).abs() <= 0.25 * pxPerMm);
  final w = dark.cols, h = dark.rows, px = _floats(dark);
  final raw = <String, double>{};
  for (final q in t.questions) {
    final (dx, dy) = shifts[q.id] ?? (0.0, 0.0);
    final vals = <double>[];
    for (final p in q.centers.expand((row) => row)) {
      final cx = pyRound(p.dx * pxPerMm + dx), cy = pyRound(p.dy * pxPerMm + dy);
      if (big <= cx && cx < w - big && big <= cy && cy < h - big) vals.add(_meanAt(px, w, cx, cy, ring));
    }
    raw[q.id] = vals.isEmpty ? 0.0 : _median(vals);
  }
  final m = _median(raw.values.toList());
  final typical = m == 0 ? 1e-6 : m;
  return {for (final MapEntry(:key, :value) in raw.entries) key: value / typical};
}
