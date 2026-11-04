/// The boundary between the app and the scanning engine. A stub fills it until the phone engine
/// (held to parity with engine/bubblelibre/scan.py) replaces it.
library;

import 'dart:typed_data';

import '../sheet/template.dart';

abstract class Engine {
  /// Reads one photo of a sheet of [t]. Throws [ScanFailure] when the photo cannot be read.
  Future<ScanOutcome> scan(Uint8List image, Template t);
}

/// The engine refused the photo; [message] is shown to the teacher (e.g. "retake it ...").
class ScanFailure implements Exception {
  ScanFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What the engine read from one photo. The camera's original is never kept, only these images.
class ScanOutcome {
  ScanOutcome({required this.responses, required this.flags, this.nameCropPng, this.flagCropsPng = const {}, this.photoWebp});

  /// Question id -> response, as the reference engine's `ScanResult.responses`.
  final Map<String, Object?> responses;
  final List<Flag> flags;

  /// The handwritten Name line, as PNG.
  final Uint8List? nameCropPng;

  /// Flagged question id -> close-up of the whole row of bubbles the flag is in (the whole question
  /// for a number or code, digit_columns), with about 4 mm margin, as PNG: the marks can be compared.
  final Map<String, Uint8List> flagCropsPng;

  /// The whole sheet as the engine straightened it: grayscale WebP, kept as evidence of what the
  /// student marked. Quality 70, long edge 1200 px: name, Student ID and answers stay readable (issue #5).
  final Uint8List? photoWebp;
}

/// A response the engine is not sure about (ADR-0005).
class Flag {
  Flag({required this.questionId, required this.reason, required this.cells, this.suggestion});

  final String questionId;

  /// ambiguous | multiple | blank | erased | invalid_rank | low_contrast (GLOSSARY.md)
  final String reason;

  /// (row, col) bubbles involved.
  final List<(int, int)> cells;

  /// The engine's best guess, for the teacher to confirm.
  final Object? suggestion;
}
