import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/type_answers_screen.dart';
import 'package:bubblelibre/widgets/tries_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'results_screen_test.dart' show seed;

/// The findings of the final review of typed scores.
void main() {
  setUpAll(loadBundledFont);

  late int quiz, list, ben;

  Future<AppDb> setUp(WidgetTester tester, {bool scores = true, String? reason = 'lost'}) async {
    final db = testDb(tester);
    if (scores) await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', null, false)]);
    await tester.runAsync(() async {
      ben = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz').id;
      await db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ben, score: 15, reason: reason);
    });
    return db;
  }

  testWidgets('the tries list marks a typed try as typed', (tester) async {
    final db = await setUp(tester);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(onPressed: () => showTriesSheet(context, quizId: quiz, studentRowId: ben), child: const Text('Open'))));
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.text('Typed'), findsOneWidget);
    expect(find.text('Lost sheet'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Try 1.*typed, Lost sheet', dotAll: true)), findsOneWidget);
    handle.dispose();
  });

  testWidgets('with scores hidden a typed row says Typed, not Scanned', (tester) async {
    final db = await setUp(tester, scores: false);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Typed'), findsOneWidget);
    expect(find.text('Scanned'), findsOneWidget); // Ana's row only
    expect(find.bySemanticsLabel(RegExp(r'Cruz, Ben.*Typed\. Lost sheet', dotAll: true)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Cruz, Ben.*Scanned', dotAll: true)), findsNothing);
    handle.dispose();
  });

  testWidgets('with scores hidden and no reason, a typed row reads Typed once, with no empty part', (tester) async {
    final db = await setUp(tester, scores: false, reason: null);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.bySemanticsLabel(RegExp(r'Cruz, Ben.*Typed\. Opens the sheet', dotAll: true)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'\. \.')), findsNothing);
    handle.dispose();
  });

  testWidgets('a typed score over the new total is checked from its row, not on the Check screen', (tester) async {
    final db = await setUp(tester);
    await tester.runAsync(() => db.setKey(quiz, jsonEncode({'template_id': quiz, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A', 'points': i <= 10 ? 1 : 0}}})));
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    await tester.tap(find.bySemanticsLabel(RegExp(r'^1 sheet to check', dotAll: true)).first);
    await settle(tester);
    expect(find.byType(CheckScreen), findsNothing);
    expect(find.text('Nothing left to check'), findsNothing);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    await tester.ensureVisible(find.text('Cruz, Ben'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cruz, Ben'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    expect(find.text('Change score'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Change score keeps 17.25 when only the reason changes', (tester) async {
    final db = testDb(tester);
    final q = await seedQuiz(tester, db, 'Partial', [{...abcd, 'count': 1}], key: {'questions': {'q1': {'answer': 'A', 'points': 20, 'scoring': 'partial'}}});
    late int id;
    await tester.runAsync(() async {
      final l = await db.addClassList('P');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana Reyes');
      id = await db.addTypedSheet(quizId: q, classListId: l, studentRowId: s, score: 17.25);
    });
    await pumpScreen(tester, db, StudentSheetScreen(quizId: q, sheetId: id), height: 3000);
    await tester.tap(find.text('Change score'));
    await settle(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '17.25');
    await tester.tap(find.text('Oral or make-up'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    final row = (await tester.runAsync(() => db.sheetsFor(q)))!.single;
    expect((row.typedScore, row.typedReason), (17.25, 'oral'));
  });

  testWidgets('the match page says a typed-only student has a typed result', (tester) async {
    final db = await setUp(tester);
    final scan = await tester.runAsync(() async {
      final l = (await db.studentsIn(list));
      return await db.addSheet(quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '999', for (var q = 1; q <= 20; q++) 'q$q': 'A'}), flagsJson: '[]', resolvedJson: '{}').then((v) => (v, l.length));
    });
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list, onlySheetId: scan!.$1), height: 1200);
    expect(find.textContaining('has a typed result'), findsOneWidget);
    expect(find.textContaining('already scanned'), findsOneWidget); // Ana
  });

  testWidgets('a retake quiz strip counts scans only, typed once', (tester) async {
    final db = await setUp(tester);
    final again = (await tester.runAsync(() async {
      final id = await createQuiz(db, {'name': 'Retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, retakeOf: quiz);
      await db.setQuizClasses(id, [list]);
      final ana = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ana Reyes').id;
      await db.addSheet(quizId: id, classListId: list, studentRowId: ana, responsesJson: jsonEncode({for (var q = 1; q <= 20; q++) 'q$q': 'A'}), flagsJson: '[]', resolvedJson: '{}');
      await db.addTypedSheet(quizId: id, classListId: list, studentRowId: ben, score: 12);
      return id;
    }))!;
    await pumpScreen(tester, db, QuizScreen(quizId: again));
    expect(find.text('1'), findsWidgets);
    expect(find.textContaining('· 1 typed'), findsWidgets);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('deleting a typed result says the other tries stay', (tester) async {
    final db = await setUp(tester);
    final id = (await tester.runAsync(() async {
      final r = await db.typedResultFor(quiz, ben);
      final retake = await createQuiz(db, {'name': 'Retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, retakeOf: quiz);
      await db.addSheet(quizId: retake, classListId: list, studentRowId: ben, responsesJson: jsonEncode({for (var q = 1; q <= 20; q++) 'q$q': 'A'}), flagsJson: '[]', resolvedJson: '{}');
      return r!.id;
    }))!;
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id), height: 3000);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.textContaining('The other try stays'), findsOneWidget);
    expect(find.textContaining('Not scanned or Missed'), findsNothing);
  });

  testWidgets('a typed result is not a scan: first step, latest sheet, last scanned class', (tester) async {
    final db = testDb(tester);
    final q = await seedQuiz(tester, db, 'Q', [{...abcd, 'count': 2}], key: {'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'A'}}});
    await tester.runAsync(() async {
      final a = await db.addClassList('A'), b = await db.addClassList('B');
      final sa = await db.addStudent(classListId: a, studentId: '1', name: 'Ana Reyes');
      final sb = await db.addStudent(classListId: b, studentId: '2', name: 'Ben Cruz');
      await db.addTypedSheet(quizId: q, classListId: a, studentRowId: sa, score: 1);
      expect((await db.firstSteps()).sheet, isFalse);
      expect(await db.lastScannedClass(), isNull);
      await db.addSheet(quizId: q, classListId: b, studentRowId: sb, responsesJson: '{"q1":"A"}', flagsJson: '[]', resolvedJson: '{}');
      await db.addTypedSheet(quizId: q, classListId: a, studentRowId: sa, score: 2);
      expect((await db.firstSteps()).sheet, isTrue);
      expect(await db.lastScannedClass(), b);
      final views = [for (final r in await db.sheetsFor(q)) SheetView(r, null, keyOf((await db.getQuiz(q))!))];
      expect(latestSheet(views)!.classListId, b);
      expect(latestSheet([views.firstWhere((v) => v.typed)]), isNull);
    });
  });

  testWidgets('the class picker adds the typed count', (tester) async {
    final db = await setUp(tester);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz));
    expect(find.textContaining('1 scanned · 1 typed'), findsOneWidget);
  });

  testWidgets('Type answers: no doubled labels, and a partly placed ranking asks before saving blank', (tester) async {
    final db = testDb(tester);
    final q = await seedQuiz(tester, db, 'Rank', [{...abcd, 'count': 1}, {'type': 'ranking', 'items': ['Math', 'Reading']}]);
    late Student st;
    await tester.runAsync(() async {
      final l = await db.addClassList('P');
      await db.addStudent(classListId: l, studentId: '1', name: 'Ana Reyes');
      st = (await db.allStudents()).first;
    });
    final quizRow = (await tester.runAsync(() => db.getQuiz(q)))!;
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, TypeAnswersScreen(quiz: quizRow, student: st), height: 3000);
    expect(find.bySemanticsLabel('Question Q1'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Question Q1.*Question Q1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rank-q2-Math-1')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text("Q2 isn't fully ranked; it will be saved blank. Save anyway?"), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(q)))!, isEmpty);
    await tester.tap(find.text('Save'));
    await settle(tester);
    await tester.tap(find.text('Save anyway'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(q)))!.single.typed, isTrue);
    handle.dispose();
  });
}
