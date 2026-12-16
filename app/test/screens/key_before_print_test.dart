
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _line = 'Set the key, then print the sheets.';
const _snack = 'Math Quiz 4 is saved without a key. Set the key, then print, from the quiz.';
const _cardTitle = 'Scan the key sheet';
const _cardBody = 'Fill in one printed sheet as the key, then scan it.';

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// Opens New quiz with a name typed; [printed] gets each print's name, and the dialog answers [answer].
Future<AppDb> _newQuiz(WidgetTester tester, List<String> printed, {bool answer = true, List<Override> overrides = const []}) async {
  final db = testDb(tester);
  await tester.runAsync(() => db.setPref('paper', 'a4'));
  await pumpScreen(tester, db, const NewQuizScreen(), height: 1800, overrides: [
    printPdfProvider.overrideWithValue((pdf, name) async {
      printed.add(name);
      return answer;
    }),
    ...overrides,
  ]);
  await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Math Quiz 4');
  await settle(tester);
  return db;
}

Future<Quiz> _only(WidgetTester tester, AppDb db) async => (await tester.runAsync(db.allQuizzes))!.single;

Future<void> _answerAll(WidgetTester tester, int n) async {
  for (var q = 1; q <= n; q++) {
    final a = find.descendant(of: find.byKey(ValueKey('key-q$q')), matching: find.text('A'));
    await tester.scrollUntilVisible(a, 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(a);
    await tester.pump();
  }
  await settle(tester);
}


void main() {
  setUpAll(loadBundledFont);

  testWidgets('one Create quiz button; the card follows the key method', (tester) async {
    await _newQuiz(tester, []);
    expect(find.text('Create quiz'), findsOneWidget);
    expect(find.text('Pass 70% · Key: type it in'), findsOneWidget);
    await openQuizSettings(tester);
    for (final (method, line) in [('Scan a key sheet', 'Pass 70% · Key: scan a key sheet'), ('Set it later', 'Pass 70% · Key: set it later')]) {
      await _tap(tester, method);
      expect(find.text(line), findsOneWidget, reason: method);
      expect(find.text('Create quiz'), findsOneWidget, reason: method);
    }
  });

  testWidgets('Type it in now makes the quiz and opens the key unprinted; Save and print saves, prints once and lands on the quiz', (tester) async {
    final printed = <String>[];
    final db = await _newQuiz(tester, printed);
    await tapFooter(tester, 'Create quiz');
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).thenPrint, isTrue);
    expect(find.text(_line), findsOneWidget);
    expect(find.text('Save key'), findsNothing);
    expect(find.text('Scan key sheet'), findsNothing); // nothing is printed yet, so there is no sheet to scan
    expect(printed, isEmpty);
    expect((await _only(tester, db)).printedAt, isNull);
    await _tap(tester, 'Save and print'); // blank questions: asked first, and Go back prints nothing
    expect(find.text('20 questions have no answer. Everyone gets the point for them.'), findsOneWidget);
    await _tap(tester, 'Go back');
    expect(printed, isEmpty);
    await _answerAll(tester, 20);
    await _tap(tester, 'Save and print');
    expect(printed, ['Math Quiz 4']);
    final q = await _only(tester, db);
    expect(q.keyJson, isNotNull);
    expect(q.printedAt, isNotNull);
    expect(find.byType(KeyScreen), findsNothing);
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.text(_snack), findsNothing);
  });

  testWidgets('a cancelled print keeps the key', (tester) async {
    final printed = <String>[];
    final db = await _newQuiz(tester, printed, answer: false);
    await tapFooter(tester, 'Create quiz');
    await _answerAll(tester, 20);
    await _tap(tester, 'Save and print');
    expect(printed, ['Math Quiz 4']);
    await _tap(tester, 'No'); // no sheet came out: the quiz is free to change again
    expect((await _only(tester, db)).printedAt, isNull);
    expect((await _only(tester, db)).keyJson, isNotNull);
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.text(_snack), findsNothing);
  });

  testWidgets('back from the key without saving: the quiz stays with no key, unprinted, and a snack bar says so once', (tester) async {
    final printed = <String>[];
    final db = await _newQuiz(tester, printed);
    await tapFooter(tester, 'Create quiz');
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.text(_snack), findsOneWidget);
    final q = await _only(tester, db);
    expect((q.keyJson, q.printedAt), (null, null));
    expect(printed, isEmpty);
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.text(_snack), findsNothing); // not queued twice
  });

  testWidgets('opened from the quiz the key screen is as before', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn), height: 800);
    expect(find.text('Save key'), findsOneWidget);
    expect(find.text('Save and print'), findsNothing);
    expect(find.text(_line), findsNothing);
  });

  testWidgets('Scan a key sheet prints first; the key camera says what to do until the first photo', (tester) async {
    final printed = <String>[];
    final camera = FakeCaptureSource(Uint8List(0));
    await _newQuiz(tester, printed, overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await openQuizSettings(tester);
    await _tap(tester, 'Scan a key sheet');
    await tapFooter(tester, 'Create quiz');
    expect(printed, ['Math Quiz 4']);
    expect(find.text(_cardTitle), findsOneWidget);
    expect(find.text(_cardBody), findsOneWidget);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text(_cardTitle), findsNothing);
    expect(find.textContaining("Can't read this sheet."), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await _tap(tester, 'Scan the answer sheet'); // asked for from the key screen: no card
    expect(find.text(_cardTitle), findsNothing);
  });

  testWidgets('a camera that does not open says so, with no card over it', (tester) async {
    await _newQuiz(tester, [], overrides: [captureProvider.overrideWithValue(() async => throw Exception('no camera'))]);
    await openQuizSettings(tester);
    await _tap(tester, 'Scan a key sheet');
    await tapFooter(tester, 'Create quiz');
    expect(find.text("The camera didn't start. If another app is using it, close that app, then tap Try again."), findsOneWidget);
    expect(find.text(_cardTitle), findsNothing);
  });

  testWidgets('a camera that is denied shows Allow camera on the key camera, with no card; Allow camera opens it again', (tester) async {
    var opens = 0;
    final camera = FakeCaptureSource(Uint8List(0));
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('bubblelibre/app'), (call) async => 'ask');
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('bubblelibre/app'), null));
    await _newQuiz(tester, [], overrides: [
      captureProvider.overrideWithValue(() async {
        if (++opens == 1) throw CameraException('CameraAccessDenied', 'x');
        return camera;
      }),
    ]);
    await openQuizSettings(tester);
    await _tap(tester, 'Scan a key sheet');
    await tapFooter(tester, 'Create quiz');
    expect(find.text('BubbleLibre needs the camera to scan sheets.'), findsOneWidget);
    expect(find.text(_cardTitle), findsNothing);
    tester.view.physicalSize = const Size(390, 672); // the board's phone; pumpScreen resets it at the end
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_camera_off.png'));
    await _tap(tester, 'Allow camera');
    expect(opens, 2);
    expect(find.byKey(const Key('sheet-guide')), findsOneWidget);
    expect(find.text(_cardTitle), findsOneWidget); // the card comes back with the camera, in the hint's place
  });

  testWidgets('Set it later prints and opens no key screen', (tester) async {
    final printed = <String>[];
    await _newQuiz(tester, printed);
    await openQuizSettings(tester);
    await _tap(tester, 'Set it later');
    await tapFooter(tester, 'Create quiz');
    expect(printed, ['Math Quiz 4']);
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.byType(KeyScreen, skipOffstage: false), findsNothing);
    expect(find.text(_snack), findsNothing);
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('key_then_print$suffix', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 4', [{...abcd, 'count': 20}]);
      await pumpScreen(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn, thenPrint: true), height: 760, width: 390, brightness: brightness);
      await _answerAll(tester, 20);
      await tester.drag(find.byType(ListView), const Offset(0, 5000)); // back to the title and its line
      await settle(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(KeyScreen), matchesGoldenFile('goldens/key_then_print$suffix.png'));
    });
  }

  testWidgets('key_scan_card', (tester) async {
    await _newQuiz(tester, [], overrides: [captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0)))]);
    await openQuizSettings(tester);
    await _tap(tester, 'Scan a key sheet');
    tester.view.physicalSize = const Size(390, 760);
    await tapFooter(tester, 'Create quiz');
    await expectGuidelines(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_scan_card.png'));
  });
}
