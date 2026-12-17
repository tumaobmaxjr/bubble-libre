// The sheets of a quiz with sets, printed by the app and read back: each is known as its own set (spec 2026-12-18).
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

const _px = 200 / 25.4;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late AppDb db;
  final engine = PhoneEngine();
  setUp(() {
    dir = Directory.systemTemp.createTempSync('bl_sets');
    db = AppDb.memory()..random = Random(11);
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<(Quiz, List<QuizSet>)> quizWith(int sets, {int perPage = 1}) async {
    final id = await createQuiz(db, {'name': 'Quiz', 'paper': 'a4', 'student_id_digits': 6, if (perPage > 1) 'per_page': perPage, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]});
    await db.setSetCount(id, sets);
    return ((await db.getQuiz(id))!, await db.setsOf(id));
  }

  /// The PDF's pages as grey pictures.
  List<cv.Mat> pages(Uint8List pdf) {
    File('${dir.path}/s.pdf').writeAsBytesSync(pdf);
    Process.runSync('pdftoppm', ['-r', '200', '-gray', '-png', '${dir.path}/s.pdf', '${dir.path}/s']);
    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')).toList()..sort((a, b) => a.path.compareTo(b.path));
    return [for (final f in files) cv.imread(f.path, flags: cv.IMREAD_GRAYSCALE)];
  }

  /// On a grey table, with the first answers of [marks] shaded.
  Uint8List photo(cv.Mat sheet, Template t, [String marks = '']) {
    for (final (i, l) in marks.split('').indexed) {
      final c = t.question('q${i + 1}').centers.first['ABCD'.indexOf(l)];
      cv.circle(sheet, cv.Point((c.dx * _px).round(), (c.dy * _px).round()), (t.bubbleDiameterMm / 2 * _px * .95).round(), cv.Scalar.all(50), thickness: -1);
    }
    final big = cv.copyMakeBorder(sheet, 60, 60, 60, 60, cv.BORDER_CONSTANT, value: cv.Scalar.all(200));
    return cv.imencode('.jpg', big).$2;
  }

  double ink(cv.Mat page, double x, double y, double w, double h) =>
      255 - page.region(cv.Rect((x * _px).round(), (y * _px).round(), (w * _px).round(), (h * _px).round())).mean().val1;

  test('one page for each set, its letter on the Name line, and each is read as its own set', () async {
    final (quiz, sets) = await quizWith(3);
    final sheets = await sheetsOf(db, quiz);
    expect([for (final (t, letter) in sheets) (t.id, letter)], [(quiz.id, 'A'), (sets[0].id, 'B'), (sets[1].id, 'C')]);
    final all = await allTemplates(db);
    expect(all.keys, unorderedEquals([quiz.id, for (final s in sets) s.id]));
    final printed = pages(await sheetsPdf(sheets));
    expect(printed, hasLength(3));
    final letters = <double>{};
    for (final (i, page) in printed.indexed) {
      final t = sheets[i].$1, b = t.nameBox!;
      letters.add(ink(page, b.x + b.w - 5, b.y + 1, 5, b.h - 2));
      final out = engine.scanSync(photo(page, t, 'ABCD'), all);
      expect(out.templateId, t.id);
      expect([for (var n = 1; n <= 4; n++) out.responses['q$n']], ['A', 'B', 'C', 'D']);
      expect(out.keySheet, isFalse);
      final (q, letter) = (await db.quizOfSheet(out.templateId))!;
      expect((q.id, letter ?? 'A'), (quiz.id, sheets[i].$2));
    }
    expect(letters, hasLength(3), reason: 'three different letters');
    expect(letters.every((v) => v > 5), isTrue);
  });

  test('a quiz with one set prints as before, with no letter', () async {
    final (quiz, _) = await quizWith(1);
    final sheets = await sheetsOf(db, quiz);
    expect([for (final (_, letter) in sheets) letter], [null]);
    final b = sheets.single.$1.nameBox!;
    expect(ink(pages(await sheetsPdf(sheets)).single, b.x + b.w - 40, b.y + 1, 40, b.h - 2), lessThan(.5));
  });

  test('half of one set over half of another is refused', () async {
    final (quiz, _) = await quizWith(4);
    final all = await allTemplates(db), sheets = await sheetsOf(db, quiz);
    final printed = pages(await sheetsPdf(sheets));
    for (var a = 0; a < 4; a++) {
      for (var b = 0; b < 4; b++) {
        if (a == b) continue;
        final w = printed[a].cols, h = printed[a].rows, cut = h ~/ 2;
        final mix = cv.vconcat(printed[a].region(cv.Rect(0, 0, w, cut)), printed[b].region(cv.Rect(0, cut, w, h - cut)));
        expect(() => engine.scanSync(photo(mix, sheets[a].$1), all), throwsA(isA<ScanFailure>()), reason: '$a over $b');
      }
    }
  });

  test('key sheets: two sets to a page when the quiz prints 2 per page, and none is left out', () async {
    final (quiz, sets) = await quizWith(3, perPage: 2);
    final all = await allTemplates(db), sheets = await sheetsOf(db, quiz);
    final printed = pages(await sheetsPdf(sheets, keySheet: true));
    expect(printed, hasLength(2));
    final read = <int>[];
    for (final page in printed) {
      final h = page.rows ~/ 2;
      for (final y in [0, h]) {
        final out = engine.scanSync(photo(page.region(cv.Rect(0, y, page.cols, h - 2)).clone(), sheets.first.$1, 'DCBA'), all);
        expect(out.keySheet, isTrue);
        expect([for (var n = 1; n <= 4; n++) out.responses['q$n']], ['D', 'C', 'B', 'A']);
        read.add(out.templateId);
      }
    }
    expect(read, [quiz.id, sets[0].id, sets[1].id, quiz.id]);
    expect(pages(await sheetsPdf(sheets)).length, 3, reason: 'answer sheets: each page is one set, ready to cut and hand out');
  });
}
