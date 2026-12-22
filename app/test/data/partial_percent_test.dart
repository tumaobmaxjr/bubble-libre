import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('thirds that add up to a whole number read as one', () {
    expect(fmtNum(13.999999999999998), '14');
    expect(fmtNum(14.000000000000002), '14');
    expect(fmtNum(17.5), '17.5');
  });

  test('thirds that add up to the pass mark are at it, not a hair under', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'multi_select', 'options': 4, 'count': 10, 'scoring': 'partial_right'}]});
    await db.setKey(quiz, jsonEncode({'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': ['A', 'B', 'C']}}}));
    final l = await db.addClassList('G');
    final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana');
    const third = ['A'], all = ['A', 'B', 'C'];
    final given = [third, third, all, all, all, all, all, all, third, <String>[]]; // 7 of 10
    await db.addSheet(quizId: quiz, classListId: l, studentRowId: s, flagsJson: '[]', resolvedJson: '{}',
        responsesJson: jsonEncode({'student_id': '1', for (final (i, g) in given.indexed) 'q${i + 1}': g}));
    final sheet = (await sheetViews(db, (await db.getQuiz(quiz))!)).single;
    expect(sheet.score, isNot(7)); // the sum itself is a hair off
    expect(sheet.percent, 70);
  });
}
