import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  Future<(int, int)> seed(WidgetTester tester, AppDb db, {bool sheets = true}) async {
    final quiz = await seedQuiz(tester, db, 'Quiz: 1', [{...abcd, 'count': 4}], key: {
      'questions': {for (final q in ['q1', 'q2', 'q3', 'q4']) q: {'answer': 'A'}}
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('P/1');
      if (!sheets) return l;
      var n = 0;
      for (final r in [
        {'q1': 'A', 'q2': 'A', 'q3': 'A', 'q4': 'A'},
        {'q1': 'A', 'q2': 'C', 'q3': 'A', 'q4': 'A'},
        {'q1': 'A', 'q2': 'C', 'q3': null, 'q4': 'A'},
      ]) {
        final s = await db.addStudent(classListId: l, studentId: '${++n}', name: 'S$n');
        await db.addSheet(
            quizId: quiz,
            classListId: l,
            studentRowId: s,
            responsesJson: jsonEncode({'student_id': '$n', ...r}),
            flagsJson: '[]',
            resolvedJson: '{}');
      }
      return l;
    }))!;
    return (quiz, list);
  }

  testWidgets('most missed first, all questions in order, Save as CSV', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    final shared = <(String, String)>[];
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async => shared.add((csv, name))),
    ]);
    expect(find.text('Item analysis'), findsOneWidget);
    expect(find.text('Quiz: 1, P/1'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('Most picked C, the key is A'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Q2')).dy, lessThan(tester.getTopLeft(find.text('Q1')).dy));
    await expectGuidelines(tester);

    await tester.tap(find.text('All questions'));
    await settle(tester);
    expect(tester.getTopLeft(find.text('Q1')).dy, lessThan(tester.getTopLeft(find.text('Q2')).dy));

    await tester.tap(find.text('Save as CSV'));
    await settle(tester);
    expect(shared.single.$2, 'Quiz- 1, P-1, item analysis.csv');
    expect(shared.single.$1, startsWith('question,percent correct,'));
    expect(find.text('Saved as CSV'), findsOneWidget);
  });

  testWidgets('a question\'s bar is red below this quiz\'s own pass mark', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db); // right: q1 100%, q2 33%, q3 67%, q4 100%
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 900);
    final p = tester.element(find.byType(ItemAnalysisScreen)).palette;
    int reds() => tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).where((b) => b.color == p.red).length;
    expect(reds(), 2); // the default, 70
    await tester.runAsync(() => db.setPassPercent(quiz, 60));
    await settle(tester);
    expect(reds(), 1);
    await tester.runAsync(() => db.setPassPercent(quiz, 30));
    await settle(tester);
    expect(reds(), 0);
  });

  testWidgets('a CSV that cannot be saved says so without the raw error', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async => throw Exception('disk full')),
    ]);
    await tester.tap(find.text('Save as CSV'));
    await settle(tester);
    expect(find.text('Could not save the CSV. Try again.'), findsOneWidget);
    expect(find.textContaining('disk full'), findsNothing);
  });

  testWidgets('no finished sheets', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: false);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('No finished sheets yet.'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  for (final b in Brightness.values) {
    testWidgets('usable at text scale 2.0, ${b.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db);
      await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), brightness: b);
      expect(tester.takeException(), isNull);
      expect(find.text('Save as CSV'), findsOneWidget);
      await expectGuidelines(tester);
    });
  }
}
