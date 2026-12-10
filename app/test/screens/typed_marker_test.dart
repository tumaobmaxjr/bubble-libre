import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart' show DashTabs;
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:flutter/material.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'results_screen_test.dart' show seed;

/// Task 4 of typed scores: a typed result says Typed wherever a score shows, and counters keep counting scans.
void main() {
  setUpAll(loadBundledFont);

  late int quiz, list, ben;

  Future<AppDb> setUp(WidgetTester tester, {String? reason}) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', null, false)]);
    await tester.runAsync(() async {
      ben = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz').id;
      await db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ben, score: 15, reason: reason);
    });
    return db;
  }

  testWidgets('a Results row says typed and its reason; the counter still counts scans and adds the typed ones', (tester) async {
    final db = await setUp(tester, reason: 'oral');
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Typed'), findsOneWidget);
    expect(find.text('Oral or make-up'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Cruz, Ben.*15 of 20.*typed.*Oral or make-up')), findsOneWidget);
    expect(find.bySemanticsLabel('1 of 2 sheets scanned, 1 typed'), findsOneWidget);
    expect(find.text('1/2 · 1 typed'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the quiz screen strip says typed in words on screen, and the class row too', (tester) async {
    final db = await setUp(tester);
    await pumpScreen(tester, db, QuizScreen(quizId: quiz));
    expect(find.text('Scanned · 1 typed'), findsOneWidget);
    expect(find.text('1/2 · 1 typed'), findsOneWidget);
  });

  testWidgets('the dashboard Quizzes tab counter says typed', (tester) async {
    final db = await setUp(tester);
    await pumpScreen(tester, db, ClassListScreen(classListId: list));
    await tester.tap(find.descendant(of: find.byType(DashTabs), matching: find.text('Quizzes')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 2 scanned · 1 typed'), findsOneWidget);
  });

  testWidgets('the student report row says typed', (tester) async {
    final db = await setUp(tester);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ben));
    expect(find.text('Typed'), findsOneWidget);
  });

  testWidgets('the Students tab cell is marked typed for a screen reader', (tester) async {
    final db = await setUp(tester);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ClassListScreen(classListId: list));
    await tester.tap(find.text('Students'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Math Quiz 3, 15 of 20, typed')), findsOneWidget);
    handle.dispose();
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('golden: Results with a typed row$suffix', (tester) async {
      final db = await setUp(tester, reason: 'oral');
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), brightness: brightness);
      await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_typed$suffix.png'));
    });

    testWidgets('golden: Students tab with a typed cell$suffix', (tester) async {
      final db = await setUp(tester, reason: 'lost');
      await pumpScreen(tester, db, ClassListScreen(classListId: list), brightness: brightness);
      await tester.tap(find.text('Students'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(ClassListScreen), matchesGoldenFile('goldens/students_tab_typed$suffix.png'));
    });
  }
}
