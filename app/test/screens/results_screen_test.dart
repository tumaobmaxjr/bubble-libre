import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:drift/drift.dart' show Value;
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/charts.dart';
import 'package:bubblelibre/widgets/ruled.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'harness.dart';
import 'scan_helpers.dart';

const privacy = 'Exports show names and IDs. Staff only.';

/// A quiz of [count] questions and a class: each of [students] is (id, name, right answers or null for no
/// sheet, flagged).
Future<(int, int)> seed(WidgetTester tester, AppDb db, List<(String, String, int?, bool)> students,
    {int count = 20, int pass = 70, List<int>? points, String name = 'Math Quiz 3', String className = 'Grade 8 Rizal'}) async {
  final quiz = await seedQuiz(tester, db, name, [{...abcd, 'count': count}], key: {
    'questions': {
      for (var i = 1; i <= count; i++) 'q$i': {'answer': 'A', if (points != null) 'points': points[i - 1]}
    }
  });
  final list = (await tester.runAsync(() async {
    await db.setPassPercent(quiz, pass);
    final l = await db.addClassList(className);
    for (final (id, student, right, flagged) in students) {
      final s = await db.addStudent(classListId: l, studentId: id, name: student);
      if (right == null) continue;
      await db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: s,
          responsesJson: jsonEncode({'student_id': id, for (var q = 1; q <= count; q++) 'q$q': q <= right ? 'A' : 'B'}),
          flagsJson: flagged
              ? jsonEncode([
                  {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
                ])
              : '[]',
          resolvedJson: '{}');
    }
    await wereThere(db);
    return l;
  }))!;
  return (quiz, list);
}

List<String> rowNames(WidgetTester tester, List<String> all) {
  final found = [for (final n in all) if (find.text(n, skipOffstage: false).evaluate().isNotEmpty) n];
  double y(String n) => tester.getTopLeft(find.text(n, skipOffstage: false)).dy;
  return found..sort((a, b) => y(a).compareTo(y(b)));
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('results: strip, distribution, rows, Export at the top and the privacy line', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    final (quiz, list) = await seed(tester, db, [
      ('004217', 'Ana Reyes', 46, false),
      ('004218', 'Ben Cruz', 40, true),
      ('004219', 'Carla Santos', 50, false),
      ('004220', 'Dan Lim', 21, false),
      ('004221', 'Ella Tan', null, false),
    ], count: 50);
    final shared = <(String, String)>[];
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async {
        shared.add((csv, name));
        return ShareResultStatus.success;
      }),
    ]);

    expect(find.text('RESULTS'), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('4/5'), findsOneWidget);
    expect(find.text('Average'), findsOneWidget);
    expect(find.text('78%'), findsOneWidget); // (46 + 50 + 21 of 50) / 3: the sheet to check does not count
    expect(find.text('2/3', findRichText: true), findsOneWidget);
    expect(find.text('Score distribution'), findsNothing);
    expect(find.text('Pass mark 70%'), findsNothing);
    expect(find.textContaining('70s \uFFFC pass'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Pass mark 70 percent')), findsOneWidget);
    expect(find.text('004217'), findsOneWidget); // no "ID" before it
    expect(find.text('46/50'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Passed')), findsOneWidget); // the strip's own label: rows carry no icon
    expect(find.bySemanticsLabel(RegExp('1 to check')), findsOneWidget); // Ben's row says only Check
    expect(find.text('Missing 1'), findsOneWidget);
    expect(find.text(privacy), findsOneWidget);
    expect(tester.widget<Text>(find.text('21/50')).style!.color, Palette.light.red);
    expect(tester.widget<Text>(find.text('46/50')).style!.color, isNot(Palette.light.red));
    await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_screen.png'));
    await expectGuidelines(tester);

    await tester.ensureVisible(find.text('Reyes, Ana')); // by last name she is further down
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.byTooltip('Export results'));
    await settle(tester);
    expect(shared.single.$2, 'Math Quiz 3, Grade 8 Rizal.csv');
    expect(shared.single.$1, startsWith('name,student_id,score,max_score,percent,status,try,counts,q1,'));
    expect(find.text('CSV shared'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('golden: results, dark', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    final (quiz, list) = await seed(tester, db, [
      ('004217', 'Ana Reyes', 46, false),
      ('004218', 'Ben Cruz', 40, true),
      ('004219', 'Carla Santos', 50, false),
      ('004220', 'Dan Lim', 21, false),
      ('004221', 'Ella Tan', null, false),
    ], count: 50);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), brightness: Brightness.dark);
    await expectGuidelines(tester);
    await expectLater(find.byType(ResultsScreen), matchesGoldenFile('goldens/results_screen_dark.png'));
  });

  testWidgets('scanned_count_leaves_removed_out', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [
      ('1', 'Ana Reyes', 18, false),
      ('2', 'Ben Cruz', 10, false),
      ('3', 'Cy Lim', null, false),
    ]);
    await tester.runAsync(() async => db.removeStudent((await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz').id));
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.bySemanticsLabel('1 of 2 sheets scanned'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget); // (90 + 50) / 2: Ben's sheet is still in the class average
  });

  testWidgets('removed_tag_in_results', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 10, false)]);
    await tester.runAsync(() async => db.removeStudent((await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz').id));
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Removed'), findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(RuledRow, 'Cruz, Ben'), matching: find.text('Removed')), findsOneWidget);
  });

  testWidgets('Not scanned lists the class\'s students without a sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [
      ('1', 'Ana Reyes', 18, false),
      ('3', 'Dan Lim', null, false),
      ('2', 'Carla Santos', null, false),
    ]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Reyes, Ana'), findsOneWidget); // All lists everyone
    await tester.tap(find.text('Missing 2'));
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsNothing);
    expect(rowNames(tester, ['Lim, Dan', 'Santos, Carla']), ['Lim, Dan', 'Santos, Carla']); // by last name
    expect(find.text('3'), findsNWidgets(2)); // Dan's ID, and Santos's number
  });

  testWidgets('a student scanned in another quiz is still not scanned in this one', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', null, false)]);
    await tester.runAsync(() async {
      final other = await seedQuizRaw(db);
      final student = (await db.studentsIn(list)).single;
      await db.addSheet(quizId: other, classListId: list, studentRowId: student.id, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    });
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Missing 1'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
  });

  testWidgets('Last name sorts by the last word, or the part before a comma', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [
      ('1', 'Ana Reyes', 12, false),
      ('2', 'Cruz, Ben', 19, true),
      ('3', 'Carla Santos', 20, false),
      ('4', 'Dan Lim', 15, false),
    ]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 1400);
    expect(rowNames(tester, ['Reyes, Ana', 'Cruz, Ben', 'Santos, Carla', 'Lim, Dan']), ['Cruz, Ben', 'Lim, Dan', 'Reyes, Ana', 'Santos, Carla']);
  });

  testWidgets('the search finds a name or an ID, and To check lists only the sheets to check', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [
      ('1', 'Ana Reyes', 12, false),
      ('2', 'Ben Cruz', 19, true),
      ('3', 'Carla Santos', 20, false),
    ], count: 20);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: 1400);
    await tester.enterText(find.byType(TextField), 'cruz');
    await settle(tester);
    expect(rowNames(tester, ['Reyes, Ana', 'Cruz, Ben', 'Santos, Carla']), ['Cruz, Ben']);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.textContaining('To check '));
    await settle(tester);
    expect(rowNames(tester, ['Reyes, Ana', 'Cruz, Ben', 'Santos, Carla']), ['Cruz, Ben']);
    await tester.tap(find.text('Cruz, Ben'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget); // a sheet to check opens the sheet, not the report
  });

  testWidgets('bands count 5 sheets correctly at each boundary (49, 50, 69, 70, 90)', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [
      ('1', 'A', 1, false), // 49
      ('2', 'B', 2, false), // 50
      ('3', 'C', 3, false), // 69
      ('4', 'D', 4, false), // 70
      ('5', 'E', 5, false), // 90
    ], count: 6, points: [49, 1, 19, 1, 20, 10]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    for (final label in ['<50', '50s–60s', '70s \uFFFC pass', '80s', '90+']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(
        find.bySemanticsLabel('Score distribution out of 5 students: 1 below 50 percent, 2 from 50 to 69, '
            '1 from 70 to 79, 0 from 80 to 89, 1 from 90 to 100. Pass mark 70 percent.'),
        findsOneWidget);
    handle.dispose();
  });

  group('the distribution reads the quiz\'s own pass mark', () {
    for (final mark in [50, 60, 70, 75, 100]) {
      testWidgets('at $mark the mark sits on its own band, and there is no pass line', (tester) async {
        await pumpScreen(tester, testDb(tester), ScoreBands(bands: const [1, 1, 1, 1, 1], passPercent: mark));
        expect(find.textContaining("\uFFFC pass"), findsOneWidget);
        expect(find.textContaining('${['<50', '50s–60s', '70s', '80s', '90+'][[0, 50, 70, 80, 90].lastIndexWhere((e) => e <= mark)]} \uFFFC pass'), findsOneWidget);
        expect(find.byKey(const ValueKey('pass-line')), findsNothing);
      });
    }

    testWidgets('a 65 mark: the same sheet is below pass there and passed at 50', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
      final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 12, false)], pass: 65);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.textContaining('50s–60s \uFFFC pass'), findsOneWidget); // the mark is moved to the band holding 65
      expect(find.text('0/1', findRichText: true), findsOneWidget);
      await tester.runAsync(() => db.setPassPercent(quiz, 50));
      await settle(tester);
      expect(find.textContaining('50s–60s \uFFFC pass'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Passed')), findsOneWidget); // the strip's label
      expect(find.text('1/1', findRichText: true), findsNWidgets(2)); // passed, and sheets scanned
      handle.dispose();
    });
  });

  group('To check on the strip', () {
    testWidgets('counts sheets, not flags, and opens Check for this class', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 18, true), ('3', 'Carla Santos', 18, true)]);
      await tester.runAsync(() async {
        await db.addSheet(
            quizId: quiz,
            classListId: list,
            responsesJson: jsonEncode({'student_id': '9'}),
            flagsJson: jsonEncode([
              {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'},
              {'question': 'q8', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'},
            ]),
            resolvedJson: '{}');
      });
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      // Ben, Carla, the unmatched sheet: 3 sheets, with 5 things to check
      expect(find.descendant(of: find.byTooltip('3 sheets to check'), matching: find.text('3')), findsOneWidget);
      final target = find.byTooltip('3 sheets to check');
      expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      await tester.tap(target);
      await settle(tester);
      expect(tester.widget<CheckScreen>(find.byType(CheckScreen)).classListId, list);
    });

    testWidgets('at 0 is not tappable', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false)]);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('0'), findsOneWidget);
      expect(find.byTooltip('0 sheets to check'), findsNothing);
    });

    testWidgets('still there when no sheet is finished, with no average or chart', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, []);
      await tester.runAsync(
          () => db.addSheet(quizId: quiz, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}'));
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      expect(find.text('78%'), findsNothing);
      expect(find.text('Score distribution'), findsNothing);
      expect(find.textContaining(RegExp(r'^No Student ID · [A-Z][a-z]{2} \d+, \d+:\d\d [AP]M$')), findsOneWidget); // with the scan's time
      expect(find.byTooltip('1 sheet to check'), findsOneWidget);
    });

    testWidgets('sheets with no student: the newest scan on top', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, []);
      await tester.runAsync(() async {
        for (final (id, at) in [('111111', DateTime(2026, 12, 9, 8, 5)), ('222222', DateTime(2026, 12, 9, 16, 31))]) {
          final s = await db.addSheet(
              quizId: quiz, classListId: list, responsesJson: jsonEncode({'student_id': id}), flagsJson: '[]', resolvedJson: '{}');
          await (db.update(db.sheets)..where((x) => x.id.equals(s))).write(SheetsCompanion(createdAt: Value(at)));
        }
      });
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
      final newer = tester.getTopLeft(find.text('222222 · Dec 9, 4:31 PM')).dy;
      expect(newer, lessThan(tester.getTopLeft(find.text('111111 · Dec 9, 8:05 AM')).dy));
    });
  });

  testWidgets('a quiz with no key says neither passed nor below pass, and asks for no check', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Q', [{...abcd, 'count': 10}]);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('C');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana Reyes');
      await db.addSheet(quizId: quiz, classListId: l, studentRowId: s, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      return l;
    }))!;
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('1'), findsNWidgets(2)); // the number and the ID
    for (final status in ['Passed', 'Below pass', 'Needs a check']) {
      expect(find.bySemanticsLabel(status), findsNothing); // neither passed nor below pass, and nothing to check
    }
    handle.dispose();
  });

  testWidgets('Scan opens the scanner for this quiz and class', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 10, false), ('2', 'Ben Cruz', null, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), overrides: scanOverrides([]));
    await tester.tap(find.widgetWithText(FilledButton, 'Scan'));
    await settle(tester);
    final scanner = tester.widget<ScanScreen>(find.byType(ScanScreen));
    expect((scanner.quizId, scanner.classListId), (quiz, list));
    await tester.tap(find.byTooltip('Stop scanning'));
    await settle(tester);
    expect(find.widgetWithText(FilledButton, 'Scan'), findsOneWidget); // still there after the visit
  });

  testWidgets('no sheets yet: Export is off, the class is still listed as Not scanned', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', null, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Export results'), matching: find.byType(IconButton))).onPressed, isNull);
    expect(find.text('Average'), findsNothing);
    expect(find.text('Missing 1'), findsOneWidget);
  });

  testWidgets('results: below the quiz\'s pass mark is red, at it is not', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
    final (quiz, list) = await seed(tester, db, [('1', 'S1', 6, false), ('2', 'S2', 7, false)], count: 10);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(tester.widget<Text>(find.text('6/10')).style!.color, Palette.light.red);
    expect(tester.widget<Text>(find.text('7/10')).style!.color, isNot(Palette.light.red));
  });

  testWidgets('large text does not overflow', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 18, true)]);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(tester.takeException(), isNull);
  });

  testWidgets('results: dark', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Ben Cruz', 18, true), ('3', 'Dan Lim', 8, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), brightness: Brightness.dark);
    await expectGuidelines(tester);
  });
  testWidgets('a CSV that cannot be saved says so without the raw error (review finding 10)', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async => throw Exception('disk full')),
    ]);
    await tester.tap(find.byTooltip('Export results'));
    await settle(tester);
    expect(find.text('Could not save the CSV. Try again.'), findsOneWidget);
    expect(find.textContaining('disk full'), findsNothing);
  });

  for (final (status, said) in [
    (ShareResultStatus.success, 'CSV shared'),
    (ShareResultStatus.unavailable, 'Sent to the share menu'),
    (ShareResultStatus.dismissed, null),
  ]) {
    testWidgets('exporting results says ${said ?? 'nothing'} when the share menu ends $status', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false)]);
      await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), overrides: [
        shareCsvProvider.overrideWithValue((csv, name) async => status),
      ]);
      await tester.tap(find.byTooltip('Export results'));
      await settle(tester);
      expect(find.byType(SnackBar), said == null ? findsNothing : findsOneWidget);
      if (said != null) expect(find.text(said), findsOneWidget);
      expect(find.text('Saved as CSV'), findsNothing);
    });
  }

  testWidgets('a student shows last name first, sorted by last name', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, [('1', 'Ana Reyes', 18, false), ('2', 'Juan Dela Cruz', 12, false), ('3', 'Cruz, Ben', 15, false)]);
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('Ana Reyes'), findsNothing);
    final y = [for (final n in ['Cruz, Ben', 'Dela Cruz, Juan', 'Reyes, Ana']) tester.getTopLeft(find.text(n)).dy];
    expect(y, [...y]..sort());
  });
}

Future<int> seedQuizRaw(AppDb db) => createQuiz(db, {'name': 'Other', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]});
