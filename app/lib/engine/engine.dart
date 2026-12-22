/// The boundary between the app and the scanning engine. A stub fills it until the phone engine
/// (held to parity with engine/bubblelibre/scan.py) replaces it.
library;

import 'dart:typed_data';

import '../sheet/template.dart';

abstract class Engine {
  /// Reads one photo of a sheet of whichever of [templates] (by id) its markers name.
  /// Throws [ScanFailure] when the photo cannot be read, [QuizNotOnPhone] when the markers name no template.
  Future<ScanOutcome> scan(Uint8List image, Map<int, Template> templates);
}

enum ScanReason { bent, corners, unclear, noSheet, twoSheets, other }

/// The engine refused the photo; [message] is shown to the teacher (e.g. "retake it ...").
class ScanFailure implements Exception {
  ScanFailure(this.message, [this.reason = ScanReason.other]);
  final String message;

  /// What the teacher can do about it: picks the app's own wording.
  final ScanReason reason;
  @override
  String toString() => message;
}

/// The markers name a quiz that is not among the templates given: deleted, or made on another phone.
class QuizNotOnPhone extends ScanFailure {
  QuizNotOnPhone(super.message);
}

/// A multi-up page photographed before cutting: two or more copies' markers in view ("Cut the sheet in half first").
class UncutSheet extends ScanFailure {
  UncutSheet(super.message);
}

/// The four markers don't fit one flat copy: mixed copies of a multi-up page, or a bad marker. Shown as
/// "Can't read this sheet", not the Cut card: without a repeated marker, "cut first" could be wrong.
class MarkerFit extends ScanFailure {
  MarkerFit(String message) : super(message, ScanReason.corners);
}

/// What the engine read from one photo. The camera's original is never kept, only these images.
class ScanOutcome {
  ScanOutcome({required this.templateId, required this.responses, required this.flags, this.nameCropPng, this.flagCropsPng = const {}, this.photoWebp, this.keySheet = false});

  /// The template (quiz) the photo's markers named.
  final int templateId;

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

  /// A printed key sheet: the teacher's, never a student's. It has no Student ID, so [responses] has none.
  final bool keySheet;
}

/// A response the engine is not sure about (ADR-0005).
class Flag {
  Flag({required this.questionId, required this.reason, required this.cells, this.suggestion});

  final String questionId;

  /// ambiguous | multiple | blank | erased | invalid_rank | low_contrast | faded | circled | stroke (GLOSSARY.md)
  final String reason;

  /// (row, col) bubbles involved.
  final List<(int, int)> cells;

  /// The engine's best guess, for the teacher to confirm.
  final Object? suggestion;
}
