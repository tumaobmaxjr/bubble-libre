/// The on-phone engine: `scan()` of engine/bubblelibre/scan.py, plus the name and flag crops and the
/// straightened evidence photo the app keeps instead of the camera's original (ADR-0006). Held to the
/// reference by test/engine/photo_parity_test.dart.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart';
import '../engine.dart';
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
      final markers = detectMarkers(gray);
      if (markers.isEmpty) throw ScanFailure('no markers found: is the whole sheet in the photo?');
      final t = identifyTemplate(markers, templates);
      aligned = align(gray, t, markers);
      dark = darknessMap(aligned, t.bubbleDiameterMm);
      final shifts = localShifts(dark, t);
      if (misaligned(shifts)) {
        throw ScanFailure("the sheet doesn't line up (bent page or a blurry photo): "
            'flatten the sheet, hold the phone still and retake it');
      }
      final contrast = outlineContrast(dark, t, shifts);
      alignedBright = align(bright, t, markers);
      final blown = clipped(alignedBright, plateau(bright), t, shifts);
      final raw = compensateContrast(fillScores(dark, t, shifts), contrast);
      final th = sheetThresholds([for (final s in raw.values) for (final row in s) ...row]);
      final scores = solidMarks(raw, compensateContrast(quarterScores(dark, t, shifts), contrast), th);
      // a far shift is the search's guess (it can snap onto paper): a read that depends on it is not sure
      final far = {
        for (final MapEntry(key: qid, value: (dx, dy)) in shifts.entries)
          if (math.max(dx.abs(), dy.abs()) >= farShiftMm * pxPerMm) qid
      };
      final plain = far.isEmpty
          ? null
          : solidMarks(compensateContrast(fillScores(dark, t, {}), contrast),
              compensateContrast(quarterScores(dark, t, {}), contrast), th);
      final washed = markerInk(dark, t) < washedInk;
      final circles = circled(scores, compensateContrast(fillScores(dark, t, shifts, ring: true), contrast), th);

      final responses = <String, Object?>{};
      final flags = <Flag>[];
      for (final q in t.questions) {
        var (value, fl) = readQuestion(q, scores[q.id]!, th);
        responses[q.id] = value;
        // the middle reads blank, the ring doesn't: not a sure blank
        if (fl.isEmpty && circles[q.id]!.isNotEmpty) {
          fl = [Flag(questionId: q.id, reason: 'circled', cells: circles[q.id]!, suggestion: value)];
        }
        if (fl.isEmpty && far.contains(q.id)) {
          final (inPlace, inPlaceFl) = readQuestion(q, plain![q.id]!, th);
          if (inPlaceFl.isNotEmpty || jsonEncode(inPlace) != jsonEncode(value)) {  // an unsure row in place reads null too
            fl = [Flag(questionId: q.id, reason: 'ambiguous', cells: [], suggestion: value)];
          }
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
            'retake it with even light and the sheet filling the frame');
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
