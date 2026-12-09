/// Auto-capture gate: decides from camera preview frames when to take the photo.
///
/// Calibrated on the 2026-11-03 corpus (ADR-0005 note), held to it by test/engine/capture_gate_test.dart.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../sheet/template.dart' show markerBlock;
import 'pipeline.dart';

class FrameInfo {
  final List<(int, List<Offset>)> markers;
  final double sharpness;
  final Size size;

  /// Would a photo of this frame line up (the engine's previewGate); null when this frame was not checked.
  final bool? linesUp;
  const FrameInfo(this.markers, this.sharpness, this.size, {this.linesUp});
}

/// Markers (Task 3's detectMarkers) and sharpness (variance of the Laplacian) of a grayscale preview frame.
/// The markers are searched for on [search], the same picture with more pixels, and given in [gray]'s pixels.
FrameInfo analyzeFrame(cv.Mat gray, {cv.Mat? search}) {
  final lap = cv.laplacian(gray, cv.MatType.CV_64F);
  final sharpness = lap.variance().val1;
  lap.dispose();
  final from = search ?? gray;
  final k = gray.cols / from.cols;
  final markers = [for (final (id, corners) in detectMarkers(from)) (id, [for (final c in corners) c * k])];
  return FrameInfo(markers, sharpness, Size(gray.cols.toDouble(), gray.rows.toDouble()));
}

class CaptureGate {
  /// Feed the gate one preview frame per [frameInterval]; the movement limit is per this interval.
  static const frameInterval = Duration(milliseconds: 500);
  static const steadyFrames = 3;
  static const maxMoveFraction = 0.015; // of the frame's long side, between consecutive frames
  static const minSharpness = 150.0;

  /// The sheet has left once this many frames in a row show no marker; then the gate re-arms. Marker
  /// detection flickers on a sheet that stays (4, 3, 4; in shadow up to 4 frames with none), so fewer
  /// missing frames do not mean a new sheet (ADR-0005 note).
  static const leftFrames = 3; // 1.5 s: about a sheet swap (owner, 2026-12-09; was 5)

  final _steady = <FrameInfo>[];
  bool _armed = true;
  int _gone = 0;
  int _holdStill = 0; // armed frames in a row that said 'Hold still'

  static const taken = 'Saved. Swap in the next sheet'; // the sheet moves, not the phone (owner, 2026-12-09)
  static const ready = 'Ready for the next sheet';
  static const cutFirst = 'Cut the sheet first';
  static const oneAtATime = 'One sheet at a time';

  /// All four squares found yet blurry or moving for [stuckFrames] frames (5 s): holding still is not the problem,
  /// so name the way out. The shutter's photo is sharper than a preview frame.
  static const stuck = 'Too dark. Tap the button';
  static const stuckFrames = 10;

  /// The preview check fails: auto-capture and the shutter wait. After [stuckFrames] the shutter opens again.
  static const flat = 'Lay it flat';
  static const stuckFlat = 'Lay it flat, or tap the button';
  bool? _linesUp; // the last check of the squares in view
  int _flat = 0; // armed frames in a row that said [flat]

  /// Ids of the quizzes on this phone printed 2 or 4 per page: only their repeated markers mean "cut first".
  Set<int> multiUpIds = {};

  /// What the teacher should do, or null when the frame looks fine.
  String? hint;
  var _photographed = false; // a photo was taken and no square has been seen since the gate re-armed: for [ready]

  /// True when the last fire was the same sheet as the fire before: it stayed in view and hardly moved. A different sheet
  /// swapped in, however fast, is false, and so is the first fire, so a signal errs toward repeating.
  bool sameSheet = false;
  FrameInfo? _fired;
  var _left = true; // the sheet has left the frame since the last fire

  /// True when this frame completes [steadyFrames] steady, sharp frames with all four markers.
  /// After firing, the gate re-arms only once the sheet has left ([leftFrames]). With [fire] false
  /// (no one would take the photo) the gate tracks the sheet but stays armed, so it fires on the
  /// first steady frame fed with [fire] true.
  bool feed(FrameInfo f, {bool fire = true}) {
    _gone = f.markers.isEmpty ? _gone + 1 : 0;
    if (_gone >= leftFrames) {
      _armed = true;
      _left = true;
    }
    final fired = _feed(f, fire);
    _holdStill = _armed && hint == 'Hold still' ? _holdStill + 1 : 0;
    if (_holdStill >= stuckFrames) hint = stuck;
    _flat = _armed && hint == flat ? _flat + 1 : 0;
    if (_flat >= stuckFrames) hint = stuckFlat;
    if (!_armed) {
      _photographed = true;
      if (hint != cutFirst && hint != oneAtATime) hint = taken;
    } else if (_photographed && f.markers.isEmpty) {
      hint = ready;
    } else {
      _photographed = false;
    }
    return fired;
  }

  bool _feed(FrameInfo f, bool fire) {
    // the same marker twice: an uncut page (or two sheets); the photo would be refused, so never fire
    if (f.markers.map((m) => m.$1).toSet().length != f.markers.length) {
      hint = multiUpIds.contains(templateId(f.markers)) ? cutFirst : oneAtATime;
      _steady.clear();
      _linesUp = null;
      return false;
    }
    if (f.markers.length < 4) {
      hint = 'Show all 4 corners';
      _steady.clear();
      _linesUp = null;
      return false;
    }
    if (f.sharpness < minSharpness || (_steady.isNotEmpty && _moved(_steady.last, f))) {
      hint = 'Hold still';
      _steady.clear();
      _linesUp = null;
      if (f.sharpness >= minSharpness) _steady.add(f); // a sharp frame starts a new steady run
      return false;
    }
    _linesUp = f.linesUp ?? _linesUp;
    hint = _linesUp == false ? flat : null;
    _steady.add(f);
    if (_steady.length > steadyFrames) _steady.removeAt(0);
    if (_linesUp == false || !_armed || !fire || _steady.length < steadyFrames) return false;
    _armed = false;
    sameSheet = !_left && _fired != null && !_moved(_fired!, f);
    _fired = f;
    _left = false;
    return true;
  }

  /// Arms the gate for the same sheet (its photo was refused) or disarms it (a manual shot of it was
  /// just taken); either way the next fire needs [steadyFrames] new frames.
  void reset({required bool armed}) {
    _armed = armed;
    _steady.clear();
    _gone = 0;
    _holdStill = 0;
    _flat = 0;
    _linesUp = null;
    _photographed = !armed; // a re-armed gate's sheet is still in view: nothing to be ready after
    hint = armed ? null : taken; // a re-armed gate must not keep saying "Got it"
  }

  /// The quiz id the markers name, like identifyTemplate, or null when they disagree or miss a pair.
  static int? templateId(List<(int, List<Offset>)> markers) {
    final high = <int>{}, low = <int>{};
    for (final (mid, _) in markers) {
      (mid ~/ markerBlock < 2 ? high : low).add(mid % markerBlock);
    }
    return high.length == 1 && low.length == 1 ? high.single * markerBlock + low.single : null;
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
