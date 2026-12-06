import 'dart:convert';

import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart' hide byLastName;
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/widgets/tries_sheet.dart';
import 'package:drift/drift.dart' show Value;
import 'package:bubblelibre/widgets/student_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Boards TriesMark and TriesList at 390 wide. Math Quiz 3 has a retake quiz of 25 questions; rule Highest.
/// Cruz: 3 tries on Quiz 3. Lim: 2, the counted one on the retake (84%). Reyes: 2, then 4 with [four]. Tan: 2, one waiting to be checked.
class _Seed {
  _Seed(this.cls, this.q3, this.retake, this.ids);
  final int cls, q3, retake;
  final Map<String, int> ids;
}

Future<_Seed> _seed(WidgetTester tester, AppDb db, {bool four = false}) async => (await tester.runAsync(() async {
      await db.setPref('show_scores_in_lists', 'true');
      final c = await db.addClassList('Grade 8 Malunggay');
      Future<int> student(String id, String name) => db.addStudent(classListId: c, studentId: id, name: name);
      final ids = {
        'cruz': await student('260107', 'Ben Cruz'),
        'lim': await student('260115', 'Dan Lim'),
        'reyes': await student('260104', 'Ana Reyes'),
        'tan': await student('260119', 'Ella Tan'),
      };
      Future<int> quiz(String name, DateTime day, {int count = 20, int? of}) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': count}]}, quizDate: day);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= count; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, 75);
        await db.setQuizClasses(id, [c]);
        if (of != null) await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(retakeOf: Value(of)));
        return id;
      }

      Future<void> sheet(int q, int s, int right, DateTime at, {int count = 20, bool flagged = false}) async {
        final id = await db.addSheet(
            quizId: q, classListId: c, studentRowId: s, resolvedJson: '{}',
            flagsJson: flagged ? jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]) : '[]',
            responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= count; i++) 'q$i': i <= right ? 'A' : 'B'}));
        await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?', [at.millisecondsSinceEpoch ~/ 1000, id]);
      }

      final q1 = await quiz('Math Quiz 1', DateTime(2026, 9, 19)), q2 = await quiz('Math Quiz 2', DateTime(2026, 10, 24));
      final q3 = await quiz('Math Quiz 3', DateTime(2026, 11, 4));
      final retake = await quiz('Math Quiz 3 retake', DateTime(2026, 11, 18), count: 25, of: q3);
      await db.setRetakeRule(q3, 'highest');
      for (final (who, a, b) in [('cruz', 16, 15), ('lim', 12, 14), ('reyes', 16, 15), ('tan', 18, 17)]) {
        await sheet(q1, ids[who]!, a, DateTime(2026, 9, 19, 9));
        await sheet(q2, ids[who]!, b, DateTime(2026, 10, 24, 9));
      }
      await sheet(q3, ids['cruz']!, 14, DateTime(2026, 11, 4, 9));
      await sheet(q3, ids['cruz']!, 15, DateTime(2026, 11, 5, 9));
      await sheet(q3, ids['cruz']!, 17, DateTime(2026, 11, 11, 9));
      await sheet(q3, ids['lim']!, 10, DateTime(2026, 11, 4, 9));
      await sheet(retake, ids['lim']!, 21, DateTime(2026, 11, 18, 9), count: 25); // 84%
      await sheet(q3, ids['reyes']!, 12, DateTime(2026, 11, 4, 9));
      await sheet(q3, ids['reyes']!, 18, DateTime(2026, 11, 11, 9));
      if (four) {
        await sheet(retake, ids['reyes']!, 21, DateTime(2026, 11, 18, 9), count: 25);
        await sheet(retake, ids['reyes']!, 22, DateTime(2026, 11, 25, 9), count: 25, flagged: true);
      }
      await sheet(q3, ids['tan']!, 15, DateTime(2026, 11, 4, 9));
      await sheet(q3, ids['tan']!, 19, DateTime(2026, 11, 11, 9), flagged: true);
      return _Seed(c, q3, retake, ids);
    }))!;

void main() {
  setUpAll(loadBundledFont);

  for (final dark in [false, true]) {
    final suffix = dark ? '_dark' : '';
    final brightness = dark ? Brightness.dark : Brightness.light;

    testWidgets('TriesMark$suffix: the Students tab', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      final data = (await tester.runAsync(() => loadDashboard(db, s.cls)))!;
      final shown = byLastName(data.reports);
      tester.view.physicalSize = const Size(390, 520);
      await pumpScreen(tester, db, Scaffold(
        body: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 40),
          StudentColumns(data.quizzes, controller: ScrollController(), sort: defaultSort, onSort: (_) {}, scores: true),
          Builder(builder: (context) => Column(children: studentRows(context, shown: shown, numbers: {for (final (i, r) in shown.indexed) r.student.id: i + 1}, scores: true, controller: ScrollController(), filter: StudentFilter.all, searched: false, onOpen: (_) {}, onMark: (_, _) {}))),
          StudentLegend(scores: true, rows: [for (final r in shown) ...r.rows], tries: 3, percents: true),
        ])),
      ), height: 520, width: 390, brightness: brightness);
      expect(find.text('84%'), findsOneWidget); // Lim's counted try is on the retake quiz of 25 questions
      expect(find.text('3'), findsWidgets);
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/tries_cells$suffix.png'));
    });

    testWidgets('TriesMark$suffix: Results, one row per student', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: s.q3, classListId: s.cls), height: 940, width: 390, brightness: brightness);
      for (final n in ['Cruz, Ben', 'Lim, Dan', 'Reyes, Ana', 'Tan, Ella']) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('3 tries'), findsOneWidget);
      expect(find.text('2 tries'), findsNWidgets(3));
      expect(find.text('17/20'), findsOneWidget);
      expect(find.text('Check'), findsWidgets);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tries_results$suffix.png'));
    });

    testWidgets('TriesMark$suffix: the student summary', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db);
      await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.ids['reyes']!), height: 844, width: 390, brightness: brightness);
      expect(find.textContaining('2 tries'), findsOneWidget);
      expect(find.text('Nov 11 · ', findRichText: true, skipOffstage: false), findsNothing); // the date is in one rich line with the mark
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tries_summary$suffix.png'));
    });

    testWidgets('TriesList$suffix: four tries, one to check, a retake quiz of 25 questions', (tester) async {
      final db = testDb(tester);
      final s = await _seed(tester, db, four: true);
      await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(
        backgroundColor: const Color(0xFF8C8E8C),
        body: Center(child: TextButton(onPressed: () => showTriesSheet(context, quizId: s.q3, studentRowId: s.ids['reyes']!), child: const Text('open'))),
      )), height: 844, width: 390, brightness: brightness);
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(find.text('4 tries'), findsOneWidget);
      expect(find.text('Highest counts. Change it in Edit quiz.'), findsOneWidget);
      expect(find.text('Counts'), findsOneWidget); // only one try counts: the best finished one, not the unchecked higher one
      expect(find.text("Doesn't count until checked"), findsOneWidget);
      expect(find.text('Math Quiz 3 retake · 25 questions'), findsNWidgets(2));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tries_list$suffix.png'));
    });
  }

  testWidgets('tapping "3 tries" opens the list, and a try opens its own sheet; the row itself opens the summary', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q3, classListId: s.cls), height: 844, width: 390);
    await tester.tap(find.text('3 tries'));
    await settle(tester);
    expect(find.text('Try 3 · Nov 11'), findsOneWidget);
    expect(find.text('Counts'), findsOneWidget);
    await tester.tap(find.text('Try 1 · Nov 4'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
  });

  testWidgets('a try on the retake quiz opens on the retake quiz, not "This sheet is gone"', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db, four: true);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: s.ids['lim']!), height: 844, width: 390);
    await tester.tap(find.textContaining('Math Quiz 3'));
    await settle(tester);
    await tester.tap(find.text('Try 2 · Nov 18'));
    await settle(tester);
    expect(find.text('This sheet is gone.'), findsNothing);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    expect(find.text('SCANNED SHEET · MATH QUIZ 3 RETAKE'), findsOneWidget);
  });

  testWidgets('Results of the retake quiz are the family\'s: same rows, and nobody with a try on the original is Missing', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await tester.runAsync(() => db.setMark(s.q3, s.ids['tan']!, 'excused')); // refused: Tan has a sheet
    await pumpScreen(tester, db, ResultsScreen(quizId: s.retake, classListId: s.cls), height: 844, width: 390);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    expect(find.text('Missing 0'), findsOneWidget);
    expect(find.text('4/4', findRichText: true), findsWidgets); // 4 students, 4 scanned: never more than the total
  });
}
