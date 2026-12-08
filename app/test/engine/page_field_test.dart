// fitGrids on its own: a code grid whose printed rows or columns sit off the template (a curled page). The same cases
// as engine/tests/test_fit_grids.py.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:bubblelibre/engine/phone/pipeline.dart';
import 'package:bubblelibre/engine/phone/read.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

final t = Template.fromJson((jsonDecode(File('test/fixtures/sheet_50-abcd.json').readAsStringSync())
    as Map<String, dynamic>)['template'] as Map<String, dynamic>);
final id = t.questions.firstWhere((q) => q.readRule == 'digit_columns');
final digits = [for (var c = 0; c < id.centers.first.length; c++) c % 10];

/// The ID grid's centres as printed: [row] or [col] (or the whole grid) moved by [mm].
List<List<Offset>> moved(Offset mm, {int? row, int? col}) => [
      for (var r = 0; r < id.centers.length; r++)
        [
          for (var c = 0; c < id.centers[r].length; c++)
            id.centers[r][c] + ((row == null || r == row) && (col == null || c == col) ? mm : Offset.zero)
        ]
    ];

/// The darkness map of an aligned sheet with the ID grid printed at [printed] and [digits] shaded.
cv.Mat dark(List<List<Offset>> printed) {
  final m = cv.Mat.zeros((t.heightMm * pxPerMm).toInt(), (t.widthMm * pxPerMm).toInt(), cv.MatType.CV_8UC1)
    ..setTo(cv.Scalar.all(255));
  void circle(Offset at, int thickness) => cv.circle(m, cv.Point(pyRound(at.dx * pxPerMm), pyRound(at.dy * pxPerMm)),
      pyRound(t.bubbleDiameterMm / 2 * pxPerMm), cv.Scalar.all(20), thickness: thickness);
  for (final q in t.questions) {
    for (final row in q.id == id.id ? printed : q.centers) {
      for (final p in row) {
        circle(p, 2);
      }
    }
  }
  for (var c = 0; c < digits.length; c++) {
    circle(printed[digits[c]][c], -1);
  }
  return darknessMap(m, t.bubbleDiameterMm);
}

/// How far fitGrids, given no grid shift, leaves the furthest ID cell from where it is printed.
double offMm(List<List<Offset>> printed) {
  final fitted = fitGrids(dark(printed), t, {for (final q in t.questions) q.id: (0.0, 0.0)}).question(id.id).centers;
  return [
    for (var r = 0; r < printed.length; r++)
      for (var c = 0; c < printed[r].length; c++) (fitted[r][c] - printed[r][c]).distance
  ].reduce((a, b) => a > b ? a : b);
}

/// The ID as the engine reads it, and whether it is flagged.
(Object?, bool) read(List<List<Offset>> printed) {
  final d = dark(printed);
  final shifts = localShifts(d, t);
  final fitted = fitGrids(d, t, shifts);
  final scores = fillScores(d, fitted, shifts);
  final (value, flags) = readQuestion(
      fitted.question(id.id), scores[id.id]!, sheetThresholds([for (final s in scores.values) for (final row in s) ...row]));
  return (value, flags.isNotEmpty);
}

void main() {
  final want = digits.join();

  for (final (name, printed) in [
    ('a row', moved(const Offset(0, 0.7), row: 3)),
    ('a column', moved(const Offset(0.7, 0), col: 2)),
  ]) {
    test('$name moved 0.7 mm is followed and read', () {
      expect(offMm(printed), lessThanOrEqualTo(0.2));
      expect(read(printed), (want, false));
    });
  }

  for (final (name, printed) in [
    ('a row down', moved(const Offset(0, 3), row: 3)),
    ('a row up', moved(const Offset(0, -3), row: 3)),
    ('a column', moved(const Offset(3, 0), col: 2)),
  ]) {
    test('$name moved half a pitch is never silently another id', () {
      final (value, flagged) = read(printed);
      expect(value == want || flagged, isTrue, reason: '$value');
    });
  }

  test('a residual of the whole grid is not counted twice', () {
    expect(offMm(moved(const Offset(0, 0.5))), lessThanOrEqualTo(0.2));
    expect(offMm(moved(const Offset(0.5, 0.5))), lessThanOrEqualTo(0.2));
  });
}
