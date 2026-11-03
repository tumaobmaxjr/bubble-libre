import 'package:flutter/material.dart' show Brightness;
import 'dart:convert';

import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Map<String, dynamic> allA(int n) => {
      'questions': {for (var i = 1; i <= n; i++) 'q$i': {'answer': 'A'}}
    };

void main() {
  setUpAll(loadBundledFont);

  testWidgets('empty state invites making a quiz', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const QuizzesScreen());
    expect(find.text('No quizzes yet. Make one to print.'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('home: rows with to check, not scanned yet and class average', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      // Reading check: 25 questions, two Grade 9 Mabini students at 80% and 88% -> 84%.
      final reading = await createQuiz(db, {
        'name': 'Reading check',
        'sections': [{'type': 'true_false', 'count': 10}, {...abcd, 'count': 15}]
      });
      await db.setKey(reading, jsonEncode(allA(25)));
      final mabini = await db.addClassList('Grade 9 Mabini');
      for (final (i, right) in [(1, 20), (2, 22)]) {
        final row = await db.addStudent(classListId: mabini, studentId: '00500$i', name: 'S$i');
        await db.addSheet(
            quizId: reading,
            classListId: mabini,
            studentRowId: row,
            responsesJson: jsonEncode({for (var q = 1; q <= 25; q++) 'q$q': q <= right ? 'A' : 'B'}),
            flagsJson: '[]',
            resolvedJson: '{}');
      }
      await createQuiz(db, {'name': 'Science unit test', 'sections': [{...abcd, 'count': 20}]});
      // Math Quiz 3: one sheet with one open flag and one unmatched sheet -> 2 to check.
      final math = await createQuiz(db, {'name': 'Math Quiz 3', 'sections': [{...abcd, 'count': 50}]});
      await db.setKey(math, jsonEncode(allA(50)));
      final rizal = await db.addClassList('Grade 8 Rizal');
      final ben = await db.addStudent(classListId: rizal, studentId: '004218', name: 'Ben Cruz');
      await db.addSheet(
          quizId: math,
          classListId: rizal,
          studentRowId: ben,
          responsesJson: jsonEncode({'q1': 'A'}),
          flagsJson: jsonEncode([
            {'question': 'q7', 'reason': 'erased', 'cells': [[0, 2]], 'suggestion': 'A'}
          ]),
          resolvedJson: '{}');
      await db.addSheet(quizId: math, classListId: rizal, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    });
    await pumpScreen(tester, db, const QuizzesScreen());

    expect(find.text('3 quizzes on this phone'), findsOneWidget);
    expect(find.text('50 questions, Grade 8 Rizal'), findsOneWidget);
    expect(find.text('2 to check'), findsOneWidget);
    expect(find.text('20 questions, not scanned yet'), findsOneWidget);
    expect(find.text('25 questions, Grade 9 Mabini'), findsOneWidget);
    expect(find.text('84%'), findsOneWidget);
    await expectGuidelines(tester);
    await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/quizzes_screen.png'));
    await pumpScreen(tester, db, const QuizzesScreen(), brightness: Brightness.dark);
    await expectGuidelines(tester);

    await tester.tap(find.text('Science unit test'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
  });

  testWidgets('New quiz and Class lists open their screens', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const QuizzesScreen());
    await tester.tap(find.text('New quiz'));
    await settle(tester);
    expect(find.byType(NewQuizScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.text('Class lists'));
    await settle(tester);
    expect(find.byType(ClassListsScreen), findsOneWidget);
  });
}
