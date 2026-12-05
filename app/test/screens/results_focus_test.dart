import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'results_screen_test.dart' show seed;

const _class = [
  ('004217', 'Ana Reyes', 18, false),
  ('004218', 'Ben Cruz', 16, true),
  ('004219', 'Dan Lim', null, false),
  ('004220', 'Dan Tan', 9, false),
  ('004221', 'Mia Garcia', null, false),
];

/// The row of [name]: its number is the first text in it.
Finder _row(String name) => find.ancestor(of: find.text(name), matching: find.byType(InkWell)).first;
String _number(WidgetTester tester, String name) =>
    tester.widget<Text>(find.descendant(of: _row(name), matching: find.byKey(const ValueKey('no')))).data!;
List<Status> _chips(WidgetTester tester, String name) =>
    [for (final c in tester.widgetList<StatusChip>(find.descendant(of: _row(name), matching: find.byType(StatusChip)))) c.status];

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.pageBack();
  await settle(tester);
}

Future<(int, int)> _pump(WidgetTester tester, AppDb db, {bool scores = true}) async {
  if (scores) await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
  final (quiz, list) = await seed(tester, db, _class);
  await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 1400);
  return (quiz, list);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('rows carry the Students tab\'s numbers, and a filter keeps them', (tester) async {
    final db = testDb(tester);
    final (_, list) = await _pump(tester, db);
    expect(find.text('No.'), findsOneWidget);
    expect(find.text('Student, by last name'), findsOneWidget);
    // Cruz, Garcia, Lim, Reyes, Tan
    expect([for (final n in ['Cruz, Ben', 'Reyes, Ana', 'Tan, Dan']) _number(tester, n)], ['1', '4', '5']);
    await _tap(tester, find.text('Missing 2'));
    expect([for (final n in ['Garcia, Mia', 'Lim, Dan']) _number(tester, n)], ['2', '3']);
    await _tap(tester, find.textContaining('To check '));
    expect(_number(tester, 'Cruz, Ben'), '1');
    await pumpScreen(tester, db, ClassListScreen(key: UniqueKey(), classListId: list), height: 1400);
    final students = find.ancestor(of: find.text('Reyes, Ana'), matching: find.byType(InkWell)).first;
    expect(find.descendant(of: students, matching: find.text('4')), findsOneWidget);
  });

  testWidgets('a sheet with no student on the list shows a dash for its number', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false)]);
    await tester.runAsync(() => db.addSheet(quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': '9'}), flagsJson: '[]', resolvedJson: '{}'));
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('–'), findsOneWidget);
  });

  testWidgets('each row ends in its status or its score with the word', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await _pump(tester, db);
    expect(find.text('90% · Passed'), findsOneWidget);
    expect(find.text('45% · Below'), findsOneWidget);
    expect(tester.widget<Text>(find.text('90% · Passed')).style!.color, Palette.light.passed);
    expect(tester.widget<Text>(find.text('45% · Below')).style!.color, Palette.light.red);
    expect(find.text('18/20', findRichText: true), findsOneWidget);
    expect(_chips(tester, 'Cruz, Ben'), [Status.toCheck]);
    expect(find.bySemanticsLabel('4. Reyes, Ana, ID 004217. 18 of 20, 90%, passed. Opens the sheet'), findsOneWidget);
    await _tap(tester, find.text('Missing 2'));
    // Cruz is still to check, so the quiz is not Done: no sheet yet is Not scanned, as in the gradebook and the board
    expect(_chips(tester, 'Lim, Dan'), [Status.notScanned]);
    expect(find.bySemanticsLabel(RegExp(r'Lim, Dan.*Not scanned')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('before any sheet of the class, a row reads Not scanned', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', null, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    await _tap(tester, find.text('Missing 1'));
    expect(_chips(tester, 'Reyes, Ana'), [Status.notScanned]);
  });

  testWidgets('with scores hidden, no row says Passed or Below', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await _pump(tester, db, scores: false);
    expect(find.textContaining('· Passed'), findsNothing);
    expect(find.textContaining('· Below'), findsNothing);
    expect(find.text('18/20', findRichText: true), findsNothing);
    expect(find.text('Scanned'), findsNWidgets(2));
    expect(find.bySemanticsLabel('4. Reyes, Ana, ID 004217. Scanned. Opens the sheet'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Reyes.*(passed|below)')), findsNothing);
    handle.dispose();
  });

  testWidgets('a scanned row opens its sheet, and Summary there opens the summary', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await _pump(tester, db);
    await _tap(tester, find.text('Reyes, Ana'));
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    expect(find.byType(StudentReportScreen), findsNothing);
    expect(find.text('Result'), findsOneWidget);
    expect(find.text('To check'), findsNothing);
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, Status.passed);
    final summary = find.widgetWithText(OutlinedButton, 'Summary');
    expect(tester.getSize(summary).height, greaterThanOrEqualTo(48));
    expect(find.byTooltip('All quizzes of Reyes, Ana'), findsOneWidget);
    expect(find.bySemanticsLabel('All quizzes of Reyes, Ana'), findsOneWidget);
    await _tap(tester, summary);
    expect(find.byType(StudentReportScreen), findsOneWidget);
    await _back(tester);
    await _back(tester);
    await _tap(tester, find.text('Tan, Dan'));
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, Status.below);
    await _back(tester);
    await _tap(tester, find.text('Cruz, Ben'));
    expect(find.text('Result'), findsNothing); // something is left to check
    handle.dispose();
  });

  testWidgets('a row with tries opens the try that counts', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false)]);
    final first = (await tester.runAsync(() async {
      await db.setRetakeRule(quiz, 'highest');
      final one = (await db.sheetsFor(quiz)).single;
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          studentRowId: one.studentRowId,
          responsesJson: jsonEncode({'student_id': '1', for (var q = 1; q <= 20; q++) 'q$q': q <= 5 ? 'A' : 'B'}),
          flagsJson: '[]',
          resolvedJson: '{}');
      return one.id;
    }))!;
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    await _tap(tester, find.text('Reyes, Ana'));
    expect(tester.widget<StudentSheetScreen>(find.byType(StudentSheetScreen)).sheetId, first);
  });

  testWidgets('a missing row opens the mark sheet, and See summary opens the summary', (tester) async {
    final db = testDb(tester);
    await _pump(tester, db);
    await _tap(tester, find.text('Missing 2'));
    await _tap(tester, find.text('Garcia, Mia'));
    expect(find.text('No sheet scanned'), findsOneWidget);
    expect(find.text("All of Mia's quizzes"), findsOneWidget);
    expect([for (final c in tester.widgetList<StatusChip>(find.byType(StatusChip))) c.status], containsAll([Status.excused, Status.exempt]));
    await _tap(tester, find.text('See summary'));
    expect(find.byType(StudentReportScreen), findsOneWidget);
    expect(find.text('No sheet scanned'), findsNothing);
    await _back(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
  });

  testWidgets('the summary\'s own mark sheet offers no See summary', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', null, false)]);
    final id = (await tester.runAsync(() async {
      await db.setQuizClasses(quiz, [list]);
      return (await db.studentsIn(list)).single.id;
    }))!;
    await pumpScreen(tester, db, StudentReportScreen(studentRowId: id));
    await _tap(tester, find.text('Math Quiz 3'));
    expect(find.text('Mark excused'), findsOneWidget);
    expect(find.text('See summary'), findsNothing);
  });

  testWidgets('large text on a narrow phone: no overflow, and the status goes under the name', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    final (quiz, list) = await seed(tester, db, _class);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 2400, width: 312);
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.text('90% · Passed')).dy, greaterThan(tester.getBottomLeft(find.text('Reyes, Ana')).dy));
  });

  for (final brightness in Brightness.values) {
    testWidgets('golden: the mark sheet from a Results row, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, _class);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 800, brightness: brightness);
      await _tap(tester, find.text('Missing 2'));
      await _tap(tester, find.text('Garcia, Mia'));
      await expectGuidelines(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/results_mark_sheet${brightness == Brightness.dark ? '_dark' : ''}.png'));
    });

    testWidgets('golden: a sheet with nothing left to check, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, _) = await seed(tester, db, _class);
      final sheet = (await tester.runAsync(() async => (await db.sheetsFor(quiz)).first.id))!;
      await tester.runAsync(() => db.customStatement('UPDATE sheets SET created_at = ?', [DateTime(2026, 11, 4, 9, 47).millisecondsSinceEpoch ~/ 1000]));
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), width: 390, brightness: brightness);
      await expectGuidelines(tester);
      await expectLater(find.byType(StudentSheetScreen), matchesGoldenFile('goldens/student_sheet_result${brightness == Brightness.dark ? '_dark' : ''}.png'));
    });

    testWidgets('golden: Results rows with scores, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
      final (quiz, list) = await seed(tester, db, _class);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 844, width: 390, brightness: brightness);
      await expectGuidelines(tester);
      await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_rows${brightness == Brightness.dark ? '_dark' : ''}.png'));
    });
  }
}
