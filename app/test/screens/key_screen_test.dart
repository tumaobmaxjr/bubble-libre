import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

Finder inRow(String qid, Finder f) => find.descendant(of: find.byKey(ValueKey('key-$qid')), matching: f);

bool saveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save key')).onPressed != null;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('key rows have a tone step, not a rule', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    BoxDecoration? deco(String qid) => tester.widget<Container>(find.byKey(ValueKey('key-$qid'))).decoration as BoxDecoration?;
    expect(deco('q1')?.border, isNull);
    expect(deco('q2')?.color, Palette.light.band);
    expect(deco('q2')?.border, isNull);
  });

  testWidgets('scanned key: unclear marks are "? tap to fix" and block Save key until fixed', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: scanOverrides([
      () => outcome('000000', {'q1': 'A', 'q2': 'B', 'q3': null, 'q4': 'C', 'q5': 'D'},
          flags: [Flag(questionId: 'q4', reason: 'erased', cells: [(0, 2), (0, 1)], suggestion: 'C')]),
    ]));
    await tester.tap(find.text('Scan the answer sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);

    expect(inRow('q3', find.text('? tap to fix')), findsOneWidget);
    expect(inRow('q4', find.text('? tap to fix')), findsOneWidget);
    expect(find.text('? tap to fix'), findsNWidgets(2));
    expect(saveEnabled(tester), isFalse);
    await expectGuidelines(tester);

    await tester.tap(inRow('q3', find.text('A')));
    await settle(tester);
    expect(saveEnabled(tester), isFalse);
    expect(inRow('q3', find.text('? tap to fix')), findsNothing);
    await tester.tap(inRow('q4', find.text('Keep C')));
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    expect(saveEnabled(tester), isTrue);

    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['template_id'], quiz);
    expect(key['questions'], {
      'q1': {'answer': 'A'},
      'q2': {'answer': 'B'},
      'q3': {'answer': 'A'},
      'q4': {'answer': 'C'},
      'q5': {'answer': 'D'},
    });
  });

  testWidgets('the key screen meets the guidelines in dark mode', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, brightness: Brightness.dark);
    await expectGuidelines(tester);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await expectGuidelines(tester);
  });

  testWidgets('type it in: every question must be answered before Save key', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'true_false', 'count': 2}, {'type': 'multi_select', 'options': 3, 'count': 1}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    expect(find.text('? tap to fix'), findsNWidgets(3));
    expect(saveEnabled(tester), isFalse);
    await tester.tap(inRow('q1', find.text('T')));
    await tester.tap(inRow('q2', find.text('F')));
    await tester.tap(inRow('q3', find.text('A')));
    await tester.tap(inRow('q3', find.text('C')));
    await settle(tester);
    expect(saveEnabled(tester), isTrue);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {
      'q1': {'answer': 'T'},
      'q2': {'answer': 'F'},
      'q3': {'answer': ['A', 'C']},
    });
  });

  testWidgets('a typed number counts without pressing Enter', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'numerical', 'digits': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField), '205');
    await settle(tester);
    expect(saveEnabled(tester), isTrue);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {'q1': {'answer': '205'}});
  });

  testWidgets('a typed number takes digits only, at most the question\'s digit count', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'numerical', 'digits': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField), '1.5e42');
    await settle(tester);
    expect(find.text('154'), findsOneWidget);
  });

  testWidgets('a ranking is chosen with bubbles, an item per row, and must use every item once', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [
      {'type': 'ranking', 'items': ['Math', 'Reading', 'Science']}
    ]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    expect(find.byType(TextFormField), findsNothing);
    Future<void> rank(String item, int pos) async {
      await tester.tap(find.byKey(ValueKey('rank-q1-$item-$pos')));
      await settle(tester);
    }

    await rank('Science', 1);
    await rank('Math', 2);
    expect(saveEnabled(tester), isFalse);
    await rank('Reading', 2); // takes position 2 from Math
    expect(saveEnabled(tester), isFalse);
    await rank('Math', 3);
    expect(saveEnabled(tester), isTrue);
    await expectGuidelines(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {'q1': {'answer': ['Science', 'Reading', 'Math']}});
  });

  testWidgets('the key sheet is captured by itself once it is steady', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800,
        overrides: scanOverrides([() => outcome('000000', {'q1': 'A', 'q2': 'B', 'q3': 'C', 'q4': 'C', 'q5': 'D'})],
            auto: [Uint8List.fromList([1])]));
    await tester.tap(find.text('Scan the answer sheet'));
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('a refused shutter photo of the key re-arms the camera', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    final camera = FakeCaptureSource(Uint8List(0));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await tester.tap(find.text('Scan the answer sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('retake it, please'), findsOneWidget);
    expect(camera.rearms, 1);
  });

  testWidgets('the camera torch toggles on and off', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    final camera = FakeCaptureSource(Uint8List(0));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await tester.tap(find.text('Scan the answer sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Torch'));
    await settle(tester);
    expect(camera.torch, [true]);
    expect(find.byIcon(Icons.flashlight_on_outlined), findsOneWidget);
    await tester.tap(find.byTooltip('Torch'));
    await settle(tester);
    expect(camera.torch, [true, false]);
  });

  testWidgets('the torch icon stays off when the phone has no flash', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    final camera = FakeCaptureSource(Uint8List(0), hasTorch: false);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await tester.tap(find.text('Scan the answer sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Torch'));
    await settle(tester);
    expect(camera.torch, [true]);
    expect(find.byIcon(Icons.flashlight_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.flashlight_on_outlined), findsNothing);
  });
}
