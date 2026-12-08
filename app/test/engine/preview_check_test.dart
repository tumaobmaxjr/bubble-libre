import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:bubblelibre/engine/phone/camera_frames.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

List<(int, List<Offset>)> squares(Iterable<int> ids) => [
      for (final id in ids) (id, const [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)])
    ];

/// A sharp, steady frame of quiz 1's four squares, with the check's [verdict].
FrameInfo frame([bool? verdict]) =>
    FrameInfo(squares([0, markerBlock, 2 * markerBlock + 1, 3 * markerBlock + 1]), 1000, const Size(360, 640), linesUp: verdict);

void main() {
  test('a failed check holds auto-capture and says why; a pass lets it fire', () {
    final gate = CaptureGate();
    for (var i = 0; i < 4; i++) {
      expect(gate.feed(frame(i.isEven ? false : null)), isFalse);
      expect(gate.hint, CaptureGate.flat);
    }
    expect(gate.feed(frame(true)), isTrue);
  });

  test('after 5 s of failing the hint names the shutter', () {
    final gate = CaptureGate();
    for (var i = 0; i < CaptureGate.stuckFrames - 1; i++) {
      gate.feed(frame(false));
    }
    expect(gate.hint, CaptureGate.flat);
    expect(gate.feed(frame(false)), isFalse);
    expect(gate.hint, CaptureGate.stuckFlat);
  });

  test('no verdict at all behaves as before', () {
    final gate = CaptureGate();
    expect([for (var i = 0; i < 3; i++) gate.feed(frame())], [false, false, true]);
  });

  test('a verdict is forgotten when the squares are lost or the gate is reset', () {
    final gate = CaptureGate()..feed(frame(false));
    gate.feed(const FrameInfo([], 1000, Size(360, 640)));
    expect([for (var i = 0; i < 3; i++) gate.feed(frame())].last, isTrue);
    gate.reset(armed: true);
    gate.feed(frame(false));
    gate.reset(armed: true);
    expect([for (var i = 0; i < 3; i++) gate.feed(frame())].last, isTrue);
  });

  group('previewVerdict', () {
    final gray = cv.Mat.zeros(4, 4, cv.MatType.CV_8UC1);
    final t = Template.fromJson(
        jsonDecode(File('test/fixtures/sheet_sample-quiz.json').readAsStringSync())['template'] as Map<String, dynamic>);
    final four = frame().markers;
    bool? run(List<(int, List<Offset>)> markers, Map<int, Template> templates, bool Function() gate) =>
        previewVerdict(gray, markers, templates, gate: (_, _) => gate());

    test('is the gate\'s answer for four squares of a quiz on this phone', () {
      expect(run(four, {1: t}, () => true), isTrue);
      expect(run(four, {1: t}, () => false), isFalse);
    });

    test('is none without that quiz, without four different squares, or when the gate throws', () {
      expect(run(four, {}, () => false), isNull);
      expect(run(four, {2: t}, () => false), isNull);
      expect(run(four.sublist(1), {1: t}, () => false), isNull);
      expect(run([...four.sublist(1), four.last], {1: t}, () => false), isNull);
      expect(run(four, {1: t}, () => throw StateError('x')), isNull);
    });
  });
}
