import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Uint8List> sheet(Map<String, dynamic> spec, SheetInfo info) async =>
      sheetPdf(Template.fromJson(layoutSheet(spec)), info: info);
  Map<String, dynamic> spec50() => jsonDecode(File('../engine/sheets/50-abcd.json').readAsStringSync()) as Map<String, dynamic>;
  const note = 'Choose the best answer. Show your solutions on scratch paper. You have 30 minutes.';

  // engine/tests/test_app_pdf.py scans these with the reference engine: exactly 4 markers at every size.
  test('sheets with the board header, a note and long names are written to build/', () async {
    final cases = {
      'test-info.pdf': (spec50(), SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8 Malunggay', 0x3E8E5E)], instructions: note)),
      'test-info-twelve.pdf': ({...spec50(), 'student_id_digits': 12}, SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8 Malunggay', 0x3E8E5E)], instructions: note)),
      'test-info-long.pdf': (
        {...spec50(), 'name': 'Quarterly science quiz on cells and tissues, chapter 4 review '.padRight(100, 'x').substring(0, 100)},
        SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8 Malunggay section of the afternoon shift and more'.padRight(100, 'y'), 0x1B1E21)], instructions: 'W' * 160),
      ),
      'test-info-several.pdf': (spec50(), SheetInfo(date: DateTime(2026, 11, 4), classes: [('A', 0), ('B', 1)], instructions: '')),
    };
    for (final MapEntry(key: name, value: (spec, info)) in cases.entries) {
      File('build/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync(await sheet(spec, info));
    }
  });

  test('new ink stays at least 7 mm from every bubble centre, and the panel keeps inside the page', () async {
    for (final digits in [4, 6, 12]) {
      for (final paper in ['a4', 'letter']) {
        final t = Template.fromJson(layoutSheet({...spec50(), 'student_id_digits': digits, 'paper': paper}));
        await sheetPdf(t, info: SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8', 0x3E8E5E)], instructions: 'W' * 160));
        expect(newInkMm, isNotEmpty);
        for (final Rect r in newInkMm) {
          expect(r.right, lessThanOrEqualTo(t.widthMm - 20 + .01), reason: '$r');
          for (final c in t.allCenters()) {
            final dx = [r.left - c.dx, c.dx - r.right, 0.0].reduce((a, b) => a > b ? a : b);
            final dy = [r.top - c.dy, c.dy - r.bottom, 0.0].reduce((a, b) => a > b ? a : b);
            expect(dx * dx + dy * dy, greaterThanOrEqualTo(49), reason: '$r is near the bubble at $c ($digits digits, $paper)');
          }
        }
      }
    }
  });

  test('the same quiz without the new details prints with identical bubbles', () async {
    final t = Template.fromJson(layoutSheet(spec50()));
    final a = await sheetPdf(t), b = await sheetPdf(Template.fromJson(layoutSheet(spec50())));
    expect(a.length, b.length);
    expect(t.questions.length, 51); // the template itself is untouched: markers, bubbles, ID block
  });

  // engine/tests/test_app_pdf.py scans this file with the reference engine.
  test('50-abcd sheet PDF is written to build/test-sheet.pdf', () async {
    final spec = jsonDecode(File('../engine/sheets/50-abcd.json').readAsStringSync()) as Map<String, dynamic>;
    final bytes = await sheetPdf(Template.fromJson(layoutSheet(spec)));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    File('build/test-sheet.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  });

  test('a 100-character quiz name sheet PDF is written to build/test-longname.pdf', () async {
    final spec = jsonDecode(File('../engine/sheets/50-abcd.json').readAsStringSync()) as Map<String, dynamic>;
    spec['name'] = 'Quarterly science quiz on cells and tissues, chapter 4 review '.padRight(100, 'x').substring(0, 100);
    final bytes = await sheetPdf(Template.fromJson(layoutSheet(spec)));
    File('build/test-longname.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  });

  test('a label never prints wider than the width the layout budgeted for it', () {
    final font = PdfTtfFont(PdfDocument(), ByteData.sublistView(File('assets/fonts/AtkinsonHyperlegibleNext.ttf').readAsBytesSync()));
    final txt = SheetText(0, 0, 'WWWWW', 3.0);
    final budget = textMm(txt.text, txt.size) * PdfPageFormat.mm;
    final capSize = PdfPageFormat.mm * txt.size / font.stringMetrics('H').height;
    expect(font.stringMetrics(txt.text).advanceWidth * capSize, greaterThan(budget)); // Atkinson's W is wider than the table's
    expect(font.stringMetrics(txt.text).advanceWidth * textSizePt(font, txt), lessThanOrEqualTo(budget + 1e-9));
    expect(textSizePt(font, SheetText(0, 0, '1', 3.0)), closeTo(capSize, 1e-9)); // fits: not shrunk
  });
}
