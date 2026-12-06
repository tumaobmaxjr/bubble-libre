import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:drift/drift.dart' show Value;
import 'package:share_plus/share_plus.dart' show ShareResultStatus;
import 'package:flutter/material.dart' show InkWell, Icons, Brightness, ButtonStyleButton, Color, Container, FilledButton, LinearProgressIndicator, TextField;
import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart' show createQuiz;
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/charts.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

Map<String, dynamic> allA(int n) => {
      'questions': {for (var i = 1; i <= n; i++) 'q$i': {'answer': 'A'}}
    };

void main() {
  setUpAll(loadBundledFont);

  group('first run', () {
    const titles = ['Add your class', 'Make a quiz', 'Print, then scan'];
    const buttons = ['Add class', 'New quiz', 'Scan'];

    /// Which of the three step buttons are there, and which of them is filled.
    (String shown, String filled) steps(WidgetTester tester) => (
          [for (final b in buttons) if (find.ancestor(of: find.text(b), matching: find.bySubtype<ButtonStyleButton>()).evaluate().isNotEmpty) b].join(', '),
          [for (final b in buttons) if (find.widgetWithText(FilledButton, b).evaluate().isNotEmpty) b].join(', '),
        );

    Future<int> aClass(WidgetTester tester, AppDb db, {bool student = true}) async => (await tester.runAsync(() async {
          final c = await db.addClassList('Grade 8 Rizal');
          if (student) await db.addStudent(classListId: c, studentId: '004217', name: 'Ana');
          return c;
        }))!;

    Future<int> aQuiz(WidgetTester tester, AppDb db) => seedQuiz(tester, db, 'Math Quiz 1', [{...abcd, 'count': 10}]);

    testWidgets('an empty Home shows the three steps, the first one filled', (tester) async {
      final db = testDb(tester);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(find.text('GETTING STARTED'), findsOneWidget);
      for (final t in titles) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.text('Import from Excel or type names and IDs.'), findsOneWidget);
      expect(find.text('Pick the number of questions and print the answer sheet.'), findsOneWidget);
      expect(find.text('Students fill in the sheet. Then scan the stack with this phone.'), findsOneWidget);
      expect(find.textContaining('No quizzes yet'), findsNothing);
      expect(steps(tester), ('Add class, New quiz, Scan', 'Add class'));
      await expectGuidelines(tester);
      handle.dispose();
    });

    testWidgets('a class with no students leaves step 1 to do', (tester) async {
      final db = testDb(tester);
      await aClass(tester, db, student: false);
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(steps(tester), ('Add class, New quiz, Scan', 'Add class'));
    });

    testWidgets('a class whose only student was removed leaves step 1 to do', (tester) async {
      final db = testDb(tester);
      final c = await aClass(tester, db, student: false);
      await tester.runAsync(() async => db.removeStudent(await db.addStudent(classListId: c, studentId: '1', name: 'Left')));
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(steps(tester), ('Add class, New quiz, Scan', 'Add class'));
    });

    testWidgets('a class with a student ticks step 1 and fills New quiz', (tester) async {
      final db = testDb(tester);
      final handle = tester.ensureSemantics();
      await aClass(tester, db);
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(steps(tester), ('New quiz, Scan', 'New quiz'));
      expect(find.bySemanticsLabel('Step 1, Add your class, done'), findsOneWidget);
      await expectGuidelines(tester);
      handle.dispose();
    });

    testWidgets('a quiz with no class ticks step 2, and Add class stays filled', (tester) async {
      final db = testDb(tester);
      await aQuiz(tester, db);
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(steps(tester), ('Add class, Scan', 'Add class'));
      expect(find.text('Math Quiz 1'), findsOneWidget);
      expect(tester.getTopLeft(find.text('GETTING STARTED')).dy, lessThan(tester.getTopLeft(find.text('Coming up')).dy));
    });

    testWidgets('a class and a quiz leave only Scan, filled', (tester) async {
      final db = testDb(tester);
      await aClass(tester, db);
      await aQuiz(tester, db);
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900);
      expect(steps(tester), ('Scan', 'Scan'));
    });

    testWidgets('the first saved sheet takes the card away, as it comes', (tester) async {
      final db = testDb(tester);
      final c = await aClass(tester, db);
      final q = await aQuiz(tester, db);
      await pumpScreen(tester, db, const QuizzesScreen());
      await tester.runAsync(() => db.addSheet(quizId: q, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}'));
      await settle(tester);
      expect(find.text('GETTING STARTED'), findsNothing);
    });

    testWidgets('a database that already has sheets, as after a restore, never shows it', (tester) async {
      final db = testDb(tester);
      // sheets, and no student: step 1 is not done, and the card is still gone
      final c = await aClass(tester, db, student: false);
      final q = await aQuiz(tester, db);
      await tester.runAsync(() => db.addSheet(quizId: q, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}'));
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(find.text('GETTING STARTED'), findsNothing);
    });

    testWidgets('once a sheet has existed the card never comes back, even with everything deleted', (tester) async {
      final db = testDb(tester);
      final c = await aClass(tester, db);
      final q = await aQuiz(tester, db);
      await tester.runAsync(() => db.addSheet(quizId: q, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}'));
      await tester.runAsync(() async {
        await db.deleteQuiz(q); // before Home was ever opened
        await db.deleteClassList(c);
      });
      await pumpScreen(tester, db, const QuizzesScreen());
      expect(find.text('GETTING STARTED'), findsNothing);
      expect(find.text('No quizzes yet. Make one to print.'), findsOneWidget);
    });

    testWidgets('sheets saved before the app remembered, as after an upgrade, are remembered once Home sees them', (tester) async {
      final db = testDb(tester);
      final c = await aClass(tester, db);
      final q = await aQuiz(tester, db);
      await tester.runAsync(() async {
        await db.addSheet(quizId: q, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        await db.delete(db.prefs).go();
      });
      await pumpScreen(tester, db, const QuizzesScreen());
      await tester.runAsync(() => db.deleteQuiz(q));
      await settle(tester);
      expect(find.text('GETTING STARTED'), findsNothing);
    });

    testWidgets('a search hides the card', (tester) async {
      await pumpScreen(tester, testDb(tester), const QuizzesScreen());
      await tester.tap(find.byTooltip('Search quizzes'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'x');
      await settle(tester);
      expect(find.text('GETTING STARTED'), findsNothing);
    });

    testWidgets('the card and its steps are headings to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, testDb(tester), const QuizzesScreen());
      for (final heading in ['GETTING STARTED', ...titles]) {
        expect(tester.getSemantics(find.text(heading)), isSemantics(isHeader: true), reason: heading);
      }
      handle.dispose();
    });

    for (final (button, screen) in [('Add class', NewClassScreen), ('New quiz', NewQuizScreen)]) {
      testWidgets('$button opens its screen', (tester) async {
        await pumpScreen(tester, testDb(tester), const QuizzesScreen(), height: 900);
        await tester.tap(find.text(button));
        await settle(tester);
        expect(find.byType(screen), findsOneWidget);
      });
    }

    testWidgets('Scan does what the bottom bar\'s Scan does: asks for a quiz first, then opens the any-quiz scanner', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900, overrides: scanOverrides([]));
      await tester.tap(find.text('Scan'));
      await settle(tester);
      expect(find.text('Make a quiz first, then scan its sheets.'), findsOneWidget);
      expect(find.byType(ScanScreen), findsNothing);
      await aQuiz(tester, db);
      await settle(tester);
      await tester.tap(find.text('Scan'));
      await settle(tester);
      final scan = tester.widget<ScanScreen>(find.byType(ScanScreen));
      expect((scan.quizId, scan.classListId), (null, null));
    });

    for (final dark in [false, true]) {
      for (final done in [false, true]) {
        final golden = 'home_first_run${done ? '_step1_done' : ''}${dark ? '_dark' : ''}';
        testWidgets('looks like the board: $golden', (tester) async {
          final db = testDb(tester);
          if (done) await aClass(tester, db);
          await pumpScreen(tester, db, const QuizzesScreen(), height: 700, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
          await expectGuidelines(tester);
          await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/$golden.png'));
        });
      }
    }
  });

  // A printed, keyed quiz with [right] of 10 correct for each student id given, in a class of [classSize].
  Future<(int, int)> scanned(WidgetTester tester, AppDb db, String name, DateTime date, String className,
      {required List<int> rights, required int classSize, int flagged = 0, int unmatched = 0}) async {
    final quiz = await seedQuiz(tester, db, name, [{...abcd, 'count': 10}], key: allA(10));
    final list = (await tester.runAsync(() async {
      await db.setQuizDate(quiz, date);
      await db.markPrinted(quiz);
      final list = await db.addClassList(className);
      final rows = [for (var i = 0; i < classSize; i++) await db.addStudent(classListId: list, studentId: '$name$i', name: '$name $i')];
      for (final (i, right) in rights.indexed) {
        await db.addSheet(
            quizId: quiz,
            classListId: list,
            studentRowId: i < rights.length - unmatched ? rows[i] : null,
            responsesJson: jsonEncode({for (var q = 1; q <= 10; q++) 'q$q': q <= right ? 'A' : 'B'}),
            flagsJson: jsonEncode([
              if (i < flagged) ...[
                {'question': 'q1', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'},
                {'question': 'q2', 'reason': 'erased', 'cells': [[0, 1]], 'suggestion': 'A'},
              ]
            ]),
            resolvedJson: '{}');
      }
      return list;
    }))!;
    return (quiz, list);
  }

  final today = DateTime(2026, 11, 4);

  group('backup card', () {
    const title = "Back up this week's scores";

    /// A quiz in progress with [sheets] sheets saved today, last backed up [last] days before [now].
    Future<AppDb> backedUp(WidgetTester tester, {int? last, int sheets = 3}) async {
      final db = testDb(tester);
      await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 30), 'Grade 8 Malunggay',
          rights: [for (var i = 0; i < sheets; i++) 9], classSize: 8);
      if (last != null) {
        await tester.runAsync(() => db.setPref('last_backup_at', DateTime.now().subtract(Duration(days: last)).toIso8601String()));
        // saved after that backup
        await tester.runAsync(() => db.update(db.sheets).write(SheetsCompanion(createdAt: Value(DateTime.now()))));
      }
      return db;
    }

    testWidgets('under the in-progress card, and never in a search', (tester) async {
      final db = await backedUp(tester, last: 12);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900);
      const body = 'Your last backup was 12 days ago. 3 sheets were scanned since. A backup file keeps them if this phone is lost.';
      expect(find.text(body), findsOneWidget);
      expect(find.bySemanticsLabel('$title. $body'), findsOneWidget);
      expect(tester.getTopLeft(find.text(title)).dy, greaterThan(tester.getBottomLeft(find.text('3 / 8 scanned')).dy));
      expect(find.widgetWithText(FilledButton, 'Back up now'), findsOneWidget);
      await expectGuidelines(tester);
      handle.dispose();
      await tester.tap(find.byTooltip('Search quizzes'));
      await settle(tester);
      expect(find.text(title), findsNothing);
    });

    testWidgets('none right after the first scan', (tester) async {
      await pumpScreen(tester, await backedUp(tester), const QuizzesScreen(), height: 900);
      expect(find.text(title), findsNothing);
    });

    testWidgets('never backed up: shows once the oldest sheet is 7 days old', (tester) async {
      final db = await backedUp(tester);
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime.now().add(const Duration(days: 7))), height: 900);
      expect(find.text("No backup recorded yet. A backup file keeps your 3 scanned sheets if this phone is lost."), findsOneWidget);
    });

    testWidgets('Not now closes it for 7 days', (tester) async {
      final db = await backedUp(tester, last: 12);
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      expect(find.text(title), findsNothing);
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime.now().add(const Duration(days: 8))), height: 900);
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('Not now that cannot be saved says so and keeps the card', (tester) async {
      final db = await backedUp(tester, last: 12);
      await tester.runAsync(() => db.customStatement(
          "CREATE TRIGGER no_close BEFORE INSERT ON prefs WHEN NEW.key = 'backup_card_closed_at' BEGIN SELECT RAISE(ABORT, 'full'); END"));
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Could not save. Try again.'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('Back up now runs the Settings backup, and the card goes once it is shared', (tester) async {
      final db = await backedUp(tester, last: 12);
      final tmp = Directory.systemTemp.createTempSync('home_backup');
      addTearDown(() => tmp.deleteSync(recursive: true));
      var shares = 0;
      await pumpScreen(tester, db, const QuizzesScreen(), height: 900, overrides: [
        tempDirProvider.overrideWithValue(() async => tmp),
        shareBackupProvider.overrideWithValue((_) async {
          shares++;
          return ShareResultStatus.success;
        }),
      ]);
      await tester.tap(find.text('Back up now'));
      await waitFor(tester, find.text('Save file'));
      await tester.pump(const Duration(seconds: 1)); // the sheet slides in
      await tester.tap(find.text('Save file'));
      for (var i = 0; i < 250 && find.text(title).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle(tester);
      expect(shares, 1);
      expect(find.text(title), findsNothing);
    });

    for (final dark in [false, true]) {
      testWidgets('looks like the board${dark ? ' (dark)' : ''}', (tester) async {
        final db = await backedUp(tester, last: 12);
        await pumpScreen(tester, db, QuizzesScreen(today: DateTime.now()), height: 760, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
        await expectGuidelines(tester);
        await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/home_backup_card${dark ? '_dark' : ''}.png'));
      });
    }
  });

  testWidgets('the in-progress card shows the quiz being scanned and Continue scanning opens its class', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 30), 'Grade 8 Malunggay',
        rights: [9, 9, 9, 8, 8], classSize: 8, flagged: 2);
    await pumpScreen(tester, db, QuizzesScreen(today: today), overrides: scanOverrides([]));

    expect(find.text('IN PROGRESS'), findsNothing);
    expect(find.text('Math Quiz 3'), findsOneWidget); // in the card, not again in a list
    expect(find.text('Marked'), findsNothing);
    expect(find.text('Grade 8 Malunggay'), findsOneWidget);
    expect(find.descendant(of: find.byTooltip('2 sheets to check'), matching: find.text('2 to check')), findsOneWidget); // sheets, not their 4 flags
    expect(find.text('5 / 8 scanned'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 5 / 8);
    await expectGuidelines(tester);

    await tester.tap(find.byTooltip('Continue scanning Grade 8 Malunggay'));
    await settle(tester);
    final scan = tester.widget<ScanScreen>(find.byType(ScanScreen));
    expect((scan.quizId, scan.classListId), (quiz, list));
  });

  testWidgets('the card\'s text opens the quiz page', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 30), 'P', rights: [9], classSize: 2);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    await tester.tap(find.text('Math Quiz 3'));
    await settle(tester);
    expect(tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId, quiz);
  });

  testWidgets('with nothing left to check the card has no count pill, only the scanned counter', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 30), 'P', rights: [9], classSize: 2);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(find.byTooltip('1 sheet to check'), findsNothing);
    expect(find.text('1 / 2 scanned'), findsOneWidget);
  });

  testWidgets('no quiz in progress: no card', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Done quiz', DateTime(2026, 10, 30), 'P', rights: [9, 8], classSize: 2);
    await seedQuiz(tester, db, 'Nothing scanned', [{...abcd, 'count': 10}]);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(find.byTooltip('Continue scanning P'), findsNothing);
    expect(find.text('Done quiz'), findsOneWidget);
    expect(find.text('Nothing scanned'), findsOneWidget);
  });

  testWidgets('Marked says Done, never a score, and Date, latest first, puts the newest on top', (tester) async {
    final db = testDb(tester);
    final (low, _) = await scanned(tester, db, 'Low', DateTime(2026, 10, 24), 'Grade 8 Malunggay', rights: [8, 8, 7], classSize: 3);
    final (high, _) = await scanned(tester, db, 'High', DateTime(2026, 10, 30), 'P', rights: [8, 8, 7], classSize: 3);
    await tester.runAsync(() async {
      await db.setPassPercent(low, 80); // average 76.67 is below this one's mark
      await db.setPassPercent(high, 70);
    });
    await pumpScreen(tester, db, QuizzesScreen(today: today));

    await tester.tap(find.text('Date')); // soonest first,
    await settle(tester);
    await tester.tap(find.text('Date')); // then latest first
    await settle(tester);
    expect(find.text('Done'), findsNWidgets(2));
    expect(find.textContaining('%'), findsNothing);
    expect(tester.getTopLeft(find.text('High')).dy, lessThan(tester.getTopLeft(find.text('Low')).dy)); // newest first
    expect(find.text('Malunggay'), findsOneWidget); // the class name without its grade
    expect(find.byTooltip('3 sheets'), findsNWidgets(2));
  });

  testWidgets('home: the card, Coming up and Marked, with dates and secondary lines', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 31), 'Grade 8 Malunggay', rights: [9, 9, 9, 8, 8, 8, 7, 7], classSize: 10, flagged: 3);
    await scanned(tester, db, 'Filipino quiz 2', DateTime(2026, 10, 30), 'Grade 8 Rizal', rights: [9, 8], classSize: 2);
    await scanned(tester, db, 'Math Quiz 2', DateTime(2026, 10, 24), 'Grade 8 Mabini', rights: [6, 7], classSize: 2);
    final science = await seedQuiz(tester, db, 'Science long test', [{...abcd, 'count': 50}]);
    final unit = await seedQuiz(tester, db, 'Unit test', [{...abcd, 'count': 20}]);
    await tester.runAsync(() async {
      await db.setQuizDate(science, DateTime(2026, 11, 6));
      await db.markPrinted(science);
      await db.setQuizDate(unit, today);
    });
    await pumpScreen(tester, db, QuizzesScreen(today: today));

    expect(tester.getTopLeft(find.text('Math Quiz 3')).dy, lessThan(tester.getTopLeft(find.text('Coming up')).dy));
    expect(tester.getTopLeft(find.text('Coming up')).dy, lessThan(tester.getTopLeft(find.text('Marked')).dy));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Fri'), findsOneWidget); // Nov 6
    expect(find.text('Oct'), findsNWidgets(2));
    expect(find.byTooltip('50 questions'), findsOneWidget);
    expect(find.text('No key'), findsNWidgets(2)); // printed or not: Science long test and Unit test
    expect(find.text('Not printed'), findsOneWidget);
    expect(find.byTooltip('Class lists'), findsNothing); // it moved to the Classes tab
    await expectGuidelines(tester);
    await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/quizzes_screen.png'));
    await pumpScreen(tester, db, QuizzesScreen(today: today), brightness: Brightness.dark);
    await expectGuidelines(tester);
    await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/quizzes_screen_dark.png'));

    // Large system text: nothing overflows.
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(find.text('Science long test'), 100);
    await tester.tap(find.text('Science long test'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
  });

  testWidgets('a quiz scanned today is under Marked; a past one not scanned is under Coming up', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Scanned today', today, 'P', rights: [8], classSize: 1);
    final past = await seedQuiz(tester, db, 'Past, not scanned', [{...abcd, 'count': 10}]);
    await tester.runAsync(() => db.setQuizDate(past, DateTime(2026, 10, 20)));
    await pumpScreen(tester, db, QuizzesScreen(today: today));

    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('Coming up'), lessThan(y('Past, not scanned')));
    expect(y('Past, not scanned'), lessThan(y('Marked')));
    expect(y('Marked'), lessThan(y('Scanned today')));
    expect(find.text('Done'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byTooltip('10 questions'), findsOneWidget);
  });

  group('a band is red only when every score in it is below the mark', () {
    // The colours of the five bands, each holding a student.
    Future<List<Color?>> colours(WidgetTester tester, int mark) async {
      await pumpScreen(tester, testDb(tester),
          ScoreBands(bands: const [1, 1, 1, 1, 1], passPercent: mark));
      final p = tester.element(find.byType(ScoreBands)).palette;
      return tester
          .widgetList<Container>(find.descendant(of: find.byType(ScoreBands), matching: find.byType(Container)))
          .map((c) => c.color)
          .where((c) => c != p.hairline && c != p.muted) // the empty bands' base marks and the pass line
          .map((c) => c == p.red ? p.red : c == p.passed ? p.passed : p.ink)
          .toList();
    }

    testWidgets('at 100, perfect scores in the top band are not red', (tester) async {
      final c = await colours(tester, 100);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.red, p.red, p.red, p.passed]);
    });

    testWidgets('at 70, 50-69 is red and the 70s are not', (tester) async {
      final c = await colours(tester, 70);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.red, p.passed, p.passed, p.passed]);
    });

    testWidgets('at 75, the 70s reach the mark and are not red', (tester) async {
      final c = await colours(tester, 75);
      final p = tester.element(find.byType(ScoreBands)).palette;
      expect(c, [p.red, p.red, p.passed, p.passed, p.passed]);
    });
  });

  testWidgets('a rebuild while covered does not leave the title against the edge after going back', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 10}]);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(tester.getTopLeft(find.text('Quizzes')).dx, gutter);
    await tester.tap(find.byTooltip('New quiz'));
    await settle(tester);
    await seedQuiz(tester, db, 'Another', [{...abcd, 'count': 10}]); // Home reloads under the form
    await settle(tester);
    await tester.tap(find.byTooltip('Close and discard'));
    await settle(tester);
    expect(find.byType(NewQuizScreen), findsNothing);
    expect(tester.getTopLeft(find.text('Quizzes')).dx, gutter);
  });

  testWidgets('the count pill on the card opens that class\'s results', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await scanned(tester, db, 'Math Quiz 3', DateTime(2026, 10, 30), 'P', rights: [9, 9], classSize: 2, flagged: 1);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    await tester.tap(find.byTooltip('1 sheet to check'));
    await settle(tester);
    final r = tester.widget<ResultsScreen>(find.byType(ResultsScreen));
    expect((r.quizId, r.classListId), (quiz, list));
  });

  testWidgets('the search icon filters the quizzes by name', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Math Quiz', [{...abcd, 'count': 10}]);
    await seedQuiz(tester, db, 'Science test', [{...abcd, 'count': 10}]);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    await tester.tap(find.byTooltip('Search quizzes'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'sci');
    await tester.pump();
    expect(find.text('Science test'), findsOneWidget);
    expect(find.text('Math Quiz'), findsNothing);
  });

  testWidgets('New quiz, the + in the title, opens its screen', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const QuizzesScreen());
    await tester.tap(find.byTooltip('New quiz'));
    await settle(tester);
    expect(find.byType(NewQuizScreen), findsOneWidget);
  });

  testWidgets('a marked quiz with no answer key says No key, not Done (review finding 9)', (tester) async {
    final db = testDb(tester);
    final (keyless, _) = await scanned(tester, db, 'Keyless', DateTime(2026, 10, 30), 'P', rights: [8, 8], classSize: 2);
    await scanned(tester, db, 'Keyed', DateTime(2026, 10, 29), 'Q', rights: [8, 8], classSize: 2);
    await tester.runAsync(() => db.customStatement('UPDATE quizzes SET key_json = NULL WHERE id = ?', [keyless]));
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('No key'), findsOneWidget);
  });

  testWidgets('a marked quiz opens Results with one class and the quiz with several (exam D4)', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Solo', DateTime(2026, 10, 30), 'P', rights: [8, 8], classSize: 2);
    final (duo, _) = await scanned(tester, db, 'Duo', DateTime(2026, 10, 29), 'Q', rights: [8, 8], classSize: 2);
    await tester.runAsync(() async => db.setQuizClasses(duo, [...await db.classesOf(duo), await db.addClassList('R')]));
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    await tester.tap(find.text('Solo'));
    await settle(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget); // the quiz page is under Results, so it can still be reached
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.text('Duo'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
  });

  testWidgets('a quiz with no key says so whether or not it is printed', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Unprinted', [{...abcd, 'count': 10}]);
    await pumpScreen(tester, db, QuizzesScreen(today: today));
    expect(find.text('No key'), findsOneWidget);
    expect(find.text('Not printed'), findsOneWidget);
  });

  testWidgets('every row has one progress pill, and No key is only ever inline red text', (tester) async {
    final db = testDb(tester);
    await scanned(tester, db, 'Half', DateTime(2026, 10, 31), 'E', rights: [8], classSize: 2); // 1 of 2 scanned
    await scanned(tester, db, 'Checking', DateTime(2026, 10, 30), 'A', rights: [8, 8], classSize: 2, flagged: 1);
    await scanned(tester, db, 'Partial', DateTime(2026, 10, 29), 'B', rights: [8, 8], classSize: 4);
    await scanned(tester, db, 'Complete', DateTime(2026, 10, 28), 'C', rights: [8, 8], classSize: 2);
    final (keyless, _) = await scanned(tester, db, 'Keyless', DateTime(2026, 10, 27), 'D', rights: [8, 8, 8], classSize: 3);
    final waiting = await seedQuiz(tester, db, 'Waiting', [{...abcd, 'count': 10}]);
    await seedQuiz(tester, db, 'Unprinted', [{...abcd, 'count': 10}]);
    await tester.runAsync(() async {
      await db.customStatement('UPDATE quizzes SET key_json = NULL WHERE id = ?', [keyless]);
      await db.markPrinted(waiting);
    });
    await pumpScreen(tester, db, QuizzesScreen(today: today));

    final pills = ['1 to check', '1/2', 'Done', '3/3', 'Not started', 'Not printed'];
    for (final t in pills) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    // Keyless is not Done; its row, like the unprinted one, says No key in the meta line, with no red pill
    expect(find.text('No key'), findsNWidgets(3)); // Keyless, Waiting, Unprinted
    expect(find.descendant(of: find.byType(StatusPill), matching: find.text('No key')), findsNothing);
  });

  group('order: Changed, newest first, by default', () {
    /// Three quizzes with no sheet (Coming up), made Zed, Amy, Mid; changed Amy, Mid, Zed; dated 9th, none, 2nd.
    Future<void> three(WidgetTester tester, AppDb db) async {
      for (final (name, at, day) in [('Zed quiz', 100, 9), ('Amy quiz', 300, 0), ('Mid quiz', 200, 2)]) {
        final id = await seedQuiz(tester, db, name, [{...abcd, 'count': 5}]);
        await tester.runAsync(() async {
          if (day > 0) await db.setQuizDate(id, DateTime(2026, 12, day));
          await db.customStatement('UPDATE quizzes SET changed_at = $at WHERE id = $id');
        });
      }
    }

    List<String> rows(WidgetTester tester) => ['Amy quiz', 'Mid quiz', 'Zed quiz']
        .where((n) => find.text(n).evaluate().isNotEmpty)
        .toList()
      ..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));

    testWidgets('opens Changed, newest first, with Changed, Name and Date in the strip', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 12, 1)));
      expect(rows(tester), ['Amy quiz', 'Mid quiz', 'Zed quiz']);
      expect(find.bySemanticsLabel('Changed, sorted newest first'), findsOneWidget);
      expect(find.bySemanticsLabel('Name'), findsOneWidget);
      expect(find.bySemanticsLabel('Date'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Name is A to Z then Z to A; Date is soonest first, then latest first', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 12, 1)));
      await tester.tap(find.text('Name'));
      await settle(tester);
      expect(rows(tester), ['Amy quiz', 'Mid quiz', 'Zed quiz']);
      expect(find.bySemanticsLabel('Name, sorted A to Z'), findsOneWidget);
      await tester.tap(find.text('Name'));
      await settle(tester);
      expect(rows(tester), ['Zed quiz', 'Mid quiz', 'Amy quiz']);
      await tester.tap(find.text('Date'));
      await settle(tester);
      // Amy has no date, so her day is when she was made (Sep 30): before the 2nd and the 9th of December
      expect(rows(tester), ['Amy quiz', 'Mid quiz', 'Zed quiz']);
      expect(find.bySemanticsLabel('Date, sorted soonest first'), findsOneWidget);
      await tester.tap(find.text('Date'));
      await settle(tester);
      expect(rows(tester), ['Zed quiz', 'Mid quiz', 'Amy quiz']);
      expect(find.bySemanticsLabel('Date, sorted latest first'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the order holds inside both sections, and search keeps it', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      await tester.runAsync(() async {
        final cls = await db.addClassList('Some class');
        for (final name in ['Old marked', 'Older marked']) {
          // one of them is the Scanning card; the other is Marked
          final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]});
          await db.addSheet(quizId: id, classListId: cls, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
          await db.customStatement('UPDATE quizzes SET changed_at = 50 WHERE id = $id');
        }
      });
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 12, 1)));
      expect(find.text('Marked'), findsOneWidget);
      expect(rows(tester), ['Amy quiz', 'Mid quiz', 'Zed quiz']);
      await tester.tap(find.byTooltip('Search quizzes'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'quiz');
      await settle(tester);
      expect(rows(tester), ['Amy quiz', 'Mid quiz', 'Zed quiz']);
    });

    testWidgets('the headings are at least 48 x 48 and meet the guidelines', (tester) async {
      final db = testDb(tester);
      await three(tester, db);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 12, 1)));
      for (final h in ['Changed', 'Name', 'Date']) {
        final size = tester.getSize(find.ancestor(of: find.text(h), matching: find.byType(InkWell)).first);
        expect(size.width, greaterThanOrEqualTo(48), reason: h);
        expect(size.height, greaterThanOrEqualTo(48), reason: h);
      }
      await expectGuidelines(tester);
      handle.dispose();
    });
  });
}
