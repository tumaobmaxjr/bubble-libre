// The top of one printed sheet over the bottom of another, in ONE camera pose (a sheet folded or torn and
// lying on another): every marker lines up, so only the ids can tell it is two sheets. Built from clean
// renders like test/sheet/id_digits_test.dart. See ADR-0001, "Ids and mixed sheets".
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

Map<String, dynamic> _spec(int count, {int options = 4}) => {
      'name': 'Quiz',
      'paper': 'a4',
      'sections': [{'type': 'options', 'options': options, 'count': count}],
    };

Future<cv.Mat> _render(Template t, Directory dir) async {
  final pdf = File('${dir.path}/${t.id}.pdf')..writeAsBytesSync(await sheetPdf(t));
  final png = '${dir.path}/${t.id}';
  Process.runSync('pdftoppm', ['-r', '200', '-gray', '-singlefile', '-png', pdf.path, png]);
  return cv.imread('$png.png', flags: cv.IMREAD_GRAYSCALE);
}

/// [top]'s upper half over [bottom]'s lower half, photographed once at a slight tilt on a grey table.
Future<Uint8List> _mixPhoto(Template top, Template bottom, Directory dir) async {
  final a = await _render(top, dir), b = await _render(bottom, dir);
  final w = a.cols, h = a.rows, cut = h ~/ 2;
  final page = cv.vconcat(a.region(cv.Rect(0, 0, w, cut)), b.region(cv.Rect(0, cut, w, h - cut)));
  final m = cv.getPerspectiveTransform(
      cv.VecPoint.fromList([cv.Point(0, 0), cv.Point(w + 0, 0), cv.Point(w + 0, h + 0), cv.Point(0, h + 0)]),
      cv.VecPoint.fromList([cv.Point(60, 80), cv.Point(w + 40, 40), cv.Point(w + 80, h + 90), cv.Point(30, h + 60)]));
  final photo = cv.warpPerspective(page, m, (w + 160, h + 170), borderValue: cv.Scalar.all(200));
  return cv.imencode('.jpg', photo).$2;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late AppDb db;
  final engine = PhoneEngine();
  setUp(() {
    dir = Directory.systemTemp.createTempSync('bl_mix');
    db = AppDb.memory();
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<Template> newQuiz(Map<String, dynamic> spec) async {
    final id = await createQuiz(db, spec);
    return (await allTemplates(db))[id]!;
  }

  test('one_pose_mix_of_new_ids_refused: ids from nextTemplateId, same layout and different layouts', () async {
    db.random = Random(7);
    final quizzes = [await newQuiz(_spec(40)), await newQuiz(_spec(40)), await newQuiz(_spec(20)), await newQuiz(_spec(30, options: 5))];
    final live = await allTemplates(db);
    expect(live.length, 4);
    for (final top in quizzes) {
      for (final bottom in quizzes) {
        if (top.id == bottom.id) continue;
        await expectLater(
            () async => engine.scanSync(await _mixPhoto(top, bottom, dir), live),
            throwsA(isA<ScanFailure>()),
            reason: '${top.id} over ${bottom.id}');
      }
    }
    // a whole sheet still reads, so the refusals are not just a broken test photo
    final whole = await _mixPhoto(quizzes[0], quizzes[0], dir);
    expect(engine.scanSync(whole, live).templateId, quizzes[0].id);
  });

  test('one_pose_mix_of_old_consecutive_ids_known_limit: quizzes made before random ids are still exposed', () async {
    // Ids 1001, 1002 share their top markers, so top of one over bottom of the other decodes to a real quiz and
    // is scored as the bottom one, with no flag. Nothing in the image can tell; new ids avoid it (above).
    final a = Template.fromJson(templateFor(_spec(40), 1001)), b = Template.fromJson(templateFor(_spec(40), 1002));
    final other = Template.fromJson(templateFor(_spec(20), 1003));
    final live = {for (final t in [a, b, other]) t.id: t};
    final scored = engine.scanSync(await _mixPhoto(a, b, dir), live);
    expect(scored.templateId, 1002, reason: 'KNOWN LIMIT: scored as the bottom sheet\'s quiz');
    final different = engine.scanSync(await _mixPhoto(b, other, dir), live);
    expect(different.templateId, 1003, reason: 'KNOWN LIMIT: different layouts too');
  });
}
