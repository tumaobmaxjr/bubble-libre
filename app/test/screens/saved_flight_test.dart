import 'dart:typed_data';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

const _flight = Key('saved-flight');
const _tick = Key('saved-tick');

/// Taps the shutter and lets the database and the card come up, with the clock at 0 ms.
Future<void> shoot(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Take the photo now'));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

Future<void> pumpScan(WidgetTester tester, List<ScanOutcome Function()> script, {bool reduced = false}) async {
  final db = testDb(tester);
  final (quiz, list) = await seedClassQuiz(tester, db);
  scanQuizId = quiz;
  await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides(script));
  if (reduced) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
  }
}

Future<List<int>> sheetPng() async => File('test/screens/assets/sheet_page.png').readAsBytes();

void main() {
  setUpAll(loadBundledFont);

  testWidgets('a clean sheet stays in the guide to be seen, then flies into the count and is gone after 1.3 s', (tester) async {
    final photo = (await tester.runAsync(sheetPng))!;
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'}, photo: photo)]);
    await shoot(tester);
    expect(find.byKey(_flight), findsOneWidget);
    final paper = find.descendant(of: find.byKey(_flight), matching: find.byType(Image));
    await tester.pump(const Duration(milliseconds: 300));
    final shown = tester.getRect(paper);
    await tester.pump(const Duration(milliseconds: 400)); // 700 ms: still where it was shown
    expect(tester.getRect(paper), shown);
    await tester.pump(const Duration(milliseconds: 300)); // 1 s: on its way
    expect(tester.getRect(paper).height, lessThan(shown.height));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(_flight), findsNothing);
  });

  for (final (name, who, flags) in [
    ('a sheet to check', '004217', [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
    ('a sheet with no student ID', '', <Flag>[]),
  ]) {
    // every saved sheet flies, with or without a problem (owner, 2026-12-09)
    testWidgets('$name flies too: it is saved', (tester) async {
      await pumpScan(tester, [() => outcome(who, {'q1': 'A'}, flags: flags)]);
      await shoot(tester);
      expect(find.byKey(_flight), findsOneWidget);
    });
  }

  testWidgets('a refused photo 300 ms into the flight removes it at once and is never covered', (tester) async {
    final photo = (await tester.runAsync(sheetPng))!;
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'}, photo: photo)]); // the 2nd shot is refused
    await shoot(tester);
    expect(find.byKey(_flight), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester);
    expect(find.byKey(_flight), findsNothing);
    final card = tester.getRect(find.textContaining("Can't read this sheet").first);
    expect(card.isEmpty, isFalse);
  });

  testWidgets('with reduced motion no image flies; a tick shows in the counter for the card\'s 1.5 s', (tester) async {
    final photo = (await tester.runAsync(sheetPng))!;
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'}, photo: photo)], reduced: true);
    await shoot(tester);
    expect(find.byKey(_flight), findsNothing);
    expect(find.descendant(of: find.byKey(_flight), matching: find.byType(Image)), findsNothing);
    expect(find.byKey(_tick), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(find.byKey(_tick), findsNothing);
  });

  testWidgets('the flight never slows scanning: the 2nd sheet is read within 650 ms of the 1st Saved, mid-flight', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    scanQuizId = quiz;
    final camera = FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([1]), Uint8List.fromList([2])]);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([() => outcome('004217', {'q1': 'A'}), () => outcome('004218', {'q1': 'A'})])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 60)); // 600 ms in all
    }
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(2));
  });

  testWidgets('the flight is not read out, and the Saved card stays the live region', (tester) async {
    final handle = tester.ensureSemantics();
    final photo = (await tester.runAsync(sheetPng))!;
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'}, photo: photo)]);
    await shoot(tester);
    expect(find.byKey(_flight), findsOneWidget);
    expect(find.semantics.byPredicate((n) => n.getSemanticsData().label.contains('check')), findsNothing);
    expect(find.ancestor(of: find.byKey(_flight), matching: find.byType(ExcludeSemantics)), findsWidgets);
    expect(find.ancestor(of: find.byKey(_flight), matching: find.byType(IgnorePointer)), findsWidgets);
    expect(tester.getSemantics(find.text('004217 · Saved')).flagsCollection.isLiveRegion || find.ancestor(of: find.text('004217 · Saved'), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true)).evaluate().isNotEmpty, isTrue);
    handle.dispose();
  });

  testWidgets('with no photo the check disc flies and nothing throws', (tester) async {
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'})]);
    await shoot(tester);
    expect(find.byKey(_flight), findsOneWidget);
    expect(find.descendant(of: find.byKey(_flight), matching: find.byType(Image)), findsNothing);
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a photo that will not decode flies as the disc alone, no error', (tester) async {
    await pumpScan(tester, [() => outcome('004217', {'q1': 'A'}, photo: [1, 2, 3])]);
    await shoot(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(_flight), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
  });
}
