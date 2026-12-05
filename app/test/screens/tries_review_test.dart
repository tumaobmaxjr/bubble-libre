import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/widgets/tries_sheet.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'harness.dart';

/// Quiz Q (20 questions, pass 75) with a retake quiz R (25 questions), rule Highest, one class.
/// Ana: Q 12/20 (60%), Q 14/20 flagged to check, R 21/25 (84%). Dan: only R 21/25. Eli: Q 16 then Q 18, none to check.
class _S {
  _S(this.db, this.cls, this.q, this.r, this.ids);
  final AppDb db;
  final int cls, q, r;
  final Map<String, int> ids;
}

Future<_S> _seed(WidgetTester tester, AppDb db, {bool breakRetakeTemplate = false}) async => (await tester.runAsync(() async {
      await db.setPref('show_scores_in_lists', 'true');
      final c = await db.addClassList('Grade 8');
      final ids = {
        'ana': await db.addStudent(classListId: c, studentId: '1', name: 'Ana Reyes'),
        'dan': await db.addStudent(classListId: c, studentId: '2', name: 'Dan Lim'),
        'eli': await db.addStudent(classListId: c, studentId: '3', name: 'Eli Tan'),
      };
      Future<int> quiz(String name, DateTime day, {int count = 20, int? of, int pass = 75}) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': count}]}, quizDate: day, retakeOf: of);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= count; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, pass);
        await db.setQuizClasses(id, [c]);
        return id;
      }

      Future<void> sheet(int q, int s, int right, int day, {int count = 20, bool flagged = false}) async {
        final id = await db.addSheet(
            quizId: q, classListId: c, studentRowId: s, resolvedJson: '{}',
            flagsJson: flagged ? jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]) : '[]',
            responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= count; i++) 'q$i': i <= right ? 'A' : 'B'}));
        await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?', [DateTime(2026, 11, day, 9).millisecondsSinceEpoch ~/ 1000, id]);
      }

      final q = await quiz('Quiz Q', DateTime(2026, 11, 4));
      final r = await quiz('Quiz Q retake', DateTime(2026, 11, 18), count: 25, of: q, pass: 90); // its own pass mark differs
      await db.setRetakeRule(q, 'highest');
      await sheet(q, ids['ana']!, 12, 4);
      await sheet(q, ids['ana']!, 14, 5, flagged: true);
      await sheet(r, ids['ana']!, 21, 18, count: 25);
      await sheet(r, ids['dan']!, 21, 18, count: 25);
      await sheet(q, ids['eli']!, 16, 4);
      await sheet(q, ids['eli']!, 18, 5);
      if (breakRetakeTemplate) await db.customStatement("UPDATE quizzes SET template_json = 'not json' WHERE id = ?", [r]);
      return _S(db, c, q, r, ids);
    }))!;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('CSV: this quiz\'s own sheets, with the try number across the family and whether it counts', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    final shared = <String>[];
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844, overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async {
        shared.add(csv);
        return ShareResultStatus.success;
      }),
    ]);
    await tester.tap(find.byTooltip('Export results'));
    await settle(tester);
    final rows = Csv().decode(shared.single);
    expect(rows.first.take(8), ['name', 'student_id', 'score', 'max_score', 'percent', 'status', 'try', 'counts']);
    String? cell(String name, int i) => [for (final r in rows.skip(1)) if (r[0] == name) r[i]].join(',');
    expect(cell('Reyes, Ana', 6), '1,2'); // Q's own two sheets, tries 1 and 2: her counted try is on R, so neither counts here
    expect(cell('Reyes, Ana', 7), 'no,no');
    expect(cell('Tan, Eli', 6), '1,2');
    expect(cell('Tan, Eli', 7), 'no,yes');
    expect(rows.skip(1).any((r) => r[0] == 'Lim, Dan'), isFalse); // Dan's only try is on R
  });

  testWidgets('Check count: sheets, not students, in the strip, the chip and what a screen reader hears', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await tester.runAsync(() async {
      // Ana's second try on Q and Eli's first are both flagged: 2 students would be 2, so give Ana a third flagged one too
      await db.addSheet(quizId: s.q, classListId: s.cls, studentRowId: s.ids['ana'], resolvedJson: '{}', responsesJson: jsonEncode({'student_id': 'x', 'q1': 'A'}),
          flagsJson: jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]));
    });
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
    expect(find.bySemanticsLabel('Show only sheets to check, 2'), findsOneWidget); // Ana has 2 sheets to check: one student, 2 sheets
    expect(find.bySemanticsLabel('2 sheets to check'), findsOneWidget);
    expect(find.text('Reyes, Ana'), findsOneWidget); // still one row for her
    handle.dispose();
  });

  testWidgets('Check on a retake quiz: the strip shows the To check rows, and a row opens its sheet on the retake quiz', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await tester.runAsync(() async {
      await db.addSheet(quizId: s.r, classListId: s.cls, studentRowId: s.ids['dan'], resolvedJson: '{}', responsesJson: jsonEncode({'student_id': 'x', 'q1': 'A'}),
          flagsJson: jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]));
    });
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
    // Ana's flagged try is on Q, Dan's on R: the Check screen can't walk both, so the tile shows the list
    await tester.tap(find.bySemanticsLabel(RegExp('sheets? to check')).first);
    await settle(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
    expect(find.text('Lim, Dan'), findsOneWidget);
    await tester.tap(find.text('Lim, Dan'));
    await settle(tester);
    expect(find.text('This sheet is gone.'), findsNothing);
    expect(tester.widget<StudentSheetScreen>(find.byType(StudentSheetScreen)).quizId, s.r);
  });

  testWidgets('the % legend shows when the only try is a percent on a retake quiz of another length', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await tester.runAsync(() => db.customStatement('DELETE FROM sheets WHERE student_row_id <> ?', [s.ids['dan']]));
    await pumpScreen(tester, db, ClassListScreen(classListId: s.cls), height: 844);
    expect(find.text('84%'), findsOneWidget);
    expect(find.textContaining('%: counted try is a retake quiz'), findsOneWidget);
  });

  testWidgets('the tries list of an unreadable retake quiz still shows, and uses the original\'s pass mark', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db, breakRetakeTemplate: true);
    await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => showTriesSheet(context, quizId: s.q, studentRowId: s.ids['ana']!), child: const Text('open')),
    )), height: 844);
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('3 tries'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tries list judges every try against the original\'s pass mark', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => showTriesSheet(context, quizId: s.q, studentRowId: s.ids['ana']!), child: const Text('open')),
    )), height: 844);
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('84% · Passed'), findsOneWidget); // R's own pass mark is 90, the original's 75
  });

  testWidgets('a screen reader can open the tries list from a Results row', (tester) async {
    final db = testDb(tester);
    final s = await _seed(tester, db);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: s.q, classListId: s.cls), height: 844);
    final data = tester.getSemantics(find.text('Tan, Eli')).getSemanticsData();
    final labels = [for (final id in data.customSemanticsActionIds ?? <int>[]) CustomSemanticsAction.getAction(id)!.label];
    expect(labels, contains('Show 2 tries'));
    handle.dispose();
  });
}
