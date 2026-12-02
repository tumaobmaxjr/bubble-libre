import 'dart:convert';

import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/scan_flow.dart';
import 'package:bubblelibre/widgets/retake_rule_sheet.dart';
import 'package:bubblelibre/widgets/scan_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// Boards ScanAlready and RetakeRule at 390 wide, to compare with the canvas.
void main() {
  setUpAll(loadBundledFont);

  testWidgets('ScanAlready: the four cards', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
    final l = (await tester.runAsync(() => db.getClassList(list)))!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9, 42);
    final nov4 = DateTime(2026, 11, 4, 9, 42), nov11 = DateTime(2026, 11, 11, 9, 42);
    final flow = ScanFlow(db, quizId: quiz, classId: list);
    final saved = (await tester.runAsync(() async {
      final ana = (await db.studentsIn(list)).first;
      await db.addSheet(
          quizId: quiz, classListId: list, studentRowId: ana.id,
          responsesJson: jsonEncode({'student_id': '004217', for (var i = 1; i <= 20; i++) 'q$i': 'A'}), flagsJson: '[]', resolvedJson: '{}');
      return Saved((await sheetViews(db, q, classListId: list)).single, q, l, tryNo: 2);
    }))!;
    AlreadyScanned card(String name, DateTime first, DateTime last, int tries) =>
        AlreadyScanned(name, first, last, q, l, sheetSaved: false, tries: tries, canRetake: true);
    Widget view(ScanCard c) => Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 10), child: ScanCardView(card: c, flow: flow, db: db, onFix: (_) {}));

    tester.view.physicalSize = const Size(390, 1090);
    await pumpScreen(tester, db, Scaffold(
      backgroundColor: const Color(0xFF0E1012),
      body: SingleChildScrollView(child: Column(children: [
        const SizedBox(height: 40),
        view(card('Reyes, Ana', nov4, nov4, 1)),
        view(card('Lim, Dan', today, today, 1)),
        view(card('Cruz, Ben', nov4, nov11, 2)),
        view(saved),
      ])),
    ), height: 1090, width: 390);
    await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/scan_already.png'));
  });

  testWidgets('RetakeRule: nothing picked, then one picked', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, Builder(builder: (context) => Scaffold(body: Center(child: TextButton(
      onPressed: () => showRetakeRuleSheet(context, quizName: 'Math Quiz 3', action: 'Save as retake'),
      child: const Text('open'))))), height: 844, width: 390);
    await tester.tap(find.text('open'));
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/retake_rule.png'));
    await tester.tap(find.text('Highest'));
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/retake_rule_picked.png'));
  });
}
