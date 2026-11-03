/// Camera preview frames for the auto-capture gate.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'capture_gate.dart';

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

/// [analyzeFrame] on the frame downscaled to a long side of 640 (360x640 for a 16:9 frame), the size the
/// gate was calibrated on (engine/tools/export_gate_fixtures.py), not the camera's full resolution.
FrameInfo analyzePreview(CameraImage img) {
  final gray = grayFromCameraImage(img);
  final scale = 640 / math.max(gray.cols, gray.rows);
  final size = ((gray.cols * scale).round(), (gray.rows * scale).round());
  final small = cv.resize(gray, size, interpolation: cv.INTER_AREA);
  try {
    return analyzeFrame(small);
  } finally {
    small.dispose();
    gray.dispose();
  }
}
