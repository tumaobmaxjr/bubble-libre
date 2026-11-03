import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/export_csv.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<SheetView> sheets;
  late Quiz quiz;

  setUp(() async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {
      'name': 'Quiz',
      'sections': [
        {'type': 'options', 'options': 4, 'count': 4},
      ],
    });
    await db.setKey(id, jsonEncode({'questions': {for (final q in ['q1', 'q2', 'q3', 'q4']) q: {'answer': 'A'}}}));
    final list = await db.addClassList('P');
    Future<void> sheet(String sid, Map<String, Object?> r, {List<Map<String, Object?>> flags = const []}) async {
      final s = await db.addStudent(classListId: list, studentId: sid, name: 'S$sid');
      await db.addSheet(
          quizId: id,
          classListId: list,
          studentRowId: s,
          responsesJson: jsonEncode({'student_id': sid, ...r}),
          flagsJson: jsonEncode(flags),
          resolvedJson: '{}');
    }

    await sheet('1', {'q1': 'A', 'q2': 'A', 'q3': 'A', 'q4': 'A'});
    await sheet('2', {'q1': 'A', 'q2': 'C', 'q3': 'A', 'q4': 'A'});
    await sheet('3', {'q1': 'A', 'q2': 'C', 'q3': null, 'q4': 'A'});
    await sheet('4', {'q1': 'A', 'q2': null, 'q3': 'A', 'q4': 'A'}, flags: [
      {'question': 'q2', 'reason': 'multiple', 'cells': [[0, 1]], 'suggestion': null}
    ]);
    quiz = (await db.getQuiz(id))!;
    sheets = await sheetViews(db, quiz);
  });

  test('classStats counts only final scores', () {
    final s = classStats(sheets);
    expect(s.counted, 3);
    expect(s.waiting, 1);
    expect(s.mps, closeTo(75, 1e-9));
    expect(s.passed, 2);
    expect(s.highest, 4);
    expect(s.lowest, 2);
    expect(s.bands.length, 10);
    expect([s.bands[9], s.bands[7], s.bands[5]], [1, 1, 1]);
  });

  test('classStats of nothing', () {
    final s = classStats([]);
    expect(s.counted, 0);
    expect(s.mps, isNull);
    expect(s.bands, everyElement(0));
  });

  test('itemAnalysis', () {
    final items = itemAnalysis(sheets, templateOf(quiz));
    expect(items.map((i) => i.questionId), ['q1', 'q2', 'q3', 'q4']);
    expect(items[0].percent, 100);
    expect(items[1].right, 1);
    expect(items[1].counted, 3);
    expect(items[1].topWrong, 'C');
    expect(items[1].topWrongCount, 2);
    expect(items[2].topWrong, 'Blank');
  });

  test('itemAnalysisCsv', () {
    final lines = itemAnalysisCsv(itemAnalysis(sheets, templateOf(quiz))).trim().split(RegExp(r'\r?\n'));
    expect(lines[0], 'question,percent correct,most picked wrong answer,count');
    expect(lines[1], '1,100,,0');
  });
}
