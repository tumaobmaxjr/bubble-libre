/// Spec §6 status colours on every surface, and the owner's decision of 2026-12-05: "Not scanned" until a quiz is Done.
library;

import 'dart:convert';

import 'package:bubblelibre/data/class_dashboard.dart' show ClassQuizSummary;
import 'package:bubblelibre/data/gradebook.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:bubblelibre/widgets/student_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/report_test.dart' show joinsTomorrow;
import 'harness.dart';
import 'missed_zero_screens_test.dart' show seed;
import 'results_screen_test.dart' as results show seed;

const _p = Palette.light;
const _laterNote = 'Not scanned becomes Missed, and counts as 0, once the quiz is Done.';

Color? _color(WidgetTester tester, Finder f) => tester.widget<Text>(f).style!.color;

/// The cell of [quiz] in the row of the student at [row] (by last name: Mia, Dan, Ana is Garcia, Lim, Reyes).
Finder _cell(int quiz, int result) => find.byWidgetPredicate((w) => w is StudentCell && w.row.quiz.id == quiz && w.row.result.index == result);
Finder _in(Finder cell, String text) => find.descendant(of: cell, matching: find.text(text));

Future<void> _showScores(WidgetTester tester) async {
  await tester.tap(find.text('Show scores'));
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('a student with no sheet is Not scanned until Done and Missed after; the numbers stay', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    await tester.runAsync(() async {
      final r = await studentReport(db, s.mia);
      String label(int quiz) => r.resultLabel(r.rows.singleWhere((x) => x.quiz.id == quiz));
      expect((label(s.q2), label(s.q3)), ('Missed', 'Not scanned'));
      expect((r.taken, r.assigned, r.average), (1, 3, 40)); // the pending quiz still counts in "of M", the Done one in the average
      final cells = (await classGradebook(db, s.cls)).rows.singleWhere((x) => x.last == 'Garcia').cells;
      expect([cells[1].kind, cells[2].kind], [GradeKind.missedZero, GradeKind.notScanned]);
    });
  });

  test('a quiz nobody has scanned reads Not scanned too', () => expect(ReportResult.notScanned.label, 'Not scanned'));

  testWidgets('the summary: each row says its status in its colour', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.mia), height: 1000);
    expect(_color(tester, find.text('80% · Passed')), _p.passed);
    expect(_color(tester, find.text('0% · Missed')), _p.missed);
    expect(find.widgetWithText(StatusChip, 'Not scanned'), findsOneWidget); // Math Quiz 3, not Done
    expect(find.text('Missed'), findsNothing);
    expect(find.text(_laterNote), findsOneWidget);
    final zero = tester.widget<RichText>(find.text('0/20', findRichText: true)).text as TextSpan;
    expect((zero.children!.single as TextSpan).style!.color, _p.missed);
  });

  testWidgets('the summary: below is red; Excused and Not on the list yet are chips', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.dan), height: 1000);
    expect(_color(tester, find.text('70% · Below pass')), _p.red);
    expect(find.widgetWithText(StatusChip, 'Excused'), findsOneWidget);
    final late = (await tester.runAsync(() async {
      final id = await db.addStudent(classListId: s.cls, studentId: '260199', name: 'Zed Yu');
      await joinsTomorrow(db, id);
      return id;
    }))!;
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: late), height: 1000);
    expect(find.widgetWithText(StatusChip, 'Not on the list yet'), findsNWidgets(3));
  });

  testWidgets('Students cells and legend: words in their colours', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    final handle = tester.ensureSemantics();
    await tester.runAsync(() => db.setMark(s.q3, s.mia, 'exempt'));
    await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 900, width: 390);
    await _showScores(tester);
    final zero = _cell(s.q2, ReportResult.missed.index);
    expect(_color(tester, _in(zero, '0')), _p.missed);
    expect(_color(tester, _in(zero, 'Missed')), _p.missed);
    expect(_color(tester, _in(_cell(s.q2, ReportResult.excused.index), 'Excused')), _p.excused);
    expect(_color(tester, _in(_cell(s.q3, ReportResult.exempt.index), 'Exempt')), _p.muted);
    expect(find.textContaining('Not scanned'), findsNothing); // nobody is waiting
    expect(_color(tester, find.text('Missed: no sheet')), _p.missed);
    expect(_color(tester, find.text('Excused').last), _p.excused);
    expect(find.widgetWithText(StatusChip, 'To check'), findsNothing); // nothing to check here
    handle.dispose();
  });

  testWidgets('Students cells and legend before Done: Not scanned, never Missed', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    final handle = tester.ensureSemantics();
    await tester.runAsync(() => db.setMark(s.q2, s.mia, 'excused'));
    await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 900, width: 390);
    final pending = _cell(s.q3, ReportResult.missed.index);
    expect(_color(tester, _in(pending, 'Not\nscanned')), _p.muted);
    expect(find.textContaining('Missed'), findsNothing);
    expect(find.text('Not scanned: no sheet yet'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Math Quiz 3, not scanned')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('scores hidden: a cell with a sheet is an ink check, passed or below', (tester) async {
    final db = testDb(tester);
    final s = await seed(tester, db);
    await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 900, width: 390);
    for (final result in [ReportResult.passed, ReportResult.below]) {
      final cell = _cell(s.q3, result.index);
      expect(cell, findsOneWidget, reason: result.name);
      expect(tester.widget<BoardIcon>(find.descendant(of: cell, matching: find.byType(BoardIcon))).color, _p.ink);
      expect(find.descendant(of: cell, matching: find.byType(Text)), findsNothing);
    }
  });

  testWidgets('Students legend: a status is named only while the table shows it', (tester) async {
    final db = testDb(tester);
    final cls = (await tester.runAsync(() => db.addClassList('Grade 8')))!;
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: {
      'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'A'}}
    });
    final ana = (await tester.runAsync(() async {
      await db.setQuizClasses(quiz, [cls]);
      return db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
    }))!;
    Finder legend(Finder f) => find.descendant(of: find.byType(StudentLegend), matching: f);
    final toCheck = legend(find.widgetWithText(StatusChip, 'To check'));
    final scanned = legend(find.text('scanned'));
    final red = legend(find.textContaining(': below pass', findRichText: true));

    // no sheet at all: nothing to check, nothing scanned, nothing below
    await pumpScreen(tester, db, ClassListScreen(classListId: cls), height: 900, width: 390);
    expect([toCheck.evaluate().length, scanned.evaluate().length], [0, 0]);
    await _showScores(tester);
    expect(red, findsNothing);

    // a passing sheet: scanned, still nothing to check or below
    await tester.runAsync(() => db.addSheet(quizId: quiz, classListId: cls, studentRowId: ana,
        responsesJson: '{"student_id":"1","q1":"A","q2":"A"}', flagsJson: '[]', resolvedJson: '{}'));
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, db, ClassListScreen(classListId: cls), height: 900, width: 390);
    expect(scanned, findsOneWidget);
    expect(toCheck, findsNothing);
    await _showScores(tester);
    expect(red, findsNothing);
  });

  testWidgets('Students tab empty filters say what Results says', (tester) async {
    final db = testDb(tester);
    final cls = (await tester.runAsync(() => db.addClassList('Grade 8')))!;
    await tester.runAsync(() => db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes'));
    await pumpScreen(tester, db, ClassListScreen(classListId: cls), height: 900, width: 390);
    for (final (segment, words) in [('To check', 'Nothing to check.'), ('Missing', 'Everyone is scanned.')]) {
      await tester.tap(find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining(segment)));
      await settle(tester);
      expect(find.text(words), findsOneWidget);
    }
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('No student matches.'), findsOneWidget);
  });

  testWidgets('the bar: passed is green, an absent who counts as 0 has an orange segment and legend', (tester) async {
    const done = ClassQuizSummary(total: 7, scanned: 6, toCheck: 0, counted: 6, passed: 4, unscored: 0);
    await pumpScreen(tester, testDb(tester), const Scaffold(body: Column(children: [
      StackedBar(done, newerQuizExists: true, height: 10, label: 'bar'), BarLegend(done, newerQuizExists: true),
    ])));
    final segments = tester.widgetList<ColoredBox>(find.descendant(of: find.byType(StackedBar), matching: find.byType(ColoredBox))).map((b) => b.color);
    expect(segments, [_p.passed, _p.red, _p.missed]);
    final swatches = tester
        .widgetList<Container>(find.descendant(of: find.byType(BarLegend), matching: find.byType(Container)))
        .map((c) => (c.decoration! as BoxDecoration).color);
    expect(swatches, [_p.passed, _p.red, _p.missed]);
    expect(find.textContaining('1 absent: counts as 0', findRichText: true), findsOneWidget);
  });

  testWidgets('the bar before Done: no orange, the rest is not scanned', (tester) async {
    const open = ClassQuizSummary(total: 7, scanned: 6, toCheck: 0, counted: 6, passed: 4, unscored: 0);
    await pumpScreen(tester, testDb(tester), const Scaffold(body: Column(children: [
      StackedBar(open, newerQuizExists: false, height: 10, label: 'bar'), BarLegend(open, newerQuizExists: false),
    ])));
    final segments = tester.widgetList<ColoredBox>(find.descendant(of: find.byType(StackedBar), matching: find.byType(ColoredBox))).map((b) => b.color);
    expect(segments, [_p.passed, _p.red, _p.hairline]);
    expect(find.textContaining('1 not scanned', findRichText: true), findsOneWidget);
  });

  testWidgets('Done pills are the green Done chip, and a quiz with no sheets is a Not started chip', (tester) async {
    await pumpScreen(tester, testDb(tester), const Scaffold(body: DonePill()));
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, Status.done);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('Results: a sheet with no student is not a student; To check counts rows', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final (quiz, list) = await results.seed(tester, db, [('004217', 'Ana Reyes', 18, true), ('004218', 'Ben Cruz', null, false)]);
    await tester.runAsync(() async {
      final ana = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ana Reyes');
      final flag = jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]);
      for (final id in [ana.id, null]) {
        await db.addSheet(quizId: quiz, classListId: list, studentRowId: id, resolvedJson: '{}', flagsJson: flag, responsesJson: jsonEncode({'student_id': '999999', 'q1': 'A'}));
      }
    });
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 1400);
    expect(find.bySemanticsLabel('Show all students, 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Show only sheets to check, 2'), findsOneWidget); // Ana once, and the unmatched sheet's row
    expect(find.bySemanticsLabel('3 sheets to check'), findsOneWidget); // sheets, as Home counts them
    expect(find.text('Sheets with no student · 1'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining('To check')));
    await settle(tester);
    expect(find.text('1 of 2 students'), findsOneWidget);
    expect(find.text('Sheets with no student · 1'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining('Missing')));
    await settle(tester);
    expect(find.textContaining('Sheets with no student'), findsNothing);
    handle.dispose();
  });
}
