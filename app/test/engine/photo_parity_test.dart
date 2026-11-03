// The phone engine held to the reference engine on photos written by
// engine/tools/export_photo_fixtures.py (real video frames and synthetic --realism hard photos).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

const _dir = 'test/fixtures/photos';

Template _template(String name) => Template.fromJson(
    (jsonDecode(File('test/fixtures/sheet_$name.json').readAsStringSync()) as Map<String, dynamic>)['template']
        as Map<String, dynamic>);

class _Tally {
  int photos = 0, refRefused = 0, phoneRefused = 0, refFlags = 0, phoneFlags = 0, extraFlags = 0;
  @override
  String toString() => '$photos photos, refused ref $refRefused / phone $phoneRefused, '
      'flags ref $refFlags / phone $phoneFlags ($extraFlags phone-only)';
}

void main() {
  final cases = Directory(_dir).listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final engine = PhoneEngine();

  test('the phone reads every photo like the reference engine (parity rule)', () {
    expect(cases.length, greaterThanOrEqualTo(35));
    final problems = <String>[];
    var safeRefusals = 0; // reference reads, phone refuses: allowed in at most 1 of 10 photos
    final tally = {'real': _Tally(), 'synth': _Tally()};
    for (final f in cases) {
      final name = f.uri.pathSegments.last.replaceAll('.json', '');
      final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final t = _template(ref['template'] as String);
      final jpeg = File('$_dir/$name.jpg').readAsBytesSync();
      final c = tally[name.split('-').first]!;
      c.photos++;
      ScanOutcome? got;
      String? error;
      try {
        got = engine.scanSync(jpeg, t);
      } on ScanFailure catch (e) {
        error = e.message;
        c.phoneRefused++;
      }
      if (ref.containsKey('error')) {
        c.refRefused++;
        if (error != ref['error']) problems.add('$name: reference refuses "${ref['error']}", phone ${error ?? 'reads'}');
        continue;
      }
      if (got == null) {
        safeRefusals++;
        continue;
      }
      final refFlagged = {for (final fl in (ref['flags'] as List)) (fl as Map)['question'] as String};
      final phoneFlagged = {for (final fl in got.flags) fl.questionId};
      c.refFlags += refFlagged.length;
      c.phoneFlags += phoneFlagged.length;
      c.extraFlags += phoneFlagged.difference(refFlagged).length;
      for (final q in refFlagged.difference(phoneFlagged)) {
        problems.add('$name: $q flagged by the reference, not by the phone');
      }
      final refResponses = ref['responses'] as Map<String, dynamic>;
      for (final MapEntry(key: q, value: v) in got.responses.entries) {
        if (phoneFlagged.contains(q)) continue;
        if (jsonEncode(v) != jsonEncode(refResponses[q])) {
          problems.add('$name: $q phone ${jsonEncode(v)}, reference ${jsonEncode(refResponses[q])}');
        }
      }
      if (t.nameBox != null && got.nameCropPng == null) problems.add('$name: no name crop');
      if ((got.flagCropsPng.keys.toList()..sort()).join() != (phoneFlagged.toList()..sort()).join()) {
        problems.add('$name: flag crops ${got.flagCropsPng.keys} for flags $phoneFlagged');
      }
    }
    // ignore: avoid_print
    print('parity: $tally; phone refused $safeRefusals photo(s) the reference reads');
    expect(problems, isEmpty);
    expect(safeRefusals, lessThanOrEqualTo(cases.length ~/ 10));
  });

  test('a sheet of another quiz is refused, not read against this template', () {
    final f = cases.firstWhere((f) {
      final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      return ref['template'] == '50-abcd' && !ref.containsKey('error');
    });
    final jpeg = File(f.path.replaceAll('.json', '.jpg')).readAsBytesSync();
    expect(
        () => engine.scanSync(jpeg, _template('sample-quiz')),
        throwsA(isA<ScanFailure>()
            .having((e) => e.message, 'message', startsWith('no known template found'))));
  });

  test('a phone\'s own photo (color, stored rotated with EXIF orientation 6) reads, upright', () {
    final jpeg = File('$_dir/real-s03-window-f045-exif6.jpg').readAsBytesSync();
    expect(engine.scanSync(jpeg, _template('50-abcd')).responses, isNotEmpty); // not refused
  });

  test('scan() reads a 12 MP photo off this isolate: a 16 ms timer here keeps ticking', () async {
    final jpeg = File('$_dir/synth-2000-sample-quiz-4000x3000.jpg').readAsBytesSync();
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 16), (_) => ticks++);
    final watch = Stopwatch()..start();
    final got = await engine.scan(jpeg, _template('sample-quiz'));
    timer.cancel();
    expect(got.responses, isNotEmpty);
    // a blocked isolate would tick at most once; allow for a slow test host
    expect(ticks, greaterThanOrEqualTo(watch.elapsedMilliseconds ~/ 16 ~/ 2));
    expect(ticks, greaterThan(1));
  });
}
