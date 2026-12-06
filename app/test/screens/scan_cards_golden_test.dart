import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/moved_sheets_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/material.dart' show Brightness, Size, Widget;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// The scanner's cards and the Moved sheets page at the board's 390 wide, to compare with the canvas boards.
void main() {
  setUpAll(loadBundledFont);

  final answers = {for (var q = 1; q <= 20; q++) 'q$q': 'A'};

  Future<int> seedOther(WidgetTester tester, AppDb db, {String name = 'Cruz, Ben', String id = '000001'}) async {
    final quiz = await seedQuiz(tester, db, 'Science long test', [{...abcd, 'count': 20}], key: {
      'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}
    });
    await tester.runAsync(() async {
      final l = await db.addClassList('Grade 8 Kamagong');
      await db.addStudent(classListId: l, studentId: id, name: name);
      await db.setQuizClasses(quiz, [l]);
    });
    return quiz;
  }

  /// Opens [outcomes] one tap at a time on the scanner, at 390 × 844.
  Future<void> scan(WidgetTester tester, AppDb db, Widget screen, List<ScanOutcome Function()> outcomes,
      {Brightness brightness = Brightness.light}) async {
    await pumpScreen(tester, db, screen, overrides: scanOverrides(outcomes), brightness: brightness);
    tester.view.physicalSize = const Size(390, 844);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
  }

  Future<void> golden(WidgetTester tester, String name) =>
      expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/$name.png'));

  testWidgets('moved to another quiz, and the Moved sheets page', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final other = await seedOther(tester, db);
    await scan(tester, db, ScanScreen(quizId: quiz, classListId: list), [() => outcome('000001', answers, quiz: other)]);
    await golden(tester, 'scan_card_moved_quiz');
    await tester.tap(find.text('1 moved'));
    await settle(tester);
    await expectLater(find.byType(MovedSheetsScreen), matchesGoldenFile('goldens/moved_sheets_screen.png'));
  });

  testWidgets('moved to another quiz, dark', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final other = await seedOther(tester, db);
    await scan(tester, db, ScanScreen(quizId: quiz, classListId: list), [() => outcome('000001', answers, quiz: other)],
        brightness: Brightness.dark);
    await golden(tester, 'scan_card_moved_quiz_dark');
  });

  testWidgets('asks to add a class, then saved to another class', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedOther(tester, db);
    await scan(tester, db, ScanScreen(quizId: quiz, classListId: list), [() => outcome('000001', answers)]);
    await golden(tester, 'scan_card_add_class');
    await tester.tap(find.text('Add Kamagong to quiz'));
    await settle(tester);
    await golden(tester, 'scan_card_moved_class');
  });

  testWidgets('asks which class when two lists have the same child', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedOther(tester, db, name: 'Ana Reyes', id: '004217');
    final kamagong = (await tester.runAsync(() async => (await db.allClassLists()).firstWhere((c) => c.name.endsWith('Kamagong')).id))!;
    await tester.runAsync(() async => db.setQuizClasses(quiz, [list, kamagong]));
    await scan(tester, db, const ScanScreen(), [() => outcome('004217', answers)]); // no class selected: rule 4
    await golden(tester, 'scan_card_which_class');
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('the any-quiz scanner names the quiz and class on a saved sheet$suffix', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await scan(tester, db, const ScanScreen(), [() => outcome('004217', answers)], brightness: brightness);
      await golden(tester, 'scan_card_saved_any$suffix');
    });
  }

  for (final (name, make) in <(String, ScanOutcome Function())>[
    ('no_id', () => outcome('', answers, flags: [Flag(questionId: 'student_id', reason: 'blank', cells: const [])])),
    ('unknown_id', () => outcome('999999', answers)),
    ('faded', () => outcome('004217', {...answers, 'q7': null}, flags: [Flag(questionId: 'q7', reason: 'faded', cells: const [])])),
  ]) {
    for (final (brightness, suffix) in [(Brightness.light, ''), if (name == 'no_id') (Brightness.dark, '_dark')]) {
      testWidgets('problem card: $name$suffix', (tester) async {
        final db = testDb(tester);
        final (quiz, list) = await seedClassQuiz(tester, db);
        await scan(tester, db, ScanScreen(quizId: quiz, classListId: list), [make], brightness: brightness);
        if (name == 'faded') expect(find.text('Retake in better light, or check the blank answers.'), findsOneWidget);
        await golden(tester, 'scan_card_$name$suffix');
      });
    }
  }

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('problem cards: already scanned and can\'t read$suffix', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await scan(tester, db, ScanScreen(quizId: quiz, classListId: list),
          [() => outcome('004217', answers), () => outcome('004217', answers), () => throw ScanFailure('no markers')],
          brightness: brightness);
      await tester.pump(const Duration(seconds: 2)); // the saved card goes by itself
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget); // no golden: the card says the time it was saved
      await tester.tap(find.text('Keep first'));
      await settle(tester);
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      await golden(tester, 'scan_card_cant_read$suffix');
    });
  }
}
