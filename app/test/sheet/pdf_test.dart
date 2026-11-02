import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
