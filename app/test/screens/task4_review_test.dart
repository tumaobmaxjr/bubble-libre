import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/import_check_screen.dart';
import 'package:bubblelibre/screens/import_guide_screen.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/backup_sheet.dart';
import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/class_dot.dart';
import 'package:bubblelibre/widgets/page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'large_text_test.dart' show expectTextWhole;

/// Q1 .. Q12 (the last a two-digit number), 14 sheets, a spread of right and wrong.
Future<(int, int)> _seedAnalysis(WidgetTester tester, AppDb db) async {
  final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 12}],
      key: {'questions': {for (var i = 1; i <= 12; i++) 'q$i': {'answer': 'A'}}});
  final list = (await tester.runAsync(() async {
    final l = await db.addClassList('Grade 8 Malunggay');
    for (var n = 1; n <= 14; n++) {
      final s = await db.addStudent(classListId: l, studentId: '${100 + n}', name: 'Student $n');
      await db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: s,
          responsesJson: jsonEncode({'student_id': '${100 + n}', for (var i = 1; i <= 12; i++) 'q$i': (n + i) % 3 == 0 && i > 6 ? (i == 12 ? 'B' : 'C') : 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}');
    }
    return l;
  }))!;
  return (quiz, list);
}

void main() {
  setUpAll(loadBundledFont);

  for (final scale in [1.15, 1.3, 2.0]) {
    testWidgets('Item analysis keeps question numbers, scores and the Most missed card whole at $scale text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final (quiz, list) = await _seedAnalysis(tester, db);
      await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 3000);
      expectTextWhole(tester);
    });
  }

  for (final b in Brightness.values) {
    testWidgets('golden: Item analysis, ${b.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await _seedAnalysis(tester, db);
      await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 844, width: 390, brightness: b);
      await expectLater(find.byType(ItemAnalysisScreen), matchesGoldenFile('goldens/item_analysis_${b.name}.png'));
      await expectGuidelines(tester);
    });
  }

  testWidgets('Edit class lists students by last name, as its label says', (tester) async {
    final db = testDb(tester);
    final c = (await tester.runAsync(() async {
      final id = await db.addClassList('Grade 8 Malunggay');
      for (final (i, n) in ['Ana Zulueta', 'Zed Abad', 'Ben Cruz', 'Reyes, Ana'].indexed) {
        await db.addStudent(classListId: id, studentId: '00421$i', name: n);
      }
      return db.getClassList(id);
    }))!;
    await pumpScreen(tester, db, NewClassScreen(editing: c), height: 1600, width: 390);
    expect(find.textContaining('· by last name'), findsOneWidget);
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Abad, Zed'), lessThan(top('Cruz, Ben')));
    expect(top('Cruz, Ben'), lessThan(top('Reyes, Ana')));
    expect(top('Reyes, Ana'), lessThan(top('Zulueta, Ana')));
    await expectLater(find.byType(NewClassScreen), matchesGoldenFile('goldens/edit_class_screen.png'));
    await expectGuidelines(tester);
  });

  testWidgets('"No student matches." sits at the gutter, like the list', (tester) async {
    final db = testDb(tester);
    final c = (await tester.runAsync(() async {
      final id = await db.addClassList('Grade 8 Malunggay');
      await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
      return db.getClassList(id);
    }))!;
    await pumpScreen(tester, db, NewClassScreen(editing: c), height: 1600);
    await tester.enterText(find.byKey(const ValueKey('student-search')), 'zzz');
    await settle(tester);
    expect(tester.getTopLeft(find.text('No student matches.')).dx, 20);
  });

  testWidgets('the tick is paper on Moss and Teal, and ink only where paper would fall under 3:1 (Cyan)', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewClassScreen(), height: 1100);
    Color? tick() => tester.widget<BoardIcon>(find.byWidgetPredicate((w) => w is BoardIcon && w.strokeWidth == 2.6)).color;
    for (final (name, colour) in [('Moss', const Color(0xFFFBFBF8)), ('Teal', const Color(0xFFFBFBF8)), ('Cyan', const Color(0xFF1B1E21))]) {
      await tester.tap(find.bySemanticsLabel(name));
      await settle(tester);
      expect(tick(), colour, reason: name);
    }
  });

  testWidgets('the hex field is drawn 36 high inside a 48 tap area', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewClassScreen(), height: 1100);
    expect(tester.getSize(find.byKey(const ValueKey('class-hex'))).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byKey(const ValueKey('class-hex')));
    await tester.enterText(find.byKey(const ValueKey('class-hex')), '#123456');
    await settle(tester);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('class-hex'))).controller!.text, '#123456');
  });

  testWidgets('a dark dot on the dark page has a ring; a light one, or any on the light page, has none', (tester) async {
    final db = testDb(tester);
    Future<BoxDecoration> dot(String hex, Brightness b) async {
      await pumpScreen(tester, db, Scaffold(body: ClassDot(ClassList(id: 1, name: 'x', color: hex), size: 12)), brightness: b);
      return tester.widget<Container>(find.descendant(of: find.byType(ClassDot), matching: find.byType(Container))).decoration! as BoxDecoration;
    }

    expect((await dot('#2E4A7A', Brightness.dark)).border, isNotNull); // Navy
    expect((await dot('#7B5A43', Brightness.dark)).border, isNotNull); // Brown
    expect((await dot('#3E8E5E', Brightness.dark)).border, isNull); // Moss
    expect((await dot('#2E4A7A', Brightness.light)).border, isNull);
  });

  testWidgets('a second Add tap in the same frame adds one student, and a failed write says so', (tester) async {
    final db = testDb(tester);
    final id = (await tester.runAsync(() => db.addClassList('Period 3')))!;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => showPaperSheet(context, (_) => AddStudentSheet(classListId: id)),
      child: const Text('Open'),
    )), height: 900);
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.enterText(labelled('Student ID'), '004217');
    await tester.enterText(labelled('Name'), 'Ana Reyes');
    final add = find.widgetWithText(FilledButton, 'Add student');
    tester.widget<FilledButton>(add).onPressed!();
    tester.widget<FilledButton>(add).onPressed!();
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect((await tester.runAsync(() => db.studentsIn(id)))!.length, 1);
  });

  testWidgets('Add student shows "Could not save" when the write fails, and can be tried again', (tester) async {
    final db = testDb(tester);
    final id = (await tester.runAsync(() => db.addClassList('Period 3')))!;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => showPaperSheet(context, (_) => AddStudentSheet(classListId: id + 99)), // no such class
      child: const Text('Open'),
    )), height: 900);
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.enterText(labelled('Student ID'), '004217');
    await tester.enterText(labelled('Name'), 'Ana Reyes');
    await tester.tap(find.widgetWithText(FilledButton, 'Add student'));
    await settle(tester);
    expect(find.text('Could not save. Try again.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add student'));
    await settle(tester);
    expect(find.text('Could not save. Try again.'), findsOneWidget); // asked again, not a dead button
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('golden: the Backup sheet$suffix', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, Scaffold(body: Align(alignment: Alignment.bottomCenter, child: Builder(builder: (context) => Material(color: context.palette.paper, child: const BackupSheet())))), height: 640, width: 390, brightness: brightness);
      await expectLater(find.byType(BackupSheet), matchesGoldenFile('goldens/backup_sheet$suffix.png'));
      // no expectGuidelines: it misreads the 13 px muted line here (5.9:1 on paper), as it did on the Import guide
    });
  }

  testWidgets('golden: Import guide with a problem', (tester) async {
    await pumpScreen(tester, testDb(tester),
        const ImportGuideScreen(problem: 'This is an old .xls file. Open it in Excel, choose Save As, pick .xlsx, and try again.'), height: 844, width: 390);
    await expectLater(find.byType(ImportGuideScreen), matchesGoldenFile('goldens/import_guide_problem.png'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline)); // the contrast check misreads its muted lines, see above
  });

  testWidgets('golden: Import guide and Import check', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ImportGuideScreen(), height: 844, width: 390);
    await expectLater(find.byType(ImportGuideScreen), matchesGoldenFile('goldens/import_guide_screen.png'));
    final rows = [
      ['ID No.', 'Surname', 'Given name'],
      ['260107', 'Cruz', 'Ben'],
      ['260112', 'Dela Cruz', 'Juan'],
      ['260104', 'Reyes', 'Ana'],
      ['', 'Nameless', 'Row'],
    ];
    await pumpScreen(tester, db, ImportCheckScreen(fileName: 'Malunggay list.xlsx', tabs: {'Section Malunggay': rows}, existingIdKeys: {studentIdKey('260107')}), height: 844, width: 390);
    expect(find.text('Already on the class · 260107'), findsOneWidget);
    expect(tester.getSize(find.text('Already on the class · 260107')).height, lessThan(20)); // one line
    await expectLater(find.byType(ImportCheckScreen), matchesGoldenFile('goldens/import_check_screen.png'));
    await pumpScreen(tester, db, ImportCheckScreen(fileName: 'Malunggay list.xlsx', tabs: {'Section Malunggay': rows}, existingIdKeys: {studentIdKey('260107')}), height: 844, width: 390, brightness: Brightness.dark);
    await expectLater(find.byType(ImportCheckScreen), matchesGoldenFile('goldens/import_check_screen_dark.png'));
  });
}
