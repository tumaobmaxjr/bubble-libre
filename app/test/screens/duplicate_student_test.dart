import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  for (final (choice, kept) in [('Keep the first', 'A'), ('Replace', 'B')]) {
    testWidgets('same student scanned twice, "$choice" keeps exactly one sheet', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
          overrides: scanOverrides([
            () => outcome('004217', {'q1': 'A'}),
            () => outcome('004217', {'q1': 'B'}),
          ]));
      await tester.tap(find.byTooltip('Scan sheet'));
      await settle(tester);
      expect(find.text('Ana Reyes'), findsOneWidget);

      await tester.tap(find.byTooltip('Scan sheet'));
      await settle(tester);
      expect(find.text('Replace or keep the first?'), findsOneWidget);
      await tester.tap(find.text(choice));
      await settle(tester);

      final saved = await savedResponses(tester, db, quiz);
      expect(saved, hasLength(1));
      expect(saved.single['q1'], kept);
      expect(find.text('1 of 2 scanned'), findsOneWidget);
    });
  }
}
