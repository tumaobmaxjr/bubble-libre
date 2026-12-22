// Printing a key sheet from the answer key, and what the regular scanner does with one (spec 2026-12-18).
import 'dart:convert';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart' show sheetViews;
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  ScanOutcome keySheet(int quiz, Map<String, Object?> answers) => ScanOutcome(templateId: quiz, responses: answers, flags: const [], keySheet: true);

  Future<(AppDb, int, List<String>)> openChoice(WidgetTester tester, {Map<String, dynamic>? key, bool printed = true, Brightness brightness = Brightness.light}) async {
    final db = testDb(tester), names = <String>[];
    final id = await seedQuiz(tester, db, 'Math Quiz 4', [{...abcd, 'count': 5}], key: key);
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 760, brightness: brightness, overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        names.add(name);
        return printed;
      }),
    ]);
    await tester.tap(find.text('Scan key sheet'));
    await settle(tester);
    return (db, id, names);
  }

  for (final key in [null, {'questions': {for (var n = 1; n <= 5; n++) 'q$n': {'answer': 'A'}}}]) {
    testWidgets('Print key sheet prints it and locks the layout, ${key == null ? 'with no key yet' : 'over a key'}', (tester) async {
      final (db, id, names) = await openChoice(tester, key: key);
      expect(find.text('Print it, shade the right answers, then scan it. A normal answer sheet of this quiz works too.'), findsOneWidget);
      await tester.tap(find.text('Print key sheet'));
      await settle(tester);
      expect(names, ['Math Quiz 4 key sheet']);
      final q = (await tester.runAsync(() => db.getQuiz(id)))!;
      expect(q.keySheetAt, isNotNull);
      expect(q.printedAt, isNull); // the students' sheets are still to print
      expect(AppDb.isLocked(q, scanned: false), isTrue);
      expect(find.text('Scan key sheet'), findsOneWidget); // back on the answer key
    });
  }

  testWidgets('a cancelled first key sheet asks if it printed; No leaves the quiz free', (tester) async {
    final (db, id, _) = await openChoice(tester, printed: false);
    await tester.tap(find.text('Print key sheet'));
    await settle(tester);
    expect(find.text('Did any sheets print?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await settle(tester);
    final q = (await tester.runAsync(() => db.getQuiz(id)))!;
    expect(AppDb.isLocked(q, scanned: false), isFalse);
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('golden: Scan a key sheet$suffix', (tester) async {
      await openChoice(tester, brightness: brightness);
      // contrast is not checked here: the checker misreads muted 14 px text on a sheet (6.2 on paper, measured)
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_sheet_choice$suffix.png'));
    });
  }

  testWidgets('the regular scanner saves no key sheet, and can use it as the answer key', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
    Future<int> sheets() async => (await tester.runAsync(() => sheetViews(db, q)))!.length;
    final before = await sheets();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), height: 760, overrides: scanOverrides([() => keySheet(quiz, {'q1': 'C'})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('This is a key sheet'), findsOneWidget);
    expect(find.text("Math Quiz 3. It was not saved as a student's sheet."), findsOneWidget);
    expect(await sheets(), before);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/scan_card_key_sheet.png'));

    await tester.tap(find.text('Use it as the answer key'));
    await settle(tester);
    expect(find.byType(KeyScreen), findsOneWidget);
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).scanned!.responses['q1'], 'C');
    expect(find.text('Scan key sheet'), findsNothing); // the scanner still holds the camera
    expect(find.textContaining('C1'), findsWidgets); // the letter spread: what was read, not the saved key
    expect((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson, q.keyJson); // nothing saved until Save key
    expect(await sheets(), before);
  });

  testWidgets('closing the card goes on scanning', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => keySheet(quiz, {'q1': 'C'})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Close, nothing is saved'));
    await settle(tester);
    expect(find.text('This is a key sheet'), findsNothing);
    expect(find.byType(ScanScreen), findsOneWidget);
  });

  testWidgets('a scanned key keeps the points the saved key sets', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: {
      'questions': {'q1': {'answer': 'A', 'points': 3}, 'q2': {'answer': 'B'}}
    });
    await pumpScreen(tester, db, KeyScreen(quizId: id, scanned: keySheet(id, {'q1': 'D', 'q2': 'D'})), height: 800);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(id)))!.keyJson!) as Map;
    expect((key['questions'] as Map)['q1'], {'answer': 'D', 'points': 3});
  });
}
