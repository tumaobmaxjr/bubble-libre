// Camera preview frames into the auto-capture gate: frame conversion and downscaling
// (camera_frames.dart), and the pacing of GatedCapture (capture.dart).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/phone/camera_frames.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

/// A one-plane camera image whose rows are [bytesPerRow] long (padding after [width] * [pixel] bytes).
CameraImage image(ImageFormatGroup group, int width, int height, int bytesPerRow, Uint8List bytes) =>
    CameraImage.fromPlatformInterface(CameraImageData(
      format: CameraImageFormat(group, raw: 0),
      planes: [CameraImagePlane(bytes: bytes, bytesPerRow: bytesPerRow)],
      height: height,
      width: width,
    ));

/// [m]'s rows padded with 0xEE to [stride] bytes; the last row unpadded, as Android sends it.
Uint8List padded(cv.Mat m, int stride) {
  final row = m.cols * m.channels;
  final out = Uint8List(stride * (m.rows - 1) + row)..fillRange(0, stride * (m.rows - 1) + row, 0xEE);
  final data = m.data;
  for (var r = 0; r < m.rows; r++) {
    out.setRange(r * stride, r * stride + row, data, r * row);
  }
  return out;
}

FrameInfo steady([double dx = 0]) => FrameInfo([
      for (final id in [4, 254, 502, 752])
        (id, [for (var k = 0; k < 4; k++) Offset(10.0 * id % 300 + k + dx, 20.0 + k)])
    ], 300, const Size(360, 640));

/// A camera whose image stream can fail to restart; its photos are files holding [7, 8, 9].
class FakeController extends Fake implements CameraController {
  FakeController(this.dir);
  final Directory dir;
  var streaming = true, failStart = false, starts = 0;
  String? error; // the value's errorDescription
  Completer<void>? holdPicture; // takePicture waits for it

  @override
  CameraValue get value => const CameraValue.uninitialized(
          CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90))
      .copyWith(isStreamingImages: streaming, errorDescription: error);

  @override
  void addListener(VoidCallback listener) {} // CameraCaptureSource watches the value for faults

  @override
  void removeListener(VoidCallback listener) {}

  @override
  Future<void> stopImageStream() async => streaming = false;

  @override
  Future<void> startImageStream(onLatestImageAvailable onAvailable) async {
    starts++;
    if (failStart) throw CameraException('stream', 'cannot restart');
    streaming = true;
  }

  @override
  Future<XFile> takePicture() async {
    await holdPicture?.future;
    return XFile((File('${dir.path}/photo.jpg')..writeAsBytesSync([7, 8, 9])).path);
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('grayFromCameraImage takes the Y plane of a YUV420 frame without row padding', () {
    final y = cv.Mat.fromList(3, 4, cv.MatType.CV_8UC1, [for (var i = 0; i < 12; i++) i * 10]);
    final gray = grayFromCameraImage(image(ImageFormatGroup.yuv420, 4, 3, 8, padded(y, 8)));
    expect(gray.rows, 3);
    expect(gray.cols, 4);
    expect(gray.data, y.data);
  });

  test('grayFromCameraImage converts an iOS BGRA frame to gray', () {
    final bgra = cv.Mat.fromList(2, 2, cv.MatType.CV_8UC4, [for (var i = 0; i < 4; i++) ...[50, 50, 50, 255]]);
    final gray = grayFromCameraImage(image(ImageFormatGroup.bgra8888, 2, 2, 12, padded(bgra, 12)));
    expect(gray.data, [50, 50, 50, 50]);
  });

  test('a full-size landscape preview frame is analyzed at the 640x360 size the gate was calibrated on', () {
    final png = cv.imread('test/fixtures/gate/s04-myphone-window-f021.png', flags: cv.IMREAD_GRAYSCALE);
    final big = cv.resize(cv.rotate(png, cv.ROTATE_90_CLOCKWISE), (1280, 720), interpolation: cv.INTER_CUBIC);
    final info = analyzePreview(image(ImageFormatGroup.yuv420, 1280, 720, 1344, padded(big, 1344)));
    expect(info.size, const Size(640, 360));
    expect(info.markers, hasLength(4));
    expect(info.sharpness, greaterThan(CaptureGate.minSharpness));
  });

  test('a 4:3 preview frame keeps its aspect ratio, long side 640', () {
    final png = cv.imread('test/fixtures/gate/s04-myphone-window-f021.png', flags: cv.IMREAD_GRAYSCALE);
    final big = cv.resize(png, (960, 1280), interpolation: cv.INTER_CUBIC);
    final info = analyzePreview(image(ImageFormatGroup.yuv420, 960, 1280, 960, big.data));
    expect(info.size, const Size(480, 640));
  });

  test('a 1280x960 frame is searched for squares at its own size; they come back in 640x480 units', () {
    // the sheet 520 px high in the middle of the frame: its squares are too small to decode at 640x480
    final photo = cv.imread('test/fixtures/flow/flow-ana.jpg', flags: cv.IMREAD_GRAYSCALE);
    final s = 520 / photo.rows;
    final sheet = cv.resize(photo, (0, 0), fx: s, fy: s, interpolation: cv.INTER_AREA);
    final left = (1280 - sheet.cols) ~/ 2;
    final frame = cv.copyMakeBorder(sheet, 220, 220, left, 1280 - sheet.cols - left, cv.BORDER_CONSTANT,
        value: cv.Scalar.all(90));
    final info = analyzePreview(image(ImageFormatGroup.yuv420, 1280, 960, 1280, frame.data));
    expect(info.size, const Size(640, 480));
    expect(info.markers, hasLength(4));
    for (final (_, corners) in info.markers) {
      for (final c in corners) {
        expect(c.dx, inInclusiveRange(left / 2, (left + sheet.cols) / 2));
        expect(c.dy, inInclusiveRange(110, 370));
      }
    }
  });

  test('a photo is kept when the image stream fails to restart; the next capture() restarts it', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final camera = FakeController(dir)..failStart = true;
    final source = CameraCaptureSource(camera);
    expect(await source.takeNow(), [7, 8, 9]);
    expect(camera.streaming, isFalse);
    camera.failStart = false;
    unawaited(source.capture());
    await flush();
    expect(camera.streaming, isTrue);
    expect(camera.starts, 2);
  });

  test('a camera that reports a fault stops auto-capture for good: no sheet is read behind the message', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final source = CameraCaptureSource(FakeController(dir)..error = 'camera in use');
    await expectLater(source.broken, throwsA(isA<CameraException>()));
    await flush();
    expect(source.capturing, isFalse);
  });

  test('capture() does not restart the image stream while a photo is being taken', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final camera = FakeController(dir)..holdPicture = Completer();
    final source = CameraCaptureSource(camera);
    final photo = source.takeNow();
    await flush();
    expect(camera.streaming, isFalse);
    unawaited(source.capture());
    await flush();
    expect(camera.starts, 0);
    camera.holdPicture!.complete();
    expect(await photo, [7, 8, 9]);
    expect(camera.starts, 1);
    expect(camera.streaming, isTrue);
  });

  group('GatedCapture', () {
    late DateTime now;
    late List<FrameInfo> analyzed;
    late Completer<FrameInfo>? hold;
    late int photos;
    late GatedCapture<FrameInfo> g;

    setUp(() {
      now = DateTime(2026);
      analyzed = [];
      hold = null;
      photos = 0;
      g = GatedCapture<FrameInfo>(
        analyze: (f) async {
          analyzed.add(f);
          return hold?.future ?? f;
        },
        take: () async => Uint8List.fromList([++photos]),
        now: () => now,
      );
    });

    Future<void> frame(FrameInfo f, {int afterMs = 500}) async {
      now = now.add(Duration(milliseconds: afterMs));
      g.onFrame(f);
      await flush();
    }

    test('feeds the gate at most one frame per CaptureGate.frameInterval', () async {
      for (var i = 0; i < 10; i++) {
        await frame(steady(), afterMs: 100);
      }
      expect(analyzed, hasLength(2));
    });

    test('seen gives each analysed frame, and no dropped or stale one', () async {
      final seen = <FrameInfo>[];
      g.seen.listen(seen.add);
      final first = steady();
      await frame(first);
      await frame(steady(), afterMs: 100); // too soon: dropped
      g.stop();
      await frame(steady());
      expect(seen, [first]);
    });

    test('drops frames while one is being analyzed', () async {
      hold = Completer();
      await frame(steady());
      await frame(steady());
      await frame(steady());
      expect(analyzed, hasLength(1));
      hold!.complete(steady());
      hold = null;
      await flush();
      await frame(steady());
      expect(analyzed, hasLength(2));
    });

    test('after stop() no photo is taken, not even from a frame already being analyzed', () async {
      final photo = g.capture();
      var done = false;
      unawaited(photo.then((_) => done = true));
      await frame(steady());
      await frame(steady());
      hold = Completer();
      await frame(steady()); // the third steady frame is being analyzed when the camera breaks
      g.stop();
      hold!.complete(steady());
      hold = null;
      for (var i = 0; i < 5; i++) {
        await frame(steady());
      }
      expect(photos, 0);
      expect(done, isFalse);
      expect(analyzed, hasLength(3));
    });

    test('capture() waits for 3 steady frames, then the same sheet is not taken again', () async {
      final first = g.capture();
      await frame(steady());
      await frame(steady());
      expect(photos, 0);
      await frame(steady());
      expect(await first, [1]);
      final second = g.capture();
      var done = false;
      unawaited(second.then((_) => done = true));
      for (var i = 0; i < 5; i++) {
        await frame(steady());
      }
      expect(done, isFalse);
      for (var i = 0; i < CaptureGate.leftFrames; i++) {
        await frame(FrameInfo(const [], 300, const Size(360, 640))); // the sheet leaves
      }
      for (var i = 0; i < 3; i++) {
        await frame(steady(5));
      }
      expect(await second, [2]);
    });

    test('capture(retake: true) re-arms the gate for the same sheet', () async {
      final first = g.capture();
      for (var i = 0; i < 3; i++) {
        await frame(steady());
      }
      await first;
      final retake = g.capture(retake: true);
      for (var i = 0; i < 3; i++) {
        await frame(steady());
      }
      expect(await retake, [2]);
    });

    test('a sheet that steadied before capture() was called is taken on the next frame', () async {
      for (var i = 0; i < 3; i++) {
        await frame(steady());
      }
      expect(photos, 0);
      final photo = g.capture();
      await frame(steady());
      expect(await photo, [1]);
    });

    test('a steady sheet nobody waited for is taken when capture() comes 3 s later, once', () async {
      final hints = <String?>[];
      g.hints.listen(hints.add);
      for (var i = 0; i < 9; i++) {
        await frame(steady()); // a scan is still running, or the replace dialog is open
      }
      expect(photos, 0);
      expect(hints, isNot(contains('Got it. Lift the phone away, then show the next sheet.')));
      final photo = g.capture();
      await frame(steady());
      expect(await photo, [1]);
      await flush();
      expect(hints.last, 'Got it. Lift the phone away, then show the next sheet.');
      final next = g.capture();
      var done = false;
      unawaited(next.then((_) => done = true));
      for (var i = 0; i < 5; i++) {
        await frame(steady());
      }
      expect(done, isFalse);
      expect(photos, 1);
    });

    test('a sheet that moved before capture() is taken once steady again', () async {
      for (var i = 0; i < 3; i++) {
        await frame(steady());
      }
      await frame(steady(30)); // moved
      final photo = g.capture();
      await flush();
      expect(photos, 0);
      for (var i = 0; i < 3; i++) {
        await frame(steady(30));
      }
      expect(await photo, [1]);
    });

    test('takeNow() shoots at once and the gate does not take that sheet again', () async {
      final hints = <String?>[];
      g.hints.listen(hints.add);
      final auto = g.capture();
      var done = false;
      unawaited(auto.then((_) => done = true));
      await frame(steady());
      expect(await g.takeNow(), [1]);
      await flush();
      expect(hints.last, 'Got it. Lift the phone away, then show the next sheet.');
      for (var i = 0; i < 5; i++) {
        await frame(steady());
      }
      expect(done, isFalse);
    });

    test('rearm() after a refused shutter photo lets the gate take the same sheet', () async {
      final auto = g.capture();
      await frame(steady());
      expect(await g.takeNow(), [1]);
      g.rearm();
      for (var i = 0; i < 3; i++) {
        await frame(steady());
      }
      expect(await auto, [2]);
    });

    test('hints follow the gate; after a fire they say the sheet was taken until it re-arms', () async {
      final hints = <String?>[];
      g.hints.listen(hints.add);
      unawaited(g.capture());
      await frame(FrameInfo(const [], 300, const Size(360, 640)));
      await frame(steady());
      expect(hints, ['Show all four corner squares', null]);
      await frame(steady());
      await frame(steady()); // fires
      await flush();
      expect(hints.last, 'Got it. Lift the phone away, then show the next sheet.');
      for (var i = 0; i < CaptureGate.leftFrames; i++) {
        await frame(FrameInfo(const [], 300, const Size(360, 640)));
      }
      expect(hints.last, 'Ready for the next sheet');
    });
  });

  test('autoScan reads a photo that arrives while busy once the app is free, instead of dropping it', () async {
    final source = FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([7])]);
    var busy = true, active = true;
    final scanned = <int>[];
    final done = autoScan(source, active: () => active, busy: () => busy, scan: (photo) async {
      scanned.add((await photo).first);
      active = false;
      return true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(scanned, isEmpty); // still busy: not read yet
    busy = false;
    await done.timeout(const Duration(seconds: 2));
    expect(scanned, [7]);
  });
}
