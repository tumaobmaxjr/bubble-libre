import 'dart:io';

import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// The saved paper: shown in the guide (500 ms), on its way (1000 ms), and the reduced-motion frame (capture-feel spec, 3).
void main() {
  setUpAll(loadBundledFont);

  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark ? '_dark' : '';

    Future<void> saved(WidgetTester tester, {bool reduced = false}) async {
      final photo = (await tester.runAsync(() => File('test/screens/assets/sheet_page.png').readAsBytes()))!;
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      scanQuizId = quiz;
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
          width: 390, height: 672, brightness: brightness, overrides: scanOverrides([() => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 17 ? 'A' : 'B'}, photo: photo)]));
      if (reduced) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await tester.pump();
      }
      await tester.tap(find.byTooltip('Take the photo now'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      if (!reduced) await settleFlightImage(tester);
    }

    testWidgets('golden: the saved paper shown at 500 ms and flying at 1000 ms (${brightness.name})', (tester) async {
      await saved(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/saved_flight_500$dark.png'));
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/saved_flight_1000$dark.png'));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('golden: reduced motion, the tick in the counter (${brightness.name})', (tester) async {
      await saved(tester, reduced: true);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/saved_static$dark.png'));
      await tester.pump(const Duration(milliseconds: 1600));
    });
  }
}

/// Decodes the flying photo (real I/O), so a golden shows it.
Future<void> settleFlightImage(WidgetTester tester) async {
  for (final e in find.byType(Image).evaluate()) {
    await tester.runAsync(() => precacheImage((e.widget as Image).image, e));
  }
  await tester.pump();
}
