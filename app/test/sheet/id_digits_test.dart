import 'dart:io';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/phone/phone_engine.dart';
import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> spec(String paper, int digits, Map<String, dynamic> section) =>
      {'id': 7, 'name': 'Long IDs', 'paper': paper, 'student_id_digits': digits, 'sections': [section]};

  int limit(String paper, int digits, Map<String, dynamic> section) {
    var n = 100;
    bool fits() {
      try {
        layoutSheet(spec(paper, digits, {...section, 'count': n}));
        return true;
      } on TemplateError {
        return false;
      }
    }
    while (!fits()) {
      n--;
    }
    return n;
  }

  const sections = <Map<String, dynamic>>[
    {'type': 'options', 'options': 4},
    {'type': 'options', 'options': 5},
    {'type': 'options', 'options': 3},
    {'type': 'true_false'},
  ];

  for (final paper in ['a4', 'letter']) {
    for (final section in sections) {
      test('$paper, ${section['type']} ${section['options'] ?? ''}: a full 12-digit sheet fits and collides with nothing', () {
        final count = limit(paper, 12, section);
        expect(count, lessThanOrEqualTo(limit(paper, 6, section)), reason: 'a wider ID block never makes room');
        final t = Template.fromJson(layoutSheet(spec(paper, 12, {...section, 'count': count}))); // its own checks: off page, markers, name field, overlaps
        final id = t.questions.firstWhere((q) => q.id == 'student_id');
        expect(id.colLabels, hasLength(12));

        final idCentres = id.centers.expand((row) => row);
        final answerCentres = t.questions.where((q) => q != id).expand((q) => q.centers.expand((row) => row)).toList();
        final r = t.bubbleDiameterMm / 2;
        final idRight = idCentres.map((p) => p.dx + r).reduce((a, b) => a > b ? a : b);
        final idTop = idCentres.map((p) => p.dy - r).reduce((a, b) => a < b ? a : b);
        final idBottom = idCentres.map((p) => p.dy + r).reduce((a, b) => a > b ? a : b);

        expect(idRight, lessThan(t.widthMm - rightMargin), reason: 'inside the page margin');
        expect(idTop, greaterThan(t.nameBox!.y + t.nameBox!.h), reason: 'below the name field and the title above it');
        // below the ID block, or (beside layout) at least a column gap right of it
        for (final p in answerCentres) {
          final below = p.dy - r > idBottom;
          final clear = p.dx - r >= idRight + columnGap;
          expect(below || clear, isTrue, reason: 'bubble at ${p.dx}, ${p.dy} touches the ID block');
        }
      });
    }
  }

  test('layout refuses 3 and 13 digits', () {
    for (final digits in [3, 13]) {
      expect(() => layoutSheet(spec('a4', digits, {...sections.first, 'count': 5})), throwsA(isA<LayoutError>()));
    }
  });

  // The PDF stays in build/ so a person can look: pdftoppm -r 90 -png build/test-sheet-12-digits.pdf
  test('a printed 12-digit sheet scans back to the student whose ID has leading zeros', () async {
    final t = Template.fromJson(layoutSheet(spec('a4', 12, {...sections.first, 'count': 88})));
    final pdf = File('build/test-sheet-12-digits.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(await sheetPdf(t));
    final dir = Directory.systemTemp.createTempSync('bl_id');
    addTearDown(() => dir.deleteSync(recursive: true));
    final png = '${dir.path}/sheet';
    Process.runSync('pdftoppm', ['-r', '200', '-gray', '-singlefile', '-png', pdf.path, png]);

    const written = '004217000123';
    final image = cv.imread('$png.png');
    final id = t.questions.firstWhere((q) => q.id == 'student_id');
    const pxPerMm = 200 / 25.4;
    for (final (col, digit) in written.split('').indexed) {
      final c = id.centers[id.rowLabels.indexOf(digit)][col];
      cv.circle(image, cv.Point((c.dx * pxPerMm).round(), (c.dy * pxPerMm).round()), (t.bubbleDiameterMm * pxPerMm * .42).round(), cv.Scalar.black, thickness: -1);
    }
    final got = PhoneEngine().scanSync(cv.imencode('.jpg', image).$2, {t.id: t});

    expect(got.responses['student_id'], written);
    expect(got.flags.where((f) => f.questionId == 'student_id'), isEmpty);
    const student = Student(id: 1, classListId: 1, studentId: written, name: 'Ana');
    const dropped = Student(id: 1, classListId: 1, studentId: '4217000123', name: 'Ana'); // Excel ate the zeros
    expect(studentWithId([student], written), student);
    expect(studentWithId([dropped], written), dropped);
  }, skip: Process.runSync('which', ['pdftoppm']).exitCode == 0 ? false : 'needs pdftoppm (poppler)');
}
