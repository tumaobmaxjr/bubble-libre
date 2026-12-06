import 'dart:convert';

import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart' hide byLastName;
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/mark_sheet.dart';
import 'package:bubblelibre/widgets/student_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Boards MarkStudent, MarkStudentClear, MarkCells and MarkCellsDark at 390 wide, to compare with the canvas.
/// Garcia misses Quiz 2, Lim is excused from it, Santos is exempt from it, and Quiz 3 is not scanned yet.
Future<(int, int, Quiz)> _seed(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
      final c = await db.addClassList('Grade 8 Malunggay');
      Future<int> student(String id, String name) => db.addStudent(classListId: c, studentId: id, name: name);
      final mia = await student('260103', 'Mia Garcia'), dan = await student('260115', 'Dan Lim'), carla = await student('260111', 'Carla Santos');
      final ana = await student('260104', 'Ana Reyes');
      Future<Quiz> quiz(String name, DateTime day) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 20}]}, quizDate: day);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, 75);
        await db.setQuizClasses(id, [c]);
        return (await db.getQuiz(id))!;
      }

      Future<void> sheet(Quiz q, int s, int right) => db.addSheet(
          quizId: q.id, classListId: c, studentRowId: s, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 20; i++) 'q$i': i <= right ? 'A' : 'B'}));
      final q1 = await quiz('Quiz 1', DateTime(2026, 9, 19)), q2 = await quiz('Math Quiz 2', DateTime(2026, 10, 24));
      await quiz('Quiz 3', DateTime(2026, 11, 4));
      await sheet(q1, mia, 16);
      await sheet(q1, dan, 12);
      await sheet(q1, carla, 17);
      await sheet(q1, ana, 18);
      await sheet(q2, ana, 15);
      await db.setMark(q2.id, dan, 'excused');
      await db.setMark(q2.id, carla, 'exempt');
      return (c, mia, q2);
    }))!;

ClassQuizSummary _sum({required int passed, required int below, required int scanned, required int total, int marked = 2}) =>
    ClassQuizSummary(total: total, marked: marked, scanned: scanned, toCheck: 0, counted: passed + below, passed: passed, unscored: 0);

void main() {
  setUpAll(loadBundledFont);

  for (final dark in [false, true]) {
    final suffix = dark ? '_dark' : '';
    final brightness = dark ? Brightness.dark : Brightness.light;

    testWidgets('MarkCells$suffix: the table, the cards, a summary row', (tester) async {
      final db = testDb(tester);
      final (c, _, _) = await _seed(tester, db);
      final data = (await tester.runAsync(() => loadDashboard(db, c)))!;
      final shown = byLastName(data.reports.where((r) => r.student.name != 'Ana Reyes'));
      final done = _sum(passed: 29, below: 8, scanned: 37, total: 38);
      final scanning = _sum(passed: 28, below: 8, scanned: 36, total: 38);
      Widget card(BuildContext context, String name, ClassQuizSummary s, Widget pill, {bool newer = false}) => Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(border: Border.all(color: context.palette.outline), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(spacing: 8, children: [Text(name, style: sheetText(15, weight: FontWeight.w800)), pill]),
              Padding(padding: const EdgeInsets.only(top: 10, bottom: 7), child: StackedBar(s, newerQuizExists: newer, height: 12, label: barLabel(name, s, newerQuizExists: newer))),
              BarLegend(s, newerQuizExists: newer),
            ]),
          );
      final controller = ScrollController();
      tester.view.physicalSize = const Size(390, 1000);
      await pumpScreen(tester, db, Scaffold(
        body: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 40),
          StudentColumns(data.quizzes, controller: ScrollController(), sort: defaultSort, onSort: (_) {}, scores: true),
          Builder(builder: (context) => Column(children: studentRows(context, shown: shown, numbers: {for (final (i, r) in shown.indexed) r.student.id: i + 3}, scores: true, controller: controller, filter: StudentFilter.all, searched: false, onOpen: (_) {}, onMark: (_, _) {}))),
          const SizedBox(height: 22),
          Builder(builder: (context) => card(context, 'Math Quiz 2', scanning, const ProgressPill(36, 38))),
          Builder(builder: (context) => card(context, 'Math Quiz 2', done, const DonePill(), newer: true)),
        ])),
      ), height: 1000, width: 390, brightness: brightness);
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/mark_cells$suffix.png'));
    });

    testWidgets('MarkCells$suffix: the Missing list with its Excused or exempt section', (tester) async {
      final db = testDb(tester);
      final (c, _, q2) = await _seed(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: q2.id, classListId: c), height: 844, width: 390, brightness: brightness);
      await tester.tap(find.text('Missing 1'));
      await settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/mark_results$suffix.png'));
    });

    testWidgets('MarkCells$suffix: the student summary of an excused student', (tester) async {
      final db = testDb(tester);
      final (c, _, _) = await _seed(tester, db);
      final dan = (await tester.runAsync(() async => (await db.allStudents()).firstWhere((s) => s.name == 'Dan Lim').id))!;
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: dan), height: 844, width: 390, brightness: brightness);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/mark_summary$suffix.png'));
      expect(c, isNotNull);
    });
  }

  for (final (clear, file, brightness) in [(false, 'mark_student', Brightness.light), (true, 'mark_student_clear', Brightness.light), (false, 'mark_student_dark', Brightness.dark)]) {
    testWidgets('$file: the mark sheet', (tester) async {
      final db = testDb(tester);
      final (c, _, q2) = await _seed(tester, db);
      final who = (await tester.runAsync(() async => (await db.allStudents()).firstWhere((s) => s.name == (clear ? 'Dan Lim' : 'Mia Garcia'))))!;
      await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(
        backgroundColor: const Color(0xFF8C8E8C),
        body: Center(child: TextButton(onPressed: () => showMarkSheet(context, db, quiz: q2, student: who, mark: clear ? 'excused' : null), child: const Text('open'))),
      )), height: 844, width: 390, brightness: brightness);
      await tester.tap(find.text('open'));
      await settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$file.png'));
      expect(c, isNotNull);
    });
  }
}
