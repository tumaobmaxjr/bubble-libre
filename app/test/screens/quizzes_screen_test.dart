import 'package:flutter/material.dart' show Brightness, Color, Container;
import 'dart:convert';

import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/charts.dart';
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

  testWidgets('home: Coming up before Done, dates, todo lines and score chart', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      // Done: Oct 20, two Grade 9 Mabini students at 80% and 88%.
      final reading = await createQuiz(db, {
        'name': 'Reading check',
        'sections': [{'type': 'true_false', 'count': 10}, {...abcd, 'count': 15}]
      });
      await db.setQuizDate(reading, DateTime(2026, 10, 20));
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
      // Today, not printed.
      final science = await createQuiz(db, {'name': 'Science unit test', 'sections': [{...abcd, 'count': 20}]});
      await db.setQuizDate(science, DateTime(2026, 11, 4));
      // Later, one sheet with an open flag: 1 to check.
      final math = await createQuiz(db, {'name': 'Math Quiz 3', 'sections': [{...abcd, 'count': 50}]});
      await db.setQuizDate(math, DateTime(2026, 11, 9));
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
    });
    final today = DateTime(2026, 11, 4);
    await pumpScreen(tester, db, QuizzesScreen(today: today));

    expect(tester.getTopLeft(find.text('Coming up')).dy, lessThan(tester.getTopLeft(find.text('Done')).dy));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget); // Nov 9
    expect(find.text('Oct'), findsOneWidget);
    expect(find.text('Not printed yet'), findsNWidgets(3));
    expect(find.text('1'), findsOneWidget); // Math Quiz 3 to check
    expect(find.text('84%'), findsOneWidget); // Reading check MPS
    expect(find.bySemanticsLabel(RegExp('Score chart')), findsOneWidget);
    expect(find.byTooltip('Class lists'), findsNothing); // it moved to the Classes tab
    await expectGuidelines(tester);
    await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/quizzes_screen.png'));
    await pumpScreen(tester, db, QuizzesScreen(today: today), brightness: Brightness.dark);
    await expectGuidelines(tester);
    await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/quizzes_screen_dark.png'));

    // Large system text: nothing overflows.
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Science unit test'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
  });

  testWidgets('the compact chart uses each quiz\'s own pass mark', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 10}], key: allA(10));
    await tester.runAsync(() async {
      await db.setQuizDate(id, DateTime(2026, 10, 20));
      final list = await db.addClassList('P');
      await db.addSheet(
          quizId: id,
          classListId: list,
          studentRowId: await db.addStudent(classListId: list, studentId: '1', name: 'S'),
          responsesJson: jsonEncode({for (var q = 1; q <= 10; q++) 'q$q': q <= 8 ? 'A' : 'B'}), // 80%
          flagsJson: '[]',
          resolvedJson: '{}');
      await db.setPassPercent(id, 90);
    });
    await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 11, 4)));
    final p = tester.element(find.byType(ScoreBands)).palette;
    Color? bar() => tester
        .widgetList<Container>(find.descendant(of: find.byType(ScoreBands), matching: find.byType(Container)))
        .map((c) => c.color)
        .firstWhere((c) => c != p.hairline);
    expect(bar(), p.red);
    await tester.runAsync(() => db.setPassPercent(id, 50));
    await settle(tester);
    expect(bar(), p.ink);
  });

  group('a band is red only when every score in it is below the mark', () {
    // The colours of bands 6 to 9, each holding a student.
    Future<List<Color?>> colours(WidgetTester tester, int mark) async {
      await pumpScreen(tester, testDb(tester),
          ScoreBands(bands: const [0, 0, 0, 0, 0, 0, 1, 1, 1, 1], compact: true, passPercent: mark));
      final p = tester.element(find.byType(ScoreBands)).palette;
      return tester
          .widgetList<Container>(find.descendant(of: find.byType(ScoreBands), matching: find.byType(Container)))
          .map((c) => c.color)
          .where((c) => c != p.hairline)
          .map((c) => c == p.red ? p.red : p.ink)
          .toList();
    }

    testWidgets('at 100, perfect scores in the top band are not red', (tester) async {
      final c = await colours(tester, 100);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.red, p.red, p.ink]);
    });

    testWidgets('at 70, the 60s are red and the 70s are not', (tester) async {
      final c = await colours(tester, 70);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.ink, p.ink, p.ink]);
    });

    testWidgets('at 75, the 70s reach the mark and are not red', (tester) async {
      final c = await colours(tester, 75);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.ink, p.ink, p.ink]);
    });
  });

  testWidgets('New quiz opens its screen', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const QuizzesScreen());
    await tester.tap(find.text('New quiz'));
    await settle(tester);
    expect(find.byType(NewQuizScreen), findsOneWidget);
  });
}
