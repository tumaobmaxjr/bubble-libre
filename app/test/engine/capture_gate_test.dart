// The auto-capture gate on real videos, from engine/tools/export_gate_fixtures.py: for every frame
// (every 0.5 s, 360x640 uncompressed like a preview) Python's markers and sharpness plus the reference
// engine's outcome on the full frame; a few lossless PNG frames hold analyzeFrame to Python.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/sheet/template.dart' show markerBlock;
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

const _dir = 'test/fixtures/gate';
// s04-myphone-shadow is a hard negative: it rarely reads, so it only must never fire on a bad frame.
const _videos = ['s01-myphone-window', 's03-myphone-lamp', 's04-myphone-window', 's04-myphone-shadow'];
const _mustFire = ['s01-myphone-window', 's03-myphone-lamp', 's04-myphone-window'];

Map<String, dynamic> _frames(String video) =>
    jsonDecode(File('$_dir/$video.json').readAsStringSync()) as Map<String, dynamic>;

FrameInfo _info(Map<String, dynamic> f) {
  final size = (f['size'] as List).cast<num>();
  return FrameInfo([
    for (final m in f['markers'] as List)
      ((m as List)[0] as int, [for (final p in m[1] as List) Offset((p as List)[0] as double, p[1] as double)])
  ], (f['sharpness'] as num).toDouble(), Size(size[0].toDouble(), size[1].toDouble()));
}

void main() {
  test('replaying real videos, the gate fires on frames the reference reads, never on bad ones', () {
    final problems = <String>[];
    for (final video in _videos) {
      final frames = _frames(video);
      final gate = CaptureGate();
      final fires = <String>[];
      for (final name in frames.keys.toList()..sort()) {
        final f = frames[name] as Map<String, dynamic>;
        if (!gate.feed(_info(f))) continue;
        fires.add('$name ${f['outcome']}');
        if (f['outcome'] != 'read_ok') problems.add('$video: fired on $name (${f['outcome']})');
      }
      // ignore: avoid_print
      print('$video: ${frames.length} frames, ${fires.length} fires: ${fires.join(', ')}');
      // each video shows one sheet: a second fire would capture it twice
      if (_mustFire.contains(video) && fires.length != 1) problems.add('$video: fired ${fires.length} times');
      if (!_mustFire.contains(video) && fires.isNotEmpty) problems.add('$video: fired on the hard negative');
    }
    expect(problems, isEmpty);
  });

  test('analyzeFrame sees what Python sees on preview frames', () {
    final pngs = Directory(_dir).listSync().where((f) => f.path.endsWith('.png')).toList();
    expect(pngs, hasLength(7));
    for (final png in pngs) {
      final stem = png.uri.pathSegments.last.replaceAll('.png', '');
      final split = stem.lastIndexOf('-');
      final want = _info(_frames(stem.substring(0, split))[stem.substring(split + 1)] as Map<String, dynamic>);
      final gray = cv.imread(png.path, flags: cv.IMREAD_GRAYSCALE);
      final got = analyzeFrame(gray);
      gray.dispose();
      expect(got.size, want.size, reason: stem);
      expect(got.sharpness, closeTo(want.sharpness, want.sharpness * 0.01), reason: stem);
      final wantById = {for (final (id, c) in want.markers) id: c};
      expect({for (final (id, _) in got.markers) id}, wantById.keys.toSet(), reason: stem);
      for (final (id, corners) in got.markers) {
        for (var i = 0; i < 4; i++) {
          expect((corners[i] - wantById[id]![i]).distance, lessThan(0.5), reason: '$stem marker $id corner $i');
        }
      }
    }
  });

  final steady = _info(_frames('s04-myphone-window')['f021'] as Map<String, dynamic>);

  test('the same steady frame 10 times fires once', () {
    expect(steady.markers, hasLength(4));
    final gate = CaptureGate();
    expect([for (var i = 0; i < 10; i++) gate.feed(steady)].where((f) => f), hasLength(1));
    expect(gate.hint, 'Got it. Lift the phone away, then show the next sheet.');
  });

  int fires(List<FrameInfo> frames) {
    final gate = CaptureGate();
    return frames.where(gate.feed).length;
  }

  final three = FrameInfo(steady.markers.take(3).toList(), steady.sharpness, steady.size);
  final none = FrameInfo(const [], steady.sharpness, steady.size);

  test('marker flicker on a sheet that stays (4,4,4,3,4,4,4) fires once', () {
    expect(fires([steady, steady, steady, three, steady, steady, steady]), 1);
  });

  test('a sheet change (4,4,4, then leftFrames frames without markers, then 4,4,4) fires twice', () {
    expect(fires([steady, steady, steady, for (var i = 0; i < CaptureGate.leftFrames; i++) none, steady, steady, steady]), 2);
    expect(fires([steady, steady, steady, for (var i = 1; i < CaptureGate.leftFrames; i++) none, steady, steady, steady]), 1);
  });

  test('reset re-arms for the same sheet (a refused photo) or disarms (a manual shot), after 3 new frames', () {
    final gate = CaptureGate();
    expect([for (var i = 0; i < 3; i++) gate.feed(steady)], [false, false, true]);
    gate.reset(armed: true);
    expect([for (var i = 0; i < 3; i++) gate.feed(steady)], [false, false, true]);
    gate.reset(armed: false);
    expect([for (var i = 0; i < 5; i++) gate.feed(steady)].where((f) => f), isEmpty);
  });

  test('reset forgets frames without markers seen before it', () {
    final gate = CaptureGate();
    for (var i = 1; i < CaptureGate.leftFrames; i++) {
      gate.feed(none);
    }
    gate.reset(armed: false); // a manual shot of the sheet coming back into view
    expect([none, steady, steady, steady].where(gate.feed), isEmpty);
  });

  group('after a photo the hint says lift, then ready', () {
    List<String?> hints(CaptureGate g, List<FrameInfo> frames) => [for (final f in frames) (g..feed(f)).hint];

    test('taken after a fire, ready once the gate re-arms on an empty frame, then the usual hints', () {
      final g = CaptureGate();
      hints(g, [steady, steady, steady]);
      expect(g.hint, CaptureGate.taken);
      expect(hints(g, [for (var i = 1; i < CaptureGate.leftFrames; i++) none]), everyElement(CaptureGate.taken));
      expect(hints(g, [none, none]), [CaptureGate.ready, CaptureGate.ready]);
      expect(hints(g, [three]), ['Show all four corner squares']);
      expect(hints(g, [none]), ['Show all four corner squares']); // ready is over once a square was seen
    });

    test('before the first photo an empty frame says show the squares', () {
      expect(hints(CaptureGate(), [for (var i = 0; i < 8; i++) none]), everyElement('Show all four corner squares'));
    });

    test('after a manual shot and the sheet leaving, ready', () {
      final g = CaptureGate()..reset(armed: false);
      expect(g.hint, CaptureGate.taken);
      expect(hints(g, [for (var i = 0; i < CaptureGate.leftFrames; i++) none]).last, CaptureGate.ready);
    });

    test('a refused photo re-arms without ready', () {
      final g = CaptureGate();
      hints(g, [steady, steady, steady]);
      g.reset(armed: true);
      expect(g.hint, isNull);
      expect(hints(g, [for (var i = 0; i < 8; i++) none]), everyElement('Show all four corner squares'));
    });
  });

  test('a frame fed with fire: false tracks the sheet but leaves the gate armed', () {
    final gate = CaptureGate();
    expect([for (var i = 0; i < 6; i++) gate.feed(steady, fire: false)].where((f) => f), isEmpty);
    expect(gate.hint, isNull);
    expect(gate.feed(steady), isTrue); // already steady: fires on the first frame that may fire
  });

  // an uncut page: the same four marker ids again, one copy lower
  final uncut = FrameInfo([
    ...steady.markers,
    for (final (id, c) in steady.markers) (id, [for (final p in c) p.translate(0, 200)])
  ], steady.sharpness, steady.size);

  // the quiz the steady frame's markers name
  final quizId = () {
    final ids = [for (final (id, _) in steady.markers) id];
    return ids.firstWhere((id) => id ~/ markerBlock < 2) % markerBlock * markerBlock +
        ids.firstWhere((id) => id ~/ markerBlock >= 2) % markerBlock;
  }();

  test('a frame with the same marker id twice never fires and hints cutFirst', () {
    expect(uncut.markers, hasLength(8));
    final gate = CaptureGate()..multiUpIds = {quizId};
    expect([for (var i = 0; i < 5; i++) gate.feed(uncut)].where((f) => f), isEmpty);
    expect(gate.hint, CaptureGate.cutFirst);
    expect(CaptureGate.cutFirst, 'Cut the sheet in half first');
  });

  test('repeated markers of a full-page or unknown quiz never fire and hint one sheet at a time', () {
    for (final ids in [<int>{}, {quizId + 1}]) {
      final gate = CaptureGate()..multiUpIds = ids;
      expect([for (var i = 0; i < 5; i++) gate.feed(uncut)].where((f) => f), isEmpty);
      expect(gate.hint, CaptureGate.oneAtATime);
    }
    expect(CaptureGate.oneAtATime, 'Show one sheet at a time');
  });

  test('a disarmed gate still says cut first or one sheet at a time, not "Got it"', () {
    for (final (ids, hint) in [({quizId}, CaptureGate.cutFirst), (<int>{}, CaptureGate.oneAtATime)]) {
      final gate = CaptureGate()..multiUpIds = ids;
      expect([steady, steady, steady].map(gate.feed).toList(), [false, false, true]);
      expect(gate.feed(uncut), isFalse);
      expect(gate.hint, hint);
      expect(gate.feed(steady), isFalse);
      expect(gate.hint, 'Got it. Lift the phone away, then show the next sheet.');
    }
  });

  test('after the uncut page is cut, the half fires normally', () {
    final gate = CaptureGate()..multiUpIds = {quizId};
    expect([uncut, uncut, steady, uncut, steady, steady, steady].map(gate.feed).toList(),
        [false, false, false, false, false, false, true]); // a repeated-id frame breaks the steady run
  });

  test('a blurred or moving frame asks to hold still', () {
    final gate = CaptureGate();
    gate.feed(FrameInfo(steady.markers, 10, steady.size));
    expect(gate.hint, 'Hold still');
    final moved = [for (final (id, c) in steady.markers) (id, [for (final p in c) p.translate(20, 0)])];
    gate.feed(steady);
    expect(gate.feed(FrameInfo(moved, steady.sharpness, steady.size)), isFalse);
    expect(gate.hint, 'Hold still');
  });

  group('stuck: "Hold still" for ${CaptureGate.stuckFrames} frames in a row names the way out', () {
    final blurry = FrameInfo(steady.markers, 100, steady.size);
    final moved = [for (final (id, c) in steady.markers) (id, [for (final p in c) p.translate(20, 0)])];
    // alternate two positions further apart than maxMoveFraction, every frame sharp
    FrameInfo shaky(int i) => FrameInfo(i.isEven ? steady.markers : moved, steady.sharpness, steady.size);
    final three = FrameInfo(steady.markers.take(3).toList(), 100, steady.size);

    test('10 blurry frames give stuck, 9 give Hold still', () {
      final gate = CaptureGate();
      for (var i = 0; i < 9; i++) {
        gate.feed(blurry);
      }
      expect(gate.hint, 'Hold still');
      gate.feed(blurry);
      expect(gate.hint, CaptureGate.stuck);
      expect(CaptureGate.stuck, "Too dark or blurry. Tap the button to take it.");
    });

    test('so do 10 frames whose squares move; 9 do not', () {
      final gate = CaptureGate()..feed(shaky(0)); // the first frame has nothing to move from
      for (var i = 1; i < 10; i++) {
        gate.feed(shaky(i));
      }
      expect(gate.hint, 'Hold still');
      gate.feed(shaky(10));
      expect(gate.hint, CaptureGate.stuck);
    });

    test('a frame with three squares resets the count', () {
      final gate = CaptureGate();
      for (var i = 0; i < 5; i++) {
        gate.feed(blurry);
      }
      gate.feed(three);
      for (var i = 0; i < 9; i++) {
        gate.feed(blurry);
      }
      expect(gate.hint, 'Hold still'); // frame 15 is not stuck
    });

    test('after a fire the gate never says stuck', () {
      final gate = CaptureGate();
      for (var i = 0; i < 3; i++) {
        gate.feed(steady);
      }
      for (var i = 0; i < 20; i++) {
        gate.feed(blurry);
        expect(gate.hint, isNot(CaptureGate.stuck));
      }
    });

    test('reset clears the count, armed or not', () {
      for (final armed in [false, true]) {
        final gate = CaptureGate();
        for (var i = 0; i < 9; i++) {
          gate.feed(blurry);
        }
        gate.reset(armed: armed);
        gate.feed(blurry);
        expect(gate.hint, armed ? 'Hold still' : CaptureGate.taken);
        for (var i = 0; i < 8; i++) {
          gate.feed(blurry);
        }
        expect(gate.hint, armed ? 'Hold still' : CaptureGate.taken);
      }
    });

    test('a doubled marker never gives stuck', () {
      final gate = CaptureGate()..multiUpIds = {quizId};
      for (var i = 0; i < 9; i++) {
        gate.feed(blurry);
      }
      for (var i = 0; i < 20; i++) {
        gate.feed(uncut);
        expect(gate.hint, CaptureGate.cutFirst);
      }
    });
  });

  group('sameSheet: a refusal of another sheet must signal again (review of fa7a0e1, finding 4)', () {
    FrameInfo frame({int id = 7, double shift = 0}) => FrameInfo([
          for (final (k, o) in const [Offset(10, 10), Offset(300, 10), Offset(10, 600), Offset(300, 600)].indexed)
            (id + k, [for (final d in const [Offset(0, 0), Offset(20, 0), Offset(20, 20), Offset(0, 20)]) o + d + Offset(shift, 0)])
        ], 500.0, const Size(360, 640));

    /// Feeds [f] until the gate fires; its sameSheet is read straight after.
    bool fires(CaptureGate g, FrameInfo f) {
      for (var i = 0; i < 20; i++) {
        if (g.feed(f)) return true;
      }
      return false;
    }

    test('the first fire is a new sheet; the same sheet retaken is the same', () {
      final g = CaptureGate();
      expect(fires(g, frame()), isTrue);
      expect(g.sameSheet, isFalse);
      g.reset(armed: true); // refused: retake
      expect(fires(g, frame()), isTrue);
      expect(g.sameSheet, isTrue);
    });

    test('a different sheet swapped in under 2.5 s is another sheet, even after a retake reset', () {
      final g = CaptureGate();
      fires(g, frame());
      g.reset(armed: true);
      expect(fires(g, frame(id: 20)), isTrue); // other quiz, markers differ
      expect(g.sameSheet, isFalse);
      g.reset(armed: true);
      expect(fires(g, frame(id: 20, shift: 80)), isTrue); // same layout, put down somewhere else
      expect(g.sameSheet, isFalse);
    });

    test('a sheet that left the frame and came back counts as another', () {
      final g = CaptureGate();
      fires(g, frame());
      for (var i = 0; i < CaptureGate.leftFrames; i++) {
        g.feed(FrameInfo(const [], 0, const Size(360, 640)));
      }
      expect(fires(g, frame()), isTrue);
      expect(g.sameSheet, isFalse);
    });
  });
}
