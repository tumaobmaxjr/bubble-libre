/// The on-phone engine: `scan()` of engine/bubblelibre/scan.py, plus the name and flag crops and the
/// straightened evidence photo the app keeps instead of the camera's original (ADR-0006). Held to the
/// reference by test/engine/photo_parity_test.dart.
library;

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart';
import '../engine.dart';
import 'page_field.dart';
import 'pipeline.dart';
import 'read.dart';

class PhoneEngine implements Engine {
  /// Scanning a 12 MP photo takes seconds: keep it off the UI isolate.
  @override
  Future<ScanOutcome> scan(Uint8List jpeg, Map<int, Template> templates) =>
      Isolate.run(() => scanSync(jpeg, templates));

  ScanOutcome scanSync(Uint8List jpeg, Map<int, Template> templates) {
    // like cli.py: cv2.imread (color, EXIF orientation applied), then scan.py's BGR2GRAY
    final color = cv.imdecode(jpeg, cv.IMREAD_COLOR);
    if (color.isEmpty) {
      color.dispose();
      throw ScanFailure('cannot read image');
    }
    final cv.Mat gray, bright;
    try {
      gray = cv.cvtColor(color, cv.COLOR_BGR2GRAY);
      bright = brightestChannel(color);
    } finally {
      color.dispose();
    }
    cv.Mat? aligned, dark, alignedBright;
    try {
      final markers = locateFourth(gray, detectMarkers(gray), templates);
      if (markers.isEmpty) throw ScanFailure('no markers found: is the whole sheet in the photo?', ScanReason.noSheet);
      var t = identifyTemplate(markers, templates);
      aligned = align(gray, t, markers);
      dark = darknessMap(aligned, t.bubbleDiameterMm);
      final (page, printed, keySheet) = fitSheet(dark, t);
      if (page.misaligned) {
        throw ScanFailure("the sheet doesn't line up (bent page or a blurry photo): "
            'flatten the sheet, hold the phone still and retake it', ScanReason.bent);
      }
      t = page.template; // every bubble now has its own centre
      const shifts = <String, (double, double)>{};
      final contrast = outlineContrast(dark, t, shifts);
      alignedBright = align(bright, t, markers);
      final blown = clipped(alignedBright, plateau(bright), t, shifts, printed);
      final raw = compensateContrast(fillScores(dark, t, shifts), contrast);
      final th = sheetThresholds([for (final s in raw.values) for (final row in s) ...row]);
      final ths = <String, Thresholds>{};
      for (final qs in blocks(printed)) { // the printed sheet's blocks: the fitted centres would split them
        final expected = qs.fold(0, (n, q) => n + (q.readRule == 'digit_columns' ? q.centers[0].length : q.centers.length));
        final b = blockThresholds([for (final q in qs) for (final row in raw[q.id]!) ...row], expected, th);
        for (final q in qs) {
          ths[q.id] = b;
        }
      }
      final quarters = compensateContrast(quarterScores(dark, t, shifts), contrast);
      final tops = compensateContrast(topScores(dark, t, shifts), contrast);
      final crosses = sectorScores(dark, t, shifts, crossBand);
      final middles = compensateContrast(fillScores(dark, t, shifts, share: middleShare), contrast);
      final washed = markerInk(dark, t) < washedInk;
      final rings = compensateContrast(fillScores(dark, t, shifts, ring: true), contrast);
      final outsides = compensateContrast({
        for (final MapEntry(key: qid, value: v) in sectorScores(dark, t, shifts, outsideBand).entries)
          qid: [for (final row in v) [for (final sec in row) sec[openSectors]]]
      }, contrast);
      final scores = <String, List<List<double>>>{}, circles = <String, List<(int, int)>>{};
      final parts = <Thresholds, List<String>>{}; // the questions read with the same thresholds together
      for (final qid in raw.keys) {
        parts.putIfAbsent(ths[qid]!, () => []).add(qid);
      }
      for (final MapEntry(key: part, value: ids) in parts.entries) {
        Map<String, V> sub<V>(Map<String, V> d) => {for (final qid in ids) qid: d[qid] as V};
        scores.addAll(solidMarks(sub(raw), sub(quarters), sub(tops), sub(crosses), part, sub(middles)));
        circles.addAll(circled(sub(scores), sub(rings), part, sub(outsides)));
      }

      final responses = <String, Object?>{};
      final flags = <Flag>[];
      for (final q in t.questions) {
        var (value, fl) = readQuestion(q, scores[q.id]!, ths[q.id]!);
        responses[q.id] = value;
        final s = scores[q.id]!, r0 = raw[q.id]!;
        final lines = [
          for (var r = 0; r < s.length; r++) for (var c = 0; c < s[r].length; c++) if (s[r][c] != r0[r][c]) (r, c)
        ];
        // only the lines are unsure: say what they are, and leave them out of the suggestion
        if (lines.isNotEmpty && fl.every((f) => f.cells.every(lines.contains))) {
          final without = [for (var r = 0; r < s.length; r++) [for (var c = 0; c < s[r].length; c++) s[r][c] != r0[r][c] ? 0.0 : s[r][c]]];
          // ink round a lighter middle is a circle or a donut; an X, a tick or a line darkens the middle most
          final reason = lines.every((rc) => rings[q.id]![rc.$1][rc.$2] >= r0[rc.$1][rc.$2]) ? 'circled' : 'stroke';
          fl = [Flag(questionId: q.id, reason: reason, cells: lines, suggestion: readQuestion(q, without, ths[q.id]!).$1)];
        }
        // the middle reads blank, the ring doesn't: not a sure blank
        if (fl.isEmpty && circles[q.id]!.isNotEmpty) {
          fl = [Flag(questionId: q.id, reason: 'circled', cells: circles[q.id]!, suggestion: value)];
        }
        // its bubbles are not where the page field says
        if (fl.isEmpty && page.residualMm[q.id]! > offFieldMm) {
          fl = [Flag(questionId: q.id, reason: 'ambiguous', cells: [], suggestion: value)];
        }
        if ((contrast[q.id]! < lowContrast || blown[q.id]!) && fl.isEmpty) {
          fl = [Flag(questionId: q.id, reason: 'low_contrast', cells: [], suggestion: value)];
        }
        // a faint mark may have washed out with the ink: not a sure blank (ADR-0005)
        if (washed && fl.isEmpty && isBlank(value)) fl = [Flag(questionId: q.id, reason: 'faded', cells: [])];
        flags.addAll(fl);
      }
      // When most of the sheet is unclear, a mark lost entirely (e.g. clipped by glare) looks like a
      // confident blank; refuse the photo instead of returning results (ADR-0005).
      if (needsRetake(flags, t.questions.length)) {
        throw ScanFailure('photo too unclear to read reliably (most marks unclear): '
            'retake it with even light and the sheet filling the frame', ScanReason.unclear);
      }
      final b = t.nameBox;
      return ScanOutcome(
        templateId: t.id,
        responses: responses,
        flags: flags,
        nameCropPng: b == null
            ? null
            : _png(aligned, pyRound(b.x * pxPerMm), pyRound(b.y * pxPerMm), pyRound(b.w * pxPerMm),
                pyRound(b.h * pxPerMm)),
        flagCropsPng: {for (final f in flags) f.questionId: _flagCrop(aligned, t.question(f.questionId), f.cells)},
        photoWebp: _photo(aligned),
        keySheet: keySheet,
      );
    } finally {
      gray.dispose();
      bright.dispose();
      aligned?.dispose();
      alignedBright?.dispose();
      dark?.dispose();
    }
  }
}

const gateLongSide = 1600; // a preview frame is 1200x1600
const gatePxPerMm = 4.0;

/// Would a photo of this preview frame line up? scan.py `preview_gate`: the same alignment steps at 4 px/mm, 4
/// squares (one may be located), the fit check and the page field's confidence rule. It cannot see glare or shine.
bool previewGate(cv.Mat gray, Map<int, Template> templates) {
  final scale = gateLongSide / math.max(gray.rows, gray.cols);
  final frame = scale < 1 ? cv.resize(gray, (0, 0), fx: scale, fy: scale, interpolation: cv.INTER_AREA) : gray;
  cv.Mat? aligned, dark;
  try {
    final markers = locateFourth(frame, detectMarkers(frame), templates, gatePxPerMm);
    final t = identifyTemplate(markers, templates);
    aligned = align(frame, t, markers, gatePxPerMm);
    dark = darknessMap(aligned, t.bubbleDiameterMm, gatePxPerMm);
    return !fitSheet(dark, t, gatePxPerMm).$1.misaligned;
  } on ScanFailure {
    return false;
  } finally {
    aligned?.dispose();
    dark?.dispose();
    if (!identical(frame, gray)) frame.dispose();
  }
}

/// The aligned sheet (cropped, straightened, gray) as the evidence photo: see [ScanOutcome.photoWebp].
/// Null if encoding fails: the sheet was read fine, so it is saved without a photo rather than refused.
Uint8List? _photo(cv.Mat aligned) {
  final scale = 1200 / math.max(aligned.rows, aligned.cols);
  final small = cv.resize(aligned, (0, 0), fx: scale, fy: scale, interpolation: cv.INTER_AREA);
  final params = cv.VecI32.fromList([cv.IMWRITE_WEBP_QUALITY, 70]);
  try {
    final (ok, webp) = cv.imencode('.webp', small, params: params);
    return ok ? webp : null;
  } catch (_) {
    return null;
  } finally {
    small.dispose();
    params.dispose();
  }
}

/// Close-up of the whole row of bubbles a flag is in, like export_app_fixtures.py `flag_crop`: a number
/// or code (digit_columns), or a flag without cells, shows the whole question.
Uint8List _flagCrop(cv.Mat aligned, Question q, List<(int, int)> cells) {
  final rows = cells.isNotEmpty && q.readRule != 'digit_columns'
      ? {for (final (r, _) in cells) r}
      : {for (var r = 0; r < q.centers.length; r++) r};
  final pts = [for (final r in rows) ...q.centers[r]];
  const pad = 4.0; // mm around the outermost bubble centres
  final x0 = math.max(0, ((pts.map((p) => p.dx).reduce(math.min) - pad) * pxPerMm).toInt());
  final y0 = math.max(0, ((pts.map((p) => p.dy).reduce(math.min) - pad) * pxPerMm).toInt());
  final x1 = ((pts.map((p) => p.dx).reduce(math.max) + pad) * pxPerMm).toInt();
  final y1 = ((pts.map((p) => p.dy).reduce(math.max) + pad) * pxPerMm).toInt();
  return _png(aligned, x0, y0, x1 - x0, y1 - y0);
}

/// PNG of a rectangle of [img], clamped to the image like a numpy slice.
Uint8List _png(cv.Mat img, int x, int y, int w, int h) {
  final x1 = math.min(x + w, img.cols), y1 = math.min(y + h, img.rows);
  final crop = img.region(cv.Rect(x, y, x1 - x, y1 - y));
  final (ok, png) = cv.imencode('.png', crop);
  crop.dispose();
  if (!ok) throw StateError('PNG encoding failed');
  return png;
}
