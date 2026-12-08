/// Camera preview frames for the auto-capture gate.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:camera/camera.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart';
import 'capture_gate.dart';
import 'phone_engine.dart' show previewGate;

/// The frame as grayscale: Android's YUV420 Y plane, or iOS BGRA8888 converted. Rows are copied
/// without the padding the camera adds after each row (`bytesPerRow`).
cv.Mat grayFromCameraImage(CameraImage img) {
  final p = img.planes.first;
  final bgra = img.format.group == ImageFormatGroup.bgra8888;
  final row = img.width * (bgra ? 4 : 1);
  final bytes = Uint8List(row * img.height);
  for (var r = 0; r < img.height; r++) {
    bytes.setRange(r * row, (r + 1) * row, p.bytes, r * p.bytesPerRow);
  }
  if (!bgra) return cv.Mat.fromList(img.height, img.width, cv.MatType.CV_8UC1, bytes);
  final color = cv.Mat.fromList(img.height, img.width, cv.MatType.CV_8UC4, bytes);
  try {
    return cv.cvtColor(color, cv.COLOR_BGRA2GRAY);
  } finally {
    color.dispose();
  }
}

/// The engine's [previewGate] on a full preview frame, or null when it cannot judge it: not four different squares of
/// a quiz in [templates] (the photo's own refusal says what is wrong then), or the check itself failed.
bool? previewVerdict(cv.Mat gray, List<(int, List<Offset>)> markers, Map<int, Template> templates,
    {bool Function(cv.Mat, Map<int, Template>) gate = previewGate}) {
  if ({for (final (id, _) in markers) id}.length != 4 || markers.length != 4) return null;
  if (!templates.containsKey(CaptureGate.templateId(markers))) return null;
  try {
    return gate(gray, templates);
  } catch (_) {
    return null;
  }
}

/// [analyzeFrame] on the frame downscaled to a long side of 640 (360x640 for a 16:9 frame), the size the
/// gate was calibrated on (engine/tools/export_gate_fixtures.py), not the camera's full resolution.
/// With [templates], also [previewVerdict] on the full frame.
FrameInfo analyzePreview(CameraImage img, [Map<int, Template> templates = const {}]) {
  final gray = grayFromCameraImage(img);
  final scale = 640 / math.max(gray.cols, gray.rows);
  final size = ((gray.cols * scale).round(), (gray.rows * scale).round());
  final small = cv.resize(gray, size, interpolation: cv.INTER_AREA);
  try {
    final f = analyzeFrame(small);
    return FrameInfo(f.markers, f.sharpness, f.size, linesUp: previewVerdict(gray, f.markers, templates));
  } finally {
    small.dispose();
    gray.dispose();
  }
}
