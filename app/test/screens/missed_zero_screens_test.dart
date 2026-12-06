/// Board MissedZero: where a Missed 0 shows, and the notes that explain it.
library;

import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/report_test.dart' show joinsTomorrow;
import 'harness.dart';
import 'results_screen_test.dart' show rowNames;

const zeroNote = 'Missed counts as 0. Mark Excused if there was a good reason.';
const laterNote = 'Not scanned becomes Missed, and counts as 0, once the quiz is Done.';
const resultsLine = 'Missed counts as 0 in the average. Mark Excused if there was a good reason.';
const legend = ' Missed: counts as 0';

typedef Seeded = ({int cls, int ana, int mia, int dan, int q2, int q3});

/// Quiz 1: everyone. Math Quiz 2: Ana only, Dan excused, so Mia is Missed, and Done since Quiz 3 has sheets.
/// Math Quiz 3, the newest: Ana and Dan, Mia Missed and not Done yet.
Future<Seeded> seed(WidgetTester tester, AppDb db, {bool danMissesToo = false}) async => (await tester.runAsync(() async {
      final c = await db.addClassList('Grade 8 Malunggay');
      final mia = await db.addStudent(classListId: c, studentId: '260103', name: 'Mia Garcia');
      final dan = await db.addStudent(classListId: c, studentId: '260115', name: 'Dan Lim');
      final ana = await db.addStudent(classListId: c, studentId: '260104', name: 'Ana Reyes');
      Future<int> quiz(String name, DateTime day) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, quizDate: day);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, 75);
        await db.setQuizClasses(id, [c]);
        return id;
      }

      Future<void> sheet(int q, int s, int right) => db.addSheet(
          quizId: q, classListId: c, studentRowId: s, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 20; i++) 'q$i': i <= right ? 'A' : 'B'}));
      final q1 = await quiz('Quiz 1', DateTime(2026, 9, 19)), q2 = await quiz('Math Quiz 2', DateTime(2026, 10, 24));
      final q3 = await quiz('Math Quiz 3', DateTime(2026, 11, 4));
      await sheet(q1, mia, 16);
      await sheet(q1, dan, 12);
      await sheet(q1, ana, 18);
      await sheet(q2, ana, 18);
      if (!danMissesToo) await db.setMark(q2, dan, 'excused');
      await sheet(q3, ana, 15);
      await sheet(q3, dan, 14);
      return (cls: c, ana: ana, mia: mia, dan: dan, q2: q2, q3: q3);
    }))!;

Color? colorOf(WidgetTester tester, Finder f) => tester.widget<Text>(f).style!.color;

void main() {
  setUpAll(loadBundledFont);

  group('student summary', () {
    testWidgets('a Missed 0 shows 0/20 and "0% · Missed" in the missed colour; both notes, each for its own row', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.mia), height: 844);
      expect(find.text('0/20', findRichText: true), findsOneWidget);
      expect(colorOf(tester, find.text('0% · Missed')), Palette.light.missed);
      final outer = tester.widget<RichText>(find.text('0/20', findRichText: true)).text as TextSpan;
      final big = outer.children!.single as TextSpan; // inside the default style Text.rich adds
      expect(big.style!.color, Palette.light.missed);
      expect(find.text('Oct 24'), findsOneWidget); // the date alone, as a scored row
      expect(find.widgetWithText(StatusChip, 'Not scanned'), findsOneWidget); // Math Quiz 3, not Done yet
      expect(find.text('Missed'), findsNothing);
      expect(find.text('Nov 4 · no sheet scanned'), findsOneWidget);
      expect(find.text(zeroNote), findsOneWidget);
      expect(find.text(laterNote), findsOneWidget);
      expect(find.textContaining('A missed quiz has no score'), findsNothing);
      expect(find.text('40%'), findsOneWidget); // (80 + 0) / 2
      // not the text contrast guideline: it samples the 14px note's antialiased edges. Ink on soft is held in contrast_test.dart.
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('only a Missed 0: no "once Done" note', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await tester.runAsync(() => db.setMark(s.q3, s.mia, 'excused'));
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.mia), height: 844);
      expect(find.text(zeroNote), findsOneWidget);
      expect(find.text(laterNote), findsNothing);
    });

    testWidgets('only a Missed not Done yet: no zero note', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await tester.runAsync(() => db.setMark(s.q2, s.mia, 'excused'));
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.mia), height: 844);
      expect(find.text(zeroNote), findsNothing);
      expect(find.text(laterNote), findsOneWidget);
    });

    testWidgets('nothing Missed: neither note', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.ana), height: 844);
      expect(find.text(zeroNote), findsNothing);
      expect(find.text(laterNote), findsNothing);
    });
  });

  group('Students tab', () {
    final cell = find.byWidgetPredicate((w) => w is StudentCell && w.row.countsAsZero);

    for (final dark in [false, true]) {
      testWidgets('the cell: 0 over Missed, both in the missed colour${dark ? ', dark' : ''}', (tester) async {
        final db = testDb(tester);
        final s = await seed(tester, db);
        final p = dark ? Palette.dark : Palette.light;
        final handle = tester.ensureSemantics();
        await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
        await tester.tap(find.text('Show scores'));
        await settle(tester);
        expect(cell, findsOneWidget);
        final zero = find.descendant(of: cell, matching: find.text('0')), word = find.descendant(of: cell, matching: find.text('Missed'));
        expect((tester.widget<Text>(zero).style!.fontSize, tester.widget<Text>(zero).style!.fontWeight, colorOf(tester, zero)), (16, FontWeight.w800, p.missed));
        expect((tester.widget<Text>(word).style!.fontSize, colorOf(tester, word)), (11, p.missed));
        expect(tester.getTopLeft(zero).dy, lessThan(tester.getTopLeft(word).dy));
        expect(find.bySemanticsLabel(RegExp('Math Quiz 2, Missed, counts as 0')), findsOneWidget);
        expect(find.textContaining(legend, findRichText: true), findsOneWidget);
        expect(find.text(zeroNote), findsOneWidget);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/missed_students${dark ? '_dark' : ''}.png'));
        await tester.tap(cell);
        await settle(tester);
        expect(find.text('Mark excused'), findsOneWidget); // as Missed does
        handle.dispose();
      });
    }

    testWidgets('scores hidden: the cell stays Missed, with no 0 in the legend and no note', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844, width: 390);
      expect(find.descendant(of: cell, matching: find.text('0')), findsNothing);
      expect(find.descendant(of: cell, matching: find.text('Missed')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('counts as 0')), findsNothing);
      expect(find.textContaining(legend, findRichText: true), findsNothing);
      expect(find.text(zeroNote), findsNothing);
      handle.dispose();
    });

    testWidgets('no Missed 0: no legend entry and no note', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await tester.runAsync(() => db.setMark(s.q2, s.mia, 'exempt'));
      await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844, width: 390);
      await tester.tap(find.text('Show scores'));
      await settle(tester);
      expect(find.textContaining(legend, findRichText: true), findsNothing);
      expect(find.text(zeroNote), findsNothing);
    });

    testWidgets('2x text: the cell does not overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final s = await seed(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 3000, width: 390);
      await tester.tap(find.text('Show scores'));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Results', () {
    testWidgets('Done: the 0 is in the average and below pass, and the line says so', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q2, classListId: s.cls), height: 844, width: 390);
      expect(find.text('45%'), findsOneWidget); // (90 + 0) / 2
      expect(find.text('1/2', findRichText: true), findsNWidgets(2)); // 1 of 2 scanned, and 1 of 2 passed: the 0 is below pass
      expect(find.bySemanticsLabel(RegExp('out of 2 students: 1 below 50 percent')), findsOneWidget);
      expect(find.text(resultsLine), findsOneWidget);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/missed_results.png'));
      await tester.tap(find.textContaining('Missing '));
      await settle(tester);
      expect(find.widgetWithText(StatusChip, 'Missed'), findsOneWidget); // Mia: Done, so she counts as 0
      handle.dispose();
    });

    testWidgets('sorted by Score, a Missed sorts as 0; the excused stay last, both ways', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q2, classListId: s.cls), height: 1400, width: 390);
      const names = ['Garcia, Mia', 'Lim, Dan', 'Reyes, Ana'];
      await tester.tap(find.text('Score'));
      await settle(tester);
      expect(rowNames(tester, names), ['Garcia, Mia', 'Reyes, Ana', 'Lim, Dan']); // Mia 0, Ana 90, Dan excused
      await tester.tap(find.text('Score'));
      await settle(tester);
      expect(rowNames(tester, names), ['Reyes, Ana', 'Garcia, Mia', 'Lim, Dan']);
    });

    testWidgets('not Done: Missed is left out and there is no line', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q3, classListId: s.cls), height: 844, width: 390);
      expect(find.text('72%'), findsOneWidget); // (75 + 70) / 2, floored below the 75 mark
      expect(find.text('0/2', findRichText: true), findsNothing);
      expect(find.text(resultsLine), findsNothing);
      await tester.tap(find.textContaining('Missing '));
      await settle(tester);
      // not Done: Mia's sheet may still come, so she is Not scanned, never Missed
      expect(find.widgetWithText(StatusChip, 'Not scanned'), findsOneWidget);
      expect(find.widgetWithText(StatusChip, 'Missed'), findsNothing);
    });
  });

  group('dashboard quiz row', () {
    Future<void> open(WidgetTester tester, AppDb db, int cls, {Brightness brightness = Brightness.light}) async {
      await pumpScreen(tester, db, ClassListScreen(classListId: cls), height: 844, width: 390, brightness: brightness);
      await tester.tap(find.descendant(of: find.byType(DashTabs), matching: find.text('Quizzes')));
      await settle(tester);
    }

    testWidgets('1 missed counts as 0, and the 0 is below pass in "passed of"', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await open(tester, db, s.cls);
      expect(find.text('Class average 45% · 1 absent counts as 0', findRichText: true), findsOneWidget);
      // said with a comma, so no screen reader says "dot"
      expect(find.bySemanticsLabel(RegExp('Class average 45 percent, below the pass mark, 1 absent counts as 0')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Math Quiz 2: 1 passed, 0 below pass, 1 absent, counted as 0, 1 excused or exempt')), findsOneWidget);
      expect(find.text('1 of 2 passed', findRichText: true), findsNWidgets(2)); // Math Quiz 2 (90 and a 0) and Math Quiz 3
      expect(find.textContaining('absent count', findRichText: true), findsOneWidget); // only the Done quiz with one
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/missed_dashboard.png'));
    });

    testWidgets('2 missed count as 0', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db, danMissesToo: true);
      await open(tester, db, s.cls);
      expect(find.text('Class average 30% · 2 absent count as 0', findRichText: true), findsOneWidget);
      expect(find.text('1 of 3 passed', findRichText: true), findsWidgets);
    });
  });

  testWidgets('the card bar: a Done quiz says its absent count as 0, one not Done says not scanned', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    final data = (await tester.runAsync(() => loadDashboard(db, s.cls)))!;
    final done = data.quizzes.singleWhere((e) => e.quiz.id == s.q2), open = data.quizzes.singleWhere((e) => e.quiz.id == s.q3);
    expect(barLabel('Q', done.summary, newerQuizExists: done.newerExists), 'Q: 1 passed, 0 below pass, 1 absent, counted as 0, 1 excused or exempt');
    expect(barLabel('Q', open.summary, newerQuizExists: open.newerExists), 'Q: 1 passed, 1 below pass, 1 not scanned');
    for (final (e, words) in [(done, '1 absent: counts as 0'), (open, '1 not scanned')]) {
      await tester.pumpWidget(MaterialApp(theme: bubbleLibreTheme(Brightness.light), home: Scaffold(body: BarLegend(e.summary, newerQuizExists: e.newerExists))));
      expect(find.text(words, findRichText: true), findsOneWidget);
    }
  });

  testWidgets('a late joiner: not on the list on the summary, and not counted on Results', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    final late = (await tester.runAsync(() async {
      final id = await db.addStudent(classListId: s.cls, studentId: '260199', name: 'Zed Uy');
      await joinsTomorrow(db, id);
      return id;
    }))!;
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: late), height: 844);
    expect(find.text('Not on the list yet'), findsNWidgets(3));
    expect(find.textContaining('not scanned'), findsNothing);
    expect(find.text(zeroNote), findsNothing);
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q2, classListId: s.cls), height: 844, width: 390);
    expect(find.bySemanticsLabel('1 of 2 sheets scanned'), findsOneWidget);
    expect(find.text('45%'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Clear mark says what Missed will do', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.dan), height: 844);
    await tester.tap(find.text('Math Quiz 2'));
    await settle(tester);
    expect(find.text('Back to Missed: counts as 0 once the quiz is Done.'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('golden: the summary of a Missed 0${dark ? ', dark' : ''}', (tester) async {
      final db = testDb(tester);
      final s = await seed(tester, db);
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.mia), height: 844, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/missed_summary${dark ? '_dark' : ''}.png'));
    });
  }
}
