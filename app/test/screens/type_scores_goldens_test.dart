import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/screens/type_answers_screen.dart';
import 'package:bubblelibre/widgets/type_score_sheet.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// Goldens of the typed-result screens and the keep-which card, light and dark, at 360 and 390 wide.
void main() {
  setUpAll(loadBundledFont);

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    Future<(AppDb, int, int, int)> seed(WidgetTester tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      final ana = (await tester.runAsync(() async => (await db.allStudents()).first.id))!;
      return (db, quiz, list, ana);
    }

    testWidgets('type answers$suffix', (tester) async {
      final (db, quiz, _, ana) = await seed(tester);
      final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
      final s = (await tester.runAsync(() => db.allStudents().then((l) => l.firstWhere((x) => x.id == ana))))!;
      await pumpScreen(tester, db, TypeAnswersScreen(quiz: q, student: s, initial: const {'q1': 'A', 'q2': 'C', 'q4': 'B'}), brightness: brightness);
      await expectLater(find.byType(TypeAnswersScreen), matchesGoldenFile('goldens/type_answers$suffix.png'));
    });

    testWidgets('type a score sheet$suffix', (tester) async {
      final (db, quiz, _, ana) = await seed(tester);
      final q = (await tester.runAsync(() => db.getQuiz(quiz)))!;
      final s = (await tester.runAsync(() => db.allStudents().then((l) => l.firstWhere((x) => x.id == ana))))!;
      await pumpScreen(tester, db, Builder(builder: (c) => TextButton(onPressed: () => showTypeScoreSheet(c, db, quiz: q, student: s), child: const Text('Open'))), brightness: brightness);
      await tester.tap(find.text('Open'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '18.5');
      await tester.tap(find.text('Oral or make-up'));
      await settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/type_score_sheet$suffix.png'));
    });

    testWidgets('typed score on the student sheet$suffix', (tester) async {
      final (db, quiz, list, ana) = await seed(tester);
      final id = (await tester.runAsync(() async {
        final id = await db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ana, score: 18, reason: 'oral');
        await (db.update(db.sheets)..where((s) => s.id.equals(id))).write(SheetsCompanion(createdAt: Value(DateTime(2026, 9, 30, 10, 15)))); // not the clock
        return id;
      }))!;
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id), brightness: brightness);
      await expectLater(find.byType(StudentSheetScreen), matchesGoldenFile('goldens/typed_student_sheet$suffix.png'));
    });

    testWidgets('keep which card$suffix', (tester) async {
      final (db, quiz, list, ana) = await seed(tester);
      await tester.runAsync(() => db.addTypedSheet(quizId: quiz, classListId: list, studentRowId: ana, score: 18));
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
          overrides: scanOverrides([() => outcome('004217', {for (var i = 1; i <= 20; i++) 'q$i': 'A'})]), brightness: brightness);
      tester.view.physicalSize = const Size(390, 844);
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      expect(find.text('Keep the typed score'), findsOneWidget);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_card_keep_which$suffix.png'));
    });
  }
}
