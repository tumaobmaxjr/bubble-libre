import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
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

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('ScanAlready: the four cards$suffix', (tester) async {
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
          AlreadyScanned(name, first, last, DateTime.now(), q, l, sheetSaved: false, tries: tries, canRetake: true);
      // the board's Cruz card comes from the any-quiz scanner, which names the quiz and class
      final anyQuiz = ScanFlow(db);
      Widget view(ScanCard c, [ScanFlow? f]) =>
          Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 10), child: ScanCardView(card: c, flow: f ?? flow, db: db, onFix: (_) {}, onKey: (_) {}));

      tester.view.physicalSize = const Size(390, 1090);
      await pumpScreen(tester, db, Scaffold(
        backgroundColor: const Color(0xFF0E1012),
        body: SingleChildScrollView(child: Column(children: [
          const SizedBox(height: 40),
          view(card('Reyes, Ana', nov4, nov4, 1)),
          view(card('Lim, Dan', today, today, 1)),
          view(card('Cruz, Ben', nov4, nov11, 2), anyQuiz),
          view(saved),
        ])),
      ), height: 1090, width: 390, brightness: brightness);
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/scan_already$suffix.png'));
    });
  }

  testWidgets('the any-quiz scanner tells the try on the Saved card too', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
    final l = (await tester.runAsync(() => db.getClassList(list)))!;
    final saved = (await tester.runAsync(() async {
      await db.addSheet(quizId: quiz, classListId: list, studentRowId: (await db.studentsIn(list)).first.id,
          responsesJson: jsonEncode({'student_id': '004217'}), flagsJson: '[]', resolvedJson: '{}');
      return Saved((await sheetViews(db, q, classListId: list)).single, q, l, tryNo: 3);
    }))!;
    await pumpScreen(tester, db, Scaffold(body: ScanCardView(card: saved, flow: ScanFlow(db), db: db, onFix: (_) {}, onKey: (_) {})));
    expect(find.text('Saved as try 3'), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget);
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

  /// Math Quiz 3 for two classes with a key and the rule, and its retake quiz; returns (original, retake).
  Future<(int, int)> seedPair(WidgetTester tester, AppDb db, {bool withRetake = true}) async {
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}],
        key: {'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}});
    final again = await tester.runAsync<int>(() async {
      await db.setQuizClasses(id, [await db.addClassList('Grade 8 Malunggay'), await db.addClassList('Grade 8 Kamagong')]);
      await db.setQuizDate(id, DateTime(2026, 11, 4));
      await db.setPassPercent(id, 60);
      await db.setRetakeRule(id, 'highest');
      return !withRetake ? 0 : createQuiz(db, {'name': 'Math Quiz 3 retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 20}]}, retakeOf: id);
    });
    return (id, again!);
  }

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('NewQuizRetake$suffix: New quiz made from a quiz', (tester) async {
      final db = testDb(tester);
      final (id, _) = await seedPair(tester, db, withRetake: false);
      final quiz = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, NewQuizScreen(from: quiz, retake: true), height: 844, width: 390, brightness: brightness);
      await settlePreview(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_retake$suffix.png'));
    });

    testWidgets('RetakeRuleEdit$suffix: the rule on the original, and read-only on its retake quiz', (tester) async {
      final db = testDb(tester);
      final (id, again) = await seedPair(tester, db);
      for (final (quiz, name) in [(id, 'retake_rule_edit'), (again, 'retake_rule_edit_readonly')]) {
        await pumpScreen(tester, db, EditQuizScreen(key: ValueKey(quiz), quizId: quiz), height: 1400, width: 390, brightness: brightness);
        await openQuizSettings(tester);
        await settle(tester);
        await settlePreview(tester);
        // the retake rule lives in Quiz settings now: the golden is the sheet
        await expectLater(find.byType(BottomSheet), matchesGoldenFile('goldens/$name$suffix.png'));
        await tester.tap(find.text('Done').last);
        await settle(tester);
      }
    });
  }
}
