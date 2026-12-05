// A photocopied sheet (Task 10 paper gate, ADR-0005 2026-12-05): the phone, like the reference engine
// (engine/tests/test_photocopy.py), flags the very faint q15 mark of kit sheet 11 on the 7 Realme frames that
// read it as a confident blank, and reads nothing else wrong.
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

const _dir = 'test/fixtures/photocopy';

void main() {
  final t = Template.fromJson(jsonDecode(File('$_dir/template.json').readAsStringSync()) as Map<String, dynamic>);
  final label = (jsonDecode(File('$_dir/s11.json').readAsStringSync()) as Map<String, dynamic>)['responses']
      as Map<String, dynamic>;
  final frames = Directory(_dir).listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('the faint mark on a photocopy is flagged, never a silent blank', () {
    expect(frames, hasLength(7));
    final engine = PhoneEngine();
    for (final f in frames) {
      final got = engine.scanSync(f.readAsBytesSync(), {t.id: t});
      final flagged = {for (final fl in got.flags) fl.questionId};
      expect(flagged, contains('q15'), reason: f.path);
      final silent = [
        for (final MapEntry(key: q, value: want) in label.entries)
          if (!flagged.contains(q) && jsonEncode(got.responses[q]) != jsonEncode(want)) q
      ];
      expect(silent, isEmpty, reason: f.path);
    }
  });
}
