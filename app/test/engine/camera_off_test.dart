import 'package:bubblelibre/engine/capture.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('bubblelibre/app');
  var calls = 0;

  void answer(Object? Function() reply) {
    calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return reply();
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  CameraException denied() => CameraException('CameraAccessDenied', 'x');

  group('cameraOff', () {
    test('denied, and Android will still ask: ask', () async {
      answer(() => 'ask');
      expect(await cameraOff(denied()), CameraOff.ask);
    });
    test('denied, and Android will not ask: settings', () async {
      answer(() => 'settings');
      expect(await cameraOff(denied()), CameraOff.settings);
    });
    test('denied, but already allowed (a race): settings', () async {
      answer(() => 'allowed');
      expect(await cameraOff(denied()), CameraOff.settings);
    });
    test('denied, the channel throws: settings', () async {
      answer(() => throw PlatformException(code: 'boom'));
      expect(await cameraOff(denied()), CameraOff.settings);
    });
    test('denied, no channel at all: settings', () async {
      messenger.setMockMethodCallHandler(channel, null);
      expect(await cameraOff(denied()), CameraOff.settings);
    });
    test('iOS denied without prompt: settings, channel not asked', () async {
      answer(() => 'ask');
      expect(await cameraOff(CameraException('CameraAccessDeniedWithoutPrompt', 'x')), CameraOff.settings);
      expect(calls, 0);
    });
    test('iOS restricted: settings, channel not asked', () async {
      answer(() => 'ask');
      expect(await cameraOff(CameraException('CameraAccessRestricted', 'x')), CameraOff.settings);
      expect(calls, 0);
    });
    test('no camera: noCamera', () async {
      expect(await cameraOff(CameraException('noCamera', 'x')), CameraOff.noCamera);
    });
    for (final e in <Object>[
      CameraException('CameraPermissionsRequestOngoing', 'x'),
      CameraException('cameraNotFound', 'x'),
      StateError('x'),
      Exception(),
    ]) {
      test('$e: failed', () async {
        answer(() => 'ask');
        expect(await cameraOff(e), CameraOff.failed);
        expect(calls, 0);
      });
    }
  });

  group('app channel', () {
    test('cameraPermission is null when the channel fails', () async {
      answer(() => throw PlatformException(code: 'boom'));
      expect(await cameraPermission(), isNull);
    });
    test('openSettings throws when the channel fails', () async {
      answer(() => throw PlatformException(code: 'boom'));
      await expectLater(openAppSettings(), throwsA(isA<PlatformException>()));
    });
  });

  group('broken', () {
    test('a fake never breaks by itself', () async {
      var done = false;
      FakeCaptureSource(Uint8List(0)).broken.then((_) {}, onError: (_) {}).whenComplete(() => done = true);
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);
    });
    test('fail() completes broken with an error', () async {
      final s = FakeCaptureSource(Uint8List(0));
      s.fail();
      await expectLater(s.broken, throwsA(isA<CameraException>()));
    });
    test('the controller listener completes once, on the first error, and can be removed', () async {
      final value = ValueNotifier<CameraValue>(const CameraValue.uninitialized(CameraDescription(
          name: 'c', lensDirection: CameraLensDirection.back, sensorOrientation: 90)));
      final watch = CameraCaptureSource.watchBroken(value);
      var done = false;
      watch.broken.then((_) {}, onError: (_) {}).whenComplete(() => done = true);
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);
      value.value = value.value.copyWith(errorDescription: 'x');
      await expectLater(watch.broken, throwsA(isA<CameraException>()));
      value.value = value.value.copyWith(errorDescription: 'y'); // a second error must not throw
      watch.dispose();
    });
    test('a disposed watch no longer hears the camera', () async {
      final value = ValueNotifier<CameraValue>(const CameraValue.uninitialized(CameraDescription(
          name: 'c', lensDirection: CameraLensDirection.back, sensorOrientation: 90)));
      final watch = CameraCaptureSource.watchBroken(value)..dispose();
      var done = false;
      watch.broken.then((_) {}, onError: (_) {}).whenComplete(() => done = true);
      value.value = value.value.copyWith(errorDescription: 'x');
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);
    });
  });
}
