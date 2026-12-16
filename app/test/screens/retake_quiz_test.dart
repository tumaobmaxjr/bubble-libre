import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/widgets/delete_quiz_sheet.dart';
import 'package:bubblelibre/widgets/quiz_options_sheet.dart';
import 'package:bubblelibre/widgets/quiz_form.dart' show PillChoice;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Task 3: a retake as a new quiz: the menu row, New quiz prefilled, the rule in Edit quiz, and the delete choices.
void main() {
  setUpAll(loadBundledFont);

  Future<void> tap(WidgetTester tester, String text) async {
    if (find.text('Quiz settings').evaluate().isNotEmpty) return tapQuizText(tester, text); // closes the sheet for the form's buttons
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  Future<void> options(WidgetTester tester) async {
    await tester.tap(find.byTooltip(quizOptionsLabel));
    await settle(tester);
  }

  /// A keyed quiz for Malunggay and Kamagong; [rule] is its retake rule.
  Future<int> seed(WidgetTester tester, AppDb db, {String? rule, String name = 'Math Quiz 3'}) async {
    final id = await seedQuiz(tester, db, name, [{...abcd, 'count': 5}],
        key: {'questions': {for (var i = 1; i <= 5; i++) 'q$i': {'answer': 'A'}}});
    await tester.runAsync(() async {
      await db.setQuizClasses(id, [await db.addClassList('Grade 8 Malunggay'), await db.addClassList('Grade 8 Kamagong')]);
      if (rule != null) await db.setRetakeRule(id, rule);
    });
    return id;
  }

  Future<List<Quiz>> quizzes(WidgetTester tester, AppDb db) async => (await tester.runAsync(db.allQuizzes))!;

  Future<int> retakeQuiz(WidgetTester tester, AppDb db, int original, String name) async => (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]}, retakeOf: original);
        return id;
      }))!;

  group('the quiz menu', () {
    testWidgets('has Make a retake quiz; on a retake quiz, Make another retake quiz', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await options(tester);
      expect(find.text('Make a retake quiz'), findsOneWidget);
      expect(find.text('New questions or key, same students. Scores count as tries.'), findsOneWidget);
      await expectGuidelines(tester);

    });

    testWidgets('on a retake quiz the row reads Make another retake quiz', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      final again = await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await pumpScreen(tester, db, QuizScreen(quizId: again), height: 1000);
      await options(tester);
      expect(find.text('Make another retake quiz'), findsOneWidget);
      expect(find.text('Make a retake quiz'), findsNothing);
    });

    testWidgets('with no rule yet, the rule sheet comes first, Back makes nothing, and the pick is saved', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await options(tester);
      await tap(tester, 'Make a retake quiz');
      expect(find.text('If a student retakes, which score counts?'), findsOneWidget);
      expect(find.text('MATH QUIZ 3 · FIRST RETAKE'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Make retake quiz')).onPressed, isNull); // nothing picked
      await tap(tester, 'Back');
      expect(find.byType(NewQuizScreen), findsNothing);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, isNull);

      await options(tester);
      await tap(tester, 'Make a retake quiz');
      await tap(tester, 'Highest');
      await tap(tester, 'Make retake quiz');
      expect(find.byType(NewQuizScreen), findsOneWidget);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, 'highest');
      expect(await quizzes(tester, db), hasLength(1)); // nothing exists until the form is saved
    });
  });

  group('New quiz as a retake', () {
    testWidgets('is prefilled, says what it is, and saves with retake_of, its own id and the copied key', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      await tester.runAsync(() => db.setPassPercent(id, 60));
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await options(tester);
      await tap(tester, 'Make a retake quiz');

      expect(tester.widget<TextField>(find.byKey(const ValueKey('quiz-name'))).controller!.text, 'Math Quiz 3 retake');
      expect(find.textContaining('Retake of Math Quiz 3.', findRichText: true), findsOneWidget);
      final note = tester.widget<RichText>(find.textContaining('Retake of Math Quiz 3.', findRichText: true)).text.toPlainText();
      expect(note, matches(r'^Retake of Math Quiz 3\. Scores count as tries for the same students in Grade 8 (Malunggay and Grade 8 Kamagong|Kamagong and Grade 8 Malunggay)\. Highest counts\.$'));
      expect(find.textContaining('Pass 60%'), findsOneWidget); // on the card
      expect(find.textContaining('copied from Math Quiz 3 · change it if the questions change'), findsOneWidget);
      expect(await quizzes(tester, db), hasLength(1));

      await tapFooter(tester, 'Create quiz'); // the key is copied, so Create quiz prints it
      final all = await quizzes(tester, db);
      final copy = all.singleWhere((q) => q.id != id);
      expect(copy.name, 'Math Quiz 3 retake');
      expect(copy.retakeOf, id);
      expect(copy.id ~/ 250, isNot(id ~/ 250)); // its own marker block and slot, never the original's
      expect(copy.id % 250, isNot(id % 250));
      expect(copy.passPercent, 60);
      expect(jsonDecode(copy.keyJson!)['template_id'], copy.id);
      expect(await tester.runAsync(() => db.classesOf(copy.id)), unorderedEquals((await tester.runAsync(() => db.classesOf(id)))!));
      expect(templateOf(copy).questions.map((q) => q.id), containsAll(['q1', 'q5']));
      expect(jsonDecode(copy.templateJson)['id'], copy.id);
    });

    testWidgets('a retake of a retake points at the original and is named retake 2', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'latest');
      final first = await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await pumpScreen(tester, db, QuizScreen(quizId: first), height: 1800);
      await options(tester);
      await tap(tester, 'Make another retake quiz');
      expect(tester.widget<TextField>(find.byKey(const ValueKey('quiz-name'))).controller!.text, 'Math Quiz 3 retake 2');
      expect(find.textContaining('Retake of Math Quiz 3.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Latest counts.', findRichText: true), findsOneWidget);
      await tapFooter(tester, 'Create quiz'); // the key is copied, so Create quiz prints it
      final second = (await quizzes(tester, db)).singleWhere((q) => q.name == 'Math Quiz 3 retake 2');
      expect(second.retakeOf, id);
      expect(second.id, isNot(anyOf(id, first)));
    });

    testWidgets('on a retake quiz, ensureRetakeRule asks for the rule and stores it on the original', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db);
      final first = await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await pumpScreen(tester, db, QuizScreen(quizId: first), height: 1800);
      await options(tester);
      await tap(tester, 'Make another retake quiz');
      expect(find.text('MATH QUIZ 3 · FIRST RETAKE'), findsOneWidget); // named for the original
      await tap(tester, 'Latest');
      await tap(tester, 'Make retake quiz');
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, 'latest');
      expect((await tester.runAsync(() => db.getQuiz(first)))!.retakeRule, isNull);
    });

    testWidgets('closing makes nothing', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await options(tester);
      await tap(tester, 'Make a retake quiz');
      await tester.tap(find.byTooltip('Close and discard'));
      await settle(tester);
      expect(await quizzes(tester, db), hasLength(1));
    });
  });

  group('Edit quiz: which score counts', () {
    Future<void> openMore(WidgetTester tester) => openQuizSettings(tester); // the retake rule is in Quiz settings

    testWidgets('not chosen yet: neither side is picked, and Save changes stores the pick', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db);
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 2400);
      await openMore(tester);
      expect(find.text('If a student retakes, which score counts?'), findsOneWidget);
      expect(find.text('Not chosen yet. The app asks at the first retake.'), findsOneWidget);
      await tap(tester, 'Latest');
      expect(find.text('Their newest try counts. Changing this re-scores nothing: it only picks a different try.'), findsOneWidget);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, isNull); // nothing is written until Save changes
      await tap(tester, 'Save changes');
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, 'latest');
    });

    testWidgets('set: shows the help for it, changes it, and Cancel leaves it', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 2400);
      await openMore(tester);
      expect(find.text('Their best try counts. Changing this re-scores nothing: it only picks a different try.'), findsOneWidget);
      await tap(tester, 'Latest');
      await tap(tester, 'Cancel');
      expect((await tester.runAsync(() => db.getQuiz(id)))!.retakeRule, 'highest');
    });

    testWidgets('on a retake quiz it is read-only, with a link to the original', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db, rule: 'highest');
      final again = await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await pumpScreen(tester, db, EditQuizScreen(quizId: again), height: 2400);
      await openMore(tester);
      expect(find.textContaining('Highest, set on Math Quiz 3', findRichText: true), findsOneWidget);
      expect(find.byType(PillChoice<String?>), findsNothing); // no picker
      await tap(tester, 'Open Math Quiz 3');
      expect(tester.widget<EditQuizScreen>(find.byType(EditQuizScreen).last).quizId, id);
    });
  });

  group('deleting the original', () {
    Future<(int, int)> withRetake(WidgetTester tester, AppDb db) async {
      final id = await seed(tester, db, rule: 'highest');
      final again = await retakeQuiz(tester, db, id, 'Math Quiz 3 retake');
      await tester.runAsync(() async {
        final c = (await db.allClassLists()).first.id;
        await db.addStudent(classListId: c, studentId: '111111', name: 'Reyes, Ana');
        final ana = (await db.studentsIn(c)).single;
        for (final q in [id, again]) {
          await db.addSheet(
              quizId: q, classListId: c, studentRowId: ana.id,
              responsesJson: jsonEncode({'student_id': '111111', 'q1': 'A'}), flagsJson: '[]', resolvedJson: '{}');
        }
      });
      return (id, again);
    }

    testWidgets('asks: delete the retake quizzes too, or keep them as plain quizzes', (tester) async {
      final db = testDb(tester);
      final (id, _) = await withRetake(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1400);
      await options(tester);
      await tap(tester, 'Delete quiz');
      expect(find.text('Math Quiz 3 has 1 retake quiz (Math Quiz 3 retake) with 1 sheet. Delete only this quiz, and the retake quizzes stay as quizzes of their own, with their sheets. They stop counting as tries for Math Quiz 3.'), findsOneWidget);
      expect(find.text('1 here, 1 on retake quizzes'), findsNWidgets(2)); // Scanned sheets, Student summaries to redo
      expect(find.text('Delete only this quiz'), findsOneWidget);
      expect(find.text('Delete this quiz and its retakes · 2 sheets'), findsOneWidget);
      await expectGuidelines(tester);
    });

    testWidgets('keep: the retake quiz stays as a plain quiz with its sheet', (tester) async {
      final db = testDb(tester);
      final (id, again) = await withRetake(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1400);
      await options(tester);
      await tap(tester, 'Delete quiz');
      await tap(tester, 'Delete only this quiz');
      expect(await tester.runAsync(() => db.getQuiz(id)), isNull);
      final kept = (await tester.runAsync(() => db.getQuiz(again)))!;
      expect(kept.retakeOf, isNull);
      expect(kept.retakeRule, 'highest');
      expect(await tester.runAsync(() => db.sheetsFor(again)), hasLength(1));
    });

    testWidgets('delete both: the retake quiz and its sheets go, no orphan sheets', (tester) async {
      final db = testDb(tester);
      final (id, again) = await withRetake(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1400);
      await options(tester);
      await tap(tester, 'Delete quiz');
      await tap(tester, 'Delete this quiz and its retakes · 2 sheets');
      expect(await quizzes(tester, db), isEmpty);
      expect(await tester.runAsync(() => db.sheetsFor(again)), isEmpty);
      final left = await tester.runAsync(() => db.customSelect('SELECT count(*) AS n FROM sheets').getSingle());
      expect(left!.read<int>('n'), 0);
    });

    testWidgets('a quiz with no retake quizzes sees no new choice', (tester) async {
      final db = testDb(tester);
      final id = await seed(tester, db);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1400);
      await options(tester);
      await tap(tester, 'Delete quiz');
      expect(find.textContaining('retake quiz'), findsNothing);
      expect(find.byType(DeleteQuizSheet), findsOneWidget);
    });
  });
}
