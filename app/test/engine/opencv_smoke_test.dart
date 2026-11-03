import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

// Python `detect_markers` on the same file (engine/bubblelibre/scan.py).
const _reference = {
  4: [[56.24, 187.12], [91.6, 184.34], [91.33, 220.6], [55.4, 223.63]],
  254: [[653.17, 137.48], [696.16, 133.9], [697.41, 174.27], [654.35, 177.64]],
  502: [[670.13, 1099.16], [714.99, 1101.79], [715.47, 1146.53], [670.77, 1144.02]],
  752: [[46.0, 1064.7], [82.7, 1067.26], [82.27, 1107.55], [45.2, 1105.27]],
};

void main() {
  test('opencv_dart finds the four markers of a real frame where Python does', () {
    final bytes = File('test/fixtures/photos/real-s02-lamp-f010.jpg').readAsBytesSync();
    final gray = cv.imdecode(bytes, cv.IMREAD_GRAYSCALE);
    final params = cv.ArucoDetectorParameters.empty()..cornerRefinementMethod = 1; // CORNER_REFINE_SUBPIX
    final detector = cv.ArucoDetector.create(
        cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_5X5_1000), params);
    final (corners, ids, _) = detector.detectMarkers(gray);

    expect(ids.toSet(), _reference.keys.toSet());
    for (var i = 0; i < ids.length; i++) {
      final want = _reference[ids[i]]!;
      for (var k = 0; k < 4; k++) {
        expect(corners[i][k].x, closeTo(want[k][0], 0.5), reason: 'marker ${ids[i]} corner $k x');
        expect(corners[i][k].y, closeTo(want[k][1], 0.5), reason: 'marker ${ids[i]} corner $k y');
      }
    }
  });
}
