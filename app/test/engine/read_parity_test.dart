import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/read.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sheet/fixtures.dart';

/// Cases written by engine/tools/export_read_fixtures.py from engine/bubblelibre/scan.py.
final fx = jsonDecode(File('test/fixtures/read.json').readAsStringSync()) as Map<String, dynamic>;

List<List<double>> matrix(Object? m) => [
      for (final row in m as List) [for (final v in row as List) (v as num).toDouble()]
    ];

Map<String, Object?> thresholdsJson(Thresholds t) =>
    {'empty': t.empty, 'filled': t.filled, 'ghost': t.ghost, 'low': t.low, 'high': t.high};

Map<String, Object?> flagJson(Flag f) => {
      'question': f.questionId,
      'reason': f.reason,
      'cells': [for (final (r, c) in f.cells) [r, c]],
      'suggestion': f.suggestion,
    };

Flag flagFrom(Map<String, dynamic> j) => Flag(
    questionId: j['question'] as String,
    reason: j['reason'] as String,
    cells: [for (final c in j['cells'] as List) ((c as List)[0] as int, c[1] as int)],
    suggestion: j['suggestion']);

List<Map<String, dynamic>> cases(String name) => (fx[name] as List).cast<Map<String, dynamic>>();

void main() {
  final t = Template.fromJson(fx['template'] as Map<String, dynamic>);

  test('read_question', () {
    expect(cases('read_question'), hasLength(300));
    for (final (i, c) in cases('read_question').indexed) {
      final p = t.question(c['question'] as String);
      final q = Question(p.id, p.label, p.answerType, p.readRule, p.rowLabels, p.colLabels, p.centers,
          c['required'] as bool);
      final th = {for (final e in (c['thresholds'] as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()};
      final (value, flags) = readQuestion(q, matrix(c['scores']),
          Thresholds(empty: th['empty']!, filled: th['filled']!, ghost: th['ghost']!, low: th['low']!, high: th['high']!));
      expectClose({'value': value, 'flags': [for (final f in flags) flagJson(f)]},
          {'value': c['value'], 'flags': c['flags']},
          path: 'read_question[$i] ${q.id}');
    }
  });

  test('sheet_thresholds', () {
    for (final (i, c) in cases('sheet_thresholds').indexed) {
      final s = [for (final v in c['scores'] as List) (v as num).toDouble()];
      expectClose(thresholdsJson(sheetThresholds(s)), c['expected'], path: 'sheet_thresholds[$i]');
    }
  });

  Thresholds thresholdsFrom(Object? j) {
    final m = {for (final e in (j as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()};
    return Thresholds(empty: m['empty']!, filled: m['filled']!, ghost: m['ghost']!, low: m['low']!, high: m['high']!);
  }

  test('block_thresholds', () {
    expect(cases('block_thresholds'), hasLength(80));
    for (final (i, c) in cases('block_thresholds').indexed) {
      final sheet = thresholdsFrom(c['sheet']);
      final out = blockThresholds([for (final v in c['scores'] as List) (v as num).toDouble()], c['expected'] as int, sheet);
      expect(!identical(out, sheet), c['own'], reason: 'block_thresholds[$i] own');
      expectClose(thresholdsJson(out), c['result'], path: 'block_thresholds[$i]');
    }
  });

  test('solid_marks', () {
    expect(cases('solid_marks'), hasLength(80));
    for (final (i, c) in cases('solid_marks').indexed) {
      final sectors = [
        for (final row in c['sectors'] as List) [for (final cell in row as List) [for (final v in cell as List) (v as num).toDouble()]]
      ];
      final args = ({'q': matrix(c['scores'])}, {'q': matrix(c['quarters'])}, {'q': matrix(c['tops'])}, {'q': sectors});
      final th = thresholdsFrom(c['thresholds']);
      expectClose(solidMarks(args.$1, args.$2, args.$3, args.$4, th, {'q': matrix(c['middles'])})['q'], c['expected'],
          path: 'solid_marks[$i]');
      expectClose(solidMarks(args.$1, args.$2, args.$3, args.$4, th)['q'], c['expected_without_middles'],
          path: 'solid_marks[$i] without middles');
    }
  });

  test('needs_retake', () {
    for (final (i, c) in cases('needs_retake').indexed) {
      final flags = [for (final f in c['flags'] as List) flagFrom(f as Map<String, dynamic>)];
      expect(needsRetake(flags, c['n_questions'] as int), c['expected'], reason: 'needs_retake[$i]');
    }
  });

  test('compensate_contrast', () {
    for (final (i, c) in cases('compensate_contrast').indexed) {
      final scores = {for (final e in (c['scores'] as Map<String, dynamic>).entries) e.key: matrix(e.value)};
      final contrast = {
        for (final e in (c['contrast'] as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()
      };
      expectClose(compensateContrast(scores, contrast), c['expected'], path: 'compensate_contrast[$i]');
    }
  });
}
