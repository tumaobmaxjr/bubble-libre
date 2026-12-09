import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:camera_android_camerax/camera_android_camerax.dart';
// the plugin exports no way to size the frame stream by itself
// ignore: implementation_imports
import 'package:camera_android_camerax/src/camerax_library.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart' show CameraPlatform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide AspectRatio;

import '../sheet/template.dart';
import 'phone/camera_frames.dart';
import 'phone/capture_gate.dart';

/// [open] at the highest resolution the phone has (the owner's choice, 2026-12-07), at 1080p if that does not open.
Future<T> atBestPreset<T>(Future<T> Function(ResolutionPreset) open) async {
  try {
    return await open(ResolutionPreset.max);
  } on CameraException catch (e) {
    if (e.code.startsWith('CameraAccess')) rethrow; // permission: a retry would ask again
    debugPrint('camera: max failed (${e.code}: ${e.description}), using veryHigh');
    return open(ResolutionPreset.veryHigh);
  }
}

/// The Android plugin gives the frame stream the photo's size setting, and the phone then sends 640x480: too few
/// pixels for the corner squares. Before the stream starts, swap in one that asks for 1280x960. The photo is untouched.
@visibleForTesting
Future<void> widenAnalysis(CameraPlatform platform) async {
  if (platform is! AndroidCameraCameraX) return;
  // ignore: invalid_use_of_visible_for_testing_member
  final old = platform.imageAnalysis, provider = platform.processCameraProvider;
  if (old == null || provider == null) return;
  try {
    final wider = ImageAnalysis(
        resolutionSelector: ResolutionSelector(
            resolutionStrategy: ResolutionStrategy(
                boundSize: CameraSize(width: 1280, height: 960),
                fallbackRule: ResolutionStrategyFallbackRule.closestHigherThenLower),
            aspectRatioStrategy: AspectRatioStrategy(
                preferredAspectRatio: AspectRatio.ratio4To3, fallbackRule: AspectRatioStrategyFallbackRule.auto)));
    await provider.unbind([old]);
    platform.imageAnalysis = wider; // startImageStream binds it
  } catch (e) {
    debugPrint('camera: the frame stream keeps its size ($e)');
  }
}

/// An open, streaming camera at the best preset. A preset that fails anywhere on the way is disposed: no camera stays held.
@visibleForTesting
Future<CameraController> startCamera(
        CameraController Function(ResolutionPreset) make, void Function(CameraImage) onFrame) =>
    atBestPreset((preset) async {
      final c = make(preset);
      try {
        await c.initialize();
        await widenAnalysis(CameraPlatform.instance);
        // upright buffers and preview however the phone is held (iOS turns them with the device)
        await c.lockCaptureOrientation(DeviceOrientation.portraitUp).catchError((Object _) {});
        await c.startImageStream(onFrame);
      } catch (_) {
        await c.dispose();
        rethrow;
      }
      debugPrint('camera: opened at ${preset.name}');
      return c;
    });

/// Why a camera screen has no camera, and so what it offers the teacher.
enum CameraOff { ask, settings, noCamera, failed }

const _appChannel = MethodChannel('bubblelibre/app');

/// "allowed", "ask" (Android will still show its dialog) or "settings"; null when the phone cannot say.
Future<String?> cameraPermission() async {
  try {
    return await _appChannel.invokeMethod<String>('cameraPermission');
  } catch (_) {
    return null;
  }
}

/// Opens this app's page in the phone's Settings. Throws when it cannot.
Future<void> openAppSettings() => _appChannel.invokeMethod<void>('openSettings');

/// What to tell the teacher about a camera that did not open or broke ([error]); never throws.
Future<CameraOff> cameraOff(Object error) async {
  if (error is! CameraException) return CameraOff.failed;
  switch (error.code) {
    case 'CameraAccessDenied':
      return await cameraPermission() == 'ask' ? CameraOff.ask : CameraOff.settings;
    case 'CameraAccessDeniedWithoutPrompt': // iOS only
    case 'CameraAccessRestricted':
      return CameraOff.settings;
    case 'noCamera':
      return CameraOff.noCamera;
    default:
      return CameraOff.failed;
  }
}

/// Where scan photos come from: the camera on a phone, fixed bytes in tests.
abstract class CaptureSource {
  Widget preview();

  /// The next photo the auto-capture gate takes: once a sheet is steady and sharp. A sheet already
  /// taken is not taken again until it leaves the frame, unless [retake] (its photo was refused).
  Future<Uint8List> capture({bool retake = false});

  /// A photo now: the shutter button.
  Future<Uint8List> takeNow();

  /// Quiz ids of this phone's quizzes printed 2 or 4 per page: a repeated marker in view on one of them means "cut first".
  set multiUpIds(Set<int> ids);

  /// This phone's quizzes, for the preview check of the sheet in view; until set, there is no check.
  set templates(Map<int, Template> templates);

  /// The last photo was refused: the gate takes the same sheet again once it is steady.
  void rearm();

  /// The photo just taken by the gate is of the same sheet as the one before it (a retake of a refused sheet).
  bool get sameSheet;

  /// What the teacher should do for the gate to fire ([CaptureGate.hint]), or null.
  Stream<String?> get hints;

  /// What the gate saw on each preview frame it analysed (2 a second), in that frame's own pixels.
  Stream<FrameInfo> get seen;

  /// Quarter turns clockwise from a [seen] frame to the upright (portrait) screen.
  int get frameTurns;

  /// The [preview] picture's size, portrait.
  Size get previewSize;

  /// The torch (the camera's flash light) on or off. True when it took effect; false (never throws)
  /// when the device has no flash or the camera refused.
  Future<bool> setTorch(bool on);

  /// Completes with an error the first time the camera reports a fault after opening (another app took it, ...).
  /// Never completes while the camera is well.
  Future<void> get broken;

  Future<void> dispose();
}

/// The back camera at its highest resolution (CameraX holds the preview and the frame stream lower), auto-capturing from its preview stream.
class CameraCaptureSource implements CaptureSource {
  @visibleForTesting
  CameraCaptureSource(this._controller) : _watch = watchBroken(_controller) {
    var n = 0;
    _gated = GatedCapture<CameraImage>(
      // the preview check on every other frame: it costs more than reading the squares
      analyze: (img) => _analyze(img, (n++).isEven ? _templates : const {}),
      take: () async {
        _taking = true;
        try {
          if (_controller.value.isStreamingImages) await _controller.stopImageStream();
          return await readAndDelete(_controller.takePicture);
        } finally {
          _taking = false;
          await _startStream();
        }
      },
    );
    // the pane says the camera didn't start: no sheet may be read and saved behind that message. A retry opens a new source.
    _watch.broken.then<void>((_) {}, onError: (Object _) => _gated.stop());
  }

  /// False once the camera reported a fault: auto-capture has stopped for good.
  @visibleForTesting
  bool get capturing => !_gated._stopped;

  final CameraController _controller;
  final BrokenWatch _watch;
  late final GatedCapture<CameraImage> _gated;
  var _taking = false; // the stream is stopped for takePicture

  /// Completes [BrokenWatch.broken] the first time [value] has an error.
  @visibleForTesting
  static BrokenWatch watchBroken(ValueListenable<CameraValue> value) => BrokenWatch._(value);

  @override
  Future<void> get broken => _watch.broken;

  /// Off the UI isolate. Static, so the closure sent to the isolate holds only the frame.
  static Future<FrameInfo> _analyze(CameraImage img, Map<int, Template> templates) =>
      Isolate.run(() => analyzePreview(img, templates));

  @override
  set templates(Map<int, Template> templates) => _templates = templates;
  Map<int, Template> _templates = const {};

  /// Opens the back camera (the first camera if the phone reports none facing back).
  static Future<CameraCaptureSource> open() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw CameraException('noCamera', 'This phone has no camera.');
    final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
    CameraCaptureSource? source; // a frame before the source exists is dropped
    final controller = await startCamera(
        (preset) => CameraController(back, preset,
            enableAudio: false,
            imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420), // grayFromCameraImage's formats
        (frame) => source?._gated.onFrame(frame));
    return source = CameraCaptureSource(controller);
  }

  /// A failed restart must not lose the photo just taken: the next [capture] tries again.
  Future<void> _startStream() async {
    try {
      if (!_controller.value.isStreamingImages) await _controller.startImageStream(_gated.onFrame);
    } catch (_) {}
  }

  /// Cover: the picture fills the box at its own shape, and the overhang is cut off on screen only.
  @override
  Widget preview() => ClipRect(
      child: FittedBox(fit: BoxFit.cover, child: SizedBox.fromSize(size: previewSize, child: CameraPreview(_controller))));

  @override
  Size get previewSize => _controller.value.previewSize!.flipped; // the plugin reports it landscape

  // iOS delivers upright buffers; Android's are as the sensor sits
  @override
  int get frameTurns => Platform.isIOS ? 0 : _controller.description.sensorOrientation ~/ 90;

  @override
  Stream<FrameInfo> get seen => _gated.seen;

  @override
  Future<Uint8List> capture({bool retake = false}) {
    if (!_taking) unawaited(_startStream());
    return _gated.capture(retake: retake);
  }

  @override
  Future<Uint8List> takeNow() => _gated.takeNow();

  @override
  void rearm() => _gated.rearm();

  @override
  bool get sameSheet => _gated._gate.sameSheet;

  @override
  set multiUpIds(Set<int> ids) => _gated._gate.multiUpIds = ids;

  @override
  Stream<String?> get hints => _gated.hints;

  @override
  Future<bool> setTorch(bool on) async {
    try {
      await _controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      return true;
    } catch (_) {
      return false; // no flash on this device
    }
  }

  @override
  Future<void> dispose() async {
    _watch.dispose();
    await _gated.close();
    await _controller.dispose();
  }
}

class BrokenWatch {
  BrokenWatch._(this._value) {
    _value.addListener(_check);
    _check();
  }

  final ValueListenable<CameraValue> _value;
  final _done = Completer<void>();

  // the pane may not be listening yet (or ever): an unwatched fault is not an unhandled error

  Future<void> get broken => _done.future..ignore();

  void _check() {
    if (_value.value.hasError && !_done.isCompleted) {
      _done.completeError(CameraException('cameraError', _value.value.errorDescription));
    }
  }

  void dispose() => _value.removeListener(_check);
}

/// Feeds preview frames of type [F] to a [CaptureGate] and takes the photo when it fires.
///
/// The gate's movement limit is calibrated per [CaptureGate.frameInterval], so at most one frame per
/// interval is analyzed; frames arriving sooner, while one is analyzed or while a photo is taken are
/// dropped.
class GatedCapture<F> {
  GatedCapture({required this.analyze, required this.take, DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Future<FrameInfo> Function(F frame) analyze;
  final Future<Uint8List> Function() take;
  final DateTime Function() _now;

  final _gate = CaptureGate();
  final _hints = StreamController<String?>.broadcast();
  DateTime? _lastFrame;
  String? _hint;
  var _analyzing = false, _taking = false, _stopped = false;
  Completer<Uint8List>? _waiting;
  Future<void> _lastTake = Future.value();

  Stream<String?> get hints => _hints.stream;
  final _seen = StreamController<FrameInfo>.broadcast();
  Stream<FrameInfo> get seen => _seen.stream;

  void onFrame(F frame) {
    final now = _now();
    if (_analyzing || _taking || _stopped) return;
    if (_lastFrame != null && now.difference(_lastFrame!) < CaptureGate.frameInterval) return;
    _lastFrame = now;
    _analyzing = true;
    analyze(frame).then((info) {
      _analyzing = false;
      if (_taking || _stopped) return; // a manual shot started meanwhile, or the camera broke; this frame is stale
      if (!_seen.isClosed) _seen.add(info);
      // no capture() waiting (a scan runs, a dialog is open): the gate must not use up the sheet
      final fire = _gate.feed(info, fire: _waiting != null);
      // the scan log (adb logcat | grep SCANLOG): what the gate saw, never a photo or a name
      debugPrint('SCANLOG frame ${info.size.width.toInt()}x${info.size.height.toInt()} '
          'ids=${info.markers.map((m) => m.$1).toList()} sharp=${info.sharpness.round()} linesUp=${info.linesUp} '
          '${fire ? 'SHOT' : 'hint=${_gate.hint}'}');
      if (fire) {
        final waiting = _waiting!;
        _waiting = null;
        waiting.complete(_shoot()); // "Got it" shows once the photo is taken
      } else {
        _showHint();
      }
    }, onError: (Object _) {
      _analyzing = false; // a bad frame is skipped like a dropped one
    });
  }

  Future<Uint8List> capture({bool retake = false}) {
    if (retake) _gate.reset(armed: true);
    return (_waiting = Completer<Uint8List>()).future;
  }

  Future<Uint8List> takeNow() {
    debugPrint('SCANLOG tapped');
    _gate.reset(armed: false); // this sheet is taken: wait for the next one
    return _shoot();
  }

  void rearm() => _gate.reset(armed: true);

  /// The camera broke: no frame is analyzed or taken from now on.
  void stop() => _stopped = true;

  Future<void> close() => Future.wait([_hints.close(), _seen.close()]);

  void _showHint() {
    if (_gate.hint != _hint && !_hints.isClosed) _hints.add(_hint = _gate.hint);
  }

  /// One photo at a time; no frames are analyzed meanwhile.
  Future<Uint8List> _shoot() {
    final photo = _lastTake.then((_) {
      _taking = true;
      return take();
    }).then((bytes) {
      _showHint();
      return bytes;
    }).whenComplete(() => _taking = false);
    _lastTake = photo.then((_) {}, onError: (_) {});
    return photo;
  }
}

/// Hands each photo the camera captures by itself to [scan] while [active]. A photo that arrives
/// while [busy] (a shutter photo is being read) waits until the app is free: the gate only fires
/// after a shutter shot once that sheet has left or was refused, so the photo is a sheet to read.
/// [scan] returns false when the photo was refused: then the gate re-arms for the same sheet.
Future<void> autoScan(CaptureSource source,
    {required bool Function() active,
    required bool Function() busy,
    required Future<bool> Function(Future<Uint8List> photo) scan}) async {
  var retake = false;
  while (active()) {
    final photo = source.capture(retake: retake);
    try {
      await photo;
    } catch (_) {} // scan() reports it
    if (!active()) return;
    // shortcut: polls busy(); a change notifier would be exact, if this ever shows up in profiles
    while (busy() && active()) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!active()) return;
    retake = !await scan(photo);
  }
}

/// Takes a photo the camera saves to its cache, reads it, then deletes the file. The app keeps a
/// small straightened copy as evidence of what the student marked, so a score can be disputed and
/// checked (issue #5), in the app's database (ADR-0006); this color original is not needed for that.
@visibleForTesting
Future<Uint8List> readAndDelete(Future<XFile> Function() take) async {
  final file = await take();
  try {
    return await file.readAsBytes();
  } finally {
    final f = File(file.path);
    if (await f.exists()) await f.delete();
  }
}

/// The shutter returns [bytes]; [capture] returns the [auto] photos in turn, then waits forever.
class FakeCaptureSource implements CaptureSource {
  FakeCaptureSource(this.bytes,
      {List<Uint8List> auto = const [], this.hints = const Stream.empty(), this.seen = const Stream.empty(), this.hasTorch = true})
      : _auto = List.of(auto);

  final Uint8List bytes;
  final List<Uint8List> _auto;

  /// The `retake` argument of every [capture] call.
  final retakes = <bool>[];

  @override
  Set<int> multiUpIds = {};

  @override
  Map<int, Template> templates = {};

  @override
  final Stream<String?> hints;

  @override
  final Stream<FrameInfo> seen;

  @override
  final int frameTurns = 0;

  @override
  final Size previewSize = const Size(360, 640);

  @override
  Widget preview() => const SizedBox.expand();

  @override
  Future<Uint8List> capture({bool retake = false}) {
    retakes.add(retake);
    return _auto.isEmpty || _broken.isCompleted ? Completer<Uint8List>().future : Future.value(_auto.removeAt(0)); // a broken camera takes nothing
  }

  @override
  Future<Uint8List> takeNow() async => bytes;

  /// How many times [rearm] was called.
  var rearms = 0;

  @override
  void rearm() => rearms++;

  /// Set by a test: false says the gate saw another sheet.
  @override
  var sameSheet = true;

  /// Every [setTorch] call; [setTorch] fails when there is no [hasTorch].
  final torch = <bool>[];
  final bool hasTorch;

  @override
  Future<bool> setTorch(bool on) async {
    torch.add(on);
    return hasTorch;
  }

  final _broken = Completer<void>();

  @override
  Future<void> get broken => _broken.future..ignore();

  /// Test: the camera reports a fault.
  void fail() {
    if (!_broken.isCompleted) _broken.completeError(CameraException('cameraError', 'x'));
  }

  @override
  Future<void> dispose() async {}
}
