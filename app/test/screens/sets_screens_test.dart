// Sets on New and Edit quiz, and after scanning: Results, the student's sheet, Item analysis, the quiz page, Home (spec 2026-12-18).
import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/screens/type_answers_screen.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:bubblelibre/widgets/set_tabs.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:bubblelibre/widgets/type_score_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Map<String, dynamic> _key(String letters) => {
      'questions': {for (final (i, l) in letters.split('').indexed) 'q${i + 1}': {'answer': l}}
    };

void main() {
  setUpAll(loadBundledFont);

  Future<(AppDb, int, int)> seed(WidgetTester tester, int sets, {String? a = 'AB', String? b}) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 4', [{...abcd, 'count': 2}], key: a == null ? null : _key(a));
    final cls = (await tester.runAsync(() async {
      await db.setSetCount(id, sets);
      if (b != null) await db.setSetKey(id, 'B', jsonEncode(_key(b)));
      final c = await db.addClassList('Grade 8 Rizal');
      await db.setQuizClasses(id, [c]);
      return c;
    }))!;
    return (db, id, cls);
  }

  Future<int> scan(WidgetTester tester, AppDb db, int quiz, int cls, String name, String sid, String letters, {String? set}) async =>
      (await tester.runAsync(() async => db.addSheet(
          quizId: quiz, classListId: cls, setLetter: set, studentRowId: await db.addStudent(classListId: cls, studentId: sid, name: name),
          responsesJson: jsonEncode({'student_id': sid, for (final (i, l) in letters.split('').indexed) 'q${i + 1}': l}), flagsJson: '[]', resolvedJson: '{}')))!;

  Future<List<String>> letters(WidgetTester tester, AppDb db, int id) async =>
      [for (final s in (await tester.runAsync(() => db.setsOf(id)))!) s.letter];

  Future<void> pick(WidgetTester tester, int n) => pickPaper(tester, 'sets', '$n');

  group('New quiz', () {
    testWidgets('starts with one set; three makes Set B and C', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
      await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Math Quiz 4');
      await settle(tester);
      await pick(tester, 3);
      expect(find.text('Set A, B, C. Each has its own key.'), findsOneWidget);
      await tapFooter(tester, 'Create quiz');
      final id = (await tester.runAsync(db.allQuizzes))!.single.id;
      expect(await letters(tester, db, id), ['B', 'C']);
      expect(find.byType(KeyScreen), findsOneWidget);
      expect(tester.widget<SetTabs>(find.byType(SetTabs)).needsKey, {'A', 'B', 'C'});
    });

    testWidgets('a copy starts with the sets of its quiz, and their keys', (tester) async {
      final (db, id, _) = await seed(tester, 2, b: 'CD');
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, NewQuizScreen(from: quiz), height: 1800);
      await tapFooter(tester, 'Create quiz');
      final copy = (await tester.runAsync(db.allQuizzes))!.firstWhere((q) => q.id != id);
      final sets = (await tester.runAsync(() => db.setsOf(copy.id)))!;
      expect(sets.single.letter, 'B');
      expect((jsonDecode(sets.single.keyJson!) as Map)['questions'], _key('CD')['questions']);
    });

    testWidgets('a copy of a quiz where only Set B has a key keeps that key', (tester) async {
      final (db, id, _) = await seed(tester, 2, a: null, b: 'CD');
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, NewQuizScreen(from: quiz), height: 1800);
      await tapFooter(tester, 'Create quiz');
      final copy = (await tester.runAsync(db.allQuizzes))!.firstWhere((q) => q.id != id);
      expect((await tester.runAsync(() => keysOf(db, copy)))!.missing, ['A']);
    });

    testWidgets('with 2 sets, a tab over the preview shows Set B; back to 1 set there are no tabs', (tester) async {
      await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: 1800);
      expect(find.byType(SetTabs), findsNothing);
      await pick(tester, 2);
      String? shown() => tester.widget<SheetPreview>(find.byType(SheetPreview)).set;
      expect(shown(), 'A');
      await tester.tap(find.descendant(of: find.byType(SetTabs), matching: find.textContaining('Set B')));
      await settle(tester);
      expect(shown(), 'B');
      await pick(tester, 1);
      expect(find.byType(SetTabs), findsNothing);
      expect(shown(), isNull);
    });

    for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
      testWidgets('golden: the Sets card$suffix', (tester) async {
        await pumpScreen(tester, testDb(tester), NewQuizScreen(today: DateTime(2026, 12, 18)), height: 1500, brightness: brightness);
        await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Math Quiz 4');
        await settle(tester);
        await pick(tester, 3);
        await settlePreview(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_sets$suffix.png'));
      });
    }
  });

  group('Edit quiz', () {
    testWidgets('sets can be added to a printed quiz: no copy, Set A keeps its key', (tester) async {
      final (db, id, _) = await seed(tester, 1);
      await tester.runAsync(() => db.markPrinted(id));
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 1800);
      await pick(tester, 2);
      await tapFooter(tester, 'Save changes');
      expect(changeTitle('Sets 1 → 2'), findsOneWidget);
      expect(find.text('The sheets already printed are Set A. Print the new sets before the quiz.'), findsOneWidget);
      await tester.tap(find.text('Save changes').last);
      await settle(tester);
      expect((await tester.runAsync(db.allQuizzes))!, hasLength(1));
      expect(await letters(tester, db, id), ['B']);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.keyJson, isNotNull);
    });

    testWidgets('another paper keeps the sets and every key', (tester) async {
      final (db, id, _) = await seed(tester, 2, b: 'CD');
      final before = (await tester.runAsync(() => db.getQuiz(id)))!;
      final to = specOf(before)!['paper'] == 'letter' ? 'A4' : 'Letter';
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 1800);
      await pickPaper(tester, 'paper-size', to);
      await tapFooter(tester, 'Save changes');
      await tester.tap(find.text('Save changes').last);
      await settle(tester);
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      expect(specOf(quiz)!['paper'], to.toLowerCase());
      final keys = (await tester.runAsync(() => keysOf(db, quiz)))!;
      expect(keys.letters, ['A', 'B']);
      expect(keys.missing, isEmpty);
    });

    testWidgets('other ID digits on a printed quiz: the copy keeps the sets and every key', (tester) async {
      final (db, id, _) = await seed(tester, 2, b: 'CD');
      await tester.runAsync(() => db.markPrinted(id));
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 1800);
      final form = tester.widget<QuizForm>(find.byType(QuizForm));
      form.values.change(() => form.values.digits = 8);
      await settle(tester);
      await tapFooter(tester, 'Save changes');
      await tester.tap(find.byType(FilledButton).last);
      await settle(tester);
      final copy = (await tester.runAsync(db.allQuizzes))!.firstWhere((q) => q.id != id);
      final keys = (await tester.runAsync(() => keysOf(db, copy)))!;
      expect(keys.letters, ['A', 'B']);
      expect(keys.missing, isEmpty);
    });

    testWidgets('a set with a sheet stays, and the form says why; one without goes after a warning', (tester) async {
      final (db, id, cls) = await seed(tester, 3, b: 'CD');
      await scan(tester, db, id, cls, 'Ana', '1', 'CD', set: 'B');
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 1800);
      expect(find.textContaining('Set B has scanned sheets, so it stays.'), findsOneWidget);
      await pick(tester, 1); // off
      expect(find.textContaining('Set A, B, C.'), findsOneWidget);
      await pick(tester, 2);
      await tapFooter(tester, 'Save changes');
      expect(changeTitle('Remove Set C'), findsOneWidget);
      await tester.tap(find.byType(FilledButton).last);
      await settle(tester);
      expect(await letters(tester, db, id), ['B']);
    });

    testWidgets('other ID digits keep every key; other questions clear them all', (tester) async {
      final (db, id, _) = await seed(tester, 2, b: 'CD');
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      await tester.runAsync(() => updateQuizSpecKeepingKeys(db, id, {...specOf(quiz)!, 'student_id_digits': 8}));
      var keys = (await tester.runAsync(() async => keysOf(db, (await db.getQuiz(id))!)))!;
      expect(keys.missing, isEmpty);
      await tester.runAsync(() => updateQuizSpec(db, id, {...specOf(quiz)!, 'sections': [{...abcd, 'count': 3}]}));
      keys = (await tester.runAsync(() async => keysOf(db, (await db.getQuiz(id))!)))!;
      expect(keys.missing, ['A', 'B']);
    });
  });

  testWidgets('with a key for Set A only, the quiz page asks for the key of Set B before scanning', (tester) async {
    final (db, id, cls) = await seed(tester, 2);
    await tester.runAsync(() => db.addStudent(classListId: cls, studentId: '000001', name: 'Ana Cruz'));
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 900);
    expect(find.byTooltip('Scan Grade 8 Rizal sheets'), findsNothing);
    await tester.tap(find.text('No sheets yet. Set the answer key first.'));
    await settle(tester);
    expect(find.text('No answer key yet for Set B'), findsOneWidget);
    await expectGuidelines(tester);
    await tester.tap(find.text('Set answer key'));
    await settle(tester);
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).set, 'B'); // the one that is missing
  });

  group('after scanning', () {
    testWidgets('Results: one list, each with its set; a set with no key waits', (tester) async {
      final (db, id, cls) = await seed(tester, 3, b: 'CD');
      await scan(tester, db, id, cls, 'Cruz, Ben', '004218', 'CD', set: 'B');
      await scan(tester, db, id, cls, 'Garcia, Mia', '004221', 'AB');
      await scan(tester, db, id, cls, 'Lim, Dan', '004219', 'AB', set: 'C');
      await pumpScreen(tester, db, ResultsScreen(quizId: id, classListId: cls), height: 900);
      expect([for (final s in ['Set B', 'Set A', 'Set C']) find.text(s).evaluate().length], [1, 1, 1]);
      expect(find.text('No key yet'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Cruz, Ben, ID 004218, Set B')), findsOneWidget);
      await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_sets.png'));
    });

    testWidgets('Results opens the item analysis of its class; none while nothing is scored', (tester) async {
      final (db, id, cls) = await seed(tester, 1);
      await pumpScreen(tester, db, ResultsScreen(quizId: id, classListId: cls), height: 900);
      expect(find.text('Item analysis'), findsNothing);
      await scan(tester, db, id, cls, 'Cruz, Ben', '004218', 'AD');
      await settle(tester);
      expect(find.text('Most missed: Q2, 0 of 1 right'), findsOneWidget);
      await tester.tap(find.text('Item analysis'));
      await settle(tester);
      expect(tester.widget<ItemAnalysisScreen>(find.byType(ItemAnalysisScreen)).classListId, cls);
    });

    testWidgets('a quiz with one set shows no set anywhere in Results', (tester) async {
      final (db, id, cls) = await seed(tester, 1);
      await scan(tester, db, id, cls, 'Cruz, Ben', '004218', 'CD');
      await pumpScreen(tester, db, ResultsScreen(quizId: id, classListId: cls), height: 900);
      expect(find.textContaining('Set '), findsNothing);
    });

    testWidgets("the student's sheet shows its set and that set's key", (tester) async {
      final (db, id, cls) = await seed(tester, 2, b: 'CD');
      final sheet = await scan(tester, db, id, cls, 'Cruz, Ben', '004218', 'CA', set: 'B');
      await pumpScreen(tester, db, StudentSheetScreen(quizId: id, sheetId: sheet), height: 900);
      expect(find.text('Set B'), findsOneWidget);
      expect(find.text('key D'), findsOneWidget);
    });

    testWidgets('Item analysis: each set by itself; the quiz page and the dashboard name the set', (tester) async {
      final (db, id, cls) = await seed(tester, 2, b: 'CD');
      await scan(tester, db, id, cls, 'Ana', '1', 'AB'); // all right
      await scan(tester, db, id, cls, 'Ben', '2', 'CA', set: 'B'); // q2 missed
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 900);
      expect(find.text('Most missed: Set B Q2, 0 of 1 right'), findsOneWidget);
      await tester.tap(find.text('Item analysis'));
      await settle(tester);
      expect(find.byType(ItemAnalysisScreen), findsOneWidget);
      expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'B');
      expect(find.text('0/1'), findsWidgets);
      await tester.tap(find.bySemanticsLabel('Set A'));
      await settle(tester);
      expect(find.text('0/1'), findsNothing);
      final top = (await tester.runAsync(() => loadDashboard(db, cls)))!.hard[id]!.top!;
      expect((top.question, top.answer), ('Set B Q2', 'D'));
    });

    testWidgets('the quiz page and Home say how many keys are set', (tester) async {
      final (db, id, _) = await seed(tester, 3);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 900);
      expect(find.text('1 of 3 sets'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Answer key'), findsOneWidget); // still what to do first
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900);
      expect(find.text('1 of 3 keys'), findsOneWidget);
    });

    testWidgets('a typed score asks for the set only when the totals differ, and is out of its own', (tester) async {
      final (db, id, cls) = await seed(tester, 2, b: 'CD');
      final student = (await tester.runAsync(() async {
        await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        return (await db.studentsIn(cls)).single;
      }))!;
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      Future<void> open() async {
        await pumpScreen(tester, db, Builder(builder: (c) => TextButton(onPressed: () => showTypeScoreSheet(c, db, quiz: quiz, student: student), child: const Text('open'))));
        await tester.tap(find.text('open'));
        await settle(tester);
      }

      await open();
      expect(find.byType(SetTabs), findsNothing);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.runAsync(() => db.setSetKey(id, 'B', jsonEncode({'questions': {'q1': {'answer': 'C', 'points': 4}, 'q2': {'answer': 'D'}}})));
      await open();
      await tester.tap(find.bySemanticsLabel('Set B'));
      await settle(tester);
      expect(find.text('/ 5'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '3');
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settle(tester);
      final view = (await tester.runAsync(() async => sheetViews(db, quiz)))!.single;
      expect((view.set, view.percent), ('B', 60));
    });

    testWidgets('a typed score that was not asked its set shows none', (tester) async {
      final (db, id, cls) = await seed(tester, 2, b: 'CD');
      final view = (await tester.runAsync(() async {
        final s = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        await db.addTypedSheet(quizId: id, classListId: cls, studentRowId: s, score: 1);
        return (await sheetViews(db, (await db.getQuiz(id))!)).single;
      }))!;
      expect((view.set, view.percent), (null, 50));
    });

    testWidgets('typed answers ask for the set', (tester) async {
      final (db, id, cls) = await seed(tester, 2, b: 'CD');
      final student = (await tester.runAsync(() async {
        final s = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        return (await db.studentsIn(cls)).firstWhere((x) => x.id == s);
      }))!;
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, TypeAnswersScreen(quiz: quiz, student: student), height: 900);
      await settle(tester);
      expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'A');
      await tester.tap(find.bySemanticsLabel('Set B'));
      await settle(tester);
      await tester.tap(find.text('C').first);
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settle(tester);
      final view = (await tester.runAsync(() async => sheetViews(db, quiz)))!.single;
      expect((view.set, view.score), ('B', 1));
    });
  });
}
