// The printed key sheet, from the app's own PDF, read back by the phone engine: the same bubbles as the answer sheet,
// no Student ID, and never taken for a student's. The engine side is held in engine/tests/test_key_sheet.py.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

const _dpi = 200.0, _px = _dpi / 25.4;

Template _template(int count, {int perPage = 1, int digits = 6, String paper = 'a4', List<Map<String, dynamic>>? sections}) => Template.fromJson(layoutSheet({
      'id': 1300,
      'name': 'Math Quiz 4',
      'paper': paper,
      'student_id_digits': digits,
      if (perPage > 1) 'per_page': perPage,
      'sections': sections ?? [{'type': 'options', 'options': 4, 'count': count}],
    }));

final _several = SheetInfo(date: DateTime(2026, 12, 18), classes: const [('Rizal', 0x2F6FDB), ('Bonifacio', 0xB3261E), ('Luna', 0x3E8E5E)], instructions: 'A note to students.');

/// A photo, tilted on a grey table, of the sheet's first copy with [marks] shaded; a name in thick marker if [named].
Future<(Uint8List, cv.Mat)> _photo(Template t, {required bool keySheet, Map<String, String> marks = const {}, bool named = false}) async {
  final dir = Directory.systemTemp.createTempSync('bl_key');
  try {
    File('${dir.path}/s.pdf').writeAsBytesSync(await sheetPdf(t, info: _several, keySheet: keySheet));
    Process.runSync('pdftoppm', ['-r', '$_dpi', '-gray', '-singlefile', '-png', '${dir.path}/s.pdf', '${dir.path}/s']);
    final page = cv.imread('${dir.path}/s.png', flags: cv.IMREAD_GRAYSCALE);
    final sheet = page.region(cv.Rect(0, 0, page.cols, (t.heightMm * _px).floor().clamp(0, page.rows))).clone();
    for (final MapEntry(key: qid, value: letter) in marks.entries) {
      final q = t.question(qid), c = q.centers.first[q.colLabels.indexOf(letter)];
      cv.circle(sheet, cv.Point((c.dx * _px).round(), (c.dy * _px).round()), (t.bubbleDiameterMm / 2 * _px * .95).round(), cv.Scalar.all(50), thickness: -1);
    }
    if (named) {
      final b = t.nameBox!;
      cv.putText(sheet, 'MWMW', cv.Point((b.x * _px).round(), ((b.y + 8) * _px).round()), 0, 1.2, cv.Scalar.all(0), thickness: 9);
    }
    final w = sheet.cols, h = sheet.rows;
    final m = cv.getPerspectiveTransform(
        cv.VecPoint.fromList([cv.Point(0, 0), cv.Point(w, 0), cv.Point(w, h), cv.Point(0, h)]),
        cv.VecPoint.fromList([cv.Point(60, 80), cv.Point(w + 40, 55), cv.Point(w + 75, h + 90), cv.Point(40, h + 70)]));
    final photo = cv.warpPerspective(sheet, m, (w + 160, h + 170), borderValue: cv.Scalar.all(200));
    return (cv.imencode('.jpg', photo).$2, photo);
  } finally {
    dir.deleteSync(recursive: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final engine = PhoneEngine();

  final sheets = {
    '10 items': _template(10),
    '50 items, 12-digit IDs': _template(50, digits: 12),
    '100 items on Letter': _template(100, paper: 'letter'),
    '2 per page': _template(20, perPage: 2),
    'mixed sections': _template(0, sections: [
      {'type': 'true_false', 'count': 10},
      {'type': 'options', 'options': 5, 'count': 15},
      {'type': 'options', 'options': 3, 'count': 10},
    ]),
  };
  for (final MapEntry(key: name, value: t) in sheets.entries) {
    test('$name: the key sheet reads back every answer, with no Student ID', () async {
      final questions = [for (final q in t.questions) if (q.id != 'student_id') q];
      final key = {for (final (i, q) in questions.indexed) q.id: q.colLabels[i * 7 % q.colLabels.length]};
      final (jpeg, photo) = await _photo(t, keySheet: true, marks: key);
      final out = engine.scanSync(jpeg, {t.id: t});
      expect(out.keySheet, isTrue);
      expect(out.responses, key);
      expect(out.flags, isEmpty);
      expect(out.nameCropPng, isNull);
      expect(previewGate(photo, {t.id: t}), isTrue, reason: 'the camera takes it by itself');
    });

    test('$name: an answer sheet is never a key sheet, whatever is on the Name line', () async {
      final (jpeg, photo) = await _photo(t, keySheet: false, named: true);
      final out = engine.scanSync(jpeg, {t.id: t});
      expect(out.keySheet, isFalse);
      expect(out.responses, contains('student_id'));
      expect(previewGate(photo, {t.id: t}), isTrue);
    });

    test('$name: the new ink stays clear of the bubbles and of itself', () async {
      await sheetPdf(t, info: _several, keySheet: true);
      final ink = [...newInkMm];
      for (final c in t.withoutStudentId.allCenters()) {
        for (final r in ink) {
          expect(r.inflate(t.bubbleDiameterMm / 2 + .5).contains(c), isFalse, reason: '$r over the bubble at $c');
        }
      }
      final page = Rect.fromLTWH(0, 0, t.widthMm, 297);
      expect(ink.every((r) => r.left >= 0 && r.right <= page.right), isTrue);
    });
  }

  test('withoutStudentId moves nothing and keeps every question number', () {
    final t = sheets['50 items, 12-digit IDs']!, k = t.withoutStudentId;
    expect([for (final q in k.questions) q.id], [for (final q in t.questions) if (q.id != 'student_id') q.id]);
    for (final q in k.questions) {
      expect(q.centers, t.question(q.id).centers);
      expect(k.texts.any((x) => x.text == q.label), isTrue, reason: q.label);
    }
    expect(k.boxes, isEmpty);
    expect(k.texts.any((x) => x.text == 'Student ID'), isFalse);
    expect(t.nameBox, isNotNull);
    expect(t.boxes, isNotEmpty);
  });
}
