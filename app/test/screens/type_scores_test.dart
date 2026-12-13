import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:bubblelibre/screens/type_answers_screen.dart';
import 'package:bubblelibre/widgets/answer_input.dart';
import 'package:bubblelibre/sheet/template.dart' show Question;
import 'large_text_test.dart' show expectTextWhole;
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/widgets/bubble.dart';
import 'package:bubblelibre/widgets/mark_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Task 3 of typed scores: Type answers, Type a score, and editing or deleting a typed result.
void main() {
  setUpAll(loadBundledFont);

  late int quiz, list, ana;

  Future<AppDb> seed(WidgetTester tester, {bool key = true}) async {
    final db = testDb(tester);
    quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}],
        key: key ? {'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}} : null);
    await tester.runAsync(() async {
      list = await db.addClassList('Grade 8 Rizal');
      ana = await db.addStudent(classListId: list, studentId: '004217', name: 'Ana Reyes');
      await db.setQuizClasses(quiz, [list]);
    });
    return db;
  }

  Future<void> openMark(WidgetTester tester, AppDb db, {String? mark, double height = 3000}) async {
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async {
        final q = (await db.getQuiz(quiz))!;
        final s = (await db.allStudents()).first;
        if (context.mounted) showMarkSheet(context, db, quiz: q, student: s, mark: mark);
      },
      child: const Text('Open'),
    )), height: height);
    await tester.tap(find.text('Open'));
    await settle(tester);
  }

  Future<List<SheetRow>> sheets(WidgetTester tester, AppDb db) async => (await tester.runAsync(() => db.sheetsFor(quiz)))!;
  Future<SheetView> view(WidgetTester tester, AppDb db, SheetRow r) async {
    final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
    final st = (await tester.runAsync(() => db.allStudents()))!.first;
    return SheetView(r, st, keyOf(q));
  }

  testWidgets('Type a score saves 18 with a reason', (tester) async {
    final db = await seed(tester);
    await openMark(tester, db);
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    expect(find.text('/ 20', findRichText: true), findsOneWidget);
    await tester.enterText(find.byType(TextField), '18');
    await tester.tap(find.text('Oral or make-up'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final rows = await sheets(tester, db);
    expect(rows.single.typed, isTrue);
    expect(rows.single.typedScore, 18);
    expect(rows.single.typedReason, 'oral');
    final v = await view(tester, db, rows.single);
    expect((v.score, v.percent), (18, 90));
  });

  testWidgets('the Results row shows the typed score', (tester) async {
    final db = await seed(tester);
    await tester.runAsync(() => db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ana, score: 18, reason: 'oral'));
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 844);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    await tester.tap(find.text('Show scores'));
    await settle(tester);
    expect(find.textContaining('90% · Passed'), findsOneWidget);
    expect(find.textContaining('18/20', findRichText: true), findsOneWidget);
  });

  testWidgets('with no key, Type a score says so and saves nothing', (tester) async {
    final db = await seed(tester, key: false);
    await openMark(tester, db);
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    expect(find.text('Set the answer key first'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(await sheets(tester, db), isEmpty);
  });

  testWidgets('a score that is not a whole number, or is over the total, is refused', (tester) async {
    final db = await seed(tester);
    await openMark(tester, db);
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '18.5');
    await tester.pump();
    expect(find.textContaining('whole number'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '21');
    await tester.pump();
    expect(find.text('The most is 20'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(await sheets(tester, db), isEmpty);
  });

  testWidgets('an Excused student is asked before the mark is replaced', (tester) async {
    final db = await seed(tester);
    await tester.runAsync(() => db.setMark(quiz, ana, 'excused'));
    await openMark(tester, db, mark: 'excused');
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '15');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Ana is marked Excused. Replace it with the typed score?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancel')));
    await settle(tester);
    expect(await sheets(tester, db), isEmpty);
    await tester.tap(find.text('Save'));
    await settle(tester);
    await tester.tap(find.text('Replace'));
    await settle(tester);
    expect((await sheets(tester, db)).single.typedScore, 15);
    expect(await tester.runAsync(() => db.marksFor(quiz)), isEmpty);
  });

  testWidgets('Type answers: A on every question but one left blank, graded by the key', (tester) async {
    final db = await seed(tester);
    await openMark(tester, db);
    await tester.tap(find.text('Type answers'));
    await settle(tester);
    for (var i = 1; i <= 19; i++) {
      await tester.tap(find.byKey(ValueKey('ans-q$i-A')));
    }
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final rows = await sheets(tester, db);
    expect(rows.single.typed, isTrue);
    expect(rows.single.typedScore, isNull);
    final r = jsonDecode(rows.single.responsesJson) as Map;
    expect((r['q1'], r['q20']), ('A', null));
    final v = await view(tester, db, rows.single);
    expect((v.score, v.percent), (19, 95));
  });

  testWidgets('Edit answers changes the score and adds no try; Delete returns the student to Not scanned', (tester) async {
    final db = await seed(tester);
    final id = (await tester.runAsync(() => db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ana, responses: {'q1': 'A'})))!;
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id), height: 3000);
    expect(find.text('Edit answers'), findsOneWidget);
    expect(find.textContaining('Photo of the sheet'), findsNothing);
    expect(find.text('Rescan'), findsNothing);
    await tester.tap(find.text('Edit answers'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('ans-q2-A')));
    await tester.tap(find.byKey(const ValueKey('ans-q1-B'))); // q1 changed from A to B
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final rows = await sheets(tester, db);
    expect(rows.map((r) => r.id), [id]);
    expect((await view(tester, db, rows.single)).score, 1);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(await sheets(tester, db), isEmpty);
  });

  testWidgets('Change score on a typed score', (tester) async {
    final db = await seed(tester);
    final id = (await tester.runAsync(() => db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ana, score: 12)))!;
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id), height: 3000);
    await tester.tap(find.text('Change score'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '14');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await sheets(tester, db)).single.typedScore, 14);
  });

  Future<void> openTypeAnswers(WidgetTester tester, AppDb db, int quizId, {double height = 3000}) async {
    final q = (await tester.runAsync(() => db.getQuiz(quizId)))!;
    final st = (await tester.runAsync(() => db.allStudents()))!.first;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TypeAnswersScreen(quiz: q, student: st))),
      child: const Text('Open answers'),
    )), height: height);
    await tester.tap(find.text('Open answers'));
    await settle(tester);
  }

  testWidgets('every kind of answer can be typed: choice (a second tap clears), multi-select, digits, ranking', (tester) async {
    final db = testDb(tester);
    quiz = await seedQuiz(tester, db, 'Mixed', [
      {'type': 'multi_select', 'options': 3, 'count': 1},
      {'type': 'numerical', 'digits': 3},
      {'type': 'ranking', 'items': ['Math', 'Reading', 'Science']},
      {...abcd, 'count': 2},
    ]);
    await tester.runAsync(() async {
      list = await db.addClassList('P');
      ana = await db.addStudent(classListId: list, studentId: '1', name: 'Ana Reyes');
    });
    await openTypeAnswers(tester, db, quiz);
    await tester.tap(find.byKey(const ValueKey('ans-q1-C')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ans-q1-A')));
    await tester.enterText(find.byType(TextField), '042');
    // a ranking is built one tap at a time: the first taps must stay placed
    await tester.tap(find.byKey(const ValueKey('rank-q3-Math-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rank-q3-Reading-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rank-q3-Science-3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ans-q4-B')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ans-q4-B'))); // clears
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ans-q5-D')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final r = jsonDecode((await sheets(tester, db)).single.responsesJson) as Map;
    expect(r['q1'], ['A', 'C']);
    expect(r['q2'], '042');
    expect(r['q3'], ['Math', 'Reading', 'Science']);
    expect(r['q4'], isNull);
    expect(r['q5'], 'D');
  });

  testWidgets('a ranking not fully placed is saved blank', (tester) async {
    final db = testDb(tester);
    quiz = await seedQuiz(tester, db, 'Rank', [{'type': 'ranking', 'items': ['Math', 'Reading']}]);
    await tester.runAsync(() async {
      list = await db.addClassList('P');
      ana = await db.addStudent(classListId: list, studentId: '1', name: 'Ana Reyes');
    });
    await openTypeAnswers(tester, db, quiz);
    await tester.tap(find.byKey(const ValueKey('rank-q1-Math-1')));
    await tester.pump();
    expect(tester.widget<Bubble>(find.byKey(const ValueKey('rank-q1-Math-1'))).state, BubbleState.filled);
    await tester.tap(find.text('Save'));
    await settle(tester);
    await tester.tap(find.text('Save anyway'));
    await settle(tester);
    expect((jsonDecode((await sheets(tester, db)).single.responsesJson) as Map)['q1'], isNull);
  });

  test('settledAnswer turns what a screen holds into what is saved, for text too', () {
    final q = Question('q1', '1', 'short', 'text', const [], const [], const [], false);
    expect(settledAnswer(q, 'a, b ,'), ['a', 'b']);
    expect(settledAnswer(q, ' , '), isNull);
    expect(settledAnswer(q, ['x']), ['x']);
    expect(settledAnswer(q, null), isNull);
  });

  testWidgets('Type answers takes a reason; Edit answers keeps it unless changed', (tester) async {
    final db = await seed(tester);
    await openTypeAnswers(tester, db, quiz);
    await tester.tap(find.byKey(const ValueKey('ans-q1-A')));
    await tester.tap(find.text('Lost sheet'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final row = (await sheets(tester, db)).single;
    expect(row.typedReason, 'lost');
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: row.id), height: 3000);
    await tester.tap(find.text('Edit answers'));
    await settle(tester);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Lost sheet')).selected, isTrue);
    await tester.tap(find.byKey(const ValueKey('ans-q2-A')));
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await sheets(tester, db)).single.typedReason, 'lost');
    await tester.tap(find.text('Edit answers'));
    await settle(tester);
    await tester.tap(find.text('Lost sheet')); // off
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await sheets(tester, db)).single.typedReason, isNull);
  });

  testWidgets('a pasted NaN is refused, and 18.5 is told to use 18', (tester) async {
    final db = await seed(tester);
    await openMark(tester, db);
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'NaN');
    await tester.pump();
    expect(find.textContaining('Type a number'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '18.5');
    await tester.pump();
    expect(find.text('Use a whole number, like 18'), findsOneWidget);
  });

  testWidgets('a retake quiz: a student with an original try types a score as a try on the retake', (tester) async {
    final db = await seed(tester);
    final again = (await tester.runAsync(() async {
      final id = await createQuiz(db, {'name': 'Math Quiz 3 retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, retakeOf: quiz);
      await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
      await db.setQuizClasses(id, [list]);
      await db.setRetakeRule(quiz, 'highest');
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          studentRowId: ana,
          responsesJson: jsonEncode({'student_id': '004217', for (var i = 1; i <= 20; i++) 'q$i': i <= 10 ? 'A' : 'B'}),
          flagsJson: '[]',
          resolvedJson: '{}');
      return id;
    }))!;
    await pumpScreen(tester, db, ResultsScreen(quizId: again, classListId: list), height: 844);
    await tester.tap(find.text('Type result'));
    await settle(tester);
    expect(find.text('Mark excused'), findsNothing);
    await tester.tap(find.text('Type a score'));
    await settle(tester);
    await tester.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)), '18');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final onRetake = (await tester.runAsync(() => db.sheetsFor(again)))!;
    expect((onRetake.single.typed, onRetake.single.typedScore), (true, 18));
    // the retake rule picks among the tries: the typed 18 beats the scanned 10
    final root = (await tester.runAsync(() => db.getQuiz(quiz)))!;
    final tries = (await tester.runAsync(() => triesOfQuiz(db, root, classListId: list)))!;
    expect(tries.map((t) => t.row.quizId).toSet(), {quiz, again});
    final v = resultsOf(tries, (await tester.runAsync(() => db.allStudents()))!, const {}, 'highest');
    expect(v.rows.single.shown.row.quizId, again);
    expect(v.rows.single.shown.score, 18);
    expect(find.text('Type result'), findsNothing);
  });

  group('at 2x text', () {
    setUp(() {
      TestWidgetsFlutterBinding.instance.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearTextScaleFactorTestValue);
    });

    testWidgets('the mark sheet, the score sheet and the answers screen fit', (tester) async {
      final db0 = await seed(tester);
      await openTypeAnswers(tester, db0, quiz, height: 1400);
      expectTextWhole(tester);
      await tester.tap(find.byKey(const ValueKey('ans-q1-A')));
      await tester.pump();
      expectTextWhole(tester);

      await tester.pageBack();
      await settle(tester);
      final db = db0;
      await openMark(tester, db, height: 1400);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Type a score'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Reason (optional)'), findsOneWidget);
    });
  });
}
