import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the engine refuses a photo: the Can\'t read card is shown, not its message, and nothing is saved', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides(feedback: fb, [() => throw ScanFailure('Only 3 markers found; retake it with the whole sheet in view.')]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text("Can't read this sheet"), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.textContaining('markers'), findsNothing);
    expect(find.textContaining('template'), findsNothing);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    expect(find.text('0 / 2'), findsOneWidget);
    expect(fb.signals, [ScanSignal.needsCheck]); // the phone buzzes so the teacher looks up
    await expectGuidelines(tester);
  });

  const plain = 'Could not read this photo. Retake it with the whole sheet in view.';

  testWidgets('any other error on the scan screen: a plain message, never the exception text', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => throw StateError('internal detail')]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text(plain), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
  });

  testWidgets('any other error scanning the key: a plain message, never the exception text', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz),
        overrides: scanOverrides([() => throw StateError('internal detail')]));
    await tester.tap(find.text('Scan key sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text(plain), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
  });

  testWidgets("the key screen refuses another quiz's sheet with a plain message", (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz),
        overrides: scanOverrides([() => throw QuizNotOnPhone('no known template found (marker template id seen: 5)')]));
    await tester.tap(find.text('Scan key sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.textContaining("This isn't this quiz's sheet"), findsOneWidget);
    expect(find.textContaining('template'), findsNothing);
  });

  testWidgets('a print error: a plain message, never the exception text', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id),
        overrides: [printPdfProvider.overrideWithValue((pdf, name) async => throw StateError('internal detail'))]);
    await tester.tap(find.byTooltip('Print answer sheets'));
    await settle(tester);
    expect(find.text('Could not print. Try again.'), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
  });

  testWidgets('a camera that will not open says what to do, never the exception text', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => throw StateError('internal detail')),
    ]);
    await settle(tester);
    expect(find.textContaining("The camera didn't open"), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
  });
}
