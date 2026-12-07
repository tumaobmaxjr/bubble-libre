import 'dart:ui';

import 'package:bubblelibre/widgets/frame_to_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void at(Offset got, double x, double y) {
    expect(got.dx, closeTo(x, 0.01));
    expect(got.dy, closeTo(y, 0.01));
  }

  const preview = Size(1080, 1920); // 9:16, portrait

  test('an upright 9:16 frame in a wider box (0.625): scaled to the width, top and bottom cut', () {
    Offset map(Offset p) => frameToView(p, const Size(360, 640), 0, preview, const Size(360, 576));
    at(map(Offset.zero), 0, -32);
    at(map(const Offset(360, 640)), 360, 608);
  });

  test('a landscape sensor frame is turned a quarter clockwise', () {
    Offset map(Offset p) => frameToView(p, const Size(640, 360), 1, preview, const Size(360, 640));
    at(map(Offset.zero), 360, 0); // the sensor's top left is the screen's top right
    at(map(const Offset(640, 360)), 0, 640);
    at(map(const Offset(640, 0)), 360, 640);
  });

  test('in a box taller than 9:16 the sides are cut', () {
    // k = 800 / 640 = 1.25: 450 wide in 360
    at(frameToView(Offset.zero, const Size(640, 360), 1, preview, const Size(360, 800)), 405, 0);
    at(frameToView(const Offset(320, 180), const Size(640, 360), 1, preview, const Size(360, 800)), 180, 400);
  });

  test('a 4:3 frame is cropped to the 16:9 preview first', () {
    // upright 480 x 640, the preview shows its middle 360
    at(frameToView(Offset.zero, const Size(640, 480), 1, preview, const Size(360, 640)), 420, 0);
    at(frameToView(const Offset(0, 420), const Size(640, 480), 1, preview, const Size(360, 640)), 0, 0);
  });

  test('half and three-quarter turns', () {
    at(frameToView(Offset.zero, const Size(360, 640), 2, preview, const Size(360, 640)), 360, 640);
    at(frameToView(Offset.zero, const Size(640, 360), 3, preview, const Size(360, 640)), 0, 640);
  });

  test('a 4:3 preview (the full sensor) and a 4:3 frame: no frame crop, only the cover crop', () {
    const full = Size(1080, 1440);
    // k = 800 / 640 = 1.25: 600 wide in 360
    at(frameToView(Offset.zero, const Size(640, 480), 1, full, const Size(360, 800)), 480, 0);
    at(frameToView(const Offset(320, 240), const Size(640, 480), 1, full, const Size(360, 800)), 180, 400);
  });

  test('a 4:3 preview and a 16:9 frame: the frame covers only the preview\'s middle', () {
    const full = Size(1080, 1440);
    // upright 360 x 640 inside a 480 x 640 preview, 60 in from each side; k = 480 / 640
    at(frameToView(const Offset(0, 360), const Size(640, 360), 1, full, const Size(360, 480)), 45, 0);
    at(frameToView(const Offset(640, 0), const Size(640, 360), 1, full, const Size(360, 480)), 315, 480);
  });
}
