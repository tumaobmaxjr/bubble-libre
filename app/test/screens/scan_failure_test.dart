import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the engine refuses a photo: its message is shown and nothing is saved', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => throw ScanFailure('Only 3 markers found; retake it with the whole sheet in view.')]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Only 3 markers found; retake it with the whole sheet in view.'), findsOneWidget);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    expect(find.text('0 of 2 scanned'), findsOneWidget);
    await expectGuidelines(tester);
  });
}
