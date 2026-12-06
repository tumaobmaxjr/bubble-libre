import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'dart:typed_data';
import 'package:bubblelibre/data/quiz_data.dart';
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
    await tester.tap(find.byTooltip('Take the photo now'));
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

  testWidgets('an uncut page: the Cut card, in these words, saves nothing and signals once', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides(feedback: fb, [() => throw UncutSheet('Cut the sheet in half first')]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Cut the sheet in half first'), findsOneWidget);
    expect(find.text('Show one sheet at a time'), findsOneWidget);
    expect(find.text("Can't read this sheet"), findsNothing);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    expect(fb.signals, [ScanSignal.needsCheck]);
    await expectGuidelines(tester);
  });

  testWidgets('the scanner tells the gate which quizzes are printed 2 per page', (tester) async {
    multiUpOverride = true;
    addTearDown(() => multiUpOverride = null);
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final half = await tester.runAsync(() => createQuiz(db, {'name': 'Half', 'paper': 'a4', 'student_id_digits': 6, 'per_page': 2, 'sections': [{...abcd, 'count': 20}]}));
    final camera = FakeCaptureSource(Uint8List.fromList([1, 2, 3]));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    expect(camera.multiUpIds, {half});
  });

  testWidgets('with multiUpSheets false the gate never says cut first', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => createQuiz(db, {'name': 'Half', 'paper': 'a4', 'student_id_digits': 6, 'per_page': 2, 'sections': [{...abcd, 'count': 20}]}));
    final camera = FakeCaptureSource(Uint8List.fromList([1, 2, 3]));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    expect(camera.multiUpIds, isEmpty);
  });

  testWidgets('scanning a key on an uncut page says the same words as the Cut card', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz),
        overrides: scanOverrides([() => throw UncutSheet('Cut the sheet in half first')]));
    await tester.tap(find.text('Scan key sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.textContaining('Cut the sheet in half first'), findsOneWidget);
    expect(find.textContaining('Show one sheet at a time'), findsOneWidget);
  });

  const plain = 'Could not read this photo. Retake it with the whole sheet in view.';

  testWidgets('any other error on the scan screen: a plain message, never the exception text', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => throw StateError('internal detail')]));
    await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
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
    expect(find.text("The camera didn't start. If another app is using it, close that app, then tap Try again."), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
  });
}
