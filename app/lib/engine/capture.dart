import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Where scan photos come from: the camera on a phone, fixed bytes in tests.
// shortcut: no auto-capture yet (needs marker detection from the phone engine); the scan screen
// has a shutter button. Upgrade in the phone engine plan.
abstract class CaptureSource {
  Widget preview();
  Future<Uint8List> capture();
  Future<void> dispose();
}

/// The back camera at high resolution.
class CameraCaptureSource implements CaptureSource {
  CameraCaptureSource._(this._controller);

  final CameraController _controller;

  /// Opens the back camera (the first camera if the phone reports none facing back).
  static Future<CameraCaptureSource> open() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw CameraException('noCamera', 'This phone has no camera.');
    final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
    final controller = CameraController(back, ResolutionPreset.high, enableAudio: false);
    await controller.initialize();
    return CameraCaptureSource._(controller);
  }

  @override
  Widget preview() => CameraPreview(_controller);

  @override
  Future<Uint8List> capture() => readAndDelete(_controller.takePicture);

  @override
  Future<void> dispose() => _controller.dispose();
}

/// Takes a photo the camera saves to its cache, reads it, then deletes the file: full photos are
/// never kept (ADR-0006).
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

/// Returns the same bytes on every capture.
class FakeCaptureSource implements CaptureSource {
  FakeCaptureSource(this.bytes);

  final Uint8List bytes;

  @override
  Widget preview() => const SizedBox.expand();

  @override
  Future<Uint8List> capture() async => bytes;

  @override
  Future<void> dispose() async {}
}
