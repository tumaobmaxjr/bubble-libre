// The camera pane's corners: hollow until read, then the guide's own corner turns green and thicker (capture-feel spec, 1).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:bubblelibre/widgets/camera_pane.dart';
import 'package:bubblelibre/widgets/found_corners.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _template = Template.fromJson(
    (jsonDecode(File('test/fixtures/sheet_50-abcd.json').readAsStringSync()) as Map)['template'] as Map<String, dynamic>);

/// A reading of the markers at [corners], [dx] frame pixels to the right.
FrameInfo _read(List<int> corners, {double dx = 0}) => FrameInfo([
      for (final c in corners)
        (
          c * markerBlock + 1,
          [for (final (x, y) in const [(0, 0), (20, 0), (20, 20), (0, 20)]) Offset(60.0 + c * 40 + x + dx, 200.0 + y)]
        )
    ], 300, const Size(360, 640));

void main() {
  late StreamController<FrameInfo> seen;
  setUp(() => seen = StreamController.broadcast());

  Future<void> pump(WidgetTester tester, {bool reduced = false, Template? guide, Widget? home}) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduced), child: child!),
      home: home ??
          Scaffold(
              body: CameraPane(
                  source: Future.value(FakeCaptureSource(Uint8List(0), seen: seen.stream)),
                  guide: guide,
                  onShutter: () {},
                  onRetry: () {})),
    ));
    await tester.pump();
  }

  Future<void> read(WidgetTester tester, FrameInfo info) async {
    seen.add(info);
    await tester.pump();
    await tester.pump();
  }

  Map<int, List<Offset>> filled(WidgetTester tester) =>
      tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<FoundPainter>().firstOrNull?.quads ??
      const {};

  List<int> hollow() => [for (var c = 0; c < 4; c++) if (find.byKey(Key('target-$c')).evaluate().isNotEmpty) c];
  List<int> green() => [for (var c = 0; c < 4; c++) if (find.byKey(Key('found-$c')).evaluate().isNotEmpty) c];

  testWidgets('the targets sit where the sheet\'s corner squares are: 12 mm, 8 mm in', (tester) async {
    await pump(tester, guide: _template);
    final sheet = tester.getRect(find.byKey(const Key('sheet-guide')));
    final mm = sheet.width / 210;
    expect(hollow(), [0, 1, 2, 3]);
    final tl = tester.getRect(find.byKey(const Key('target-0'))), br = tester.getRect(find.byKey(const Key('target-2')));
    expect(tl.width, closeTo(12 * mm, 0.01));
    expect(tl.left - sheet.left, closeTo(8 * mm, 0.01));
    expect(tl.top - sheet.top, closeTo(8 * mm, 0.01));
    expect(sheet.right - br.right, closeTo(8 * mm, 0.01));
    expect(sheet.bottom - br.bottom, closeTo(8 * mm, 0.01));
  });

  testWidgets('a read marker is drawn on its place in the preview, behind the status bar too', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 40);
    await pump(tester, guide: _template);
    await read(tester, _read([0]));
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is FoundPainter);
    // the camera area is 390 x 488 (above the 152 bar); the 360 x 640 picture covers it at 390/360, cut 102.67 top and bottom
    final at = tester.getTopLeft(paint) + filled(tester)[0]!.first;
    expect(at.dx, closeTo(60 * 390 / 360, 0.01));
    expect(at.dy, closeTo(200 * 390 / 360 - (640 * 390 / 360 - 488) / 2, 0.01));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('two corners read: their guide corners turn green, the other two stay hollow', (tester) async {
    await pump(tester, guide: _template);
    final target = tester.getRect(find.byKey(const Key('target-0')));
    await read(tester, _read([0, 2]));
    expect(filled(tester).keys, unorderedEquals([0, 2]));
    expect(hollow(), [1, 3]);
    expect(green(), [0, 2]);
    expect(tester.getRect(find.byKey(const Key('found-0'))), target); // in the same place, not on the preview
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('golden: two corners read, two still to find', (tester) async {
    await pump(tester, guide: _template);
    await read(tester, _read([0, 2]));
    await expectLater(find.byType(CameraPane), matchesGoldenFile('goldens/found_corners_two.png'));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('scan anywhere has no targets; the brackets of read corners turn green', (tester) async {
    await pump(tester);
    await read(tester, _read([0, 1, 2]));
    expect(filled(tester).keys, unorderedEquals([0, 1, 2]));
    expect(hollow(), isEmpty);
    expect(green(), [0, 1, 2]);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('two of the same corner (two sheets): nothing is filled', (tester) async {
    await pump(tester, guide: _template);
    await read(tester, _read([0, 1]));
    await read(tester, _read([0, 0, 1]));
    expect(filled(tester), isEmpty);
    expect(hollow(), [0, 1, 2, 3]);
    expect(green(), isEmpty);
  });

  testWidgets('one missed read does not blink; a corner gone for over a second is hollow again', (tester) async {
    await pump(tester, guide: _template);
    await read(tester, _read([0, 1]));
    await tester.pump(const Duration(milliseconds: 533));
    await read(tester, _read([1]));
    await tester.pump(const Duration(milliseconds: 533));
    expect(filled(tester).keys, unorderedEquals([0, 1])); // 1066 ms after corner 0's reading
    await read(tester, _read([1]));
    await tester.pump(const Duration(milliseconds: 200));
    expect(filled(tester).keys, [1]);
    expect(hollow(), [0, 2, 3]);
    await tester.pump(const Duration(seconds: 2));
    expect(filled(tester), isEmpty);
  });

  for (final reduced in [false, true]) {
    testWidgets(reduced ? 'with reduced motion a square jumps' : 'a square glides to its new reading in 0.4 s', (tester) async {
      await pump(tester, reduced: reduced);
      await read(tester, _read([0]));
      final from = filled(tester)[0]!.first.dx;
      await read(tester, _read([0], dx: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final early = filled(tester)[0]!.first.dx;
      await tester.pump(const Duration(milliseconds: 320));
      final to = filled(tester)[0]!.first.dx;
      expect(to, greaterThan(from + 50));
      expect(early, reduced ? to : allOf(greaterThan(from), lessThan(to)));
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('the camera screen holds portrait, and gives rotation back when it closes', (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') calls.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pump(tester);
    expect(calls, [
      ['DeviceOrientation.portraitUp']
    ]);
    await pump(tester, home: const SizedBox());
    await tester.pumpAndSettle();
    expect(calls.last, isEmpty);
  });
}
