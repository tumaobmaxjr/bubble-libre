import 'dart:typed_data';

/// One question the engine would not decide on its own (reasons as in the glossary).
class Flag {
  const Flag({
    required this.questionId,
    required this.reason,
    required this.cells,
    this.suggestion,
  });

  final String questionId;
  final String reason;
  final List<(int, int)> cells;
  final Object? suggestion;
}

class ScanOutcome {
  const ScanOutcome({
    required this.responses,
    required this.flags,
    this.nameCropPng,
    this.flagCropsPng = const {},
  });

  final Map<String, Object?> responses;
  final List<Flag> flags;
  final Uint8List? nameCropPng;
  final Map<String, Uint8List> flagCropsPng;
}
