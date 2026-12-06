import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter/widgets.dart' show Container, Key;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// Board ScanShutter, frame 2: stuck in dim light. Camera colours, so one file serves both themes.
void main() {
  setUpAll(loadBundledFont); // the app's font, as every other golden: the board's words, not test boxes

  for (final (name, scale) in [('scan_stuck', 1.0), ('scan_stuck_big_text', 2.0)]) {
    testWidgets('golden: $name', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 390, height: 672, overrides: [
        engineProvider.overrideWithValue(StubEngine([])),
        captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: Stream.value(CaptureGate.stuck))),
      ]);
      await settle(tester);
      expect(find.text(CaptureGate.stuck), findsOneWidget);
      final guide = tester.getRect(find.byKey(const Key('sheet-guide')));
      final pill = tester.getRect(find.ancestor(of: find.text(CaptureGate.stuck), matching: find.byType(Container)).first);
      expect(pill.top - guide.bottom, greaterThanOrEqualTo(8)); // the pill never covers the guide
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/$name.png'));
    });
  }
}
