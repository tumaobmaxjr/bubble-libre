import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// Fixes from the Task 2 design review.
void main() {
  setUpAll(loadBundledFont);

  final answers = {for (var q = 1; q <= 20; q++) 'q$q': 'A'};
  const aside = 'Set this sheet aside, nothing is saved';

  Future<void> scanHome(WidgetTester tester, AppDb db, ScanOutcome Function() sheet) async {
    await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([sheet, sheet]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
  }

  Future<void> twoNarras(WidgetTester tester, AppDb db, int quiz) => tester.runAsync(() async {
        final a = await db.addClassList('Grade 7 Narra'), b = await db.addClassList('Grade 8 Narra');
        await db.setQuizClasses(quiz, [...await db.classesOf(quiz), a, b]);
      });

  testWidgets('classes that share a short name keep their full names on the buttons', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await twoNarras(tester, db, quiz);
    await scanHome(tester, db, () => outcome('999999', answers));
    expect(find.text('Grade 7 Narra'), findsOneWidget);
    expect(find.text('Grade 8 Narra'), findsOneWidget);
    expect(find.text('Narra'), findsNothing);
  });

  testWidgets("the card's X takes a tap anywhere in its 48 box, not just on the glyph", (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await twoNarras(tester, db, quiz);
    await scanHome(tester, db, () => outcome('999999', answers));
    await tester.tapAt(tester.getCenter(find.byTooltip(aside)) + const Offset(0, 16));
    await settle(tester);
    expect(find.text('Which class is this sheet for?'), findsNothing);
  });

  group('at twice the text size on a 640-high phone', () {
    Future<void> big(WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }

    testWidgets('No student ID keeps both its buttons reachable', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await big(tester);
      await scanHome(tester, db, () => outcome('', answers, flags: [Flag(questionId: 'student_id', reason: 'blank', cells: const [])]));
      await tester.ensureVisible(find.text('Pick student'));
      await tester.ensureVisible(find.text('Leave unmatched'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Which class lists every class, reachable by scrolling', (tester) async {
      final db = testDb(tester);
      final (quiz, _) = await seedClassQuiz(tester, db);
      await twoNarras(tester, db, quiz);
      await big(tester);
      await scanHome(tester, db, () => outcome('999999', answers));
      await tester.ensureVisible(find.text('Grade 8 Narra'));
      expect(tester.takeException(), isNull);
    });
  });
}
