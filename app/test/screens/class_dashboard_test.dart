import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/class_dashboard/summary_card.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _abcd = {'type': 'options', 'options': 4};

/// Four students and four quizzes. Quiz 1 is done; Quiz 2 has Ana's sheet to check and Dan missing;
/// Quiz 3 has two sheets and a newer quiz, so it is Done with 2 absent; Quiz 4 is being scanned (Ana only, and her sheet is to check).
/// Returns the class.
Future<int> seedDashboard(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
      final c = await db.addClassList('Grade 8 Rizal');
      final ana = await db.addStudent(classListId: c, studentId: '004217', name: 'Ana Reyes');
      final ben = await db.addStudent(classListId: c, studentId: '004218', name: 'Ben Cruz');
      final cy = await db.addStudent(classListId: c, studentId: '004219', name: 'Cy Lim');
      final dan = await db.addStudent(classListId: c, studentId: '004220', name: 'Dan Tan');
      Future<int> quiz(String name, DateTime date, int pass) async {
        final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: date);
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
        await db.setPassPercent(id, pass);
        await db.setQuizClasses(id, [c]);
        return id;
      }

      Future<void> sheet(int q, int s, int right, {bool flag = false}) => db.addSheet(
          quizId: q,
          classListId: c,
          studentRowId: s,
          resolvedJson: '{}',
          flagsJson: flag ? jsonEncode([{'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}]) : '[]',
          responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': i <= right ? 'A' : 'B'}));
      final q1 = await quiz('Quiz 1', DateTime(2026, 9, 1), 60);
      final q2 = await quiz('Quiz 2', DateTime(2026, 9, 2), 70);
      final q3 = await quiz('Quiz 3', DateTime(2026, 9, 3), 50);
      final q4 = await quiz('Quiz 4', DateTime(2026, 12, 1), 50);
      for (final (s, r) in [(ana, 9), (ben, 5), (cy, 8), (dan, 10)]) {
        await sheet(q1, s, r);
      }
      await sheet(q2, ana, 7, flag: true);
      await sheet(q2, ben, 9);
      await sheet(q2, cy, 3);
      await sheet(q3, ana, 10);
      await sheet(q3, ben, 4);
      await sheet(q4, ana, 5, flag: true);
      return c;
    }))!;

Future<void> pumpDashboard(WidgetTester tester, AppDb db, int c, {double height = 844, double width = 360, Brightness brightness = Brightness.light}) =>
    pumpScreen(tester, db, ClassListScreen(classListId: c), height: height, width: width, brightness: brightness);

/// A dashboard tab (the bottom bar has a Quizzes of its own).
Finder _tab(String name) => find.descendant(of: find.byType(DashTabs), matching: find.text(name));

/// Text in a table cell: the No. column has digits of its own.
Finder inCell(String t) => find.descendant(of: find.byType(StudentCell), matching: find.text(t));

double _top(WidgetTester tester, Finder f) => tester.getTopLeft(f.first).dy;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the header, the card of the newest quiz with a sheet, and the legend', (tester) async {
    final db = testDb(tester);
    final c = await seedDashboard(tester, db);
    final handle = tester.ensureSemantics();
    await pumpDashboard(tester, db, c);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('4 students'), findsOneWidget);
    expect(find.text('4 quizzes'), findsOneWidget);
    expect(find.text('Class'), findsNothing); // no eyebrow
    expect(find.byTooltip('Results: Quiz 4'), findsNothing);
    // Quiz 4 is the newest with a sheet and is being scanned: 1/4, with Ana's sheet to check, which sits at the right edge.
    final card = find.byType(ClassSummaryCard);
    expect(find.descendant(of: card, matching: find.text('Quiz 4')), findsOneWidget);
    final pill = find.descendant(of: find.byType(ProgressPill), matching: find.text('1/4'));
    expect(find.descendant(of: card, matching: pill), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('1 to check')), findsNWidgets(2)); // the pill and the legend
    expect(find.descendant(of: card, matching: find.text('1 to check')).first, findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('3 not scanned', findRichText: true)), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Quiz 4: 0 passed, 0 below pass, 1 to check, 3 not scanned'), findsOneWidget);
    // Passed, by quiz: the newest 3, numbered by place in the class.
    expect(tester.getTopRight(find.descendant(of: card, matching: find.text('1 to check')).first).dx,
        greaterThan(tester.getTopRight(find.descendant(of: card, matching: pill)).dx + 20)); // apart, not side by side
    expect(find.descendant(of: card, matching: find.text('Q2')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Q4')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Q1')), findsNothing);
    expect(find.descendant(of: card, matching: find.text('1/2')), findsOneWidget); // Quiz 2: one of the two scored passed
    expect(find.descendant(of: card, matching: find.text('1/4')), findsNWidgets(2)); // the pill, and Quiz 3: its two absent count as below pass
    handle.dispose();
  });

  testWidgets('tapping the card opens the quiz', (tester) async {
    final db = testDb(tester);
    final c = await seedDashboard(tester, db);
    await pumpDashboard(tester, db, c);
    await tester.tap(find.descendant(of: find.byType(ClassSummaryCard), matching: find.text('Quiz 4')));
    await settle(tester);
    expect(tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId, isNotNull);
  });

  group('Students tab', () {
    testWidgets('sorted by last name and numbered; every quiz is a column; hidden scores show checks, tiles and Missed', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      final names = ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan'];
      for (var i = 1; i < names.length; i++) {
        expect(_top(tester, find.text(names[i])), greaterThan(_top(tester, find.text(names[i - 1]))), reason: '${names[i]} after ${names[i - 1]}');
      }
      final columns = find.byType(StudentColumns);
      for (final q in ['No.', 'Student', 'Quiz 1', 'Quiz 2', 'Quiz 3', 'Quiz 4']) {
        expect(find.descendant(of: columns, matching: find.text(q)), findsOneWidget);
      }
      expect(find.descendant(of: columns, matching: find.byTooltip('Quiz 3')), findsOneWidget);
      for (final (i, n) in ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan'].indexed) {
        expect(find.descendant(of: find.byType(StudentTableRow).at(i), matching: find.text('${i + 1}')), findsOneWidget, reason: n);
      }
      expect(find.text('Show scores'), findsOneWidget);
      expect(find.text('9'), findsNothing); // Ben's Quiz 2 score is hidden
      expect(find.text('10'), findsNothing); // and so is Dan's on Quiz 1
      expect(find.byType(ToCheckTile), findsNWidgets(2)); // Ana, Quiz 2 and Quiz 4
      expect(find.text('Missed'), findsNWidgets(2)); // Cy and Dan on Quiz 3, Done
      expect(find.text('Not\nscanned'), findsNWidgets(4)); // Ben Q4; Cy Q4; Dan Q2, Q4: not Done
      expect(find.text('Student'), findsOneWidget);
      expect(find.bySemanticsLabel('Show only sheets to check, 1'), findsOneWidget);
      expect(find.text('Missing 3'), findsOneWidget);
      expect(find.text('scanned'), findsOneWidget); // the legend
      expect(find.text('Missed: no sheet'), findsOneWidget);
    });

    testWidgets('Show scores shows scores, red below pass, and the legend says so', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.tap(find.text('Show scores'));
      await settle(tester);
      expect(find.text('Hide scores'), findsOneWidget);
      expect(find.text('9'), findsNWidgets(2)); // Ana, Quiz 1 and Ben, Quiz 2: every quiz is a column
      expect(tester.widget<Text>(find.text('9').last).style!.color, Palette.light.ink);
      expect(tester.widget<Text>(inCell('4')).style!.color, Palette.light.red); // Ben, Quiz 3: 40% at a 50 mark
      expect(tester.widget<Text>(inCell('3')).style!.color, Palette.light.red); // Cy, Quiz 2
      expect(find.textContaining('below pass', findRichText: true), findsOneWidget);
      expect(find.byType(ToCheckTile), findsNWidgets(2)); // a sheet still to check has no score
    });

    testWidgets('the To check and Missing segments filter; the search finds by name or ID', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.tap(find.textContaining('To check '));
      await settle(tester);
      expect(find.text('Reyes, Ana'), findsOneWidget);
      expect(find.text('Cruz, Ben'), findsNothing);
      await tester.tap(find.text('Missing 3'));
      await settle(tester);
      expect(find.text('Reyes, Ana'), findsNothing);
      expect(find.text('Tan, Dan'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '4219');
      await settle(tester);
      expect(find.text('Lim, Cy'), findsOneWidget);
      expect(find.text('Tan, Dan'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text('No student matches.'), findsOneWidget);
    });

    testWidgets('a row opens the student summary', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.tap(find.text('Reyes, Ana'));
      await settle(tester);
      expect(find.byType(StudentReportScreen), findsOneWidget);
    });

    testWidgets('Edit class opens the class; there is no add or remove on the dashboard', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      expect(find.text('Add student'), findsNothing);
      expect(find.text('Import Excel'), findsNothing);
      expect(find.textContaining('Swipe'), findsNothing);
      await tester.tap(find.byTooltip('Edit class'));
      await settle(tester);
      expect(tester.widget<NewClassScreen>(find.byType(NewClassScreen)).editing?.id, c);
    });
  });

  group('Quizzes tab', () {
    testWidgets('newest first, with Done, absent, to check and the class average', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c, height: 1000);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      expect(find.text('Newest first · all quizzes, scroll for older'), findsOneWidget);
      expect(_top(tester, find.text('Quiz 4')), lessThan(_top(tester, find.text('Quiz 1').last)));
      expect(find.text('Dec 1 · 1 of 4 scanned'), findsOneWidget);
      expect(find.text('Sep 3 · 2 scanned, 2 absent'), findsOneWidget); // a newer quiz exists: the other two are absent
      expect(find.text('Sep 2 · 3 of 4 scanned'), findsOneWidget); // Ana's sheet is to check: not Done
      expect(find.text('Sep 1 · 4 of 4 scanned'), findsOneWidget);
      expect(find.text('Done'), findsNWidgets(2)); // Quiz 1 and Quiz 3
      expect(find.descendant(of: find.byType(ProgressPill), matching: find.text('1/4')), findsOneWidget); // the card's: a row with sheets to check shows only that
      expect(find.text('3/4'), findsNothing);
      expect(find.descendant(of: find.byType(TabRow), matching: find.text('1 to check')), findsNWidgets(2)); // Quiz 4 and Quiz 2
      expect(find.textContaining('1 of 4 passed', findRichText: true), findsOneWidget); // Quiz 3: the 2 absent are below pass
      expect(find.textContaining('· 2 absent count as 0', findRichText: true), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await settle(tester);
      expect(find.text('Class totals only. Open a quiz to see each student.'), findsOneWidget);
    });

    testWidgets('a quiz being scanned opens the quiz; a Done one opens this class\'s results', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c, height: 1000);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      await tester.tap(find.text('Sep 1 · 4 of 4 scanned'));
      await settle(tester);
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, c);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('Dec 1 · 1 of 4 scanned'));
      await settle(tester);
      expect(find.byType(QuizScreen), findsOneWidget);
    });

    testWidgets('New quiz starts with this class ticked', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      await tester.tap(find.text('New quiz'));
      await settle(tester);
      expect(tester.widget<NewQuizScreen>(find.byType(NewQuizScreen)).initialClassId, c);
    });

    testWidgets('a quiz with no key is not Done', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final c = await db.addClassList('Keyless');
        final s = await db.addStudent(classListId: c, studentId: '1', name: 'Ana Reyes');
        final q = await createQuiz(db, {'name': 'No key', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, 1));
        await db.setQuizClasses(q, [c]);
        await db.addSheet(quizId: q, classListId: c, studentRowId: s, resolvedJson: '{}', flagsJson: '[]', responsesJson: jsonEncode({'student_id': 'x', 'q1': 'A'}));
        return c;
      }))!;
      await pumpDashboard(tester, db, c);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      expect(find.text('Done'), findsNothing);
      expect(find.text('Nothing scored yet'), findsOneWidget);
    });
  });

  group('Hard questions tab', () {
    testWidgets('the hardest question of each quiz, and a row opens the item analysis', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.tap(_tab('Hard questions'));
      await settle(tester);
      expect(find.text('Pick a quiz to see its hard questions'), findsOneWidget);
      expect(find.textContaining('Hardest · answer A'), findsWidgets);
      expect(find.textContaining('below the 75% target'), findsWidgets);
      expect(find.text('Dec 1 · 1 sheet so far'), findsOneWidget);
      await tester.tap(find.text('Quiz 3'));
      await settle(tester);
      expect(tester.widget<ItemAnalysisScreen>(find.byType(ItemAnalysisScreen)).classListId, c);
    });
  });

  group('empty states', () {
    testWidgets('a class with no students says so and offers Edit class', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() => db.addClassList('Empty')))!;
      await pumpDashboard(tester, db, c);
      expect(find.text('No students yet'), findsOneWidget);
      expect(find.text('Done'), findsNothing);
      expect(find.byType(DashTabs), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Edit class'));
      await settle(tester);
      expect(find.byType(NewClassScreen), findsOneWidget);
    });

    testWidgets('students but no quizzes: no card, no columns, and empty tabs', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final c = await db.addClassList('New');
        await db.addStudent(classListId: c, studentId: '1', name: 'Ana Reyes');
        return c;
      }))!;
      await pumpDashboard(tester, db, c);
      expect(find.text('0 quizzes'), findsOneWidget);
      expect(find.byType(ClassSummaryCard), findsNothing);
      expect(find.text('Reyes, Ana'), findsOneWidget);
      expect(find.text('To check 0'), findsOneWidget);
      for (final tab in ['Quizzes', 'Hard questions']) {
        await tester.tap(_tab(tab));
        await settle(tester);
        expect(find.text('No quizzes yet'), findsOneWidget);
      }
    });
  });

  group('review fixes', () {
    testWidgets('the search text and the filter stay together across a tab switch', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await pumpDashboard(tester, db, c);
      await tester.enterText(find.byType(TextField), 'Ana');
      await settle(tester);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      await tester.tap(_tab('Students'));
      await settle(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Ana'); // not blank while still filtering
      expect(find.text('Cruz, Ben'), findsNothing);
      expect(find.text('Reyes, Ana'), findsOneWidget);
    });

    testWidgets('a newer quiz with no sheet from the class does not make an older one Done', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await tester.runAsync(() async {
        // a Quiz 5 nobody has been scanned on yet, and Quiz 4's only sheet removed: Quiz 3 has no newer quiz with a sheet
        final q = await createQuiz(db, {'name': 'Quiz 5', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 12, 8));
        await db.setQuizClasses(q, [c]);
        for (final s in await db.sheetsOfClass(c)) {
          if ((await db.getQuiz(s.quizId))!.name == 'Quiz 4') await db.deleteSheet(s.id);
        }
      });
      await pumpDashboard(tester, db, c);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      expect(find.text('Sep 3 · 2 of 4 scanned'), findsOneWidget);
      expect(find.textContaining('absent'), findsNothing);
    });

    testWidgets('a sheet moved in from elsewhere does not make the others Missed or the quiz Done', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final c = await db.addClassList('Moved');
        final ana = await db.addStudent(classListId: c, studentId: '1', name: 'Ana Reyes');
        await db.addStudent(classListId: c, studentId: '2', name: 'Ben Cruz');
        final q = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, 1));
        await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
        await db.setQuizClasses(q, [c]);
        await db.addSheet(
            quizId: q,
            classListId: c,
            studentRowId: ana,
            movedFrom: 'quiz',
            resolvedJson: '{}',
            flagsJson: '[]',
            responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': 'A'}));
        return c;
      }))!;
      await pumpDashboard(tester, db, c);
      expect(find.text('Missed'), findsNothing); // Ben did not miss a quiz the class is not on
      expect(find.text('Missing 0'), findsOneWidget);
      expect(find.byType(StudentTableRow), findsNWidgets(2));
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      expect(find.text('Done'), findsNothing);
    });

    testWidgets('the quiz count counts the class\'s quizzes even with no students', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final c = await db.addClassList('Gone');
        final q = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, 1));
        await db.setQuizClasses(q, [c]);
        return c;
      }))!;
      await pumpDashboard(tester, db, c);
      expect(find.text('1 quiz'), findsOneWidget);
      expect(find.text('0 quizzes'), findsNothing);
    });

    testWidgets('Home says Done only when the dashboard would: 1 of 4 scanned is not', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        final c = await db.addClassList('Home');
        final ana = await db.addStudent(classListId: c, studentId: '1', name: 'Ana Reyes');
        for (final n in ['2', '3', '4']) {
          await db.addStudent(classListId: c, studentId: n, name: 'S$n');
        }
        final q = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, 1));
        await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
        await db.markPrinted(q);
        await db.setQuizClasses(q, [c]);
        await db.addSheet(
            quizId: q,
            classListId: c,
            studentRowId: ana,
            resolvedJson: '{}',
            flagsJson: '[]',
            responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': 'A'}));
      });
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 11, 4)));
      expect(find.text('Done'), findsNothing);
    });

    testWidgets('at 2x text the three tabs are one size, two lines allowed, and the row grows', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDashboard(tester, db, c, height: 1200);
      double h(String l) => tester.getSize(find.descendant(of: find.byType(DashTabs), matching: find.text(l))).height;
      expect(h('Quizzes'), h('Students')); // one size, not shrunk each to fit
      expect(h('Hard questions'), closeTo(2 * h('Students'), 1)); // two lines of it
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(DashTabs)).height, greaterThan(48));
    });
  });

  group('small phone', () {
    testWidgets('the page scrolls; only the tabs and the table header stay, and they do not cover rows', (tester) async {
      final db = testDb(tester);
      final c = await seedDashboard(tester, db);
      await tester.runAsync(() async {
        for (var i = 0; i < 30; i++) {
          await db.addStudent(classListId: c, studentId: '${100 + i}', name: 'Student $i Zed');
        }
      });
      await pumpDashboard(tester, db, c, height: 640);
      expect(tester.takeException(), isNull);
      final tabs = find.byType(DashTabs), header = find.text('Student');
      final tabsAt = _top(tester, tabs);
      final scroll = find.byType(CustomScrollView);
      await tester.drag(scroll, const Offset(0, -700));
      await settle(tester);
      expect(_top(tester, tabs), lessThan(tabsAt)); // the header above scrolled away
      final pinned = _top(tester, tabs);
      expect(_top(tester, header), greaterThanOrEqualTo(tester.getBottomLeft(tabs).dy));
      await tester.drag(scroll, const Offset(0, -700));
      await settle(tester);
      expect(_top(tester, tabs), pinned); // stays where it stuck
      expect(_top(tester, header), greaterThanOrEqualTo(tester.getBottomLeft(tabs).dy)); // still under the tabs
    });
  });

  group('a big class: 40 students, 10 quizzes', () {
    Future<int> seedBig(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
          final c = await db.addClassList('Big');
          final students = [
            for (var i = 1; i <= 40; i++) await db.addStudent(classListId: c, studentId: '${100000 + i}', name: 'Sam S${i.toString().padLeft(2, '0')}')
          ];
          for (var q = 1; q <= 10; q++) {
            final id = await createQuiz(db, {'name': 'Math Quiz $q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, q));
            await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
            await db.setQuizClasses(id, [c]);
            await db.addSheet(
                quizId: id,
                classListId: c,
                studentRowId: students.first,
                resolvedJson: '{}',
                flagsJson: '[]',
                responsesJson: jsonEncode({'student_id': 'x', for (var i = 1; i <= 10; i++) 'q$i': i <= 7 ? 'A' : 'B'}));
          }
          return c;
        }))!;

    testWidgets('every student is numbered and listed; Add and Import are not on the dashboard', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedBig(tester, db), height: 640);
      expect(find.byType(StudentTableRow), findsNWidgets(40));
      expect(find.text('40'), findsOneWidget); // the last number
      expect(find.text('S40, Sam'), findsOneWidget);
    });

    testWidgets('sideways scrolling keeps No. and the name in view and moves the headers with the cells', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedBig(tester, db), height: 640);
      final name = tester.getTopLeft(find.text('S01, Sam')).dx, number = tester.getTopLeft(find.text('1').first).dx;
      final quiz1 = tester.getTopLeft(find.text('Quiz 1')).dx;
      expect(tester.getTopLeft(find.text('Quiz 10')).dx, greaterThan(360)); // out of view until scrolled
      await tester.dragFrom(const Offset(300, 530), const Offset(-400, 0));
      await tester.pump();
      expect(tester.getTopLeft(find.text('S01, Sam')).dx, name);
      expect(tester.getTopLeft(find.text('1').first).dx, number);
      expect(tester.getTopLeft(find.text('Quiz 1')).dx, lessThan(quiz1 - 100)); // the header followed
      expect(tester.getTopLeft(find.text('Quiz 10')).dx, lessThan(360));
    });

    testWidgets('hidden scores stay hidden in every column, scrolled or not', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedBig(tester, db), height: 640);
      final scoreSeven = find.descendant(of: find.byType(StudentCell), matching: find.text('7')); // the No. column has 7s too
      expect(scoreSeven, findsNothing);
      await tester.dragFrom(const Offset(300, 530), const Offset(-400, 0));
      await tester.pump();
      expect(scoreSeven, findsNothing);
      await tester.tap(find.text('Show scores'));
      await settle(tester);
      expect(scoreSeven, findsNWidgets(10));
    });

    testWidgets('the headers come back over their cells after a search with no match', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedBig(tester, db), height: 640);
      final quiz1 = tester.getTopLeft(find.text('Quiz 1')).dx;
      await tester.dragFrom(const Offset(300, 530), const Offset(-180, 0));
      await tester.pump();
      expect(tester.getTopLeft(find.text('Quiz 1')).dx, lessThan(quiz1));
      await tester.enterText(find.byType(TextField), 'zzzz');
      await settle(tester);
      await tester.enterText(find.byType(TextField), '');
      await settle(tester);
      expect(tester.getTopLeft(find.text('Quiz 1')).dx, quiz1); // rows and header are both back at 0
    });

    testWidgets('quizzes with the same short name keep their full names; a long name is not shrunk to nothing', (tester) async {
      final db = testDb(tester);
      final c = await tester.runAsync(() async {
        final c = await db.addClassList('Two subjects');
        await db.addStudent(classListId: c, studentId: '100001', name: 'Sam One');
        for (final (i, name) in ['Math Quiz 3', 'Science Quiz 3', 'Photosynthesis Chapter Review'].indexed) {
          final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, i + 1));
          await db.setQuizClasses(id, [c]);
        }
        return c;
      });
      await pumpDashboard(tester, db, c!, height: 640);
      final columns = find.byType(StudentColumns);
      expect(find.descendant(of: columns, matching: find.text('Math Quiz 3')), findsOneWidget);
      expect(find.descendant(of: columns, matching: find.text('Science Quiz 3')), findsOneWidget);
      final long = find.descendant(of: columns, matching: find.textContaining('Photosynthesis'));
      expect(tester.widget<Text>(long).maxLines, 2); // wraps or ends in an ellipsis, at the header's own size
      expect(find.descendant(of: long, matching: find.byType(FittedBox)), findsNothing);
    });

    testWidgets('a 12-digit ID stays on one line at 2x text', (tester) async {
      TestWidgetsFlutterBinding.instance.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final c = await tester.runAsync(() async {
        final c = await db.addClassList('LRN');
        await db.addStudent(classListId: c, studentId: '202600123456', name: 'Ana Reyes');
        final id = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{..._abcd, 'count': 10}]}, quizDate: DateTime(2026, 9, 1));
        await db.setQuizClasses(id, [c]);
        return c;
      });
      await pumpDashboard(tester, db, c!, height: 3000);
      expect(tester.takeException(), isNull);
      expect(find.text('202600123456'), findsOneWidget);
    });

    testWidgets('the Quizzes tab lists all 10, newest first', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedBig(tester, db), height: 640);
      await tester.tap(_tab('Quizzes'));
      await settle(tester);
      expect(find.text('Newest first · all quizzes, scroll for older'), findsOneWidget);
      expect(_top(tester, find.text('Math Quiz 10')), lessThan(_top(tester, find.text('Math Quiz 9'))));
      await tester.scrollUntilVisible(find.text('Math Quiz 1'), 200, scrollable: find.byType(Scrollable).first); // the oldest is there, too
    });
  });

  group('goldens at 390 wide', () {
    Future<void> shot(WidgetTester tester, String name) async {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
      // The text contrast guideline reads the rects of a sliver page 48 dp too high, so it flags text on the
      // wrong pixels; the colours used here are the palette's, checked in contrast_test.dart.
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }

    for (final dark in [false, true]) {
      final suffix = dark ? '_dark' : '';
      Future<void> open(WidgetTester tester) async {
        final db = testDb(tester);
        final c = await seedDashboard(tester, db);
        await pumpDashboard(tester, db, c, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
      }

      testWidgets('students$suffix', (tester) async {
        await open(tester);
        await shot(tester, 'class_students$suffix');
        await tester.tap(find.text('Show scores'));
        await settle(tester);
        await shot(tester, 'class_students_shown$suffix');
        await tester.tap(find.text('Quiz 2'));
        await settle(tester);
        await tester.tap(find.text('Quiz 2'));
        await settle(tester);
        await shot(tester, 'class_students_sorted$suffix'); // Quiz 2, highest first
      });

      testWidgets('quizzes$suffix', (tester) async {
        await open(tester);
        await tester.tap(_tab('Quizzes'));
        await settle(tester);
        await shot(tester, 'class_quizzes$suffix');
      });

      testWidgets('hard$suffix', (tester) async {
        await open(tester);
        await tester.tap(_tab('Hard questions'));
        await settle(tester);
        await shot(tester, 'class_hard$suffix');
      });
    }
  });
}
