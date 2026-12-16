import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'harness.dart';

const privacy = 'Exports include full student names and IDs. Share them only with school staff.';

/// Ana: Quiz 1 16/20, Quiz 2 missed, Quiz 3 18/20; (class, Ana, Quiz 1, its sheet).
Future<(int, int, int, int)> seedAna(WidgetTester tester, AppDb db, {bool flagThird = false}) async =>
    (await tester.runAsync(() async {
      final cls = await db.addClassList('Grade 8 Malunggay');
      final ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      final ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
      Future<int> quiz(String name, DateTime date) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, quizDate: date);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
        await db.setQuizClasses(id, [cls]);
        return id;
      }
      Future<int> sheet(int q, int student, int right, {bool flag = false}) => db.addSheet(
          quizId: q, classListId: cls, studentRowId: student, resolvedJson: '{}',
          flagsJson: flag ? jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]) : '[]',
          responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 20; i++) 'q$i': i <= right ? 'A' : 'B'}));
      final q1 = await quiz('Math Quiz 1', DateTime(2026, 9, 19));
      final first = await sheet(q1, ana, 16);
      await sheet(await quiz('Math Quiz 2', DateTime(2026, 10, 24)), ben, 15);
      await sheet(await quiz('Math Quiz 3', DateTime(2026, 11, 4)), ana, flagThird ? 3 : 18, flag: flagThird);
      return (cls, ana, q1, first);
    }))!;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the report: strip, a row per quiz, the Missed 0 note, Share PDF and Print', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('STUDENT SUMMARY'), findsOneWidget);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('ID 004217 · Grade 8 Malunggay'), findsOneWidget);
    expect(find.text('Average'), findsOneWidget);
    expect(find.text('56%'), findsOneWidget); // (80 + 0 + 90) / 3: Quiz 3 has sheets, so Quiz 2 is Done
    expect(find.text('Quizzes taken'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('Pass mark'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    expect(find.text('Sep 19'), findsOneWidget);
    expect(find.text('16/20', findRichText: true), findsOneWidget);
    expect(find.text('80% · Passed'), findsOneWidget);
    expect(find.text('90% · Passed'), findsOneWidget);
    expect(find.text('Oct 24'), findsOneWidget);
    expect(find.text('0% · Missed'), findsOneWidget);
    expect(find.text('Missed counts as 0. Mark Excused if there was a good reason.'), findsOneWidget);
    expect(find.text(privacy), findsOneWidget);
    expect(find.textContaining('lass average'), findsNothing);
    await expectLater(find.byType(StudentReportScreen), matchesGoldenFile('goldens/student_report_screen.png'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('To check shows on the row, stays out of the average, and is explained', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db, flagThird: true);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('To check'), findsOneWidget);
    expect(find.text('Nov 4 · sheet needs a check'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget); // (80 + 0) / 2: the sheet to check does not count, the Missed 0 does
    expect(find.text('80% · Passed'), findsOneWidget);
    expect(find.text('A quiz still to check is left out of the average.'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('a below-pass row is red and never rounds up to the mark: 39/56 = 69.64% at 70 shows 69%', (tester) async {
    final db = testDb(tester);
    final ana = (await tester.runAsync(() async {
      final cls = await db.addClassList('Grade 8 Malunggay');
      final ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      final q = await createQuiz(db, {'name': 'Long quiz', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 56}]}, quizDate: DateTime(2026, 9, 19));
      await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 56; i++) 'q$i': {'answer': 'A'}}}));
      await db.addSheet(quizId: q, classListId: cls, studentRowId: ana, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({for (var i = 1; i <= 56; i++) 'q$i': i <= 39 ? 'A' : 'B'}));
      return ana;
    }))!;
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('69% · Below pass'), findsOneWidget);
    expect(find.text('Sep 19'), findsOneWidget);
    expect(find.text('39/56', findRichText: true), findsOneWidget);
    expect(find.text('69%'), findsOneWidget); // the average
    expect(find.text('70%'), findsOneWidget); // only the pass mark
    expect((find.text('69%').evaluate().single.widget as Text).style!.color, Palette.light.red);
    expect((find.text('69% · Below pass').evaluate().single.widget as Text).style!.color, Palette.light.red);
  });

  testWidgets('removed_student_report_has_no_missed_rows', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db);
    final ben = (await tester.runAsync(() async => (await db.studentsIn((await db.allClassLists()).single.id)).firstWhere((s) => s.name == 'Ben Cruz').id))!;
    await tester.runAsync(() async {
      await db.removeStudent(ana);
      await db.removeStudent(ben);
    });
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 1000);
    expect(find.text('Missed'), findsNothing); // Quiz 2 was not theirs to take
    expect(find.textContaining('Passed'), findsNWidgets(2)); // Quizzes 1 and 3
    expect(find.textContaining('Math Quiz 2'), findsNothing);
  });

  testWidgets('another class scanned the quiz and this one has not: Not scanned, not Missed', (tester) async {
    final db = testDb(tester);
    final (cls, ana, _, _) = await seedAna(tester, db);
    await tester.runAsync(() async {
      final other = await db.addClassList('Other class');
      final q = await createQuiz(db, {'name': 'Shared quiz', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, quizDate: DateTime(2026, 11, 5));
      await db.setQuizClasses(q, [cls, other]);
      await db.addSheet(quizId: q, classListId: other, flagsJson: '[]', resolvedJson: '{}', responsesJson: '{"student_id":""}');
    });
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 1000);
    expect(find.widgetWithText(StatusChip, 'Not scanned'), findsOneWidget);
    expect(find.text('Nov 5 · not scanned'), findsOneWidget);
    expect(find.text('0% · Missed'), findsOneWidget); // only Quiz 2's
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('mixed pass marks: each scored row names its mark and the strip reads Varies', (tester) async {
    final db = testDb(tester);
    final (_, ana, q1, _) = await seedAna(tester, db);
    await tester.runAsync(() => db.setPassPercent(q1, 85));
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('Varies'), findsOneWidget);
    expect(find.text('80% · Below pass (85%)'), findsOneWidget);
    expect(find.text('90% · Passed (70%)'), findsOneWidget);
    expect(find.text('0% · Missed'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a sheet not matched: the row, an open highlight, out of the average, and the note', (tester) async {
    final db = testDb(tester);
    final (cls, ana, _, _) = await seedAna(tester, db);
    final q2 = (await tester.runAsync(() => db.allQuizzes()))!.firstWhere((q) => q.name == 'Math Quiz 2').id;
    await tester.runAsync(() => db.addSheet(quizId: q2, classListId: cls, resolvedJson: '{}', responsesJson: '{"student_id":"00421"}',
        flagsJson: jsonEncode([{'question': 'student_id', 'reason': 'blank', 'cells': [[0, 0]], 'suggestion': null}])));
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('Missed'), findsNothing);
    expect(find.text('Sheet not matched'), findsOneWidget);
    expect(find.text('Oct 24 · a sheet here has an unclear ID'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('A quiz with a sheet not matched yet is left out of the average.'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('a row for a quiz with a sheet opens the student sheet; a missed one opens the mark sheet', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    await tester.tap(find.text('Math Quiz 2'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsNothing);
    expect(find.text('No sheet scanned'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    await tester.tap(find.text('Math Quiz 1'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
  });

  testWidgets('Print uses the printer, Share PDF the share menu, on the paper from Settings', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db);
    await tester.runAsync(() => db.setPref('paper', 'letter'));
    final printed = <(Uint8List, String)>[], shared = <(List<int>, String)>[];
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844, overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        printed.add((pdf, name));
        return true;
      }),
      sharePdfProvider.overrideWithValue((pdf, name) async {
        shared.add((pdf, name));
        return ShareResultStatus.success;
      }),
    ]);
    await tester.tap(find.text('Print'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await settle(tester);
    expect(printed.single.$2, 'Reyes, Ana student summary');
    expect(latin1.decode(printed.single.$1), contains('612 792'));
    await tester.tap(find.text('Share PDF'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await settle(tester);
    expect(shared.single.$2, 'Reyes, Ana student summary.pdf');
  });

  testWidgets('a failed Print and a failed Share each say so; a double tap sends once', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db);
    var prints = 0;
    final printing = Completer<void>(); // the print menu stays open across both taps
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844, overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        prints++;
        await printing.future;
        throw StateError('no printer');
      }),
      sharePdfProvider.overrideWithValue((pdf, name) async => throw StateError('no share menu')),
    ]);
    await tester.tap(find.text('Print'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await tester.pump(const Duration(milliseconds: 600)); // the progress bar is gone
    await tester.pump();
    await tester.tap(find.text('Print'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    expect(prints, 1);
    printing.complete();
    await settle(tester);
    expect(find.text('Could not open printing. Try again.'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
    await settle(tester);
    await tester.tap(find.text('Share PDF'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await settle(tester);
    expect(find.text('Could not open the share menu. Try again.'), findsOneWidget);
  });

  testWidgets('a No key row is explained on the screen, like on the PDF', (tester) async {
    final db = testDb(tester);
    final ana = (await tester.runAsync(() async {
      final cls = await db.addClassList('C');
      final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
      final q = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]});
      await db.addSheet(quizId: q, classListId: cls, studentRowId: ana, flagsJson: '[]', resolvedJson: '{}', responsesJson: '{}');
      return ana;
    }))!;
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844);
    expect(find.text('No key yet'), findsOneWidget);
    expect(find.text('A quiz with no answer key is left out of the average.'), findsOneWidget);
  });

  testWidgets('dark mode meets the guidelines', (tester) async {
    final db = testDb(tester);
    final (_, ana, _, _) = await seedAna(tester, db, flagThird: true);
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: ana), height: 844, brightness: Brightness.dark);
    await expectGuidelines(tester);
  });

  testWidgets('Results: a matched row and an unknown sheet open the sheet; a not-scanned row opens its marks', (tester) async {
    final db = testDb(tester);
    final (cls, _, q1, _) = await seedAna(tester, db);
    await tester.runAsync(() => db.addSheet(quizId: q1, classListId: cls, responsesJson: '{"student_id":"777"}', flagsJson: '[]', resolvedJson: '{}'));
    await pumpScreen(tester, db, ResultsScreen(quizId: q1, classListId: cls), height: 1000);
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.text('Unknown student'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.text('Missing 1'));
    await settle(tester);
    await tester.tap(find.text('Cruz, Ben'));
    await settle(tester);
    expect(find.text('Mark excused'), findsOneWidget);
  });
}
