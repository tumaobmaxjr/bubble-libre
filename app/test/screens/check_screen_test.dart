import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('check a flag, then match an unknown student', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fixture = jsonDecode(File('test/fixtures/scans/20-abcd-1.json').readAsStringSync()) as Map;
    final crop = base64Decode(fixture['flag_crops_png']['q12'] as String);
    final nameCrop = base64Decode(fixture['name_crop_png'] as String);
    await tester.runAsync(() async {
      final ben = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz');
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          studentRowId: ben.id,
          responsesJson: jsonEncode({'student_id': '004218', for (var q = 1; q <= 20; q++) 'q$q': q == 7 ? null : 'A'}),
          flagsJson: jsonEncode([
            {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0], [0, 2]], 'suggestion': 'A', 'crop_png': base64Encode(crop)}
          ]),
          resolvedJson: '{}');
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          responsesJson: jsonEncode({'student_id': '777777', 'q1': 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}',
          nameCrop: nameCrop);
    });
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));

    expect(find.text('Check Q7'), findsOneWidget);
    expect(find.text('Cruz, Ben, 1 of 2 to check'), findsOneWidget);
    expect(find.text('C looks erased. Which did Ben mean?'), findsOneWidget);
    expect(find.text('Next (1 left)'), findsOneWidget);
    await settleImages(tester);
    await expectGuidelines(tester);
    await expectLater(find.byType(CheckScreen), matchesGoldenFile('goldens/check_screen.png'));
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list), brightness: Brightness.dark);
    await settleImages(tester);
    await expectGuidelines(tester);
    await expectLater(find.byType(CheckScreen), matchesGoldenFile('goldens/check_screen_dark.png'));

    await tester.tap(find.text('Next (1 left)'));
    await settle(tester);
    var sheets = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect(jsonDecode(sheets.first.resolvedJson), {'q7': 'A'});

    expect(find.text('Who is this?'), findsOneWidget);
    expect(find.text('2 of 2 to check'), findsOneWidget);
    expect(find.text('Student ID 777777 is not on Grade 8 Rizal.'), findsOneWidget);
    await expectGuidelines(tester);
    await tester.enterText(find.byType(TextField), 'ana');
    await settle(tester);
    expect(find.text('Cruz, Ben'), findsNothing);
    await tester.tap(find.text('Reyes, Ana'));
    await settle(tester);
    sheets = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect(sheets.last.studentRowId, isNotNull);
    expect(find.text('Nothing left to check.'), findsOneWidget);
  });

  testWidgets('Leave blank checks the flag as no answer', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() async {
      final ana = (await db.studentsIn(list)).first;
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          studentRowId: ana.id,
          responsesJson: jsonEncode({'student_id': '004217', 'q3': null}),
          flagsJson: jsonEncode([
            {'question': 'q3', 'reason': 'multiple', 'cells': [[0, 1], [0, 2]], 'suggestion': null}
          ]),
          resolvedJson: '{}');
    });
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    expect(find.text('B and C are both filled. Which did Ana mean?'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Leave blank'));
    await settle(tester);
    final sheet = (await tester.runAsync(() => db.sheetsFor(quiz)))!.single;
    expect(jsonDecode(sheet.resolvedJson), {'q3': null});
  });

  Future<(int, int)> seedNumberAndRanking(WidgetTester tester, AppDb db, List<Map<String, Object?>> flags) async {
    final quiz = await seedQuiz(tester, db, 'Quiz', [
      {'type': 'numerical', 'digits': 3},
      {'type': 'ranking', 'items': ['Math', 'Reading', 'Science']},
    ], key: {
      'questions': {
        'q1': {'answer': '42'},
        'q2': {'answer': ['Math', 'Reading', 'Science']},
      }
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('P');
      final ana = await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      await db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: ana,
          responsesJson: jsonEncode({'student_id': '004217', 'q1': null, 'q2': null}),
          flagsJson: jsonEncode(flags),
          resolvedJson: '{}');
      return l;
    }))!;
    return (quiz, list);
  }

  testWidgets('a flagged number takes digits only, at most its digit count', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedNumberAndRanking(tester, db, [
      {'question': 'q1', 'reason': 'ambiguous', 'cells': [[2, 1]], 'suggestion': '1?3'}
    ]);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    bool canGoOn() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Done')).onPressed != null;
    expect(canGoOn(), isFalse); // "1?3" is the engine's guess, not a number
    await tester.enterText(find.byType(TextField), ''); // the teacher clears the guess first
    await tester.enterText(find.byType(TextField), '0x427');
    await settle(tester);
    expect(find.text('042'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await settle(tester);
    final sheet = (await tester.runAsync(() => db.sheetsFor(quiz)))!.single;
    expect(jsonDecode(sheet.resolvedJson), {'q1': '042'});
  });

  testWidgets('a flagged ranking is chosen with bubbles and must use every item once', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedNumberAndRanking(tester, db, [
      {'question': 'q2', 'reason': 'invalid_rank', 'cells': [[0, 0], [1, 0]], 'suggestion': null}
    ]);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list), height: 800);
    bool canGoOn() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Done')).onPressed != null;
    expect(find.byType(TextField), findsNothing);
    for (final (item, pos) in [('Reading', 1), ('Math', 2), ('Science', 3)]) {
      expect(canGoOn(), isFalse);
      await tester.tap(find.byKey(ValueKey('rank-q2-$item-$pos')));
      await settle(tester);
    }
    await expectGuidelines(tester);
    await tester.tap(find.text('Done'));
    await settle(tester);
    final sheet = (await tester.runAsync(() => db.sheetsFor(quiz)))!.single;
    expect(jsonDecode(sheet.resolvedJson), {'q2': ['Reading', 'Math', 'Science']});
  });

  testWidgets('a blank on a faded print says why, without asking which mark', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() async {
      final ben = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ben Cruz');
      await db.addSheet(
          quizId: quiz,
          classListId: list,
          studentRowId: ben.id,
          responsesJson: jsonEncode({'student_id': '004218', for (var q = 1; q <= 20; q++) 'q$q': q == 7 ? null : 'A'}),
          flagsJson: jsonEncode([{'question': 'q7', 'reason': 'faded', 'cells': [], 'suggestion': null}]),
          resolvedJson: '{}');
    });
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list));
    expect(find.text('The print looks faded. Retake in better light, or check the blank answers.'), findsOneWidget);
    await settleImages(tester);
    await expectGuidelines(tester);
    await expectLater(find.byType(CheckScreen), matchesGoldenFile('goldens/check_screen_faded.png'));
  });

  test('a number\'s flag sentence names the digits marked, not the column positions', () {
    final t = Template.fromJson(
        jsonDecode(File('test/fixtures/sheet_spec-example.json').readAsStringSync())['template'] as Map<String, dynamic>);
    final q = t.question('student_id');
    expect(flagSentence(Flag(questionId: q.id, reason: 'ambiguous', cells: [(4, 1)]), q, 'Ana Reyes'),
        '4 is lightly marked. Which did Ana mean?');
    expect(flagSentence(Flag(questionId: q.id, reason: 'erased', cells: [(7, 0), (3, 0)], suggestion: '7'), q, 'Ana'),
        '3 looks erased. Which did Ana mean?');
    // a bubble circled or shaded around a white middle, not filled in (ADR-0005, 2026-12-07)
    expect(flagSentence(Flag(questionId: q.id, reason: 'circled', cells: [(7, 5)], suggestion: '12345'), q, 'Ana'),
        '7 looks circled, not shaded. Which did Ana mean?');
    // an X or a tick is never read on its own: it may mean "not this one" (the owner's call, 2026-12-07)
    expect(flagSentence(Flag(questionId: q.id, reason: 'stroke', cells: [(7, 5)], suggestion: null), q, 'Ana'),
        '7 has an X or a check, not shading. Which did Ana mean?');
  });
}
