// The phone engine held to the reference engine on photos written by
// engine/tools/export_photo_fixtures.py (real video frames and synthetic --realism hard photos).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

const _dir = 'test/fixtures/photos';

Template _template(String name) => Template.fromJson(
    (jsonDecode(File('test/fixtures/sheet_$name.json').readAsStringSync()) as Map<String, dynamic>)['template']
        as Map<String, dynamic>);

Map<int, Template> _templates(List<String> names) => {for (final n in names) _template(n).id: _template(n)};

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
        got = engine.scanSync(jpeg, {t.id: t});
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

  test('each read sheet keeps a straightened grayscale WebP, long edge 1200 px, that the app can show', () async {
    final kb = <double>[];
    for (final f in cases.where((f) => f.uri.pathSegments.last.startsWith('real-'))) {
      final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      if (ref.containsKey('error')) continue;
      final t = _template(ref['template'] as String);
      final ScanOutcome got;
      try {
        got = engine.scanSync(File(f.path.replaceAll('.json', '.jpg')).readAsBytesSync(), {t.id: t});
      } on ScanFailure {
        continue;
      }
      final webp = got.photoWebp!;
      expect(String.fromCharCodes(webp.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(webp.sublist(8, 12)), 'WEBP');
      kb.add(webp.length / 1024);

      final codec = await ui.instantiateImageCodec(webp); // Image.memory decodes it the same way
      final image = (await codec.getNextFrame()).image;
      expect(image.height, 1200); // the paper is portrait: straightened means its shape, not the photo's
      expect(image.width, closeTo(1200 * t.widthMm / t.heightMm, 1));

      final channels = cv.split(cv.imdecode(webp, cv.IMREAD_COLOR));
      expect(cv.minMaxLoc(cv.absDiff(channels[0], channels[2])).$2, lessThanOrEqualTo(2)); // gray: B = R
    }
    kb.sort();
    final mean = kb.reduce((a, b) => a + b) / kb.length;
    // ignore: avoid_print
    print('evidence photo on ${kb.length} real photos: mean ${mean.toStringAsFixed(1)} KB, '
        'min ${kb.first.toStringAsFixed(1)}, max ${kb.last.toStringAsFixed(1)}');
    expect(kb.length, greaterThanOrEqualTo(15));
    expect(kb.last, lessThan(50)); // a class of 40 stays under 2 MB (issue #5)
  });

  test('a sheet of another quiz is refused, not read against this template', () {
    final f = cases.firstWhere((f) {
      final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      return ref['template'] == '50-abcd' && !ref.containsKey('error');
    });
    final jpeg = File(f.path.replaceAll('.json', '.jpg')).readAsBytesSync();
    expect(
        () => engine.scanSync(jpeg, _templates(['sample-quiz'])),
        throwsA(isA<QuizNotOnPhone>()
            .having((e) => e.message, 'message', startsWith('no known template found'))));
  });

  test('a phone\'s own photo (color, stored rotated with EXIF orientation 6) reads, upright', () {
    final jpeg = File('$_dir/real-s03-window-f045-exif6.jpg').readAsBytesSync();
    expect(engine.scanSync(jpeg, _templates(['50-abcd'])).responses, isNotEmpty); // not refused
  });

  test('scan() reads a 12 MP photo off this isolate: a 16 ms timer here keeps ticking', () async {
    final jpeg = File('$_dir/synth-2000-sample-quiz-4000x3000.jpg').readAsBytesSync();
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 16), (_) => ticks++);
    final watch = Stopwatch()..start();
    final got = await engine.scan(jpeg, _templates(['sample-quiz']));
    timer.cancel();
    expect(got.responses, isNotEmpty);
    // a blocked isolate would tick at most once; allow for a slow test host
    expect(ticks, greaterThanOrEqualTo(watch.elapsedMilliseconds ~/ 16 ~/ 2));
    expect(ticks, greaterThan(1));
  });

  File photoOf(String template) => File(cases.firstWhere((f) {
        final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        return ref['template'] == template && !ref.containsKey('error');
      }).path.replaceAll('.json', '.jpg'));

  test('finds_the_right_template_among_many', () {
    final jpeg = photoOf('50-abcd').readAsBytesSync();
    final many = _templates(['sample-quiz', '20-abcd', '10tf-20abcd', '50-abcd']);
    final got = engine.scanSync(jpeg, many);
    expect(got.templateId, 1002);
    final alone = engine.scanSync(jpeg, _templates(['50-abcd']));
    expect(jsonEncode(got.responses), jsonEncode(alone.responses));
    expect(got.flags.length, alone.flags.length);
  });

  test('unknown_quiz_throws_QuizNotOnPhone', () {
    expect(() => engine.scanSync(photoOf('50-abcd').readAsBytesSync(), _templates(['sample-quiz', '20-abcd'])),
        throwsA(isA<QuizNotOnPhone>()));
  });

  test('markers_disagreeing_still_refused', () {
    // the stacked photo (two sheets, same top markers) is refused whatever the map holds
    final jpeg = File('$_dir/synth-2009-stacked.jpg').readAsBytesSync();
    expect(() => engine.scanSync(jpeg, _templates(['20-abcd', '50-abcd', 'sample-quiz'])),
        throwsA(isA<ScanFailure>().having((e) => e.message, 'message', startsWith('markers disagree'))));
  });

  test('mixed_sheet_photo_refused: top of one sheet over the bottom of another is never scored', () {
    // 50-abcd (1002) on top, sample-quiz (1) below: the top markers say 4, the bottom ones 1, and 4*250+1 =
    // 1001 is a real quiz in this map. Content from two sheets must not be read as that third quiz.
    final map = _templates(['sample-quiz', '20-abcd', '50-abcd']);
    String name(File f) => f.uri.pathSegments.last;
    final tops = Directory(_dir).listSync().whereType<File>().where((f) => name(f).startsWith('synth-') && name(f).contains('-50-abcd.jpg'));
    final bottoms = Directory(_dir).listSync().whereType<File>().where((f) => name(f).contains('-sample-quiz.jpg'));
    var tried = 0;
    for (final a in tops) {
      for (final b in bottoms) {
        final top = cv.imread(a.path, flags: cv.IMREAD_GRAYSCALE), bottom = cv.imread(b.path, flags: cv.IMREAD_GRAYSCALE);
        expect(top.rows, bottom.rows);
        final h = top.rows ~/ 2;
        final mixed = cv.vconcat(top.region(cv.Rect(0, 0, top.cols, h)), bottom.region(cv.Rect(0, h, bottom.cols, top.rows - h)));
        expect(() => engine.scanSync(cv.imencode('.jpg', mixed).$2, map), throwsA(isA<ScanFailure>()),
            reason: '${name(a)} over ${name(b)}');
        tried++;
      }
    }
    expect(tried, greaterThanOrEqualTo(8));
  });
}
