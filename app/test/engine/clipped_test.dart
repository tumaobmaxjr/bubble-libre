// The clipped-highlight flag (engine/bubblelibre/scan.py `clipped`, ADR-0005) and its white-sheet exception,
// on synthetic aligned sheets like engine/tests/test_distortions.py.
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/phone/pipeline.dart';
import 'package:bubblelibre/engine/phone/read.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

Template _template(String name) => Template.fromJson(
    (jsonDecode(File('test/fixtures/sheet_$name.json').readAsStringSync()) as Map<String, dynamic>)['template']
        as Map<String, dynamic>);

/// An aligned sheet at [value] with black corner squares; [paint] edits it in place (row-major bytes).
cv.Mat _aligned(Template t, int value, [void Function(List<int> px, int w, int h)? paint]) {
  final w = (t.widthMm * pxPerMm).toInt(), h = (t.heightMm * pxPerMm).toInt();
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC1)..setTo(cv.Scalar.all(value.toDouble()));
  final px = m.data;
  void square(int ink) {
    for (final sq in t.markerSquaresMm().values) {
      for (var y = (sq[0].dy * pxPerMm).toInt(); y < (sq[2].dy * pxPerMm).toInt(); y++) {
        for (var x = (sq[0].dx * pxPerMm).toInt(); x < (sq[2].dx * pxPerMm).toInt(); x++) {
          px[y * w + x] = ink;
        }
      }
    }
  }

  square(0);
  paint?.call(px, w, h);
  return m;
}

void main() {
  final t = _template('50-abcd');

  test('paper at the ceiling all over with black markers (a scan, a clean render): nothing flagged', () {
    final white = _aligned(t, 255);
    expect(whiteSheet(white, 255, t), isTrue);
    expect(clipped(white, 255, t, {}).values, everyElement(isFalse));
  });

  test('glare over the whole sheet lifts the markers: every question flagged', () {
    final lifted = _aligned(t, 255, (px, w, h) {
      for (var i = 0; i < px.length; i++) {
        if (px[i] == 0) px[i] = 120;
      }
    });
    expect(whiteSheet(lifted, 255, t), isFalse);
    expect(clipped(lifted, 255, t, {}).values, everyElement(isTrue));
  });

  test('a spot leaves margins under the clip band: the clipped questions are flagged', () {
    final spot = _aligned(t, 255, (px, w, h) {
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w ~/ 2; x++) {
          if (px[y * w + x] != 0) px[y * w + x] = 230;
        }
      }
    });
    expect(whiteSheet(spot, 255, t), isFalse);
    expect(clipped(spot, 255, t, {}).values, contains(isTrue));
  });

  test('the band sits under the brightest channel, not the grey: a warm tint keeps red at the ceiling', () {
    final bgr = cv.Mat.fromList(1, 2, cv.MatType.CV_8UC3, [191, 242, 255, 10, 20, 30]); // B x0.75, G x0.95 clipped
    final b = brightestChannel(bgr);
    expect([b.at<int>(0, 0), b.at<int>(0, 1)], [255, 30]);
  });
}
