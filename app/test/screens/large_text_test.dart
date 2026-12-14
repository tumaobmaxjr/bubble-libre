import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_dashboard/parts.dart' show DashTabs;
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/import_check_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/screens/student_report_screen.dart';
import 'package:bubblelibre/widgets/delete_quiz_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'class_dashboard_test.dart' show seedDashboard;
import 'harness.dart';

/// No overflow, no word broken across lines, no line clipped. Ellipsized text (a set maxLines) is meant to be cut.
void expectTextWhole(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  for (final e in find.byType(RichText).evaluate()) {
    final text = e.widget as RichText, box = e.renderObject! as RenderParagraph;
    if (text.maxLines != null) continue;
    final what = text.text.toPlainText();
    expect(box.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(box.size.width + 0.5), reason: 'a word is broken: "$what"');
    expect(box.getMinIntrinsicHeight(box.size.width), lessThanOrEqualTo(box.size.height + 0.5), reason: 'clipped: "$what"');
  }
}

Future<void> _open(WidgetTester tester, AppDb db, double height, Widget screen) async {
  await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
    child: const Text('Open'),
  )), height: height);
  await tester.tap(find.text('Open'));
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  // 640 is a small phone; 3000 builds every row of the list, which 640 only reaches by scrolling.
  for (final height in [640.0, 3000.0]) {
    group('at 2x text, 360 dp wide and $height high', () {
      setUp(() {
        TestWidgetsFlutterBinding.instance.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearTextScaleFactorTestValue);
      });

      testWidgets('New quiz', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.addClassList('Grade 8 Malunggay'));
        await _open(tester, db, height, NewQuizScreen(today: DateTime(2026, 9, 30))); // Wed, Sep 30: about the widest date
        expectTextWhole(tester);
        if (height > 640) {
          await tester.tap(find.text('Custom').first);
          await settle(tester);
          expectTextWhole(tester);
          for (final box in ['Classes', 'Answer key', 'More options']) {
            await tester.tap(find.text(box));
            await settle(tester);
          }
          expectTextWhole(tester);
        }
      });

      testWidgets('Class dashboard, on each tab', (tester) async {
        final db = testDb(tester);
        final c = await seedDashboard(tester, db);
        await pumpScreen(tester, db, ClassListScreen(classListId: c), height: height);
        expectTextWhole(tester);
        // on a small phone at 2x the tabs start below the fold: the page scrolls to them
        if (height < 1000) await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await settle(tester);
        for (final tab in ['Quizzes', 'Hard questions']) {
          await tester.tap(find.descendant(of: find.byType(DashTabs), matching: find.text(tab)));
          await settle(tester);
          expectTextWhole(tester);
        }
      });

      testWidgets('Edit class, with students', (tester) async {
        final db = testDb(tester);
        final c = await seedDashboard(tester, db);
        final list = (await tester.runAsync(() => db.getClassList(c)))!;
        await _open(tester, db, height, NewClassScreen(editing: list));
        expectTextWhole(tester);
      });

      testWidgets('Settings, with Appearance on one line', (tester) async {
        final db = testDb(tester);
        await pumpScreen(tester, db, const SettingsScreen(), height: height);
        expect(tester.takeException(), isNull);
        expect(find.text('System'), findsOneWidget);
        final system = tester.renderObject<RenderParagraph>(find.text('System'));
        expect(system.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(system.size.width + 0.5));
      });

      testWidgets('Student report', (tester) async {
        final db = testDb(tester);
        final c = await seedDashboard(tester, db);
        final student = (await tester.runAsync(() => db.studentsIn(c)))!.first.id;
        await _open(tester, db, height, StudentReportScreen(studentRowId: student));
        expectTextWhole(tester);
      });

      testWidgets('Import check', (tester) async {
        final db = testDb(tester);
        await _open(tester, db, height, ImportCheckScreen(fileName: 'Malunggay list.xlsx', tabs: const {
          'Section': [['ID No.', 'Surname', 'Given name'], ['260107', 'Cruz', 'Ben'], ['260112', 'Dela Cruz', 'Juan']],
        }, existingIdKeys: {studentIdKey('260107')}));
        expectTextWhole(tester);
      });

      testWidgets('New class', (tester) async {
        final db = testDb(tester);
        await _open(tester, db, height, const NewClassScreen());
        expectTextWhole(tester);
      });

      testWidgets('Edit quiz with sheets', (tester) async {
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
        await tester.runAsync(() async {
          final a = await db.addClassList('Grade 8 Malunggay');
          await db.setQuizClasses(id, [a]);
          await db.setQuizDate(id, DateTime(2026, 11, 4));
          await db.markPrinted(id);
          await db.addSheet(quizId: id, classListId: a, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        });
        await _open(tester, db, height, EditQuizScreen(quizId: id));
        expectTextWhole(tester);
      });

      testWidgets('Edit quiz with sections', (tester) async {
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Mixed', [{'type': 'true_false', 'count': 10}, {...abcd, 'count': 20}]);
        await _open(tester, db, height, EditQuizScreen(quizId: id));
        expectTextWhole(tester);
      });

      testWidgets('Sections', (tester) async {
        final db = testDb(tester);
        await _open(tester, db, height, const SectionsEditorScreen(
          heading: 'New quiz · Math Quiz 4',
          base: {'paper': 'a4', 'student_id_digits': 6},
          sections: [{'type': 'true_false', 'count': 10}, {...abcd, 'count': 20}],
          passPercent: 70,
        ));
        expectTextWhole(tester);
      });

      testWidgets('Answer key, past Q10', (tester) async {
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 12}, {'type': 'true_false', 'count': 2}]);
        await _open(tester, db, height, KeyScreen(quizId: id, start: KeyStart.typeIn));
        expectTextWhole(tester);
        await tester.scrollUntilVisible(find.text('Q10'), 300, scrollable: find.byType(Scrollable).first); // rows past Q10 too
        await settle(tester);
        expectTextWhole(tester);
      });

      testWidgets('the delete sheet', (tester) async {
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
        await tester.runAsync(() async {
          final a = await db.addClassList('Grade 8 Malunggay'), b = await db.addClassList('Grade 8 Kamagong');
          await db.setQuizClasses(id, [a, b]);
          await db.addSheet(quizId: id, classListId: a, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        });
        await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
          onPressed: () => showDeleteQuizSheet(context, id),
          child: const Text('Open'),
        )), height: height);
        await tester.tap(find.text('Open'));
        await settle(tester);
        expect(find.text('Student summaries to redo'), findsOneWidget);
        expectTextWhole(tester);
      });
    });
  }
}
