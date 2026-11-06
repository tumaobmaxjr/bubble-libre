import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
