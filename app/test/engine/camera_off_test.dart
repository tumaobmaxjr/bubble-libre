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

  group('the preset', () {
    Future<(Object?, List<ResolutionPreset>)> open(String? Function(ResolutionPreset) fails) async {
      final tried = <ResolutionPreset>[];
      try {
        return (
          await atBestPreset((preset) async {
            tried.add(preset);
            final code = fails(preset);
            if (code != null) throw CameraException(code, 'x');
            return preset;
          }),
          tried
        );
      } on CameraException catch (e) {
        return (e.code, tried);
      }
    }

    test('is the highest the phone has', () async {
      final (got, tried) = await open((_) => null);
      expect(got, ResolutionPreset.max);
      expect(tried, [ResolutionPreset.max]);
    });

    test('falls back to 1080p when the highest does not open', () async {
      final (got, tried) = await open((p) => p == ResolutionPreset.max ? 'IllegalArgumentException' : null);
      expect(got, ResolutionPreset.veryHigh);
      expect(tried, [ResolutionPreset.max, ResolutionPreset.veryHigh]);
    });

    test('a refused permission is not asked for twice', () async {
      final (got, tried) = await open((_) => 'CameraAccessDenied');
      expect(got, 'CameraAccessDenied');
      expect(tried, [ResolutionPreset.max]);
    });
  });
}
