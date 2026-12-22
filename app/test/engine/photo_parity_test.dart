// The phone engine held to the reference engine on photos written by
// engine/tools/export_photo_fixtures.py (real video frames and synthetic --realism hard photos).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/page_field.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/engine/phone/pipeline.dart';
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

/// Parity of a read: every reference flag is a phone flag, and every unflagged phone answer is the reference's.
List<String> _readProblems(String name, Map<String, dynamic> ref, ScanOutcome got, Template t) {
  final problems = <String>[];
  final refFlagged = {for (final fl in (ref['flags'] as List)) (fl as Map)['question'] as String};
  final phoneFlagged = {for (final fl in got.flags) fl.questionId};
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
  final key = ref['key_sheet'] == true;
  if (got.keySheet != key) problems.add('$name: key sheet ${got.keySheet} on the phone, $key in the reference');
  if (t.nameBox != null && !key && got.nameCropPng == null) problems.add('$name: no name crop');
  if ((got.flagCropsPng.keys.toList()..sort()).join() != (phoneFlagged.toList()..sort()).join()) {
    problems.add('$name: flag crops ${got.flagCropsPng.keys} for flags $phoneFlagged');
  }
  return problems;
}

const _markerFit = "the corner squares don't fit one sheet";

/// Where the reference refuses as MarkerFit, the phone may refuse as MarkerFit (its mm may differ) or UncutSheet.
bool _refusesLikeMarkerFit(Map<String, dynamic> ref, String? error) =>
    (ref['error'] as String).startsWith(_markerFit) &&
    error != null &&
    (error.startsWith(_markerFit) || error.startsWith('Cut the'));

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
        if (error != ref['error'] && !_refusesLikeMarkerFit(ref, error)) problems.add('$name: reference refuses "${ref['error']}", phone ${error ?? 'reads'}');
        continue;
      }
      if (got == null) {
        // the synth-24xx photos hold the locate, the page field and the loop band: no refusal allowed
        if (name.startsWith('synth-24')) problems.add('$name: reference reads, phone refuses "$error"');
        safeRefusals++;
        continue;
      }
      final refFlagged = {for (final fl in (ref['flags'] as List)) (fl as Map)['question'] as String};
      final phoneFlagged = {for (final fl in got.flags) fl.questionId};
      c.refFlags += refFlagged.length;
      c.phoneFlags += phoneFlagged.length;
      c.extraFlags += phoneFlagged.difference(refFlagged).length;
      problems.addAll(_readProblems(name, ref, got, t));
    }
    // ignore: avoid_print
    print('parity: $tally; phone refused $safeRefusals photo(s) the reference reads');
    expect(problems, isEmpty);
    expect(safeRefusals, lessThanOrEqualTo(cases.length ~/ 10));
  });

  test('the locate and the page field give the reference engine\'s numbers on the synth-24xx photos', () {
    const cornerPx = 1.0, margin = 0.01, residualMm = 0.1;
    final held = cases.where((f) => f.uri.pathSegments.last.startsWith('synth-24')).toList();
    expect(held, hasLength(4));
    for (final f in held) {
      final name = f.uri.pathSegments.last.replaceAll('.json', '');
      final ref = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final want = ref['field'] as Map<String, dynamic>;
      final t = _template(ref['template'] as String);
      final gray = cv.imdecode(File('$_dir/$name.jpg').readAsBytesSync(), cv.IMREAD_GRAYSCALE);
      final found = detectMarkers(gray);
      final markers = locateFourth(gray, found, {t.id: t});
      expect(found, hasLength(want['decoded'] as int), reason: name);
      expect(markers, hasLength(ref['markers_found'] as int), reason: name);
      final located = want['located'] as List;
      for (var m = 0; m < located.length; m++) {
        for (var i = 0; i < 4; i++) {
          final p = (located[m] as List)[i] as List;
          expect((markers[found.length + m].$2[i] - ui.Offset((p[0] as num).toDouble(), (p[1] as num).toDouble())).distance,
              lessThan(cornerPx), reason: '$name corner $i');
        }
      }
      final fit = fitPage(darknessMap(align(gray, t, markers), t.bubbleDiameterMm), t);
      expect(fit.margin, closeTo((want['margin'] as num).toDouble(), margin), reason: name);
      for (final MapEntry(key: q, value: r) in (want['residual_mm'] as Map<String, dynamic>).entries) {
        expect(fit.residualMm[q], closeTo((r as num).toDouble(), residualMm), reason: '$name $q');
      }
      final got = engine.scanSync(File('$_dir/$name.jpg').readAsBytesSync(), {t.id: t});
      expect({for (final fl in got.flags) '${fl.questionId} ${fl.reason}'},
          {for (final fl in ref['flags'] as List) '${(fl as Map)['question']} ${fl['reason']}'}, reason: name);
      gray.dispose();
    }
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
  }, timeout: const Timeout(Duration(minutes: 2))); // decodes every real fixture at full size: about 30 s on a 4-core host, more under load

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
        throwsA(isA<ScanFailure>().having((e) => e.message, 'message', startsWith('markers disagree'))
            .having((e) => e.reason, 'reason', ScanReason.twoSheets)));
  });

  Map<String, dynamic> refOf(String name) =>
      jsonDecode(File('$_dir/$name.json').readAsStringSync()) as Map<String, dynamic>;
  ScanOutcome scanHalf(String name) =>
      engine.scanSync(File('$_dir/$name.jpg').readAsBytesSync(), _templates(['half-20abcd']));

  void readsLikeReference(List<String> names) {
    final problems = <String>[];
    for (final name in names) {
      final ref = refOf(name);
      expect(ref.containsKey('error'), isFalse, reason: '$name: the reference reads it');
      problems.addAll(_readProblems(name, ref, scanHalf(name), _template('half-20abcd')));
    }
    expect(problems, isEmpty);
  }

  test('a bubble circled, crossed or ticked, not shaded, is flagged so on the same cells as the reference (ADR-0005)',
      () {
    final ref = refOf('synth-2200-strokes');
    final got = engine.scanSync(File('$_dir/synth-2200-strokes.jpg').readAsBytesSync(), _templates(['sample-quiz']));
    String shown(Iterable<(String, String, Object, Object?)> flags) =>
        [for (final (q, r, c, s) in flags) '$q $r $c ${jsonEncode(s)}'].join(', ');
    final want = shown([
      for (final f in ref['flags'] as List)
        if (f['reason'] == 'circled' || f['reason'] == 'stroke')
          (f['question'] as String, f['reason'] as String, [for (final c in f['cells'] as List) '(${c[0]}, ${c[1]})'],
              f['suggestion'])
    ]);
    expect(want, allOf(contains('q3 circled [(0, 1)]'), contains('q5 stroke [(0, 1)]'), contains('q7 circled [(0, 3)]')));
    expect(
        shown([
          for (final f in got.flags)
            if (f.reason == 'circled' || f.reason == 'stroke') (f.questionId, f.reason, f.cells, f.suggestion)
        ]),
        want);
  });

  test('half sheets read like the reference engine', () {
    readsLikeReference(['synth-2100-half', 'synth-2101-half', 'synth-2102-half']);
  });

  test('a faint mark clipped to paper white by glare: Python refuses the photo, the phone refuses it too', () {
    for (final (name, template) in [
      ('synth-1-187-half-20abcd-glare', 'half-20abcd'),
      ('synth-1-183-50-abcd-glare', '50-abcd'),
      ('synth-1-187-half-20abcd-glare-warm', 'half-20abcd'), // colour, B x0.75: the brightest-channel ceiling
      ('synth-1-187-half-20abcd-glare-x2', 'half-20abcd'), // overexposed x2: black markers, clipped margins (midTone)
    ]) {
      expect(refOf(name)['error'], startsWith('photo too unclear'), reason: name);
      expect(() => engine.scanSync(File('$_dir/$name.jpg').readAsBytesSync(), _templates([template])),
          throwsA(isA<ScanFailure>().having((e) => e.message, 'message', startsWith('photo too unclear'))
              .having((e) => e.reason, 'reason', ScanReason.unclear)),
          reason: name);
    }
  });

  test('every photo Python refuses as UncutSheet the phone refuses as UncutSheet', () {
    for (final name in ['synth-2103-half-uncut', 'synth-2107-half-side-by-side']) {
      expect(refOf(name)['error'], 'Cut the sheet in half first', reason: name);
      expect(() => scanHalf(name),
          throwsA(isA<UncutSheet>().having((e) => e.message, 'message', 'Cut the sheet in half first')),
          reason: name);
    }
  });

  test('every photo Python refuses as MarkerFit the phone refuses', () {
    // the page's outer four corners only: the middle markers lost to glare
    const name = 'synth-2104-half-outer-corners';
    expect(refOf(name)['error'], startsWith(_markerFit));
    expect(
        () => scanHalf(name),
        throwsA(anyOf(
            isA<MarkerFit>().having((e) => e.message, 'message',
                allOf(startsWith(_markerFit), endsWith('retake with all four corner squares in view'))),
            isA<UncutSheet>())));
  });

  test('one copy in view reads like Python', () {
    readsLikeReference(['synth-2108-half-one-copy']);
  });

  test('markerFitMm: one flat copy fits, the page\'s outer corners miss by far more than the bound', () {
    final t = _template('half-20abcd');
    final squares = t.markerSquaresMm(), ids = t.markerIds();
    List<(int, List<ui.Offset>)> view(double yOffBottom) => [
          for (final c in [0, 1, 2, 3])
            (ids[c]!, [for (final p in squares[c]!) ui.Offset(p.dx * 10, (p.dy + (c < 2 ? 0 : yOffBottom)) * 10)])
        ];
    for (final (yOff, check) in [(0.0, lessThan(0.01)), (t.heightMm, greaterThan(1.5 * maxMarkerFitMm))]) {
      final markers = view(yOff);
      final h = markerHomography(t, markers).$1;
      expect(markerFitMm(t, markers, h), check);
      h.dispose();
    }
    expect(maxMarkerFitMm, 2.0);
  });

  test('markerFitMm: one copy in a low-res frame (1.3 px per mm, 0.4 px corner noise) fits under the bound', () {
    // RANSAC's 0.5 mm inlier bound dropped a whole marker here and missed by 3 mm (ADR-0009)
    final t = _template('half-20abcd');
    final squares = t.markerSquaresMm(), ids = t.markerIds();
    var worst = 0.0;
    for (var seed = 0; seed < 50; seed++) {
      final rng = Random(seed);
      double noise() => sqrt(-2 * log(1 - rng.nextDouble())) * cos(2 * pi * rng.nextDouble()) * 0.4;
      final markers = [
        for (final c in [0, 1, 2, 3]) (ids[c]!, [for (final p in squares[c]!) ui.Offset(p.dx * 1.3 + noise(), p.dy * 1.3 + noise())])
      ];
      final h = markerHomography(t, markers).$1;
      worst = max(worst, markerFitMm(t, markers, h));
      h.dispose();
    }
    expect(worst, lessThan(maxMarkerFitMm));
  });

  test('every format refuses a marker that does not fit; a flat copy is read', () {
    // least squares has no outlier rejection: one bad corner pulls the whole page, so the check runs on full pages too
    final full = _template('50-abcd'), half = _template('half-20abcd');
    List<(int, List<ui.Offset>)> markers(Template t, ui.Offset Function(int c, int i) off) => [
          for (final MapEntry(key: c, value: id) in t.markerIds().entries)
            (id, [for (final (i, p) in t.markerSquaresMm()[c]!.indexed) (p + off(c, i)) * 10])
        ];
    final gray = cv.Mat.zeros(3000, 2200, cv.MatType.CV_8UC1);
    expect(full.perPage, 1);
    for (final t in [full, half]) {
      align(gray, t, markers(t, (c, i) => ui.Offset.zero)).dispose(); // read, not refused
      // one marker taken from the copy below (a half sheet's height down)
      expect(() => align(gray, t, markers(t, (c, i) => ui.Offset(0, c == 3 ? half.heightMm : 0))), throwsA(isA<MarkerFit>()));
      for (final mm in [5.0, 10.0]) { // one corner off: glare, or a partly hidden marker
        expect(() => align(gray, t, markers(t, (c, i) => c == 0 && i == 2 ? ui.Offset(mm, mm) / sqrt2 : ui.Offset.zero)),
            throwsA(isA<MarkerFit>()), reason: '${t.perPage} per page, $mm mm');
      }
    }
    gray.dispose();
  });
}
