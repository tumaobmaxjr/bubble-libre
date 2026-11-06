import 'package:drift/drift.dart' show Value;
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/home_shell.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/widgets/ruled.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'results_screen_test.dart' show seed;
import 'scan_helpers.dart';

Future<void> scoresOn(WidgetTester tester, AppDb db) =>
    tester.runAsync(() => db.setPref('show_scores_in_lists', 'true')).then((_) {});

/// A marked quiz (past date, printed, everyone scanned): Ben's sheet is to check.
Future<(int, int)> marked(WidgetTester tester, AppDb db, {bool check = true}) async {
  final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 10, check), ('3', 'Cy Lim', 15, false)]);
  await tester.runAsync(() async {
    await db.setQuizDate(quiz, DateTime(2026, 10, 20));
    await db.markPrinted(quiz);
  });
  return (quiz, list);
}

void main() {
  setUpAll(loadBundledFont);
  final today = DateTime(2026, 11, 4);

  group('bottom bar', () {
    testWidgets('bar_is_quizzes_scan_classes', (tester) async {
      await pumpScreen(tester, testDb(tester), const HomeShell());
      expect(find.byKey(const Key('scan-button')), findsOneWidget);
      expect(find.text('Classes'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('tab-bar')), matching: find.text('Quizzes')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('tab-bar')), matching: find.text('Settings')), findsNothing);
      expect(tester.getSize(find.byKey(const Key('scan-button'))).width, greaterThanOrEqualTo(44));
    });

    testWidgets('scan_opens_any_quiz_scanner', (tester) async {
      final db = testDb(tester);
      await marked(tester, db);
      await pumpScreen(tester, db, const HomeShell(), overrides: scanOverrides([]));
      await tester.tap(find.byKey(const Key('scan-button')));
      await settle(tester);
      expect(tester.widget<ScanScreen>(find.byType(ScanScreen)).quizId, isNull);
    });

    testWidgets('scan_with_no_quizzes_says_make_one', (tester) async {
      await pumpScreen(tester, testDb(tester), const HomeShell(), overrides: scanOverrides([]));
      await tester.tap(find.byKey(const Key('scan-button')));
      await settle(tester);
      expect(find.byType(ScanScreen), findsNothing);
      expect(find.text('Make a quiz first, then scan its sheets.'), findsOneWidget);
    });

    testWidgets('gear_opens_settings_with_back', (tester) async {
      await pumpScreen(tester, testDb(tester), const HomeShell());
      await tester.tap(find.byTooltip('Settings'));
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byTooltip('New quiz'), findsOneWidget);
    });
  });

  group('Home and Quiz', () {
    for (final on in [false, true]) {
      testWidgets('home_marked_row_shows_status_not_score${on ? ', with the switch on' : ''}', (tester) async {
        final db = testDb(tester);
        await marked(tester, db);
        final (_, _) = await seed(tester, db, [('1', 'Dee Go', 18, false)], name: 'Clean quiz', className: 'B');
        await tester.runAsync(() async => db.setQuizDate(2, DateTime(2026, 10, 21)));
        // The newest scan still has a student to go, so it is Home's card and the other rows are plain.
        await seed(tester, db, [('1', 'Eve Ong', 18, false), ('2', 'Fay Lo', null, false)], name: 'Card quiz', className: 'C');
        if (on) await scoresOn(tester, db);
        await pumpScreen(tester, db, QuizzesScreen(today: today));
        expect(find.text('1 to check'), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
      });
    }

    testWidgets('quiz_class_row_shows_status', (tester) async {
      final db = testDb(tester);
      final (quiz, _) = await marked(tester, db);
      await tester.runAsync(() async => db.setQuizClasses(quiz, [...await db.classesOf(quiz), await db.addClassList('Empty class')]));
      await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 1000);
      expect(find.textContaining('%'), findsNothing);
      expect(find.byTooltip('1 sheet to check'), findsOneWidget);
      expect(find.text('Not started'), findsOneWidget);
    });
  });

  group('Results', () {
    Future<(int, int)> withTags(WidgetTester tester, AppDb db) async {
      final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 10, true), ('3', 'Cy Lim', 15, false)]);
      await tester.runAsync(() async {
        final students = await db.studentsIn(list);
        await db.removeStudent(students.firstWhere((s) => s.name == 'Cy Lim').id);
        final sheet = (await db.sheetsFor(quiz)).first;
        await (db.update(db.sheets)..where((s) => s.id.equals(sheet.id))).write(const SheetsCompanion(movedFrom: Value('quiz')));
      });
      return (quiz, list);
    }

    testWidgets('results_hides_scores_by_default', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('18/20'), findsNothing);
      expect(find.text('15/20'), findsNothing);
      expect(find.text('••'), findsNWidgets(2)); // Ana and Cy; Ben's row says Check
      expect(find.byIcon(Icons.visibility_off_outlined), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp('Score hidden')), findsNWidgets(2));
      expect(find.text('Check'), findsWidgets); // the strip says it too
      expect(find.text('Moved here'), findsOneWidget);
      expect(find.text('Removed'), findsOneWidget);
      handle.dispose();
      expect(find.descendant(of: find.byType(RuledRow), matching: find.byIcon(Icons.check)), findsNothing); // passed and below-pass marks say the score too
      expect(find.descendant(of: find.byType(RuledRow), matching: find.byIcon(Icons.close)), findsNothing);
      expect(find.text('Score'), findsNothing); // sorting by score would rank them
    });

    testWidgets('results_show_button_lasts_one_visit', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      await tester.tap(find.text('Show scores'));
      await settle(tester);
      expect(find.text('18/20'), findsOneWidget);
      expect(find.text('••'), findsNothing);
      expect(find.text('Show scores'), findsNothing);
      await pumpScreen(tester, db, const SizedBox());
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list)); // a new visit
      expect(find.text('18/20'), findsNothing);
      expect(find.text('Show scores'), findsOneWidget);
    });

    testWidgets('results_shows_scores_and_no_button_when_the_switch_is_on', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      await scoresOn(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('18/20'), findsOneWidget);
      expect(find.text('Show scores'), findsNothing);
    });

    testWidgets('results_class_numbers_stay_visible', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('Average'), findsOneWidget);
      expect(find.textContaining('70s ▲ pass'), findsOneWidget);
      expect(find.textContaining('%'), findsWidgets);
    });

    testWidgets('exports_unchanged', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      final shared = <String>[];
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list),
          overrides: [shareCsvProvider.overrideWithValue((csv, _) async => shared.add(csv))]);
      await tester.tap(find.byTooltip('Export results'));
      await settle(tester);
      expect(shared.single, contains('Ana Reyes,1,18,20,90'));
    });
  });

  group('Classes and Settings', () {
    testWidgets('class_list_no_average_when_off', (tester) async {
      final db = testDb(tester);
      final (_, list) = await marked(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ClassListScreen(classListId: list), height: 844);
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('Average'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('1 sheet to check')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('class_list_average_when_on', (tester) async {
      final db = testDb(tester);
      final (_, list) = await marked(tester, db);
      await scoresOn(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: list), height: 844);
      expect(find.text('90%'), findsOneWidget);
      expect(find.text('Average'), findsOneWidget);
    });

    testWidgets('switch_defaults_off_after_upgrade', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const SettingsScreen());
      expect(tester.widget<Switch>(find.byKey(const Key('show-scores-switch'))).value, isFalse);
      await tester.tap(find.text('Show scores in lists'));
      await settle(tester);
      expect(tester.widget<Switch>(find.byKey(const Key('show-scores-switch'))).value, isTrue);
      expect((await tester.runAsync(() => db.getPref('show_scores_in_lists'))), 'true');
    });
  });
}
