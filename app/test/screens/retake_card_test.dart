import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:drift/native.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// A database whose getQuiz can be made to fail: the rule sheet reads the quiz first.
class _FailingDb extends AppDb {
  _FailingDb() : super(NativeDatabase.memory());
  var failing = false;
  @override
  Future<Quiz?> getQuiz(int id) => failing ? Future.error(StateError('disk')) : super.getQuiz(id);
}

/// Task 2 on screen: the Already scanned card, the rule sheet, and the check screen's question.
void main() {
  setUpAll(loadBundledFont);

  final answers = {for (var q = 1; q <= 20; q++) 'q$q': 'A'};

  /// Ana's sheets already saved, one per entry of [daysAgo].
  Future<void> seedTries(WidgetTester tester, AppDb db, int quiz, int list, List<int> daysAgo, {bool withId = true}) =>
      tester.runAsync(() async {
        final ana = (await db.studentsIn(list)).firstWhere((s) => s.studentId == '004217');
        for (final d in daysAgo) {
          final id = await db.addSheet(
              quizId: quiz,
              classListId: list,
              studentRowId: withId ? ana.id : null,
              responsesJson: jsonEncode({'student_id': '004217', ...answers}),
              flagsJson: '[]',
              resolvedJson: '{}');
          await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?',
              [DateTime.now().subtract(Duration(days: d)).millisecondsSinceEpoch ~/ 1000, id]);
        }
      });

  Future<void> scanOnce(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
  }

  Finder filled(String label) => find.widgetWithText(FilledButton, label);

  Future<void> pumpScan(WidgetTester tester, AppDb db, int quiz, int list, int scans, {int right = 20}) => pumpScreen(
        tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([for (var i = 0; i < scans; i++) () => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= right ? 'A' : 'B'})]));

  testWidgets('a first sheet from an earlier day fills Save as retake; the rule sheet comes once and Back saves nothing', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7]);
    await pumpScan(tester, db, quiz, list, 3, right: 12); // the first try has 20
    await scanOnce(tester);
    expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget);
    expect(find.textContaining('Save this as a retake, or keep just one?'), findsOneWidget);
    expect(find.text('Keep first'), findsOneWidget);
    expect(filled('Save as retake'), findsOneWidget);
    expect(filled('Replace'), findsNothing);

    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    expect(find.text('If a student retakes, which score counts?'), findsOneWidget);
    expect(find.text('MATH QUIZ 3 · FIRST RETAKE'), findsOneWidget);
    expect(tester.widget<FilledButton>(filled('Save as retake').last).onPressed, isNull); // nothing picked yet
    await tester.tap(find.text('Back'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(1));
    expect((await tester.runAsync(() => db.getQuiz(quiz)))!.retakeRule, isNull);
    expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget); // the card is still there

    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    await tester.tap(find.text('Latest'));
    await settle(tester);
    await tester.tap(filled('Save as retake').last);
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(2));
    expect((await tester.runAsync(() => db.getQuiz(quiz)))!.retakeRule, 'latest');
    expect(find.text('004217 · Saved as try 2'), findsOneWidget);
    expect(find.text('12/20'), findsOneWidget); // this sheet's score, not the first try's

    // 2 tries now: the labels name the try, and the rule sheet does not come again
    await scanOnce(tester);
    expect(find.textContaining('2 tries saved, the last '), findsOneWidget);
    expect(find.text("Don't save"), findsOneWidget);
    expect(find.text('Replace try 2'), findsOneWidget);
    expect(filled('Replace try 2'), findsOneWidget); // the latest try is from today
    await tester.tap(find.text('Save as try 3'));
    await settle(tester);
    expect(find.text('If a student retakes, which score counts?'), findsNothing);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(3));
    expect(find.text('004217 · Saved as try 3'), findsOneWidget);
  });

  testWidgets('a first sheet from today fills Replace and keeps the button places', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [0]);
    await pumpScan(tester, db, quiz, list, 1);
    await scanOnce(tester);
    expect(find.textContaining('A sheet was saved today, '), findsOneWidget);
    expect(find.textContaining('Replace it, keep it, or save this as a retake?'), findsOneWidget);
    expect(filled('Replace'), findsOneWidget);
    expect(filled('Save as retake'), findsNothing);
    final keep = tester.getTopLeft(find.text('Keep first')).dx;
    expect(tester.getTopLeft(find.text('Save as retake')).dx, greaterThan(keep)); // second in the row
    expect(tester.getTopLeft(find.text('Replace')).dy, greaterThan(tester.getTopLeft(find.text('Keep first')).dy)); // filled, under it
  });

  testWidgets('with 2 tries the date rule reads the latest try: today fills Replace try 2, so a fast tap adds no duplicate', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7, 0]);
    await pumpScan(tester, db, quiz, list, 1);
    await scanOnce(tester);
    expect(filled('Replace try 2'), findsOneWidget);
    expect(filled('Save as try 3'), findsNothing);
  });

  testWidgets('Replace try 2 replaces only the latest, and no rule is asked', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [14, 7]);
    final before = (await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id).toList();
    await pumpScan(tester, db, quiz, list, 1);
    await scanOnce(tester);
    await tester.tap(find.text('Replace try 2'));
    await settle(tester);
    final after = (await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id).toList();
    expect(after, hasLength(2));
    expect(after.first, before.first);
    expect(after.last, isNot(before.last));
    expect(find.text('004217 · Saved as try 2'), findsOneWidget);
    expect(find.text('If a student retakes, which score counts?'), findsNothing);
  });

  testWidgets('check screen: matching a student who has a sheet asks the same three choices; Back on the rule saves nothing', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7]);
    await tester.runAsync(() => db.addSheet(
        quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '777777', ...answers}), flagsJson: '[]', resolvedJson: '{}'));
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.text('Reyes, Ana is already scanned'), findsOneWidget);
    expect(find.text('Replace it, keep the first, or save this as a retake?'), findsOneWidget);
    expect(find.text('Keep the first'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save as retake'), findsOneWidget); // the first is from an earlier day
    expect(find.widgetWithText(FilledButton, 'Replace'), findsNothing);
    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    expect(find.text('If a student retakes, which score counts?'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.where((s) => s.studentRowId == null), hasLength(1)); // nothing saved

    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    await tester.tap(find.text('Highest'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save as retake').last);
    await settle(tester);
    final sheets = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect(sheets.map((s) => s.studentRowId).toSet().length, 1);
    expect(sheets, hasLength(2));
    expect((await tester.runAsync(() => db.getQuiz(quiz)))!.retakeRule, 'highest');
  });

  /// An unmatched sheet scanned [daysAgo] days ago, for the check screen to match.
  Future<void> seedUnmatched(WidgetTester tester, AppDb db, int quiz, int list, {int daysAgo = 0}) => tester.runAsync(() async {
        final id = await db.addSheet(
            quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '777777', ...answers}), flagsJson: '[]', resolvedJson: '{}');
        await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?',
            [DateTime.now().subtract(Duration(days: daysAgo)).millisecondsSinceEpoch ~/ 1000, id]);
      });

  testWidgets('check screen: with 2 tries, the first from an earlier day and the last from today: the date rule reads the latest', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7, 0]);
    await seedUnmatched(tester, db, quiz, list);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.widgetWithText(FilledButton, 'Replace try 2'), findsOneWidget); // the latest try is from today
    expect(find.widgetWithText(FilledButton, 'Save as try 3'), findsNothing);
    // more than one try: the dialog says so, with the card's wording (the design gives the dialog's copy for one try only)
    expect(find.textContaining('2 tries saved, the last '), findsOneWidget);
    expect(find.textContaining('Save this as try 3, or keep just those?'), findsOneWidget);
  });

  testWidgets('check screen: the date rule compares with the new sheet\'s own day, not now', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7]);
    await seedUnmatched(tester, db, quiz, list, daysAgo: 7); // the same paper, scanned the same day, matched later
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.widgetWithText(FilledButton, 'Replace'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save as retake'), findsNothing);
  });

  testWidgets('check screen: an error saving the rule is shown and nothing is saved', (tester) async {
    final db = _FailingDb();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7]);
    await seedUnmatched(tester, db, quiz, list);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    db.failing = true;
    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    expect(find.text("Couldn't do that. Try again."), findsOneWidget);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.where((s) => s.studentRowId == null), hasLength(1));
  });

  testWidgets('scanner card: an error saving the rule is shown and nothing is saved', (tester) async {
    final db = _FailingDb();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedTries(tester, db, quiz, list, [7]);
    await pumpScan(tester, db, quiz, list, 1);
    await scanOnce(tester);
    db.failing = true;
    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    expect(find.text("Couldn't do that. Try again."), findsOneWidget);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(1));
    expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget);
  });

  for (final label in ['Replace', 'Keep the first']) {
    testWidgets('check screen with 2 tries: ${label == 'Replace' ? 'Replace try 2 removes the latest try only' : "Don't save removes this sheet"}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await seedTries(tester, db, quiz, list, [14, 7]);
      final ids = (await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id).toList();
      await tester.runAsync(() => db.addSheet(
          quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '777777', ...answers}), flagsJson: '[]', resolvedJson: '{}'));
      await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
      await tester.tap(find.text('Reyes, Ana'));
      await settle(tester);
      expect(find.text("Don't save"), findsOneWidget); // 2 tries: the label names no "first"
      await tester.tap(find.text(label == 'Replace' ? 'Replace try 2' : "Don't save"));
      await settle(tester);
      final left = (await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id).toList();
      expect(left, hasLength(2));
      if (label == 'Replace') {
        expect(left.first, ids.first);
        expect(left, isNot(contains(ids.last)));
      } else {
        expect(left, ids);
      }
    });
  }

  /// A retake quiz of [quiz], for the same class, with one unmatched sheet on [target].
  Future<int> retakeQuizOf(WidgetTester tester, AppDb db, int quiz, int list) => tester.runAsync(() async {
        final id = await createQuiz(db, {
          'name': 'Math Quiz 3 retake', 'paper': 'a4', 'student_id_digits': 6,
          'sections': [{...abcd, 'count': 20}],
        }, retakeOf: quiz);
        await db.setQuizClasses(id, [list]);
        return id;
      }).then((v) => v!);

  Future<void> unmatchedOn(WidgetTester tester, AppDb db, int quiz, int list) => tester.runAsync(() => db.addSheet(
      quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '777777', ...answers}), flagsJson: '[]', resolvedJson: '{}'));

  testWidgets('check screen on the original: Replace never deletes the try on the retake quiz', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final again = await retakeQuizOf(tester, db, quiz, list);
    await seedTries(tester, db, quiz, list, [14]);
    await seedTries(tester, db, again, list, [7]);
    final first = (await tester.runAsync(() => db.sheetsFor(quiz)))!.single.id;
    final second = (await tester.runAsync(() => db.sheetsFor(again)))!.single.id;
    await unmatchedOn(tester, db, quiz, list);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.text('Replace try 1'), findsOneWidget); // the one on this quiz, not "try 2"
    await tester.tap(find.text('Replace try 1'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(again)))!.map((s) => s.id), [second]);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id), isNot(contains(first)));
  });

  testWidgets('check screen on a retake quiz: a student with a sheet only on the original gets no question', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final again = await retakeQuizOf(tester, db, quiz, list);
    await seedTries(tester, db, quiz, list, [7]);
    await unmatchedOn(tester, db, again, list);
    await pumpScreen(tester, db, CheckScreen(quizId: again, classListId: list));
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    final sheets = (await tester.runAsync(() => db.sheetsFor(again)))!;
    expect(sheets.single.studentRowId, isNotNull); // linked, and the original's sheet is untouched
    expect(await tester.runAsync(() => db.sheetsFor(quiz)), hasLength(1));
  });
}
