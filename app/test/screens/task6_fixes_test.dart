import 'dart:convert';

import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Task 6 fixes after the whole-branch review. Quiz Q (20 questions, pass 75, rule Highest) with a retake quiz R (25 questions).
/// Class of Ana Reyes, Dan Lim, Carla Santos, Amy Young, Ben Xu. Dan has one try, on R (21/25 = 84%).
class _S {
  _S(this.db, this.cls, this.q, this.r, this.ids);
  final AppDb db;
  final int cls, q, r;
  final Map<String, int> ids;
}

Future<_S> _seed(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
      final c = await db.addClassList('Grade 8');
      final ids = {
        for (final (k, id, name) in [
          ('ana', '1', 'Ana Reyes'),
          ('dan', '2', 'Dan Lim'),
          ('carla', '3', 'Carla Santos'),
          ('amy', '4', 'Amy Young'),
          ('ben', '5', 'Ben Xu'),
        ])
          k: await db.addStudent(classListId: c, studentId: id, name: name),
      };
      Future<int> quiz(String name, DateTime day, {int count = 20, int? of}) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': count}]}, quizDate: day, retakeOf: of);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= count; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, 75);
        await db.setQuizClasses(id, [c]);
        return id;
      }

      final q = await quiz('Quiz Q', DateTime(2026, 11, 4));
      final r = await quiz('Quiz Q retake', DateTime(2026, 11, 18), count: 25, of: q);
      await db.setRetakeRule(q, 'highest');
      await sheet(db, c, r, ids['dan']!, 21, 18, count: 25);
      // the sheets are dated in the past: the students were on the list then
      await db.update(db.students).write(const StudentsCompanion(addedAt: Value(null)));
      return _S(db, c, q, r, ids);
    }))!;

Future<void> sheet(AppDb db, int cls, int quiz, int student, int right, int day, {int count = 20}) async {
  final id = await db.addSheet(
      quizId: quiz, classListId: cls, studentRowId: student, resolvedJson: '{}', flagsJson: '[]',
      responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= count; i++) 'q$i': i <= right ? 'A' : 'B'}));
  await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?', [DateTime(2026, 11, day, 9).millisecondsSinceEpoch ~/ 1000, id]);
}

void main() {
  setUpAll(loadBundledFont);

  group('1. a retake quiz is not progress', () {
    testWidgets('inProgress leaves it out and the line says retake of the original', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      final all = (await tester.runAsync(() => quizSummaries(db)))!;
      final retake = all.firstWhere((q) => q.quiz.id == s.r);
      expect(retake.retakeLine, '1 sheet · retake of Quiz Q');
      expect(all.firstWhere((q) => q.quiz.id == s.q).retakeLine, isNull);
      expect(homeLine(retake), '1 sheet · retake of Quiz Q');
      // Dan's scan on R is the latest, but the card is the original it joins
      expect(inProgress(all)!.quiz.quiz.id, s.q);
      // alone, a retake quiz is never the card
      await tester.runAsync(() => db.setQuizClasses(s.q, []));
      expect(inProgress((await tester.runAsync(() => quizSummaries(db)))!), isNull);
    });

    testWidgets('Quizzes: the row has no progress pill and says retake of; a golden of that row', (tester) async {
      final db = testDb(tester);
      await _seed(tester, db);
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 11, 20)), height: 460, width: 390); // the sort strip takes 48 more
      expect(find.text('Quiz Q retake'), findsOneWidget);
      expect(find.text('1 sheet · retake of Quiz Q'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Scanning, ')), findsNothing);
      expect(find.text('1/5'), findsNothing);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/quizzes_retake_row.png'));
    });

    testWidgets('Quiz screen: no Scanning pill, and the line', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: s.r), height: 844);
      expect(find.widgetWithText(StatusPill, 'Scanning'), findsNothing);
      expect(find.text('1 sheet · retake of Quiz Q'), findsOneWidget);
      expect(find.text('/5'), findsNothing); // no "1/5" scanned of the whole class
    });
  });

  group('2. a try waiting for a key blocks the score', () {
    testWidgets('Results flags the row: no score, No key yet, left out of the stats', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await tester.runAsync(() async {
        await db.customStatement('DELETE FROM sheets');
        final n = await createQuiz(db, {'name': 'Later', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 20}]}, retakeOf: s.q);
        await db.setQuizClasses(n, [s.cls]);
        await sheet(db, s.cls, s.q, s.ids['ana']!, 16, 4);
        await sheet(db, s.cls, n, s.ids['ana']!, 20, 18); // no key yet: it could be the higher one
        await db.setPref('show_scores_in_lists', 'true');
      });
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
      expect(find.text('No key yet'), findsOneWidget);
      expect(find.text('16/20'), findsNothing);
      expect(find.text('—'), findsNWidgets(2)); // average and passed: she is not counted
    });
  });

  group('3. percent when the counted try is of another length', () {
    testWidgets('Results shows 84% for Dan, and the count when it is on the original', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await tester.runAsync(() async {
        await sheet(db, s.cls, s.q, s.ids['ana']!, 16, 4);
        await db.setPref('show_scores_in_lists', 'true');
      });
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
      expect(find.text('84%'), findsOneWidget);
      expect(find.text('21/25'), findsNothing);
      expect(find.text('16/20'), findsOneWidget);
    });
  });

  group('4. no marking on a retake-quiz column', () {
    testWidgets('a class on the retake quiz but not its original has an unmarkable Missed cell', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await tester.runAsync(() => db.setQuizClasses(s.q, []));
      final reports = (await tester.runAsync(() => classReports(db, s.cls)))!;
      final row = reports.firstWhere((r) => r.student.id == s.ids['ana']).rows.single;
      expect((row.quiz.id, row.result), (s.r, ReportResult.missed));
      expect(markable(row), isFalse);
      // on an original it is markable as before
      await tester.runAsync(() => db.setQuizClasses(s.q, [s.cls]));
      final again = (await tester.runAsync(() => classReports(db, s.cls)))!;
      expect(markable(again.firstWhere((r) => r.student.id == s.ids['ana']).rows.firstWhere((x) => x.quiz.id == s.q)), isTrue);
    });
  });

  group('5. Missing and Excused or exempt are in last-name order', () {
    testWidgets('resultsOf', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await tester.runAsync(() async {
        await db.setMark(s.q, s.ids['amy']!, 'excused');
        await db.setMark(s.q, s.ids['ben']!, 'exempt');
      });
      final v = (await tester.runAsync(() async =>
          resultsOf(await triesOfQuiz(db, (await db.getQuiz(s.q))!), await db.studentsIn(s.cls), await db.marksFor(s.q), 'highest')))!;
      expect([for (final x in v.missing) x.name], ['Ana Reyes', 'Carla Santos']); // Lim has a try; Reyes before Santos
      expect([for (final x in v.marked) x.name], ['Ben Xu', 'Amy Young']); // first-name order would put Amy first
    });
  });

  group('6. the % legend line only shows scores', () {
    testWidgets('hidden scores: no % line', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844);
      expect(find.textContaining('%: counted try'), findsNothing);
    });

    testWidgets('shown scores: the % line', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
      await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844);
      expect(find.textContaining('%: counted try'), findsOneWidget);
    });
  });

  group('8. Results of a retake quiz say they are with the original', () {
    testWidgets('one line under the header, and a golden', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: s.r, classListId: s.cls), height: 700, width: 390);
      expect(find.text('With Quiz Q: every try counts there.'), findsOneWidget);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/results_retake_quiz.png'));
    });

    testWidgets('not on the original', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
      expect(find.textContaining('every try counts there'), findsNothing);
    });
  });
}
