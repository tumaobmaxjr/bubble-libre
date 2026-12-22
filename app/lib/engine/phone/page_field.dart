/// Where each printed bubble really is on the page, and the 4th corner square when only 3 decode.
///
/// Port of `render` (render.py), `fit_page` and `locate_fourth` (scan.py); constants are copied from there
/// (ADR-0002). The blank sheet is drawn with the same OpenCV calls as the reference, not from the app's PDF.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart';
import '../engine.dart';
import 'pipeline.dart';
import 'read.dart' show lowContrast, pxPerMm;

const double fineMm = 1.0, outlierMm = 0.6, offFieldMm = 0.6, maxOffFraction = 0.1, minBlockMargin = 0.025;
const double locateSearchMm = 15.0, locatePadMm = 3.0, locateMinNcc = 0.6, locateMinMargin = 0.15;
const double locateMinBitsNcc = 0.8, locateMinBitsMargin = 0.15;

const _font = 0; // FONT_HERSHEY_SIMPLEX
const _fontCapPx = 22.0;
const _letterDarkness = 0.55, _letterCapMm = 2.0;

/// The sheet as printed, nothing filled in: render.py `render` at [ppm]. A CV_8UC1 Mat.
cv.Mat renderBlank(Template t, [double ppm = pxPerMm]) {
  int px(double v) => pyRound(v * ppm);
  final img = cv.Mat.zeros(px(t.heightMm), px(t.widthMm), cv.MatType.CV_8UC1)..setTo(cv.Scalar.all(255));
  final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000);
  final ids = t.markerIds(), side = px(t.markerSizeMm);
  for (final MapEntry(key: corner, value: sq) in t.markerSquaresMm().entries) {
    final marker = dict.generateImageMarker(ids[corner]!, side);
    final at = img.region(cv.Rect(px(sq[0].dx), px(sq[0].dy), side, side));
    marker.copyTo(at);
    at.dispose();
    marker.dispose();
  }
  dict.dispose();

  final black = cv.Scalar.all(0), line = math.max(1, px(0.25)), r = px(t.bubbleDiameterMm / 2);
  for (final c in t.allCenters()) {
    cv.circle(img, cv.Point(px(c.dx), px(c.dy)), r, black, thickness: line, lineType: cv.LINE_AA);
  }
  for (final b in t.boxes) {
    final x = px(b.x), y = px(b.y);
    // a Rect's far corner is drawn one pixel inside it; render.py gives both corners
    cv.rectangle(img, cv.Rect(x, y, px(b.x + b.w) - x + 1, px(b.y + b.h) - y + 1), black,
        thickness: line, lineType: cv.LINE_AA);
  }

  void put(String text, int x, int y, double capPx, String align, double grey) {
    final scale = capPx / _fontCapPx, thick = math.max(1, pyRound(scale * 1.6));
    final (size, _) = cv.getTextSize(text, _font, scale, thick);
    if (align == 'right') x -= size.width;
    if (align == 'center') x -= size.width ~/ 2;
    cv.putText(img, text, cv.Point(x, y + size.height ~/ 2), _font, scale, cv.Scalar.all(grey),
        thickness: thick, lineType: cv.LINE_AA);
  }

  final texts = [...t.texts];
  final nb = t.nameBox;
  if (nb != null) {
    cv.line(img, cv.Point(px(nb.x), px(nb.y + nb.h)), cv.Point(px(nb.x + nb.w), px(nb.y + nb.h)), black,
        thickness: line, lineType: cv.LINE_AA);
    texts.add(SheetText(nb.x, nb.y + nb.h - 2.5, 'Name:', 3.2));
  }
  for (final txt in texts) {
    if (t.letters && txt.header) continue; // the letters inside the bubbles replace these
    put(txt.text, px(txt.x), px(txt.y), txt.size * ppm, txt.align, 0);
  }
  if (t.letters) {
    final grey = (255 * (1 - _letterDarkness)).roundToDouble();
    for (final q in t.questions) {
      for (var row = 0; row < q.centers.length; row++) {
        for (var col = 0; col < q.centers[row].length; col++) {
          final c = q.centers[row][col];
          put(q.readRule == 'digit_columns' ? q.rowLabels[row] : q.colLabels[col], px(c.dx), px(c.dy),
              _letterCapMm * ppm, 'center', grey);
        }
      }
    }
  }
  cv.putText(img, 'BubbleLibre template ${t.id}',
      cv.Point(px(t.widthMm / 2 - 20), px(t.heightMm - t.markerMarginMm - 2)), _font, 2.0 * ppm / _fontCapPx,
      cv.Scalar.all(90), thickness: 1, lineType: cv.LINE_AA);
  return img;
}

/// The sheet as printed, drawn once per template object and size (read only).
final _blanks = Expando<Map<double, cv.Mat>>();
cv.Mat _blankOf(Template t, double ppm) => (_blanks[t] ??= {}).putIfAbsent(ppm, () => renderBlank(t, ppm));

/// Zero mean, unit length; all zero for a flat patch.
Float32List _unit(cv.Mat m) {
  final copy = m.convertTo(cv.MatType.CV_32FC1);
  final v = Float32List.fromList(floatsOf(copy));
  copy.dispose();
  var mean = 0.0, norm = 0.0;
  for (final x in v) {
    mean += x / v.length;
  }
  for (var i = 0; i < v.length; i++) {
    v[i] -= mean;
    norm += v[i] * v[i];
  }
  final scale = norm > 1e-6 ? 1 / math.sqrt(norm) : 0.0;
  for (var i = 0; i < v.length; i++) {
    v[i] *= scale;
  }
  return v;
}

/// (correlation of the seen inner 5x5 cells with their own id, best with any other id of the dictionary), each
/// marker as printed and blurred 0.5 mm (scan.py `bits_scores`).
(double, double) bitsScores(cv.Mat seen, int markerId, int side, double ppm) {
  final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000);
  final s = _unit(seen), cell = pyRound(side / 7); // the black border is one cell of 7
  var own = 0.0, other = -1.0;
  for (var id = 0; id < 1000; id++) {
    final marker = dict.generateImageMarker(id, side);
    final f = marker.convertTo(cv.MatType.CV_32FC1);
    final soft = cv.gaussianBlur(f, (0, 0), 0.5 * ppm);
    final inner = soft.region(cv.Rect(cell, cell, side - 2 * cell, side - 2 * cell));
    final bits = _unit(inner);
    var score = 0.0;
    for (var i = 0; i < s.length; i++) {
      score += s[i] * bits[i];
    }
    if (id == markerId) {
      own = score;
    } else {
      other = math.max(other, score);
    }
    for (final m in [marker, f, soft, inner]) {
      m.dispose();
    }
  }
  dict.dispose();
  return (own, other);
}

class PageFit {
  PageFit(this.template, this.shifts, this.residualMm, this.margin);

  /// The template with every bubble centre where the page has it.
  final Template template;

  /// Mean displacement per question, px.
  final Map<String, (double, double)> shifts;

  /// Median miss of each question's bubbles from the field.
  final Map<String, double> residualMm;

  /// Smallest whole-pitch margin of any block.
  final double margin;

  bool get misaligned =>
      margin < minBlockMargin ||
      residualMm.values.where((r) => r > offFieldMm).length > maxOffFraction * residualMm.length;
}

double _median(List<double> v) {
  final s = [...v]..sort();
  final n = s.length, m = n ~/ 2;
  return n.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// The questions printed as one column of one kind.
Iterable<List<Question>> blocks(Template t) {
  final out = <(String, int), List<Question>>{};
  for (final q in t.questions) {
    final x = q.centers.expand((r) => r).map((c) => c.dx).reduce(math.min);
    out.putIfAbsent((q.readRule, pyRound(x * 10)), () => []).add(q);
  }
  return out.values;
}

/// (x, y) bubble pitch of a block in mm; a block of one row or column takes the other pitch.
(double, double) _pitch(List<Question> qs) {
  double step(double Function(Offset) axis) {
    final v = {for (final q in qs) for (final r in q.centers) for (final c in r) (axis(c) * 100).roundToDouble() / 100}
        .toList()
      ..sort();
    final d = [for (var i = 1; i < v.length; i++) if (v[i] - v[i - 1] > 1) v[i] - v[i - 1]];
    return d.isEmpty ? 0.0 : _median(d);
  }

  final x = step((c) => c.dx), y = step((c) => c.dy);
  return (x != 0 ? x : (y != 0 ? y : 6.0), y != 0 ? y : (x != 0 ? x : 6.0));
}

/// Index of the first maximum.
int _argmax(Float32List v) {
  var best = 0;
  for (var i = 1; i < v.length; i++) {
    if (v[i] > v[best]) best = i;
  }
  return best;
}

/// Per question of a block, its displacement in px to within the fine search, and the block's margin
/// (scan.py `_coarse`): the whole-pitch offset is the one at which the blank paper round the block matches the print.
(List<(double, double)>, double) _coarse(Float32List dark, Float32List response, Float32List blank, int w, int h,
    Template t, List<Question> qs, double ppm) {
  final (pitchX, pitchY) = _pitch(qs);
  final pvx = pitchX * ppm, pvy = pitchY * ppm;
  final s = (math.min(pitchX, pitchY) / 2 * ppm - 1).ceil(), n = 2 * s + 1;
  final centres = [
    for (final q in qs) [for (final r in q.centers) for (final c in r) (c.dx * ppm, c.dy * ppm)]
  ];
  final dx = List.filled(qs.length, 0.0), dy = List.filled(qs.length, 0.0);
  for (var i = 0; i < qs.length; i++) {
    final acc = Float32List(n * n);
    for (final (x, y) in centres[i]) {
      final cx = pyRound(x), cy = pyRound(y);
      if (s <= cx && cx < w - s && s <= cy && cy < h - s) {
        for (var v = 0; v < n; v++) {
          for (var u = 0; u < n; u++) {
            acc[v * n + u] += response[(cy - s + v) * w + cx - s + u];
          }
        }
      }
    }
    final best = _argmax(acc);
    dx[i] = (best % n - s).toDouble();
    dy[i] = (best ~/ n - s).toDouble();
  }
  for (var i = 1; i < qs.length; i++) { // neighbours in a block differ by well under half a pitch
    dx[i] += pyRound((dx[i - 1] - dx[i]) / pvx) * pvx;
    dy[i] += pyRound((dy[i - 1] - dy[i]) / pvy) * pvy;
  }

  final every = centres.expand((c) => c);
  final r = t.bubbleDiameterMm / 2 * ppm + 2;
  final bx0 = every.map((c) => c.$1).reduce(math.min) - r, by0 = every.map((c) => c.$2).reduce(math.min) - r;
  final bx1 = every.map((c) => c.$1).reduce(math.max) + r, by1 = every.map((c) => c.$2).reduce(math.max) + r;
  final regions = <(Int32List, Int32List)>[]; // per question: the pixels that tell offsets apart
  for (var i = 0; i < qs.length; i++) {
    final x0 = (centres[i].map((c) => c.$1).reduce(math.min) - 1.5 * pvx).toInt();
    final y0 = (centres[i].map((c) => c.$2).reduce(math.min) - 1.5 * pvy).toInt();
    final x1 = (centres[i].map((c) => c.$1).reduce(math.max) + 1.5 * pvx).toInt();
    final y1 = (centres[i].map((c) => c.$2).reduce(math.max) + 1.5 * pvy).toInt();
    final whole = qs.length > 1 && (i == 0 || i == qs.length - 1);
    final xs = <int>[], ys = <int>[];
    for (var y = math.max(y0, 0); y < math.min(y1, h); y++) {
      for (var x = math.max(x0, 0); x < math.min(x1, w); x++) {
        if (whole || !(x >= bx0 && x <= bx1 && y >= by0 && y <= by1)) {
          xs.add(x);
          ys.add(y);
        }
      }
    }
    regions.add((Int32List.fromList(xs), Int32List.fromList(ys)));
  }

  final scores = <(double, int, int)>[];
  for (var kx = -1; kx <= 1; kx++) {
    for (var ky = -1; ky <= 1; ky++) {
      var m = 0;
      var sa = 0.0, sb = 0.0, saa = 0.0, sbb = 0.0, sab = 0.0;
      for (var i = 0; i < qs.length; i++) {
        final ox = pyRound(dx[i] + kx * pvx), oy = pyRound(dy[i] + ky * pvy);
        final (xs, ys) = regions[i];
        for (var j = 0; j < xs.length; j++) {
          final x = xs[j] + ox, y = ys[j] + oy;
          if (x < 0 || y < 0 || x >= w || y >= h) continue;
          final a = blank[ys[j] * w + xs[j]];
          var b = dark[y * w + x];
          if (b > 0.5) b = 0.5;
          m++;
          sa += a;
          sb += b;
          saa += a * a;
          sbb += b * b;
          sab += a * b;
        }
      }
      var cc = -1.0;
      if (m > 10) {
        final va = saa - sa * sa / m, vb = sbb - sb * sb / m;
        if (va > 1e-9 && vb > 1e-9) cc = (sab - sa * sb / m) / math.sqrt(va * vb);
      }
      scores.add((cc, kx, ky));
    }
  }
  scores.sort((a, b) => a.$1 != b.$1
      ? b.$1.compareTo(a.$1)
      : a.$2 != b.$2
          ? b.$2 - a.$2
          : b.$3 - a.$3);
  final (_, kx, ky) = scores.first;
  return ([for (var i = 0; i < qs.length; i++) (dx[i] + kx * pvx, dy[i] + ky * pvy)], scores[0].$1 - scores[1].$1);
}

/// Sub-pixel place of the maximum at index [i], by a parabola through its neighbours.
double _peak(double Function(int) line, int i, int n) {
  if (i > 0 && i < n - 1) {
    final den = line(i - 1) - 2 * line(i) + line(i + 1);
    if (den < 0) return i + 0.5 * (line(i - 1) - line(i + 1)) / den;
  }
  return i.toDouble();
}

List<double> _cubic(Offset p, Template t) {
  final x = p.dx / t.widthMm, y = p.dy / t.heightMm;
  return [for (var i = 0; i < 4; i++) for (var j = 0; j < 4 - i; j++) math.pow(x, i) * math.pow(y, j) * 1.0];
}

/// Weighted least squares for both axes: 10 cubic coefficients each.
List<List<double>> _solve(List<List<double>> a, List<(double, double)> d, List<double> weight) {
  final am = cv.Mat.fromList(a.length, 10, cv.MatType.CV_64FC1,
      [for (var i = 0; i < a.length; i++) for (final v in a[i]) v * weight[i]]);
  final dm = cv.Mat.fromList(d.length, 2, cv.MatType.CV_64FC1,
      [for (var i = 0; i < d.length; i++) ...[d[i].$1 * weight[i], d[i].$2 * weight[i]]]);
  final (_, c) = cv.solve(am, dm, flags: cv.DECOMP_SVD);
  final out = [for (var k = 0; k < 10; k++) [c.at<double>(k, 0), c.at<double>(k, 1)]];
  for (final m in [am, dm, c]) {
    m.dispose();
  }
  return out;
}

(double, double) _apply(List<List<double>> coef, List<double> basis) {
  var x = 0.0, y = 0.0;
  for (var k = 0; k < 10; k++) {
    x += basis[k] * coef[k][0];
    y += basis[k] * coef[k][1];
  }
  return (x, y);
}

/// Every bubble outline's own displacement, outliers out, one cubic per axis over the whole page.
PageFit fitPage(cv.Mat dark, Template t, [double ppm = pxPerMm]) {
  final response = ringResponse(dark, t, ppm);
  final blankImg = _blankOf(t, ppm);
  final blank = Float32List(blankImg.rows * blankImg.cols);
  final grey = blankImg.data;
  for (var i = 0; i < blank.length; i++) {
    blank[i] = 1.0 - f32(grey[i] / 255.0);
  }
  final w = dark.cols, h = dark.rows, px = floatsOf(dark);
  final s = (fineMm * ppm).toInt(), n = 2 * s + 1;
  final at = <Offset>[], moved = <(double, double)>[], owner = <int>[];
  var margin = double.infinity;
  final index = {for (var i = 0; i < t.questions.length; i++) t.questions[i].id: i};
  for (final qs in blocks(t)) {
    final (coarse, blockMargin) = _coarse(px, response, blank, w, h, t, qs, ppm);
    margin = math.min(margin, blockMargin);
    for (var qi = 0; qi < qs.length; qi++) {
      final (ddx, ddy) = coarse[qi];
      for (final c in qs[qi].centers.expand((r) => r)) {
        final cx = pyRound(c.dx * ppm + ddx), cy = pyRound(c.dy * ppm + ddy);
        if (!(s + 1 <= cx && cx < w - s - 1 && s + 1 <= cy && cy < h - s - 1)) continue;
        double win(int u, int v) => response[(cy - s + v) * w + cx - s + u];
        var bu = 0, bv = 0;
        for (var v = 0; v < n; v++) {
          for (var u = 0; u < n; u++) {
            if (win(u, v) > win(bu, bv)) {
              bu = u;
              bv = v;
            }
          }
        }
        at.add(c);
        moved.add((
          cx + _peak((u) => win(u, bv), bu, n) - s - c.dx * ppm,
          cy + _peak((v) => win(bu, v), bv, n) - s - c.dy * ppm
        ));
        owner.add(index[qs[qi].id]!);
      }
    }
  }
  if (at.isEmpty) return PageFit(t, {}, {for (final q in t.questions) q.id: double.infinity}, 0);

  final mine = [for (var i = 0; i < t.questions.length; i++) <int>[]];
  for (var i = 0; i < owner.length; i++) {
    mine[owner[i]].add(i);
  }
  final kept = <int>[];
  for (final ix in mine) {
    if (ix.isEmpty) continue;
    final mx = _median([for (final i in ix) moved[i].$1]), my = _median([for (final i in ix) moved[i].$2]);
    kept.addAll(ix.where((i) => Offset(moved[i].$1 - mx, moved[i].$2 - my).distance <= outlierMm * ppm));
  }
  kept.sort();
  final basis = [for (final p in at) _cubic(p, t)];
  double miss(List<List<double>> coef, int i) {
    final (x, y) = _apply(coef, basis[i]);
    return Offset(x - moved[i].$1, y - moved[i].$2).distance;
  }

  final a = [for (final i in kept) basis[i]], d = [for (final i in kept) moved[i]];
  var weight = List.filled(kept.length, 1.0);
  late List<List<double>> coef;
  for (var it = 0; it < 4; it++) { // reweighted least squares: a bubble far off the surface counts less
    coef = _solve(a, d, weight);
    weight = [for (final i in kept) 1.0 / math.max(miss(coef, i), 0.3 * ppm)];
  }

  final residual = <String, double>{}, shifts = <String, (double, double)>{}, questions = <Question>[];
  for (var qi = 0; qi < t.questions.length; qi++) {
    final q = t.questions[qi];
    residual[q.id] =
        mine[qi].isEmpty ? double.infinity : _median([for (final i in mine[qi]) miss(coef, i) / ppm]);
    var sx = 0.0, sy = 0.0, count = 0;
    final centers = [
      for (final row in q.centers)
        [
          for (final c in row)
            () {
              final (x, y) = _apply(coef, _cubic(c, t));
              sx += x;
              sy += y;
              count++;
              return c + Offset(x / ppm, y / ppm);
            }()
        ]
    ];
    shifts[q.id] = (sx / count, sy / count);
    questions.add(Question(q.id, q.label, q.answerType, q.readRule, q.rowLabels, q.colLabels, centers, q.required));
  }
  return PageFit(t.withQuestions(questions), shifts, residual, margin);
}

/// With exactly 3 markers decoded and naming one template, find the 4th by its known printed pattern and add it;
/// otherwise return the markers as they are (scan.py `locate_fourth`, ADR-0001).
List<(int, List<Offset>)> locateFourth(cv.Mat gray, List<(int, List<Offset>)> markers, Map<int, Template> templates,
    [double ppm = pxPerMm]) {
  if (markers.length != 3) return markers;
  final Template t;
  try {
    t = identifyTemplate(markers, templates);
  } on ScanFailure {
    return markers; // including QuizNotOnPhone and UncutSheet: the caller raises them
  }
  final wanted = {for (final MapEntry(key: c, value: mid) in t.markerIds().entries) mid: c};
  final found = {for (final (mid, _) in markers) mid};
  final missing = [for (final MapEntry(key: mid, value: c) in wanted.entries) if (!found.contains(mid)) c];
  if (missing.length != 1) return markers;
  final squares = t.markerSquaresMm();
  final src = cv.Mat.fromList(12, 2, cv.MatType.CV_64FC1,
      [for (final (mid, _) in markers) for (final p in squares[wanted[mid]]!) ...[p.dx * ppm, p.dy * ppm]]);
  final dst = cv.Mat.fromList(
      12, 2, cv.MatType.CV_64FC1, [for (final (_, pts) in markers) for (final p in pts) ...[p.dx, p.dy]]);
  final h = cv.findHomography(src, dst, method: 0); // template px -> photo px
  src.dispose();
  dst.dispose();
  if (h.isEmpty) {
    h.dispose();
    return markers;
  }
  final m = [for (var r = 0; r < 3; r++) for (var c = 0; c < 3; c++) h.at<double>(r, c)];
  h.dispose();
  final sq = squares[missing[0]]!;
  final x0 = sq[0].dx - locatePadMm, y0 = sq[0].dy - locatePadMm;
  final x1 = sq[2].dx + locatePadMm, y1 = sq[2].dy + locatePadMm;
  final wx = ((x0 - locateSearchMm) * ppm).toInt(), wy = ((y0 - locateSearchMm) * ppm).toInt();
  final size = (((x1 + locateSearchMm) * ppm).toInt() - wx, ((y1 + locateSearchMm) * ppm).toInt() - wy);
  final shifted = cv.Mat.fromList(3, 3, cv.MatType.CV_64FC1, [
    for (var r = 0; r < 3; r++) ...[m[3 * r], m[3 * r + 1], m[3 * r] * wx + m[3 * r + 1] * wy + m[3 * r + 2]]
  ]);
  final window = cv.warpPerspective(gray, shifted, size,
      flags: cv.INTER_LINEAR | cv.WARP_INVERSE_MAP, borderValue: cv.Scalar.all(0));
  final window32 = window.convertTo(cv.MatType.CV_32FC1);
  final blank = _blankOf(t, ppm);
  final left = (x0 * ppm).toInt(), top = (y0 * ppm).toInt();
  final crop = blank.region(cv.Rect(left, top, (x1 * ppm).toInt() - left, (y1 * ppm).toInt() - top));
  final crop32 = crop.convertTo(cv.MatType.CV_32FC1);
  final printed = cv.gaussianBlur(crop32, (0, 0), 0.5 * ppm);
  final match = cv.matchTemplate(window32, printed, cv.TM_CCOEFF_NORMED);
  final w = match.cols, rows = match.rows, r = Float32List.fromList(floatsOf(match));
  for (final mat in [shifted, window, crop, crop32, printed, match]) {
    mat.dispose();
  }
  final at = _argmax(r), ix = at % w, iy = at ~/ w, best = r[at];
  final k = (3 * ppm).toInt();
  var other = -1.0;
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < w; x++) {
      if ((x - ix).abs() <= k && (y - iy).abs() <= k) continue;
      other = math.max(other, r[y * w + x]);
    }
  }
  final onEdge = [ix, iy, w - 1 - ix, rows - 1 - iy].reduce(math.min) < 2;
  if (best < locateMinNcc || best - other < locateMinMargin || onEdge) {
    window32.dispose();
    return markers;
  }
  final side = pyRound(t.markerSizeMm * ppm), cell = pyRound(side / 7);
  final seen = window32.region(cv.Rect(ix + pyRound(sq[0].dx * ppm) - left + cell,
      iy + pyRound(sq[0].dy * ppm) - top + cell, side - 2 * cell, side - 2 * cell));
  final (own, otherId) = bitsScores(seen, t.markerIds()[missing[0]]!, side, ppm);
  seen.dispose();
  window32.dispose();
  if (own < locateMinBitsNcc || own - otherId < locateMinBitsMargin) return markers;
  final movedX = ix - (left - wx), movedY = iy - (top - wy); // template px off its predicted place
  Offset map(Offset p) {
    final x = p.dx * ppm + movedX, y = p.dy * ppm + movedY, z = m[6] * x + m[7] * y + m[8];
    return Offset((m[0] * x + m[1] * y + m[2]) / z, (m[3] * x + m[4] * y + m[5]) / z);
  }

  return [...markers, (t.markerIds()[missing[0]]!, [for (final p in sq) map(p)])];
}

const double _keyInk = 0.75;

/// scan.py `key_square`: within 2 mm of its place, a solid 3 mm window with clean paper 2.8 to 3.6 mm from its middle.
bool keySquare(cv.Mat dark, Template t, [double ppm = pxPerMm]) {
  final b = t.nameBox;
  if (b == null) return false;
  final half = (1.5 * ppm).toInt(), r = (2 * ppm).toInt(), inner = (2.8 * ppm).toInt(), outer = (3.6 * ppm).toInt();
  final m = r + outer, side = 2 * m + 1;
  final x0 = ((b.x + keySquareMm / 2) * ppm).toInt() - m, y0 = ((b.y + b.h / 2) * ppm).toInt() - m;
  final w = dark.cols, px = floatsOf(dark), ink = markerInk(dark, t, ppm);

  /// How many pixels at least [level] dark lie in the (2k + 1) square round (x, y).
  int Function(int x, int y, int k) counter(double level) {
    final sums = List.filled((side + 1) * (side + 1), 0);
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        sums[(y + 1) * (side + 1) + x + 1] = sums[y * (side + 1) + x + 1] + sums[(y + 1) * (side + 1) + x] - sums[y * (side + 1) + x] +
            (px[(y0 + y) * w + x0 + x] >= level ? 1 : 0);
      }
    }
    int at(int x, int y) => sums[y * (side + 1) + x];
    return (x, y, k) => at(x + k + 1, y + k + 1) - at(x - k, y + k + 1) - at(x + k + 1, y - k) + at(x - k, y - k);
  }

  int area(int k) => (2 * k + 1) * (2 * k + 1);
  final solid = counter(_keyInk * ink), marked = counter(0.5 * ink);
  for (var y = outer; y <= outer + 2 * r; y++) {
    for (var x = outer; x <= outer + 2 * r; x++) {
      if (solid(x, y, half) >= 0.9 * area(half) && marked(x, y, outer) - marked(x, y, inner) <= 0.05 * (area(outer) - area(inner))) return true;
    }
  }
  return false;
}

/// scan.py `fit_sheet`: the page fit, the template as printed, and whether this is a key sheet: the solid square and
/// no Student ID outlines. Both, as glare or a slip of paper can hide a student's outlines too.
(PageFit, Template, bool) fitSheet(cv.Mat dark, Template t, [double ppm = pxPerMm]) {
  final page = fitPage(dark, t, ppm);
  if (!keySquare(dark, t, ppm)) return (page, t, false);
  if (!page.misaligned && (outlineContrast(dark, page.template, const {}, ppm)['student_id'] ?? 1) >= lowContrast) {
    return (page, t, false);
  }
  final key = t.withoutStudentId;
  return (fitPage(dark, key, ppm), key, true);
}
