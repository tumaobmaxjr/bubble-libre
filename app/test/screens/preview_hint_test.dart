import 'dart:async';
import 'dart:typed_data';

import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/widgets/camera_pane.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('a failing preview check holds the shutter and says why; stuck or passing opens it', (tester) async {
    final hints = StreamController<String?>.broadcast();
    addTearDown(hints.close);
    final source = Future<CaptureSource>.value(FakeCaptureSource(Uint8List(0), hints: hints.stream));
    var shots = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CameraPane(source: source, onShutter: () => shots++, onRetry: () {}))));
    await tester.pump();
    for (final (hint, opens) in [(CaptureGate.flat, false), (CaptureGate.stuckFlat, true), (null, true)]) {
      hints.add(hint);
      await tester.pump();
      await tester.pump();
      expect(find.text(hint ?? 'Hold the phone over the sheet'), findsWidgets);
      final before = shots;
      await tester.tap(find.byTooltip('Take the photo now'));
      expect(shots - before, opens ? 1 : 0, reason: '$hint');
    }
  });
}
