// The page field, the 4th-square locate and the preview gate, as in engine/tests/test_page_field.py,
// test_fourth_square.py and test_preview_gate.py.
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/page_field.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/engine/phone/pipeline.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

Template template(String name) => Template.fromJson(
    (jsonDecode(File('test/fixtures/sheet_$name.json').readAsStringSync()) as Map<String, dynamic>)['template']
        as Map<String, dynamic>);

final t = template('sample-quiz');

/// The blank sheet with q1's B shaded and [moveQ]'s bubbles printed [by] mm off.
cv.Mat sheet({String? moveQ, Offset by = Offset.zero}) {
  final printed = moveQ == null
      ? t
      : t.withQuestions([
          for (final q in t.questions)
            q.id != moveQ
                ? q
                : Question(q.id, q.label, q.answerType, q.readRule, q.rowLabels, q.colLabels,
                    [for (final row in q.centers) [for (final c in row) c + by]], q.required)
        ]);
  final img = renderBlank(printed);
  final c = printed.question('q1').centers[0][1];
  cv.circle(img, cv.Point(pyRound(c.dx * 8), pyRound(c.dy * 8)), pyRound(t.bubbleDiameterMm * 4), cv.Scalar.all(20),
      thickness: -1);
  return img;
}

ScanOutcome scan(cv.Mat img) => PhoneEngine().scanSync(cv.imencode('.png', img).$2, {t.id: t});

void cover(cv.Mat img, int corner, {required bool blur, double sigmaMm = 1.0}) {
  final sq = t.markerSquaresMm()[corner]!;
  final centre = (sq[0] + sq[2]) / 2;
  if (!blur) {
    cv.ellipse(img, cv.Point((centre.dx * 8).toInt(), (centre.dy * 8).toInt()), cv.Point(104, 80), 35, 0, 360,
        cv.Scalar.all(150), thickness: -1);
    return;
  }
  final x0 = ((sq[0].dx - 4) * 8).toInt(), y0 = ((sq[0].dy - 4) * 8).toInt();
  final part = img.region(cv.Rect(x0, y0, 20 * 8, 20 * 8));
  cv.gaussianBlur(part, (0, 0), sigmaMm * 8).copyTo(part);
}

void main() {
  for (final name in ['half-mixed-letters', 'sample-quiz']) {
    test('the blank $name sheet is drawn as the reference draws it', () {
      final want = cv.imread('test/fixtures/blank/$name.png', flags: cv.IMREAD_GRAYSCALE);
      final got = renderBlank(template(name), 4);
      expect((got.cols, got.rows), (want.cols, want.rows));
      final w = want.data, g = got.data;
      expect([for (var i = 0; i < w.length; i++) if ((w[i] - g[i]).abs() > 8) i].length, 0);
    });
  }

  test('a flat page reads', () {
    final out = scan(sheet());
    expect(out.responses['q1'], 'B');
  });

  test('a question printed off the page field is flagged', () {
    final out = scan(sheet(moveQ: 'q7', by: const Offset(0, 1.5)));
    expect(out.flags.map((f) => f.questionId), contains('q7'));
  });

  for (var corner = 0; corner < 2; corner++) {
    test('a blurred square $corner is located', () {
      final blurred = sheet();
      cover(blurred, corner, blur: true);
      expect(detectMarkers(blurred), hasLength(3));
      expect(locateFourth(blurred, detectMarkers(blurred), {t.id: t}), hasLength(4));
      expect(scan(blurred).responses['q1'], 'B');
    });
  }

  test('a square blurred past telling its bits is refused', () {
    final img = sheet();
    cover(img, 0, blur: true, sigmaMm: 1.3);
    expect(detectMarkers(img), hasLength(3));
    expect(() => scan(img), throwsA(isA<ScanFailure>()));
  });

  for (final kind in ['black', 'box', 'other-id']) {
    for (final off in const [Offset.zero, Offset(-8, 0), Offset(0, -8)]) {
      test('a $kind square ${off.dx},${off.dy} mm off is not located', () {
        final img = sheet();
        final side = pyRound(t.markerSizeMm * 8), sq = t.markerSquaresMm()[2]!;
        cv.rectangle(img, cv.Rect(((sq[0].dx - 2) * 8).toInt(), ((sq[0].dy - 2) * 8).toInt(), side + 32, side + 32),
            cv.Scalar.all(250), thickness: -1);
        final x = ((sq[0].dx + off.dx) * 8).toInt(), y = ((sq[0].dy + off.dy) * 8).toInt();
        final part = img.region(cv.Rect(x, y, side, side));
        if (kind == 'other-id') {
          final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000);
          cv.gaussianBlur(dict.generateImageMarker(t.markerIds()[2]! + 7, side), (0, 0), 8).copyTo(part);
        } else {
          part.setTo(cv.Scalar.all(25));
          if (kind == 'box') {
            final k = pyRound(1.7 * 8);
            img.region(cv.Rect(x + k, y + k, side - 2 * k, side - 2 * k)).setTo(cv.Scalar.all(250));
          }
        }
        final markers = detectMarkers(img);
        expect(markers, hasLength(3));
        expect(locateFourth(img, markers, {t.id: t}), hasLength(3));
        expect(() => scan(img), throwsA(isA<ScanFailure>()));
      });
    }
  }

  test('a square that could as well be another id is not located', () {
    final own = t.markerIds()[2]!, side = pyRound(t.markerSizeMm * 8), cell = pyRound(side / 7);
    final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000);
    final sq = t.markerSquaresMm()[2]!;
    final x = pyRound(sq[0].dx * 8), y = pyRound(sq[0].dy * 8);
    // the id nearest to `own` bit for bit, mixed 42 % into it
    final mine = dict.generateImageMarker(own, side);
    var near = 0, best = double.negativeInfinity;
    for (var i = 0; i < 1000; i++) {
      if (i == own) continue;
      final other = dict.generateImageMarker(i, side);
      final r = cv.matchTemplate(mine.region(cv.Rect(cell, cell, side - 2 * cell, side - 2 * cell)),
          other.region(cv.Rect(cell, cell, side - 2 * cell, side - 2 * cell)), cv.TM_CCOEFF_NORMED);
      final score = cv.minMaxLoc(r).$2;
      if (score > best) {
        best = score;
        near = i;
      }
      other.dispose();
    }
    final img = sheet();
    final mix = cv.addWeighted(mine, 0.58, dict.generateImageMarker(near, side), 0.42, 0);
    cv.gaussianBlur(mix, (0, 0), 0.8 * 8).copyTo(img.region(cv.Rect(x, y, side, side)));
    final (o, other) = bitsScores(img.region(cv.Rect(x + cell, y + cell, side - 2 * cell, side - 2 * cell)), own, side, 8);
    expect(o, greaterThanOrEqualTo(locateMinBitsNcc));
    expect(o - other, lessThan(locateMinBitsMargin)); // only the margin refuses it
    expect(detectMarkers(img), hasLength(3));
    expect(locateFourth(img, detectMarkers(img), {t.id: t}), hasLength(3));
  });

  for (var corner = 0; corner < 4; corner++) {
    test('a covered square $corner is refused', () {
      final covered = sheet();
      cover(covered, corner, blur: false);
      expect(() => scan(covered), throwsA(isA<ScanFailure>()));
    });
  }

  test('the preview gate passes a flat sheet and fails one with 2 squares', () {
    expect(previewGate(sheet(), {t.id: t}), isTrue);
    final two = sheet();
    cover(two, 0, blur: false);
    cover(two, 1, blur: false);
    expect(previewGate(two, {t.id: t}), isFalse);
  });
}
