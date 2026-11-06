import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../sheet/template.dart';
import 'engine.dart';

/// Returns scripted outcomes in order, then fails. Stands in for the phone engine.
class StubEngine implements Engine {
  StubEngine(List<ScanOutcome Function()> script) : _script = List.of(script);

  /// Scan outputs written by engine/tools/export_app_fixtures.py, in file name order.
  factory StubEngine.fromFixtures(String dir) {
    final files = Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return StubEngine([
      for (final f in files)
        () => scanOutcomeFromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)
    ]);
  }

  final List<ScanOutcome Function()> _script;
  var _next = 0;

  @override
  Future<ScanOutcome> scan(Uint8List image, Map<int, Template> templates) async {
    if (_next >= _script.length) throw ScanFailure('no more stub sheets');
    return _script[_next++]();
  }
}

/// A reference-engine scan output (`ScanResult.to_dict()` plus PNG crops as base64).
ScanOutcome scanOutcomeFromJson(Map<String, dynamic> doc) {
  final name = doc['name_crop_png'] as String?;
  return ScanOutcome(
    templateId: doc['template_id'] as int,
    responses: Map<String, Object?>.of(doc['responses'] as Map<String, dynamic>),
    flags: [
      for (final f in (doc['flags'] as List).cast<Map<String, dynamic>>())
        Flag(
          questionId: f['question'] as String,
          reason: f['reason'] as String,
          cells: [for (final c in (f['cells'] as List).cast<List>()) (c[0] as int, c[1] as int)],
          suggestion: f['suggestion'],
        )
    ],
    nameCropPng: name == null ? null : base64Decode(name),
    flagCropsPng: {
      for (final MapEntry(:key, :value) in ((doc['flag_crops_png'] ?? const {}) as Map<String, dynamic>).entries)
        key: base64Decode(value as String)
    },
  );
}
