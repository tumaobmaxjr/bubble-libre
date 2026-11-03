import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('results: a ruled gradebook, red only for failing, Save as CSV', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 50}], key: {
      'questions': {for (var i = 1; i <= 50; i++) 'q$i': {'answer': 'A'}}
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Grade 8 Rizal');
      for (final (id, name, right, flagged) in [
        ('004217', 'Ana Reyes', 46, false),
        ('004218', 'Ben Cruz', 40, true),
        ('004219', 'Carla Santos', 50, false),
        ('004220', 'Dan Lim', 21, false),
      ]) {
        final s = await db.addStudent(classListId: l, studentId: id, name: name);
        await db.addSheet(
            quizId: quiz,
            classListId: l,
            studentRowId: s,
            responsesJson: jsonEncode({'student_id': id, for (var q = 1; q <= 50; q++) 'q$q': q <= right ? 'A' : 'B'}),
            flagsJson: flagged
                ? jsonEncode([
                    {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
                  ])
                : '[]',
            resolvedJson: '{}');
      }
      return l;
    }))!;
    final shared = <(String, String)>[];
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async => shared.add((csv, name))),
    ]);

    expect(find.text('Math Quiz 3'), findsOneWidget);
    expect(find.text('Grade 8 Rizal, 4 students, average 78%'), findsOneWidget);
    expect(find.text('46/50'), findsOneWidget);
    expect(find.text('needs review'), findsOneWidget);
    expect(find.text('004218'), findsOneWidget);
    expect(tester.widget<Text>(find.text('21/50')).style!.color, Palette.light.red);
    expect(tester.widget<Text>(find.text('46/50')).style!.color, isNot(Palette.light.red));
    await expectGuidelines(tester);
    await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_screen.png'));

    await tester.tap(find.text('Save as CSV'));
    await settle(tester);
    expect(shared.single.$2, 'Math Quiz 3, Grade 8 Rizal.csv');
    expect(shared.single.$1, startsWith('name,student_id,score,max_score,percent,status,q1,'));
    expect(find.text('Saved as CSV'), findsOneWidget);
  });
}
