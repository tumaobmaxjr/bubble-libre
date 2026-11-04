import 'dart:io';

import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  test('ready-made sheets are the engine\'s, byte for byte', () {
    for (final f in Directory('../engine/sheets').listSync().whereType<File>()) {
      final copy = File('assets/sheets/${f.uri.pathSegments.last}');
      expect(copy.readAsStringSync(), f.readAsStringSync(), reason: copy.path);
    }
  });

  test('paper is Letter in the US, Canada, Mexico and the Philippines, A4 elsewhere', () {
    expect(defaultPaper(const Locale('en', 'PH')), 'letter');
    expect(defaultPaper(const Locale('en', 'US')), 'letter');
    expect(defaultPaper(const Locale('en', 'GB')), 'a4');
    expect(defaultPaper(const Locale('fil')), 'a4');
  });

  testWidgets('the paper size chosen in Settings is the one new quizzes use', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'a4')); // the test phone's region would say Letter
    await pumpScreen(tester, db, const NewQuizScreen());
    await waitFor(tester, find.text('20 questions A–D'));
    await tester.tap(find.text('20 questions A–D'));
    await settle(tester);
    final q = (await tester.runAsync(() => db.getQuiz(1)))!;
    expect(specOf(q)!['paper'], 'a4');
  });

  testWidgets('picking a ready-made sheet makes the quiz under the next template id', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Old', [{...abcd, 'count': 5}]); // id 1
    await pumpScreen(tester, db, const NewQuizScreen());
    await waitFor(tester, find.text('20 questions A–D'));
    expect(find.text('20 questions A–D'), findsOneWidget);
    expect(find.text('50 questions A–D'), findsOneWidget);
    expect(find.text('10 True/False + 20 A–D'), findsOneWidget);
    expect(find.text('Build your own'), findsOneWidget);
    await expectGuidelines(tester);

    await tester.enterText(find.byType(TextField), 'Math Quiz 3');
    await tester.tap(find.text('10 True/False + 20 A–D'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
    final q = (await tester.runAsync(() => db.getQuiz(2)))!;
    expect(q.name, 'Math Quiz 3');
    final t = templateOf(q);
    expect(t.id, 2);
    expect(questionCount(t), 30);
    expect(t.question('q1').answerType, 'true_false');
    expect(t.question('student_id').colLabels, hasLength(6));
  });

  testWidgets('without a name the quiz is named after the sheet', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen());
    await waitFor(tester, find.text('20 questions A–D'));
    await tester.tap(find.text('20 questions A–D'));
    await settle(tester);
    expect((await tester.runAsync(() => db.getQuiz(1)))!.name, '20 questions A–D');
  });

  testWidgets('Build your own opens the sections editor', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen());
    await waitFor(tester, find.text('20 questions A–D'));
    await tester.tap(find.text('Build your own'));
    await settle(tester);
    expect(find.byType(SectionsEditorScreen), findsOneWidget);
  });

  testWidgets('the quiz date defaults to today', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 4, 15, 30)));
    await waitFor(tester, find.text('20 questions A–D'));
    expect(find.text('Quiz date'), findsOneWidget);
    expect(find.text('Wed, Nov 4'), findsOneWidget);
    await tester.tap(find.text('20 questions A–D'));
    await settle(tester);
    expect((await tester.runAsync(() => db.getQuiz(1)))!.quizDate, DateTime(2026, 11, 4));
  });

  testWidgets('a picked quiz date is saved with the quiz', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 4)));
    await waitFor(tester, find.text('20 questions A–D'));
    await tester.tap(find.text('Quiz date'));
    await settle(tester);
    await tester.tap(find.text('10'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Tue, Nov 10'), findsOneWidget);
    await tester.tap(find.text('20 questions A–D'));
    await settle(tester);
    expect((await tester.runAsync(() => db.getQuiz(1)))!.quizDate, DateTime(2026, 11, 10));
  });
}
