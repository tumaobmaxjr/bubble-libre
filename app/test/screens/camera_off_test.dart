import 'dart:ui' show Tristate;

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

const _channel = MethodChannel('bubblelibre/app');
const _askLine = 'BubbleLibre needs the camera to scan sheets.';
const _settingsLine = 'BubbleLibre needs the camera to scan sheets. In Settings, tap Permissions, then Camera, and allow it.';
const _noSettingsLine = "Couldn't open settings. Open your phone's Settings, then Apps, then BubbleLibre, then Permissions.";
const _failedLine = "The camera didn't start. If another app is using it, close that app, then tap Try again.";
const _noCameraLine = "BubbleLibre can't find a camera on this phone, so it can't scan sheets.";
const _hint = 'Hold the phone over the sheet';

/// What the mock `bubblelibre/app` channel answers and records.
class Channel {
  String permission = 'settings';
  bool settingsThrows = false;
  final methods = <String>[];
}

/// Opens throw `CameraException(code)` for each of [codes], then give a good fake.
class Camera {
  Camera(this.codes);
  final List<String> codes;
  var opens = 0;
  final sources = <FakeCaptureSource>[];

  Future<CaptureSource> open() async {
    opens++;
    if (codes.isNotEmpty) throw CameraException(codes.removeAt(0), 'x');
    return FakeCaptureSource(Uint8List.fromList([1, 2, 3]))..also(sources.add);
  }
}

extension on FakeCaptureSource {
  void also(void Function(FakeCaptureSource) f) => f(this);
}

Channel mockChannel(WidgetTester tester) {
  final c = Channel();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (call) async {
    c.methods.add(call.method);
    if (call.method == 'cameraPermission') return c.permission;
    if (call.method == 'openSettings' && c.settingsThrows) throw PlatformException(code: 'openSettings');
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  return c;
}

List<Override> overrides(Camera camera) => [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(camera.open),
    ];

Future<Camera> pumpScan(WidgetTester tester, List<String> codes,
    {Brightness brightness = Brightness.light, double height = 640, double width = 360}) async {
  final db = testDb(tester);
  final (quiz, list) = await seedClassQuiz(tester, db);
  final camera = Camera(codes);
  await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
      overrides: overrides(camera), brightness: brightness, height: height, width: width);
  return camera;
}

bool _shutterOn(WidgetTester tester) => tester.getSemantics(find.byTooltip('Take the photo now')).flagsCollection.isEnabled != Tristate.isFalse;

void expectNoCameraUi(WidgetTester tester) {
  expect(find.byKey(const Key('sheet-guide')), findsNothing);
  expect(find.text(_hint), findsNothing);
  expect(_shutterOn(tester), isFalse);
}

Future<void> resume(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  group('each kind shows its line and button', () {
    for (final (code, line, button) in [
      ('CameraAccessDenied', _askLine, 'Allow camera'), // the channel says "ask" below
      ('cameraNotFound', _failedLine, 'Try again'),
    ]) {
      testWidgets(code, (tester) async {
        mockChannel(tester).permission = 'ask';
        await pumpScan(tester, [code]);
        expect(find.text(line), findsOneWidget);
        expect(find.text(button), findsOneWidget);
        expectNoCameraUi(tester);
      });
    }

    testWidgets('settings', (tester) async {
      mockChannel(tester).permission = 'settings';
      await pumpScan(tester, ['CameraAccessDenied']);
      expect(find.text(_settingsLine), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
      expectNoCameraUi(tester);
    });

    testWidgets('noCamera has no button', (tester) async {
      mockChannel(tester);
      await pumpScan(tester, ['noCamera']);
      expect(find.text(_noCameraLine), findsOneWidget);
      expect(find.descendant(of: find.byType(Scaffold), matching: find.byType(FilledButton)), findsNothing);
      expect(find.descendant(of: find.byType(Scaffold), matching: find.byType(TextButton)), findsNothing);
      expectNoCameraUi(tester);
    });
  });

  testWidgets('Allow camera opens the camera again; a good one brings the hint and the guide back', (tester) async {
    mockChannel(tester).permission = 'ask';
    final camera = await pumpScan(tester, ['CameraAccessDenied']);
    expect(camera.opens, 1);
    await tester.tap(find.text('Allow camera'));
    await settle(tester);
    expect(camera.opens, 2);
    expect(find.text(_hint), findsOneWidget);
    expect(find.byKey(const Key('sheet-guide')), findsOneWidget);
    expect(find.text(_askLine), findsNothing);
    expect(_shutterOn(tester), isTrue);
  });

  testWidgets('Open settings sends openSettings; when it throws the line says where to go instead', (tester) async {
    final channel = mockChannel(tester)..permission = 'settings';
    await pumpScan(tester, ['CameraAccessDenied']);
    await tester.tap(find.text('Open settings'));
    await settle(tester);
    expect(channel.methods, contains('openSettings'));
    expect(find.text(_settingsLine), findsOneWidget); // it opened: nothing changes

    channel.settingsThrows = true;
    await tester.tap(find.text('Open settings'));
    await settle(tester);
    expect(find.text(_noSettingsLine), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  group('coming back to the app', () {
    testWidgets('settings, and now allowed: the camera opens', (tester) async {
      final channel = mockChannel(tester)..permission = 'settings';
      final camera = await pumpScan(tester, ['CameraAccessDenied']);
      channel.permission = 'allowed';
      await resume(tester);
      expect(camera.opens, 2);
      expect(find.text(_hint), findsOneWidget);
    });

    for (final still in ['ask', 'settings']) {
      testWidgets('settings, still "$still": nothing happens', (tester) async {
        final channel = mockChannel(tester)..permission = 'settings';
        final camera = await pumpScan(tester, ['CameraAccessDenied']);
        channel.permission = still;
        await resume(tester);
        expect(camera.opens, 1);
        expect(find.text(_settingsLine), findsOneWidget);
      });
    }

    testWidgets('ask, and now allowed: the camera opens', (tester) async {
      final channel = mockChannel(tester)..permission = 'ask';
      final camera = await pumpScan(tester, ['CameraAccessDenied']);
      channel.permission = 'allowed';
      await resume(tester);
      expect(camera.opens, 2);
    });

    testWidgets('failed: the camera opens again by itself', (tester) async {
      mockChannel(tester);
      final camera = await pumpScan(tester, ['cameraNotFound']);
      await resume(tester);
      expect(camera.opens, 2);
      expect(find.text(_hint), findsOneWidget);
    });

    testWidgets('no camera: nothing happens', (tester) async {
      mockChannel(tester);
      final camera = await pumpScan(tester, ['noCamera']);
      await resume(tester);
      expect(camera.opens, 1);
      expect(find.text(_noCameraLine), findsOneWidget);
    });

    testWidgets('a working camera is left alone', (tester) async {
      mockChannel(tester);
      final camera = await pumpScan(tester, []);
      await resume(tester);
      expect(camera.opens, 1);
    });
  });

  testWidgets('a camera that breaks after opening shows Try again, and the torch and shutter stop', (tester) async {
    mockChannel(tester);
    final camera = await pumpScan(tester, []);
    expect(find.text(_hint), findsOneWidget);
    camera.sources.single.fail();
    await settle(tester);
    expect(find.text(_failedLine), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expectNoCameraUi(tester);
    // the torch only: the "to check" pill beside the shutter still works, so it is not drawn as off
    expect(find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0.45), findsOneWidget);
    await tester.tap(find.byTooltip('Torch'), warnIfMissed: false);
    await tester.pump();
    expect(camera.sources.single.torch, isEmpty);
  });

  testWidgets('Try again stops the old camera\'s scanning loop', (tester) async {
    mockChannel(tester);
    final camera = await pumpScan(tester, []);
    final old = camera.sources.single;
    expect(old.retakes, isNotEmpty); // the loop is waiting on its first photo
    old.fail();
    await settle(tester);
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(camera.opens, 2);
    expect(find.text(_hint), findsOneWidget);
    final calls = old.retakes.length;
    await resume(tester);
    await settle(tester);
    expect(old.retakes.length, calls);
    expect(camera.sources.last.retakes, isNotEmpty);
  });

  testWidgets('the state is a live region, and passes the tap-target and contrast guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    mockChannel(tester).permission = 'ask';
    await pumpScan(tester, ['CameraAccessDenied']);
    expect(tester.getSemantics(find.text(_askLine)).flagsCollection.isLiveRegion, isTrue);
    expect(find.bySemanticsLabel('Allow camera'), findsOneWidget);
    await expectGuidelines(tester);
    handle.dispose();
  });

  group('goldens', () {
    for (final (name, code, perm, brightness) in [
      ('camera_off_ask', 'CameraAccessDenied', 'ask', Brightness.light),
      ('camera_off_ask_dark', 'CameraAccessDenied', 'ask', Brightness.dark),
      ('camera_off_settings', 'CameraAccessDenied', 'settings', Brightness.light),
      ('camera_off_failed', 'cameraNotFound', 'ask', Brightness.light),
      ('camera_off_none', 'noCamera', 'ask', Brightness.light),
    ]) {
      testWidgets(name, (tester) async {
        mockChannel(tester).permission = perm;
        await pumpScan(tester, [code], brightness: brightness, width: 390, height: 672);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
      });
    }

    testWidgets('camera_off_settings_big_text', (tester) async {
      mockChannel(tester).permission = 'settings';
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScan(tester, ['CameraAccessDenied'], width: 390, height: 672);
      expect(tester.getRect(find.text('Open settings')).bottom, lessThanOrEqualTo(672 - 152));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/camera_off_settings_big_text.png'));
    });
  });
}
