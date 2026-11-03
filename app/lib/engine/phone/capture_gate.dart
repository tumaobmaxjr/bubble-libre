/// Auto-capture gate: decides from camera preview frames when to take the photo.
///
/// Calibrated on the 2026-11-03 corpus (ADR-0005 note), held to it by test/engine/capture_gate_test.dart.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'pipeline.dart';

class FrameInfo {
  final List<(int, List<Offset>)> markers;
  final double sharpness;
  final Size size;
  const FrameInfo(this.markers, this.sharpness, this.size);
}

/// Markers (Task 3's detectMarkers) and sharpness (variance of the Laplacian) of a grayscale preview frame.
FrameInfo analyzeFrame(cv.Mat gray) {
  final lap = cv.laplacian(gray, cv.MatType.CV_64F);
  final sharpness = lap.variance().val1;
  lap.dispose();
  return FrameInfo(detectMarkers(gray), sharpness, Size(gray.cols.toDouble(), gray.rows.toDouble()));
}

class CaptureGate {
  /// Feed the gate one preview frame per [frameInterval]; the movement limit is per this interval.
  static const frameInterval = Duration(milliseconds: 500);
  static const steadyFrames = 3;
  static const maxMoveFraction = 0.015; // of the frame's long side, between consecutive frames
  static const minSharpness = 150.0;

  final _steady = <FrameInfo>[];
  bool _armed = true;

  /// What the teacher should do, or null when the frame looks fine.
  String? hint;

  /// True when this frame completes [steadyFrames] steady, sharp frames with all four markers.
  /// After firing, the gate re-arms only after a frame with fewer than 4 markers (the next sheet).
  bool feed(FrameInfo f) {
    if (f.markers.length < 4) {
      hint = 'Show all four corner squares';
      _armed = true;
      _steady.clear();
      return false;
    }
    if (f.sharpness < minSharpness || (_steady.isNotEmpty && _moved(_steady.last, f))) {
      hint = 'Hold still';
      _steady.clear();
      if (f.sharpness >= minSharpness) _steady.add(f); // a sharp frame starts a new steady run
      return false;
    }
    hint = null;
    _steady.add(f);
    if (_steady.length > steadyFrames) _steady.removeAt(0);
    if (!_armed || _steady.length < steadyFrames) return false;
    _armed = false;
    return true;
  }

  /// Arms the gate for the same sheet (its photo was refused) or disarms it (a manual shot of it was
  /// just taken); either way the next fire needs [steadyFrames] new frames.
  void reset({required bool armed}) {
    _armed = armed;
    _steady.clear();
  }

  static bool _moved(FrameInfo a, FrameInfo b) {
    final limit = maxMoveFraction * math.max(b.size.width, b.size.height);
    final before = {for (final (id, c) in a.markers) id: c};
    for (final (id, corners) in b.markers) {
      final old = before[id];
      if (old == null) return true; // a different marker set cannot be compared
      for (var i = 0; i < corners.length; i++) {
        if ((corners[i] - old[i]).distance > limit) return true;
      }
    }
    return false;
  }
}
