import 'dart:async';
import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/import_csv.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart' show DashTabs;
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/widgets/progress.dart';
import 'package:bubblelibre/widgets/class_dot.dart';
import 'package:bubblelibre/widgets/delete_class_sheet.dart';
import 'package:bubblelibre/widgets/ruled.dart';
import 'package:bubblelibre/widgets/swipe_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'import_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  Future<void> swipe(WidgetTester tester, String row) async {
    await tester.drag(find.text(row), const Offset(-300, 0));
    await settle(tester);
  }

  /// Two classes and three quizzes: Rizal has 2 students, 2 sheets on Quiz 1 and 1 on Quiz 2, and Quiz 3 is assigned;
  /// Other has a sheet on Quiz 1. Returns (Rizal, Other, Quiz 1, Ana).
  Future<(int, int, int, int)> seedClasses(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
        final rizal = await db.addClassList('Grade 8 Rizal');
        final other = await db.addClassList('Other class');
        final ana = await db.addStudent(classListId: rizal, studentId: '004217', name: 'Ana Reyes');
        final ben = await db.addStudent(classListId: rizal, studentId: '004218', name: 'Ben Cruz');
        Future<int> quiz(String name, DateTime date, int pass) async {
          final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 10}]}, quizDate: date);
          await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
          await db.setPassPercent(id, pass);
          await db.setQuizClasses(id, [rizal]);
          return id;
        }
        Future<void> sheet(int q, int c, int? s, int right, {bool flag = false}) => db.addSheet(
            quizId: q, classListId: c, studentRowId: s, resolvedJson: '{}',
            flagsJson: flag ? jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]) : '[]',
            responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': i <= right ? 'A' : 'B'}));
        final q1 = await quiz('Quiz 1', DateTime(2026, 9, 1), 60);
        final q2 = await quiz('Quiz 2', DateTime(2026, 9, 2), 70);
        await quiz('Quiz 3', DateTime(2026, 12, 1), 50); // not scanned yet: not the latest
        await sheet(q1, rizal, ana, 9);
        await sheet(q1, rizal, ben, 5);
        await sheet(q2, rizal, ana, 7, flag: true);
        await sheet(q1, other, null, 3);
        return (rizal, other, q1, ana);
      }))!;

  testWidgets('new class, then rename it and change its colour from a swipe', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen());
    expect(find.textContaining('No classes yet'), findsOneWidget);
    await expectGuidelines(tester);

    await tester.tap(find.byTooltip('New class'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('class-name')), 'Grade 8 Rizal');
    await settle(tester);
    await tester.tap(find.text('Create class'));
    await settle(tester);
    expect(find.byType(ClassListsScreen), findsOneWidget); // back on Classes, as the canvas links it
    expect(find.text('Grade 8 Rizal'), findsOneWidget);

    expect(find.byTooltip('0 students'), findsOneWidget);
    expect(find.byTooltip('0 quizzes'), findsOneWidget);
    expect(find.text('1 class'), findsOneWidget);
    expect(find.text('0 students'), findsOneWidget); // in the title
    await swipe(tester, 'Grade 8 Rizal');
    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.text('Edit class'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('class-name'))).controller!.text, 'Grade 8 Rizal');
    await tester.enterText(find.byKey(const ValueKey('class-name')), 'Grade 8 Rizal B');
    await tester.tap(find.bySemanticsLabel('Plum'));
    await settle(tester);
    await tester.tap(find.text('Save changes'));
    await settle(tester);
    expect(find.text('Grade 8 Rizal B'), findsOneWidget);
    expect((await tester.runAsync(db.allClassLists))!.single.color, '#8E57B5');
    final row = find.ancestor(of: find.text('Grade 8 Rizal B'), matching: find.byType(RuledRow));
    expect(tester.widget<ClassDot>(find.descendant(of: row, matching: find.byType(ClassDot))).c.color, '#8E57B5');
  });

  testWidgets('classes: counts, swipe copy and search', (tester) async {
    final db = testDb(tester);
    await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen());
    expect(find.text('Classes'), findsOneWidget);
    expect(find.text('2 classes'), findsOneWidget);
    expect(find.text('2 students'), findsOneWidget);
    expect(find.text('Swipe left to edit'), findsOneWidget);
    expect(find.byTooltip('2 students'), findsOneWidget); // a bare number keeps its full label
    expect(find.byTooltip('3 quizzes'), findsOneWidget);
    expect(find.byTooltip('0 students'), findsOneWidget);
    expect(find.byTooltip('1 quiz'), findsOneWidget);
    expect(find.text('Import Excel'), findsOneWidget);
    final at = tester.getTopLeft(find.text('Import Excel')).dy; // under the search, above the swipe hint and the list
    expect(at, greaterThan(tester.getTopLeft(find.byType(TextField)).dy));
    expect(at, lessThan(tester.getTopLeft(find.text('Swipe left to edit')).dy));
    expect(at, lessThan(tester.getTopLeft(find.text('Grade 8 Rizal')).dy));
    await expectLater(find.byType(ClassListsScreen), matchesGoldenFile('goldens/classes_screen.png'));
    await expectGuidelines(tester);

    await tester.enterText(find.byType(TextField), 'rizal');
    await settle(tester);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('Other class'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nothing like it');
    await settle(tester);
    expect(find.text('No class matches.'), findsOneWidget);
  });

  testWidgets('a swiped row shows its actions; a tap closes it and does not open the class', (tester) async {
    final db = testDb(tester);
    await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen());
    expect(find.text('Delete'), findsNothing); // hidden from taps and screen readers until swiped
    await swipe(tester, 'Grade 8 Rizal');
    expect(find.text('Delete'), findsOneWidget);
    await expectGuidelines(tester);
    await tester.tapAt(tester.getCenter(find.text('Edit')) - const Offset(88, 0)); // the part of the row still showing
    await settle(tester);
    expect(find.byType(ClassListScreen), findsNothing);
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.text('Grade 8 Rizal'));
    await settle(tester);
    expect(find.byType(ClassListScreen), findsOneWidget);
  });

  testWidgets('a screen reader gets Edit and Delete without swiping', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen());
    final data = tester.getSemantics(find.ancestor(of: find.text('Grade 8 Rizal'), matching: find.byType(SwipeActions))).getSemanticsData();
    expect(data.customSemanticsActionIds, hasLength(2));
    expect([for (final id in data.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label],
        unorderedEquals(['Edit Grade 8 Rizal', 'Delete Grade 8 Rizal']));
    handle.dispose();
  });

  testWidgets('deleting a class shows its counts and removes it', (tester) async {
    final db = testDb(tester);
    final (rizal, other, q1, _) = await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), height: 844);
    await swipe(tester, 'Grade 8 Rizal');
    await tester.tap(find.text('Delete'));
    await settle(tester);

    expect(find.text('Delete Grade 8 Rizal?'), findsOneWidget);
    expect(find.text('This cannot be undone. Deleting the class also deletes everything scanned for it.'), findsOneWidget);
    expect(find.text('Students on the list'), findsOneWidget);
    expect(find.text('Scanned sheets'), findsOneWidget);
    expect(find.descendant(of: find.byType(DeleteClassSheet), matching: find.text('3')), findsOneWidget);
    expect(find.text('Quizzes affected'), findsOneWidget);
    expect(find.text('Quiz 1, Quiz 2, Quiz 3'), findsOneWidget);
    expect(find.text('Its 3 sheets are removed from Quiz 1 and Quiz 2. The quizzes stay.'), findsOneWidget);
    expect(find.text('Scores and sheet photos go too. Export the results first if you might need them later.'), findsOneWidget);
    expect(find.text('Export results first'), findsOneWidget);
    expect(find.text('Keep this class'), findsOneWidget);
    await expectLater(find.byType(DeleteClassSheet), matchesGoldenFile('goldens/delete_class_sheet.png'));
    await expectGuidelines(tester);

    await tester.tap(find.text('Keep this class'));
    await settle(tester);
    expect(find.byType(DeleteClassSheet), findsNothing);
    expect((await tester.runAsync(() => db.allClassLists()))!, hasLength(2));

    await swipe(tester, 'Grade 8 Rizal');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.text('Delete class and 3 sheets'));
    await settle(tester);
    expect(find.byType(DeleteClassSheet), findsNothing);
    expect(find.text('Grade 8 Rizal'), findsNothing);
    expect(find.text('1 class'), findsOneWidget);
    final left = (await tester.runAsync(() async => (await db.sheetsFor(q1), await db.allQuizzes(), await db.classesOf(q1))))!;
    expect(left.$1.map((s) => s.classListId), [other]);
    expect(left.$2, hasLength(3));
    expect(left.$3, [other]);
  });

  testWidgets('a class with nothing scanned: no export, just Delete class', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.addClassList('Empty'));
    await pumpScreen(tester, db, const ClassListsScreen(), height: 844);
    await swipe(tester, 'Empty');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('None'), findsOneWidget);
    expect(find.text('Export results first'), findsNothing);
    await tester.tap(find.text('Delete class'));
    await settle(tester);
    expect((await tester.runAsync(() => db.allClassLists()))!, isEmpty);
  });

  testWidgets('Export results first asks which quiz and opens its Results for this class', (tester) async {
    final db = testDb(tester);
    await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), height: 844);
    await swipe(tester, 'Grade 8 Rizal');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.text('Export results first'));
    await settle(tester);
    expect(find.text('Export which quiz?'), findsOneWidget);
    expect(find.text('Quiz 3'), findsNothing); // nothing scanned on it
    await tester.tap(find.text('Quiz 2'));
    await settle(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
  });

  testWidgets('import a class from a file names it, imports it and opens it', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen(), overrides: [
      pickedCsv('id,name\r\n004217,Ana Reyes\r\n004218,Ben Cruz\r\n'),
    ]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseAndAdd(tester);
    await tester.enterText(find.byType(TextField).last, 'Period 3');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Imported 2 students'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.byType(ClassListScreen), findsOneWidget);
    expect(find.text('Reyes, Ana'), findsOneWidget);
  });

  testWidgets('a file with no students says why, makes no class, and does not ask for a name', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen(), overrides: [pickedCsv('id,name\r\nabc,Ana\r\n')]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseFile(tester);
    expect(find.text("Row 2 has an ID that isn't all digits."), findsOneWidget);
    expect(find.text('No students to add'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'No students to add')).onPressed, isNull);
    expect(find.text('Class name'), findsNothing);
    expect((await tester.runAsync(() => db.allClassLists()))!, isEmpty);
  });

  testWidgets('an empty file does not claim every row was imported', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen(), overrides: [pickedCsv('id,name\r\n')]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseFile(tester);
    expect(find.text('No students to add'), findsOneWidget);
    expect(find.text('Every row was imported.'), findsNothing);
  });

  testWidgets('a double tap on Delete class deletes once and closes only the sheet', (tester) async {
    final db = testDb(tester);
    await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen());
    await swipe(tester, 'Other class');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    final button = find.textContaining('Delete class and');
    await tester.ensureVisible(button);
    await settle(tester);
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await settle(tester);
    expect(find.byType(ClassListsScreen), findsOneWidget); // not popped past it
    expect(find.byType(DeleteClassSheet), findsNothing);
    expect(find.text('Other class'), findsNothing);
    expect((await tester.runAsync(() => db.allClassLists()))!.map((c) => c.name), ['Grade 8 Rizal']);
  });

  testWidgets('a double tap on Remove student closes only the sheet: the class stays open', (tester) async {
    final db = testDb(tester);
    final (rizal, _, _, _) = await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), height: 1600);
    await tester.tap(find.text('Grade 8 Rizal'));
    await settle(tester);
    await tester.tap(find.byTooltip('Edit class'));
    await settle(tester);
    await tester.tap(find.byTooltip('Remove Cruz, Ben'));
    await settle(tester);
    final button = find.text('Remove student');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await settle(tester);
    expect(find.byType(NewClassScreen), findsOneWidget);
    expect(find.text('Remove student'), findsNothing);
    expect((await tester.runAsync(() => db.studentsIn(rizal)))!.map((s) => s.name), ['Ana Reyes']);
  });

  testWidgets('cancelling the file picker makes no class', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen(), overrides: [pickedCsv(null)]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseFile(tester);
    expect(find.text('Choose Excel file'), findsOneWidget); // still on the guide
    expect(find.byType(AlertDialog), findsNothing);
    expect((await tester.runAsync(() => db.allClassLists()))!, isEmpty);
  });

  testWidgets('classes and students meet the guidelines in dark mode', (tester) async {
    final db = testDb(tester);
    final (rizal, _, _, _) = await seedClasses(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), brightness: Brightness.dark);
    await expectGuidelines(tester);
    await swipe(tester, 'Grade 8 Rizal');
    await expectGuidelines(tester);
    await pumpScreen(tester, db, ClassListScreen(classListId: rizal), brightness: Brightness.dark, height: 844);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline)); // contrast: see class_dashboard_test.dart
    for (final tab in ['Quizzes', 'Hard questions']) {
      await tester.tap(find.descendant(of: find.byType(DashTabs), matching: find.text(tab)));
      await settle(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline)); // contrast: see class_dashboard_test.dart
    }
  });

  group('students', () {
    // (the dashboard's own tests are in class_dashboard_test.dart)
    testWidgets('remove_warning_says_scores_kept', (tester) async {
      final db = testDb(tester);
      final (rizal, _, q1, _) = await seedClasses(tester, db);
      await pumpScreen(tester, db, await editingClass(tester, db, rizal), height: 1600);
      await tester.tap(find.byTooltip('Remove Reyes, Ana'));
      await settle(tester);
      expect(find.text('Remove Reyes, Ana?'), findsOneWidget);
      expect(find.text('Their 2 sheets on Quiz 1 and Quiz 2 stay, and so do their scores. They leave the class list.'), findsOneWidget);
      await expectGuidelines(tester);
      await tester.tap(find.text('Keep this student'));
      await settle(tester);
      expect((await tester.runAsync(() => db.studentsIn(rizal)))!, hasLength(2));

      await tester.tap(find.byTooltip('Remove Reyes, Ana'));
      await settle(tester);
      await tester.tap(find.text('Remove student'));
      await settle(tester);
      expect(find.text('Reyes, Ana'), findsNothing);
      final quiz = (await tester.runAsync(() => db.getQuiz(q1)))!;
      final sheets = (await tester.runAsync(() => sheetViews(db, quiz, classListId: rizal)))!;
      expect(sheets, hasLength(2));
      final was = sheets.firstWhere((s) => s.student?.name == 'Ana Reyes'); // still hers, and still scored
      expect(was.score, isNotNull);
          });

    testWidgets('removing a student with no sheets just says so', (tester) async {
      final db = testDb(tester);
      final list = (await tester.runAsync(() async {
        final l = await db.addClassList('P');
        await db.addStudent(classListId: l, studentId: '1', name: 'Ana Reyes');
        return l;
      }))!;
      await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600);
      await tester.tap(find.byTooltip('Remove Reyes, Ana'));
      await settle(tester);
      expect(find.text('They have no scanned sheets.'), findsOneWidget);
    });
  });

  testWidgets('add a student; the same ID twice is refused', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Add student'));
      await settle(tester);
      await tester.enterText(labelled('Student ID'), '004217');
      await tester.enterText(labelled('Name'), 'Ana Reyes');
      await tester.tap(find.widgetWithText(FilledButton, 'Add student'));
      await settle(tester);
    }
    expect(find.text('004217 is already on this list.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('004217'), findsOneWidget);
    expect(find.textContaining('Students · 1'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('Import Excel adds students and lists every row it did not import', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [
      pickedCsv('id,name\r\n004217,Ana Reyes\r\n004218,"Cruz, Ben"\r\n\r\n004219,Carla\r\n004219,Carla\r\n'),
    ]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseAndAdd(tester);
    expect(find.text('Imported 2 students'), findsOneWidget);
    expect(find.text('Already on the list: 004217, 004219'), findsOneWidget);
    expect(find.text('No ID in row 4'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    expect(find.textContaining('Students · 3'), findsOneWidget);
  });

  testWidgets('Import: 4217 is already on the list as 004217, and an ID shorter than the sheet warns once', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [
      pickedCsv('4217,Ana Reyes\r\n4218,Ben Cruz\r\n4219,Carla\r\n'),
    ]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseAndAdd(tester);
    expect(find.text('Imported 2 students'), findsOneWidget);
    expect(find.text('Already on the list: 4217'), findsOneWidget);
    expect(find.text(shortIdWarning(6)), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    final ids = (await tester.runAsync(() => db.studentsIn(list)))!.map((s) => s.studentId);
    expect(ids, unorderedEquals(['004217', '4218', '4219'])); // stored as typed
  });

  testWidgets('Import: IDs as long as the sheet\'s do not warn; the class\'s quizzes set the length', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      final q = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 4, 'sections': [{...abcd, 'count': 10}]});
      await db.setQuizClasses(q, [l]);
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [
      pickedCsv('4218,Ben Cruz\r\n'),
    ]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseAndAdd(tester);
    expect(find.text('Imported 1 student'), findsOneWidget);
    expect(find.textContaining('leading zeros'), findsNothing);
  });

  testWidgets('Add student: 4217 is taken by 004217', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600);
    await tester.tap(find.text('Add student'));
    await settle(tester);
    await tester.enterText(labelled('Student ID'), '4217');
    await tester.enterText(labelled('Name'), 'Someone');
    await tester.tap(find.widgetWithText(FilledButton, 'Add student'));
    await settle(tester);
    expect(find.text('4217 is already on this list.'), findsOneWidget);
    expect((await tester.runAsync(() => db.studentsIn(list)))!, hasLength(1));
  });

  testWidgets('a student added by CSV gets the sheet already scanned with their ID', (tester) async {
    final db = testDb(tester);
      await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    final (list, quiz) = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      final q = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 10}]});
      await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
      await db.addSheet(quizId: q, classListId: l, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({'student_id': '004217', for (var i = 1; i <= 10; i++) 'q$i': 'A'}));
      return (l, q);
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [
      pickedCsv('004217,Ana Reyes\r\n'),
    ]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseAndAdd(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    final sheet = (await tester.runAsync(() => db.sheetsFor(quiz)))!.single;
    expect(sheet.studentRowId, isNotNull);
  });

  testWidgets('Add student with a removed student\'s ID says so once, then brings them back (review finding 9)', (tester) async {
    final db = testDb(tester);
    final (list, ana) = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      final a = await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      await db.removeStudent(a);
      return (l, a);
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600);
    await tester.tap(find.text('Add student'));
    await settle(tester);
    await tester.enterText(labelled('Student ID'), '004217');
    await tester.enterText(labelled('Name'), 'Ana R.');
    final add = find.widgetWithText(FilledButton, 'Add student');
    await tester.tap(add);
    await settle(tester);
    expect(find.textContaining('004217 was Reyes, Ana, who was removed'), findsOneWidget);
    expect((await tester.runAsync(() => db.studentsIn(list)))!, isEmpty); // not restored yet
    await tester.tap(add);
    await settle(tester);
    final back = (await tester.runAsync(() => db.studentsIn(list)))!;
    expect((back.single.id, back.single.name), (ana, 'Ana R.'));
  });

  testWidgets('a big import shows that it is working, then the result', (tester) async {
    final gate = Completer<void>();
    final db = _SlowDb(gate.future);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final list = (await tester.runAsync(() => db.addClassList('Big')))!;
    final students = [for (var i = 0; i < 150; i++) ImportedStudent('${100000 + i}', 'Student $i')];
    await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(body: TextButton(
        onPressed: () => importStudents(context, db, list, const [], (students: students, problems: ImportProblems())), child: const Text('Go')))));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Adding 150 students…'), findsOneWidget);
    expect(find.byType(ProgressBar), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.text('Adding 150 students…'), findsNothing);
    expect(find.text('Imported 150 students'), findsOneWidget);
  });

  group('order: Date, newest first, by default', () {
    /// Zed made first, then Amy, then Mid; changed the other way round: Amy last, Zed first.
    Future<void> three(WidgetTester tester, AppDb db) async => tester.runAsync(() async {
          for (final (name, at) in [('Zed class', 100), ('Amy class', 300), ('Mid class', 200)]) {
            final id = await db.addClassList(name);
            await db.customStatement('UPDATE class_lists SET changed_at = $at WHERE id = $id');
          }
        });

    List<String> rows(WidgetTester tester) {
      final names = [for (final n in ['Amy class', 'Mid class', 'Zed class']) if (find.text(n).evaluate().isNotEmpty) n];
      return names..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
    }

    testWidgets('opens Date, newest first: Date is ink with an arrow down, Name is faint', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, const ClassListsScreen());
      expect(rows(tester), ['Amy class', 'Mid class', 'Zed class']);
      expect(find.text('Sort'), findsNothing); // the headings and arrows are enough
      expect(find.bySemanticsLabel('Date, sorted newest first'), findsOneWidget);
      expect(find.bySemanticsLabel('Name'), findsOneWidget);
      final changed = tester.widget<Text>(find.text('Date'));
      expect(changed.style!.fontWeight, FontWeight.w800);
      handle.dispose();
    });

    testWidgets('Name sorts A to Z, a 2nd tap Z to A, and a 3rd back; Date starts newest first again', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, const ClassListsScreen());
      await tester.tap(find.text('Name'));
      await settle(tester);
      expect(rows(tester), ['Amy class', 'Mid class', 'Zed class']);
      expect(find.bySemanticsLabel('Name, sorted A to Z'), findsOneWidget);
      await tester.tap(find.text('Name'));
      await settle(tester);
      expect(rows(tester), ['Zed class', 'Mid class', 'Amy class']);
      expect(find.bySemanticsLabel('Name, sorted Z to A'), findsOneWidget);
      await tester.tap(find.text('Date'));
      await settle(tester);
      expect(rows(tester), ['Amy class', 'Mid class', 'Zed class']); // newest first on its first tap
      await tester.tap(find.text('Date'));
      await settle(tester);
      expect(rows(tester), ['Zed class', 'Mid class', 'Amy class']);
      expect(find.bySemanticsLabel('Date, sorted oldest first'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Name A to Z lists Grade 7 before Grade 10', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        await db.addClassList('Grade 10 class');
        await db.addClassList('Grade 7 class');
      });
      await pumpScreen(tester, db, const ClassListsScreen());
      await tester.tap(find.text('Name'));
      await settle(tester);
      expect(tester.getTopLeft(find.text('Grade 7 class')).dy, lessThan(tester.getTopLeft(find.text('Grade 10 class')).dy));
    });

    testWidgets('a class that changes moves to the top; search keeps the order', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      await pumpScreen(tester, db, const ClassListsScreen());
      await tester.enterText(find.byType(TextField), 'class');
      await settle(tester);
      expect(rows(tester), ['Amy class', 'Mid class', 'Zed class']);
      final zed = (await tester.runAsync(() => db.allClassLists()))!.firstWhere((c) => c.name == 'Zed class');
      await tester.runAsync(() => db.addStudent(classListId: zed.id, studentId: '1', name: 'Ana'));
      await settle(tester);
      expect(rows(tester).first, 'Zed class');
    });

    testWidgets('no class, no strip; a search that matches nothing keeps it', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const ClassListsScreen());
      expect(find.text('Name'), findsNothing);
      await tester.runAsync(() => db.addClassList('Amy class'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text('No class matches.'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
    });

    testWidgets('the headings are at least 48 x 48 and meet the guidelines, light and dark', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, const ClassListsScreen());
      for (final h in ['Date', 'Name']) {
        final size = tester.getSize(find.ancestor(of: find.text(h), matching: find.byType(InkWell)).first);
        expect(size.width, greaterThanOrEqualTo(48), reason: h);
        expect(size.height, greaterThanOrEqualTo(48), reason: h);
      }
      await expectGuidelines(tester);
      handle.dispose();
    });
  });
}

/// A database whose batch add waits for the test.
class _SlowDb extends AppDb {
  _SlowDb(this._gate) : super.memory();
  final Future<void> _gate;
  @override
  Future<List<int>> addStudents(int classListId, List<({String studentId, String name})> list) async {
    await _gate;
    return super.addStudents(classListId, list);
  }
}
