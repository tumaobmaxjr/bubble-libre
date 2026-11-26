import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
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
import 'package:bubblelibre/widgets/paper_switch.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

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

    testWidgets('a double tap on Scan opens one scanner', (tester) async {
      final db = testDb(tester);
      await marked(tester, db);
      await pumpScreen(tester, db, const HomeShell(), overrides: scanOverrides([]));
      final press = tester.widget<IconButton>(find.byKey(const Key('scan-button'))).onPressed!;
      press(); // two taps before the first has opened anything
      press();
      await settle(tester);
      expect(find.byType(ScanScreen), findsOneWidget);
      await tester.binding.handlePopRoute(); // the phone's back button
      await settle(tester);
      expect(find.byType(ScanScreen), findsNothing); // one back lands on Home, not on a second scanner
    });

    testWidgets('coming back from Scan keeps the tab', (tester) async {
      final db = testDb(tester);
      await marked(tester, db);
      await pumpScreen(tester, db, const HomeShell(), overrides: scanOverrides([]));
      await tester.tap(find.text('Classes'));
      await settle(tester);
      await tester.tap(find.byKey(const Key('scan-button')));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Import Excel'), findsOneWidget);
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
      expect(find.text('Hide scores'), findsOneWidget); // a toggle: tap again to hide
      await pumpScreen(tester, db, const SizedBox());
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list)); // a new visit
      expect(find.text('18/20'), findsNothing);
      expect(find.text('Show scores'), findsOneWidget);
    });

    testWidgets('results_shows_scores_and_can_hide_them_when_the_switch_is_on', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      await scoresOn(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('18/20'), findsOneWidget);
      expect(find.text('Show scores'), findsNothing);
      await tester.tap(find.text('Hide scores')); // same as the dashboard
      await settle(tester);
      expect(find.text('18/20'), findsNothing);
      expect(find.text('Show scores'), findsOneWidget);
    });

    testWidgets('results_class_numbers_stay_visible', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await withTags(tester, db);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('Average'), findsOneWidget);
      expect(find.textContaining('70s \uFFFC pass'), findsOneWidget);
      expect(find.textContaining('%'), findsWidgets);
    });

    testWidgets('exports_unchanged', (tester) async {
      final shared = <String>[];
      final overrides = [shareCsvProvider.overrideWithValue((csv, _) async {
        shared.add(csv);
        return ShareResultStatus.success;
      })];
      Future<String> csv(AppDb db, int quiz, int list) async {
        await pumpScreen(tester, db, ResultsScreen(key: UniqueKey(), quizId: quiz, classListId: list), overrides: overrides);
        await tester.tap(find.byTooltip('Export results'));
        await settle(tester);
        return shared.last;
      }

      final off = testDb(tester);
      final (q1, l1) = await withTags(tester, off);
      final on = testDb(tester);
      final (q2, l2) = await withTags(tester, on);
      await scoresOn(tester, on);
      final hidden = await csv(off, q1, l1);
      expect(hidden, contains('"Reyes, Ana",1,18,20,90')); // the score is in the file with the switch off
      expect(await csv(on, q2, l2), hidden);
    });

    testWidgets('the backup workbook has the same sheets with the switch on or off', (tester) async {
      final db = testDb(tester);
      await withTags(tester, db);
      Future<Map<String, List<int>>> parts(String name) async => (await tester.runAsync(() async {
            final path = '${Directory.systemTemp.path}/$name.xlsx';
            await writeBackupXlsx(db, path);
            final zip = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
            File(path).deleteSync();
            // The database part holds the switch itself; every workbook sheet must match.
            return {for (final f in zip.files) if (f.name.startsWith('xl/worksheets/')) f.name: f.content as List<int>};
          }))!;
      final off = await parts('off');
      await scoresOn(tester, db);
      expect(off, isNotEmpty);
      expect(await parts('on'), off);
    });
  });

  group('Classes and Settings', () {
    testWidgets('class_list_no_scores_when_off', (tester) async {
      final db = testDb(tester);
      final (_, list) = await marked(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ClassListScreen(classListId: list), height: 844);
      expect(find.text('Cruz, Ben'), findsOneWidget);
      expect(find.text('Show scores'), findsOneWidget);
      expect(find.text('18'), findsNothing); // Ana's score
      expect(find.text('10'), findsNothing);
      expect(find.byType(ToCheckTile), findsOneWidget); // Ben's sheet is still marked
      expect(find.bySemanticsLabel(RegExp('Math Quiz 3, to check')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('class_list_scores_when_on, and the button lasts one visit', (tester) async {
      final db = testDb(tester);
      final (_, list) = await marked(tester, db);
      await scoresOn(tester, db);
      await pumpScreen(tester, db, ClassListScreen(classListId: list), height: 844);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('Hide scores'), findsOneWidget);
      await tester.tap(find.text('Hide scores'));
      await settle(tester);
      expect(find.text('18'), findsNothing);
      expect(find.text('Show scores'), findsOneWidget);
    });

    testWidgets('switch_defaults_off_after_upgrade', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const SettingsScreen());
      expect(tester.widget<PaperSwitch>(find.byKey(const Key('show-scores-switch'))).value, isFalse);
      await tester.tap(find.text('Show scores in lists'));
      await settle(tester);
      expect(tester.widget<PaperSwitch>(find.byKey(const Key('show-scores-switch'))).value, isTrue);
      expect((await tester.runAsync(() => db.getPref('show_scores_in_lists'))), 'true');
    });
  });
}
