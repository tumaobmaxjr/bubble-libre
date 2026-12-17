import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'harness.dart';

/// Right: q1 100%, q2 33%, q3 67%, q4 100%. On q2 two chose C; on q3 one left it blank.
const _sample = [
  {'q1': 'A', 'q2': 'A', 'q3': 'A', 'q4': 'A'},
  {'q1': 'A', 'q2': 'C', 'q3': 'A', 'q4': 'A'},
  {'q1': 'A', 'q2': 'C', 'q3': null, 'q4': 'A'},
];

void main() {
  setUpAll(loadBundledFont);

  Future<(int, int)> seed(WidgetTester tester, AppDb db, {List<Map<String, String?>> sheets = _sample}) async {
    final quiz = await seedQuiz(tester, db, 'Quiz: 1', [{...abcd, 'count': sheets.isEmpty ? 4 : sheets.first.length}], key: {
      'questions': {for (var i = 1; i <= (sheets.isEmpty ? 4 : sheets.first.length); i++) 'q$i': {'answer': 'A'}}
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('P/1');
      var n = 0;
      for (final r in sheets) {
        final s = await db.addStudent(classListId: l, studentId: '${++n}', name: 'S$n');
        await db.addSheet(
            quizId: quiz,
            classListId: l,
            studentRowId: s,
            responsesJson: jsonEncode({'student_id': '$n', ...r}),
            flagsJson: '[]',
            resolvedJson: '{}');
      }
      return l;
    }))!;
    return (quiz, list);
  }

  Finder rich(String text) => find.text(text, findRichText: true);

  testWidgets('the header is the canvas\'s, with real data', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('Item analysis'), findsOneWidget);
    expect(find.text('QUIZ: 1'), findsOneWidget);
    expect(find.text('P/1'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('the card names the most missed question and the wrong answer most chose', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    final handle = tester.ensureSemantics();
    expect(find.text('MOST MISSED'), findsOneWidget);
    expect(find.text('got it right'), findsOneWidget);
    expect(find.text('1/3'), findsNWidgets(2)); // the card and its row
    expect(find.text('Answer A'), findsOneWidget);
    expect(find.text('2 chose C'), findsOneWidget);
    // the short chips keep the whole sentence for a screen reader
    expect(find.bySemanticsLabel(RegExp('The answer is A, but 2 students chose C. Likely a shared misunderstanding.')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('an answer of several letters is on one line, inside its pill', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'multi_select', 'options': 4, 'count': 1}], key: {
      'questions': {'q1': {'answer': ['A', 'B', 'C', 'D']}}
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('P');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'S1');
      await db.addSheet(quizId: quiz, classListId: l, studentRowId: s, responsesJson: jsonEncode({'student_id': '1', 'q1': ['A']}), flagsJson: '[]', resolvedJson: '{}');
      return l;
    }))!;
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 900);
    final text = find.text('A, B, C, D');
    final pill = find.ancestor(of: text, matching: find.byType(Container)).first;
    expect(tester.getSize(text).height, lessThan(26));
    expect(tester.getSize(pill).width, greaterThan(tester.getSize(text).width));
    expect(tester.takeException(), isNull);
  });

  testWidgets('spread wrong answers say so', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'B', 'q2': 'A'},
      {'q1': 'C', 'q2': 'A'},
    ]);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(rich('Wrong answers are spread out.'), findsOneWidget);
    expect(find.textContaining('Likely a shared', findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(RegExp('answer A, wrong answers spread evenly')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('blanks read as blanks', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': null, 'q2': 'A'},
      {'q1': null, 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
    ]);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('2 students left it blank'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('The answer is A, but 2 students left it blank.')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('answer A, most left it blank')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('one student is singular and not a shared misunderstanding', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'B', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
    ]);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('1 chose B'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'The answer is A, but 1 student chose B\.$')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tie for most missed goes to the lower question number', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'A', 'q2': 'B', 'q3': 'C'},
      {'q1': 'A', 'q2': 'A', 'q3': 'A'},
    ]);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    // Q2 on the card and first in the list, Q3 only in the list.
    expect(find.text('Q2'), findsNWidgets(2));
    expect(find.text('Q3'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Q2').last).dy, lessThan(tester.getTopLeft(find.text('Q3')).dy));
  });

  testWidgets('most missed first, every question listed', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 900);
    final handle = tester.ensureSemantics();
    expect(find.text('Most missed'), findsOneWidget);
    expect(find.text('75% target'), findsOneWidget);
    expect(find.text('most chosen wrong'), findsOneWidget);
    expect(find.text('right'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('answer A, most chose C, 1 of 3 right')), findsOneWidget);
    expect(find.text('1/3'), findsNWidgets(2)); // the card and its row
    expect(find.text('2/3'), findsOneWidget);
    expect(tester.getTopLeft(find.text('1/3').last).dy, lessThan(tester.getTopLeft(find.text('2/3')).dy));
    expect(find.text('Q1'), findsOneWidget);
    expect(find.text('Q4'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Q4, answer A, nobody missed it, 3 of 3 right')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('nothing missed: no card, and every question is still listed', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
    ]);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('MOST MISSED'), findsNothing);
    expect(find.text('2/2'), findsNWidgets(2));
  });

  testWidgets('Print makes a PDF named after the quiz and class; a failed one is said', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    final names = <String>[];
    var fail = false;
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        if (fail) throw StateError('internal detail');
        expect(String.fromCharCodes(pdf.take(4)), '%PDF');
        names.add(name);
        return true;
      }),
    ]);
    await tester.tap(find.byTooltip('Print item analysis'));
    await settle(tester);
    expect(names, ['Quiz- 1, P-1, item analysis']);
    fail = true;
    await tester.tap(find.byTooltip('Print item analysis'));
    await settle(tester);
    expect(find.text('Could not open printing. Try again.'), findsOneWidget);
  });

  testWidgets('with nothing scored, Print and Export are off', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: []);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    for (final tip in ['Print item analysis', 'Export item analysis']) {
      expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton))).onPressed, isNull);
    }
  });

  testWidgets('a row is red below the 75% target, whatever the quiz\'s pass mark', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'B', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'B'},
      {'q1': 'A', 'q2': 'B'},
      {'q1': 'A', 'q2': 'B'},
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
    ]); // right: q1 7 of 8, q2 5 of 8 = 62.5%
    await tester.runAsync(() => db.setPassPercent(quiz, 60));
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 900);
    final p = tester.element(find.byType(ItemAnalysisScreen)).palette;
    expect(tester.widget<Text>(find.text('5/8').last).style?.color, p.red);
    expect(tester.widget<Text>(find.text('7/8').last).style?.color, p.ink);
  });

  testWidgets('a question at exactly 75% is not red', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: [
      {'q1': 'B', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
      {'q1': 'A', 'q2': 'A'},
    ]);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), height: 900);
    final p = tester.element(find.byType(ItemAnalysisScreen)).palette;
    expect(tester.widget<Text>(find.text('3/4').last).style?.color, p.ink);
  });

  testWidgets('only the class the screen was opened for counts', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await tester.runAsync(() async {
      final other = await db.addClassList('Other');
      final s = await db.addStudent(classListId: other, studentId: '9', name: 'Other');
      await db.addSheet(
          quizId: quiz,
          classListId: other,
          studentRowId: s,
          responsesJson: jsonEncode({'student_id': '9', 'q1': 'B', 'q2': 'B', 'q3': 'B', 'q4': 'B'}),
          flagsJson: '[]',
          resolvedJson: '{}');
    });
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('1/3'), findsNWidgets(2)); // the other class's sheet is not counted
    expect(find.text('1/4'), findsNothing);
  });

  testWidgets('Answer key opens the key', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    await tester.tap(find.byTooltip('Answer key'));
    await settle(tester);
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).quizId, quiz);
  });

  testWidgets('Export item analysis shares one row per question, with the privacy line', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    final shared = <(String, String)>[];
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async {
        shared.add((csv, name));
        return ShareResultStatus.success;
      }),
    ]);
    expect(find.text('Exports show the answers. Staff only.'), findsOneWidget);
    await tester.tap(find.byTooltip('Export item analysis'));
    await settle(tester);
    expect(shared.single.$2, 'Quiz- 1, P-1, item analysis.csv');
    expect(shared.single.$1.trim().split(RegExp(r'\r?\n')), hasLength(5));
    expect(shared.single.$1, startsWith('question,answer,right,total,percent,'));
    expect(find.text('CSV shared'), findsOneWidget);
  });

  testWidgets('a CSV that cannot be saved says so without the raw error', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), overrides: [
      shareCsvProvider.overrideWithValue((csv, name) async => throw Exception('disk full')),
    ]);
    await tester.tap(find.byTooltip('Export item analysis'));
    await settle(tester);
    expect(find.text('Could not save the CSV. Try again.'), findsOneWidget);
    expect(find.textContaining('disk full'), findsNothing);
  });

  testWidgets('a quiz with no scanned sheets shows "Scan sheets to see which questions were hard"', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seed(tester, db, sheets: const []);
    await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list));
    expect(find.text('Scan sheets to see which questions were hard'), findsOneWidget);
    expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Export item analysis'), matching: find.byType(IconButton)).first).onPressed, isNull);
  });

  for (final b in Brightness.values) {
    testWidgets('usable at text scale 2.0, ${b.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final (quiz, list) = await seed(tester, db);
      await pumpScreen(tester, db, ItemAnalysisScreen(quizId: quiz, classListId: list), brightness: b);
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Export item analysis'), findsOneWidget);
      await expectGuidelines(tester);
    });
  }
}
