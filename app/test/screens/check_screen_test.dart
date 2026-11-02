import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/screens/check_screen.dart';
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
    expect(find.text('Ben Cruz, 1 of 2 to check'), findsOneWidget);
    expect(find.text('C looks erased. Which did Ben mean?'), findsOneWidget);
    expect(find.text('Next (1 left)'), findsOneWidget);
    await settleImages(tester);
    await expectGuidelines(tester);
    await expectLater(find.byType(CheckScreen), matchesGoldenFile('goldens/check_screen.png'));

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
    expect(find.text('Ben Cruz'), findsNothing);
    await tester.tap(find.text('Ana Reyes'));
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
}
