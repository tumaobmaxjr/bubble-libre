import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/class_dashboard/summary_card.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'class_dashboard_test.dart' show seedDashboard;
import 'harness.dart';

/// A database whose setMark throws.
class _MarkFailsDb extends AppDb {
  _MarkFailsDb() : super(NativeDatabase.memory());
  @override
  Future<bool> setMark(int quizId, int studentRowId, String? mark) => Future.error(StateError('disk'));
}

Future<int> _quizId(WidgetTester tester, AppDb db, String name) async =>
    (await tester.runAsync(() async => (await db.allQuizzes()).firstWhere((q) => q.name == name).id))!;

Future<int> _student(WidgetTester tester, AppDb db, String name) async =>
    (await tester.runAsync(() async => (await db.allStudents()).firstWhere((s) => s.name == name).id))!;

/// Dan Tan missed Quiz 2, in the class dashboard's seed. His cell on the Students tab: rows are Cruz, Lim, Reyes, Tan; 4 quizzes each.
Finder _danQuiz2(WidgetTester tester) => find.byType(StudentCell).at(3 * 4 + 1);

Future<void> _tapMark(WidgetTester tester, String row) async {
  await tester.tap(find.text(row));
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  group('the mark sheet refuses what the database refuses', () {
    Future<void> openMark(WidgetTester tester, AppDb db) async {
      final c = await seedDashboard(tester, db);
      final q2 = await _quizId(tester, db, 'Quiz 2');
      await pumpScreen(tester, db, ResultsScreen(quizId: q2, classListId: c), height: 844);
      await tester.tap(find.text('Missing 1'));
      await settle(tester);
      await tester.tap(find.byTooltip('Mark Tan, Dan excused or exempt'));
      await settle(tester);
    }

    testWidgets('only try on a retake quiz: the original does not list them as Missing, so there is no mark to offer', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      final q2 = await _quizId(tester, db, 'Quiz 2'), dan = await _student(tester, db, 'Dan Tan');
      await tester.runAsync(() async {
        final retake = await createQuiz(db, {'name': 'Quiz 2 retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]});
        await (db.update(db.quizzes)..where((q) => q.id.equals(retake))).write(QuizzesCompanion(retakeOf: Value(q2)));
        await db.addSheet(quizId: retake, classListId: c, studentRowId: dan, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      });
      await pumpScreen(tester, db, ResultsScreen(quizId: q2, classListId: c), height: 844);
      await tester.tap(find.text('Missing 0'));
      await settle(tester);
      expect(find.byTooltip('Mark Tan, Dan excused or exempt'), findsNothing);
      expect(await tester.runAsync(() => db.marksFor(q2)), isEmpty);
    });

    testWidgets('an error says "Couldn\'t do that. Try again." where it can be seen', (tester) async {
      final db = _MarkFailsDb();
      addTearDown(() => tester.runAsync(db.close));
      await openMark(tester, db);
      await _tapMark(tester, 'Mark excused');
      expect(find.text("Couldn't do that. Try again."), findsOneWidget);
      expect(find.text('No sheet scanned'), findsNothing);
    });
  });

  testWidgets('a summary row that opens the mark sheet says so to a screen reader', (tester) async {
    final db = testDb(tester);
    await seedDashboard(tester, db);
    final dan = await _student(tester, db, 'Dan Tan');
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: dan), height: 844);
    final handle = tester.ensureSemantics();
    expect(tester.getSemantics(find.text('Quiz 2').first), isSemantics(onTapHint: 'Mark excused or exempt'));
    handle.dispose();
  });

  testWidgets('the legend says "absent" once the quiz is Done, "not scanned" before', (tester) async {
    const s = ClassQuizSummary(total: 3, scanned: 2, toCheck: 0, counted: 2, passed: 1, unscored: 0);
    for (final (newer, words) in [(true, '1 absent'), (false, '1 not scanned')]) {
      await pumpScreen(tester, testDb(tester), Scaffold(body: BarLegend(s, newerQuizExists: newer)));
      expect(find.textContaining(words, findRichText: true), findsOneWidget);
    }
  });

  test('the bar says how many are excused or exempt to a screen reader', () {
    const s = ClassQuizSummary(total: 3, scanned: 1, toCheck: 0, counted: 1, passed: 1, unscored: 0, marked: 2);
    expect(barLabel('Quiz', s, newerQuizExists: false), 'Quiz: 1 passed, 0 below pass, 2 not scanned yet, 2 excused or exempt');
  });

  group('Students tab', () {
    testWidgets('a Missed cell opens the mark sheet; Mark excused turns it into the Excused pill and the card counts it', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844);
      await tester.tap(_danQuiz2(tester));
      await settle(tester);
      expect(find.text('QUIZ 2 · SEP 2'), findsOneWidget);
      expect(find.text('Tan, Dan'), findsNWidgets(2)); // the row behind, and the sheet's title
      expect(find.text('No sheet scanned'), findsOneWidget);
      expect(find.text('Missed it for a good reason. May still hand in a make-up.'), findsOneWidget);
      expect(find.text("Doesn't have to take this quiz."), findsOneWidget);
      expect(find.textContaining('Excused and exempt students are not missing or absent'), findsOneWidget);
      await _tapMark(tester, 'Mark excused');
      expect(find.text('No sheet scanned'), findsNothing); // the sheet closed
      expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Excused')), findsOneWidget);
      final q2 = await _quizId(tester, db, 'Quiz 2'), dan = await _student(tester, db, 'Dan Tan');
      expect(await tester.runAsync(() => db.marksFor(q2)), {dan: 'excused'});
    });

    testWidgets('an Excused cell opens Clear mark and Mark exempt instead; clearing brings Missed back', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      final q2 = await _quizId(tester, db, 'Quiz 2'), dan = await _student(tester, db, 'Dan Tan');
      await tester.runAsync(() => db.setMark(q2, dan, 'excused'));
      await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844);
      expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Excused')), findsOneWidget);
      await tester.tap(_danQuiz2(tester));
      await settle(tester);
      expect(find.text('Back to Missed: counts as 0 once the quiz is Done.'), findsOneWidget);
      expect(find.text('Mark exempt instead'), findsOneWidget);
      await _tapMark(tester, 'Mark exempt instead');
      expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Exempt')), findsOneWidget);
      await tester.tap(_danQuiz2(tester));
      await settle(tester);
      expect(find.text('Mark excused instead'), findsOneWidget);
      await _tapMark(tester, 'Clear mark');
      expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Missed')), findsOneWidget);
    });

    testWidgets('the card leaves a marked student out of the count and says how many are excused or exempt', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844, width: 480); // Quiz 4's column in view
      expect(find.descendant(of: find.byType(ProgressPill), matching: find.text('1/4')), findsOneWidget); // Quiz 4: Ana only
      await tester.tap(find.byType(StudentCell).at(3)); // Cruz, Ben: Quiz 4 has no sheet of his
      await settle(tester);
      await _tapMark(tester, 'Mark exempt');
      final card = find.byType(ClassSummaryCard);
      expect(find.descendant(of: card, matching: find.text('1/3')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.textContaining('2 not scanned', findRichText: true)), findsOneWidget);
      expect(find.descendant(of: card, matching: find.textContaining('1 excused or exempt', findRichText: true)), findsOneWidget);
    });

    testWidgets('a score cell and the rest of the row open the summary, not the mark sheet', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844);
      await tester.tap(find.byType(StudentCell).at(3 * 4)); // Dan's Quiz 1: a sheet
      await settle(tester);
      expect(find.byType(StudentReportScreen), findsOneWidget);
      expect(find.text('No sheet scanned'), findsNothing);
    });

    testWidgets('a markable cell is a 48 tap target', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844);
      final size = tester.getSize(_danQuiz2(tester));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });

  group('Results, Missing list', () {
    Future<(int, int)> pumpMissing(WidgetTester tester, AppDb db, {String quizName = 'Quiz 2'}) async {
      final c = await seedDashboard(tester, db);
      final q = await _quizId(tester, db, quizName);
      await pumpScreen(tester, db, ResultsScreen(quizId: q, classListId: c), height: 844);
      await tester.tap(find.text('Missing 1'));
      await settle(tester);
      return (c, q);
    }

    testWidgets('a 48 by 48 button marks a missing student, who moves to Excused or exempt and leaves the counts', (tester) async {
      final db = testDb(tester);
      await pumpMissing(tester, db);
      expect(find.text('3/4'), findsOneWidget);
      final more = find.byTooltip('Mark Tan, Dan excused or exempt');
      expect(tester.getSize(more), const Size(48, 48));
      await tester.tap(more);
      await settle(tester);
      await _tapMark(tester, 'Mark excused');
      expect(find.text('Missing 0'), findsOneWidget);
      expect(find.text('3/3'), findsOneWidget);
      expect(find.text('Excused or exempt · 1'), findsOneWidget);
      expect(find.text('Excused'), findsOneWidget); // Dan's pill
      expect(find.text('Everyone is scanned.'), findsNothing); // the marked ones still list
      // a marked row opens the summary; its button clears the mark
      await tester.tap(find.byTooltip('Mark Tan, Dan excused or exempt'));
      await settle(tester);
      await _tapMark(tester, 'Clear mark');
      expect(find.text('Missing 1'), findsOneWidget);
      expect(find.textContaining('Excused or exempt'), findsNothing);
    });

    testWidgets('a row still opens the summary', (tester) async {
      final db = testDb(tester);
      await pumpMissing(tester, db);
      await tester.tap(find.text('Tan, Dan'));
      await settle(tester);
      expect(find.byType(StudentReportScreen), findsOneWidget);
    });

    testWidgets('on a retake quiz, Mark excused marks on the original, and the retake Results read the original\'s marks', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      final q2 = await _quizId(tester, db, 'Quiz 2');
      final retake = (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Quiz 2 retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]});
        await db.setQuizClasses(id, [c]);
        await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(retakeOf: Value(q2)));
        return id;
      }))!;
      await pumpScreen(tester, db, ResultsScreen(quizId: retake, classListId: c), height: 844);
      await tester.tap(find.textContaining('Missing '));
      await settle(tester);
      await tester.tap(find.byTooltip('Mark Tan, Dan excused or exempt'));
      await settle(tester);
      await _tapMark(tester, 'Mark excused');
      await settle(tester);
      expect(await tester.runAsync(() => db.marksFor(q2)), {await _student(tester, db, 'Dan Tan'): 'excused'});
      expect(await tester.runAsync(() => db.marksFor(retake)), isEmpty);
      expect(find.text('Excused or exempt · 1'), findsOneWidget);
      expect(find.textContaining('Missing '), findsOneWidget);
      expect(find.byTooltip('Mark Tan, Dan excused or exempt'), findsOneWidget); // now in the Excused or exempt section, still markable
    });
  });

  group('Student summary', () {
    testWidgets('a Missed row opens the mark sheet; marked, it reads Excused and Quizzes taken leaves it out', (tester) async {
      final db = testDb(tester);
      await seedDashboard(tester, db);
      final dan = await _student(tester, db, 'Dan Tan');
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: dan), height: 844);
      final before = (await tester.runAsync(() => studentReport(db, dan)))!;
      expect(find.text('${before.taken} of ${before.assigned}'), findsOneWidget);
      await tester.tap(find.text('Quiz 2'));
      await settle(tester);
      expect(find.text('No sheet scanned'), findsOneWidget);
      await _tapMark(tester, 'Mark exempt');
      expect(find.text('Exempt'), findsOneWidget);
      expect(find.text('${before.taken} of ${before.assigned - 1}'), findsOneWidget);
      final missed = before.rows.where((r) => r.result == ReportResult.missed && !r.countsAsZero).length; // a Missed 0 reads "0% · Missed"
      expect(find.text('Missed'), findsNWidgets(missed - 1)); // only Quiz 2 was marked
      // clearing from the same row
      await tester.tap(find.text('Quiz 2'));
      await settle(tester);
      await _tapMark(tester, 'Clear mark');
      expect(find.text('Exempt'), findsNothing);
      expect(find.text('Missed'), findsNWidgets(missed));
      expect(find.text('${before.taken} of ${before.assigned}'), findsOneWidget);
    });

    testWidgets('a row with a sheet opens the sheet, never the mark sheet', (tester) async {
      final db = testDb(tester);
      await seedDashboard(tester, db);
      final dan = await _student(tester, db, 'Dan Tan');
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: dan), height: 844);
      await tester.tap(find.text('Quiz 1'));
      await settle(tester);
      expect(find.text('No sheet scanned'), findsNothing);
      expect(find.text('Mark excused'), findsNothing);
    });
  });

  // Review Focus 4
  testWidgets('Excused, then a make-up sheet shows the score, then the sheet deleted brings the mark back', (tester) async {
    final db = testDb(tester);
    final c = await seedDashboard(tester, db);
    final q2 = await _quizId(tester, db, 'Quiz 2'), dan = await _student(tester, db, 'Dan Tan');
    await tester.runAsync(() => db.setMark(q2, dan, 'excused'));
    await pumpScreen(tester, db, ClassListScreen(classListId: c), height: 844);
    await tester.tap(find.text('Show scores'));
    await settle(tester);
    expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Excused')), findsOneWidget);

    final sheet = (await tester.runAsync(() => db.addSheet(
        quizId: q2, classListId: c, studentRowId: dan, flagsJson: '[]', resolvedJson: '{}',
        responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': i <= 8 ? 'A' : 'B'}))))!;
    await settle(tester);
    expect(find.descendant(of: _danQuiz2(tester), matching: find.text('8')), findsOneWidget);
    expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Excused')), findsNothing);
    // the mark is kept, and a score cell opens the summary, not the mark sheet
    expect(await tester.runAsync(() => db.marksFor(q2)), {dan: 'excused'});
    await tester.tap(_danQuiz2(tester));
    await settle(tester);
    expect(find.byType(StudentReportScreen), findsOneWidget);
    expect(find.text('No sheet scanned'), findsNothing);
    await tester.pageBack();
    await settle(tester);

    await tester.runAsync(() => db.deleteSheet(sheet));
    await settle(tester);
    expect(find.descendant(of: _danQuiz2(tester), matching: find.text('Excused')), findsOneWidget);
  });
}
