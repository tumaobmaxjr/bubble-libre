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

  group('opening the camera', () {
    Future<(Object?, List<_Controller>)> start(Set<ResolutionPreset> streamFails) async {
      final made = <_Controller>[];
      try {
        return (
          await startCamera((preset) {
            final c = _Controller(preset, streamFails.contains(preset));
            made.add(c);
            return c;
          }, (_) {}),
          made
        );
      } on CameraException catch (e) {
        return (e.code, made);
      }
    }

    test('a stream that does not start at the highest opens at 1080p, and frees the first camera', () async {
      final (got, made) = await start({ResolutionPreset.max});
      expect(made.map((c) => c.preset), [ResolutionPreset.max, ResolutionPreset.veryHigh]);
      expect(got, same(made.last));
      expect(made.map((c) => c.disposed), [true, false]);
      expect(made.last.locked, DeviceOrientation.portraitUp);
      expect(made.last.flash, FlashMode.off); // never the flash: its glint hides pencil marks
    });

    test('no stream at either: the error, and no camera held', () async {
      final (got, made) = await start({ResolutionPreset.max, ResolutionPreset.veryHigh});
      expect(got, 'stream');
      expect(made.map((c) => c.disposed), [true, true]);
    });
  });
}

class _Controller extends Fake implements CameraController {
  _Controller(this.preset, this.streamFails);
  final ResolutionPreset preset;
  final bool streamFails;
  var disposed = false;
  DeviceOrientation? locked;
  FlashMode? flash;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> lockCaptureOrientation([DeviceOrientation? orientation]) async => locked = orientation;

  @override
  Future<void> setFlashMode(FlashMode mode) async => flash = mode;

  @override
  Future<void> startImageStream(onLatestImageAvailable onAvailable) async {
    if (streamFails) throw CameraException('stream', 'x');
  }

  @override
  Future<void> dispose() async => disposed = true;
}
