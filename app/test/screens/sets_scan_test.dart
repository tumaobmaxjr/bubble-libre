// Scanning the sheets of a quiz with sets: nothing to pick, each sheet goes to its quiz as its own set (spec 2026-12-18).
import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  for (final anyQuiz in [false, true]) {
    testWidgets("Set B's sheet is saved on the quiz as Set B, with its key${anyQuiz ? ', from the any-quiz scanner' : ''}; a retake may be another set", (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      final setB = (await tester.runAsync(() async {
        await db.setSetCount(quiz, 2);
        await db.setRetakeRule(quiz, 'highest'); // or the first retake asks
        await db.setSetKey(quiz, 'B', jsonEncode({'questions': {'q1': {'answer': 'D'}}}));
        return (await db.setsOf(quiz)).single.id;
      }))!;
      ScanOutcome sheet(int template, String answer) =>
          ScanOutcome(templateId: template, responses: {'student_id': '004217', 'q1': answer}, flags: const []);
      await pumpScreen(tester, db, anyQuiz ? const ScanScreen() : ScanScreen(quizId: quiz, classListId: list),
          overrides: scanOverrides([() => sheet(setB, 'D'), () => sheet(quiz, 'B')]));
      Future<void> shoot() async {
        await tester.tap(find.byTooltip('Take the photo now'));
        await settle(tester);
      }

      Future<List<(String?, double?)>> saved() async =>
          [for (final v in (await tester.runAsync(() async => sheetViews(db, (await db.getQuiz(quiz))!)))!) (v.row.setLetter, v.score)];
      await shoot();
      expect(await saved(), [('B', 1)]);
      await shoot();
      expect(find.textContaining('Already scanned'), findsOneWidget); // the same student on the same quiz
      await tester.tap(find.text('Save as retake'));
      await settle(tester);
      expect((await saved()).map((s) => s.$1), ['B', null]);
    });
  }

  testWidgets('printing a quiz with sets makes one PDF with every set', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await tester.runAsync(() => db.setSetCount(id, 3));
    var pages = 0;
    await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        pages = '/Type/Page/'.allMatches(latin1.decode(pdf).replaceAll(' ', '')).length;
        return true;
      }),
    ]);
    await tester.tap(find.byTooltip('Print answer sheets'));
    await settle(tester);
    expect(pages, 3);
  });
}
