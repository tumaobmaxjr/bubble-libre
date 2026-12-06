import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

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

  test('a note with many line breaks, or glyphs the font lacks, still keeps all ink 7 mm from the bubbles', () async {
    final t = Template.fromJson(layoutSheet({...spec50(), 'student_id_digits': 12}));
    await sheetPdf(t, info: SheetInfo(classes: [('Grade 8 🌱 ₱ 学', 0)], instructions: '${List.filled(40, 'line').join('\n')} ₱✓'));
    for (final Rect r in newInkMm) {
      for (final c in t.allCenters()) {
        final dx = [r.left - c.dx, c.dx - r.right, 0.0].reduce((a, b) => a > b ? a : b);
        final dy = [r.top - c.dy, c.dy - r.bottom, 0.0].reduce((a, b) => a > b ? a : b);
        expect(dx * dx + dy * dy, greaterThanOrEqualTo(49), reason: '$r is near the bubble at $c');
      }
    }
  });

  // --- two per A4 (format 2) ---
  Map<String, dynamic> halfSpec([int digits = 6]) => {
        'id': 11, 'name': 'Half', 'per_page': 2, 'student_id_digits': digits,
        'sections': [{'type': 'options', 'options': 4, 'count': 20}],
      };
  // wide text: capitals and m's, the widest the font has in running words
  String sample(int n) => 'Choose the BEST Answer. Show ALL your Solutions. WWW MMM '.padRight(n, 'M').substring(0, n);
  final halfInfo = SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8', 0x3E8E5E)], instructions: 'Choose the best answer.');

  test('format-1 sheet PDF is unchanged', () async {
    // saved after the caption came off the note on 2026-12-06: the layout and every bubble are as before; only the panel's ink moved
    final info = SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8 Malunggay', 0x3E8E5E)], instructions: 'Choose the best answer.');
    final bytes = await sheet(spec50(), info);
    // the trailer /ID is random per save; every other byte must match
    String masked(List<int> b) => latin1.decode(b).replaceAll(RegExp(r'/ID\[<[0-9a-f]+><[0-9a-f]+>\]'), '/ID[]');
    expect(masked(bytes), masked(File('test/sheet/golden/format1-50abcd.pdf').readAsBytesSync()));
  });

  test('half-page PDF is A4 with two identical copies and a dashed cut line at 148.5 mm', () async {
    final t = Template.fromJson(layoutSheet(halfSpec()));
    final bytes = await sheetPdf(t, info: halfInfo);
    File('build/test-half.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    expect(latin1.decode(bytes), matches(RegExp(r'/MediaBox\s*\[\s*0\s+0\s+595\.2\d*\s+841\.8\d*\s*\]')));
    // 254 dpi: 10 px per mm, so the cut is exactly at row 1485
    final dir = Directory.systemTemp.createTempSync('half');
    addTearDown(() => dir.deleteSync(recursive: true));
    await Process.run('pdftoppm', ['-r', '254', '-gray', '-singlefile', 'build/test-half.pdf', '${dir.path}/p']);
    final pgm = File('${dir.path}/p.pgm').readAsBytesSync();
    final head = latin1.decode(pgm.sublist(0, 20)).split('\n'); // P5 / w h / 255
    final (w, h) = (int.parse(head[1].split(' ')[0]), int.parse(head[1].split(' ')[1]));
    final px = pgm.sublist(pgm.length - w * h);
    expect((w, h), (2100, 2970));
    int at(int x, int y) => px[y * w + x];
    // the top copy, from 4 mm below the top (the cut line shares the seam) to 4 mm above the cut, equals the one
    // 148.5 mm lower; poppler snaps thin strokes to its pixel grid, so compare 10-px (1 mm) blocks, not pixels
    for (var y = 40; y < 1440; y += 10) {
      for (var x = 0; x < w; x += 10) {
        var d = 0;
        for (var j = 0; j < 10; j++) {
          for (var i = 0; i < 10; i++) {
            d += at(x + i, y + j) - at(x + i, y + j + 1485);
          }
        }
        if (d.abs() / 100 > 25) fail('copies differ in the 1 mm block at ($x, $y)');
      }
    }
    // the cut line: grey 0x5A..0x5F, dashed (some dark, some white along a row beside the label), under 0.4 mm thick
    final grey = [for (var x = 0; x < 600; x++) at(x, 1485)];
    expect(grey.any((v) => v >= 0x50 && v <= 0x70), isTrue);
    expect(grey.any((v) => v == 255), isTrue, reason: 'dashed: gaps between the dashes');
    expect(at(300, 1485 - 6) > 200 && at(300, 1485 + 6) > 200, isTrue, reason: 'a thin line, not a band');
    // no other ink in the left margin around the seam
    for (var y = 1445; y < 1525; y++) {
      if ((y - 1485).abs() < 8) continue; // the cut line itself
      for (var x = 0; x < 20; x++) {
        if (at(x, y) < 250) fail('ink in the left margin at ($x, $y)');
      }
    }
  });

  test('half-page header, panel and legend keep 7 mm from every bubble centre, in both copies', () async {
    for (final digits in [4, 12]) {
      final t = Template.fromJson(layoutSheet(halfSpec(digits)));
      await sheetPdf(t, info: SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8', 0x3E8E5E)], instructions: sample(halfNoteLimit)));
      expect(newInkMm, isNotEmpty);
      final centres = [for (final c in t.allCenters()) ...[c, c.translate(0, t.heightMm)]];
      for (final Rect r in newInkMm) {
        expect(r.right, lessThanOrEqualTo(t.widthMm - 20 + .01), reason: '$r');
        for (final c in centres) {
          final dx = [r.left - c.dx, c.dx - r.right, 0.0].reduce((a, b) => a > b ? a : b);
          final dy = [r.top - c.dy, c.dy - r.bottom, 0.0].reduce((a, b) => a > b ? a : b);
          expect(dx * dx + dy * dy, greaterThanOrEqualTo(49), reason: '$r is near the bubble at $c ($digits digits)');
        }
      }
      expect(newInkMm.where((r) => r.top >= t.heightMm).length, newInkMm.where((r) => r.bottom <= t.heightMm).length,
          reason: 'both copies are recorded');
    }
  });

  test('a note of halfNoteLimit characters never fails to print on a half page, in the worst cases at 12 digits', () async {
    // two note lines at 2.0 mm cap or more; the panel ends at 51, clear of "Choose one" at 55
    final t = Template.fromJson(layoutSheet(halfSpec(12)));
    final w16 = List.filled(3, 'W' * 16).join(' ');
    final cases = {
      'all W': 'W' * halfNoteLimit,
      'all caps with spaces': 'MAKE SURE TO WRITE YOUR NAME AND SECTION CLEARLY AND NEATLY'.padRight(halfNoteLimit, 'M').substring(0, halfNoteLimit),
      'three 16-W words': w16.padRight(halfNoteLimit, 'W').substring(0, halfNoteLimit),
      'W and space': 'W ' * (halfNoteLimit ~/ 2),
      'mixed': sample(halfNoteLimit),
      'a typical note': 'Shade the circle of the correct answer. Use pencil only.',
    };
    for (final MapEntry(key: name, value: text) in cases.entries) {
      expect(text.length, lessThanOrEqualTo(halfNoteLimit), reason: name);
      await sheetPdf(t, info: SheetInfo(instructions: text));
      expect(halfNoteCapMm, greaterThanOrEqualTo(2.0 - 1e-9), reason: name);
      expect(halfPanelBottomMm, lessThanOrEqualTo(51.0), reason: name);
    }
    expect(halfNoteLimit, 60);
  });

  test('halfNoteFits: 60 of every letter, digit and plain punctuation fits at 12 digits; % and wider glyphs may not', () async {
    final t = Template.fromJson(layoutSheet(halfSpec(12)));
    for (var c = 33; c < 127; c++) {
      final ch = String.fromCharCode(c);
      if (ch == '%') continue;
      expect(await halfNoteFits(t, ch * halfNoteLimit), isTrue, reason: ch);
      expect(await halfNoteFits(t, List.filled(halfNoteLimit ~/ 2, '$ch ').join()), isTrue, reason: '$ch with spaces');
    }
    expect(await halfNoteFits(t, '%' * halfNoteLimit), isFalse); // 7% wider than W: the form must refuse it, not print
    expect(await halfNoteFits(t, '‰' * 40), isFalse);
    expect(await halfNoteFits(t, ''), isTrue);
  });

  test('the panel on a half page ends by 51 mm with and without a note', () async {
    for (final digits in [4, 12]) {
      final t = Template.fromJson(layoutSheet(halfSpec(digits)));
      for (final text in ['', 'Choose the best answer.']) {
        await sheetPdf(t, info: SheetInfo(instructions: text));
        expect(halfPanelBottomMm, lessThanOrEqualTo(51.0));
      }
    }
  });

  // --- 100 questions on one page: columns beside the ID block, the half page's band (sheet-100) ---
  Map<String, dynamic> spec100([int digits = 6]) => {
        'id': 12, 'name': 'Hundred', 'student_id_digits': digits,
        'sections': [{'type': 'options', 'options': 4, 'count': 100}],
      };

  test('a 100-item sheet\'s header, panel and legend keep 7 mm from every bubble centre', () async {
    for (final (digits, text) in [(6, 'x' * 60), (12, 'W' * 60), (6, sample(halfNoteLimit))]) {
      final t = Template.fromJson(layoutSheet(spec100(digits)));
      await sheetPdf(t, info: SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8', 0x3E8E5E)], instructions: text));
      expect(newInkMm, isNotEmpty);
      for (final Rect r in newInkMm) {
        expect(r.right, lessThanOrEqualTo(t.widthMm - 20 + .01), reason: '$r');
        for (final c in t.allCenters()) {
          final dx = [r.left - c.dx, c.dx - r.right, 0.0].reduce((a, b) => a > b ? a : b);
          final dy = [r.top - c.dy, c.dy - r.bottom, 0.0].reduce((a, b) => a > b ? a : b);
          expect(dx * dx + dy * dy, greaterThanOrEqualTo(49), reason: '$r is near the bubble at $c ($digits digits)');
        }
      }
    }
  });

  test('the panel on a beside sheet ends by 51 mm with and without a note', () async {
    for (final digits in [4, 12]) {
      final t = Template.fromJson(layoutSheet(spec100(digits)));
      for (final text in ['', 'Choose the best answer.', 'W' * 60]) {
        await sheetPdf(t, info: SheetInfo(instructions: text));
        expect(halfPanelBottomMm, lessThanOrEqualTo(51.0), reason: '$digits digits, "$text"');
      }
    }
  });

  test('a sheet that fits below the ID keeps the full-page panel', () async {
    final t = Template.fromJson(layoutSheet(spec50()));
    expect(topBand(t), isFalse);
    expect(panelTop(t), 42.0);
    expect(topBand(Template.fromJson(layoutSheet(spec100()))), isTrue);
    expect(panelTop(Template.fromJson(layoutSheet(spec100()))), 37.0);
  });

  test('100-item sheets are written to build/ for the engine to scan', () async {
    for (final (name, digits) in [('test-100', 6), ('test-100-12d', 12)]) {
      final t = Template.fromJson(layoutSheet(spec100(digits)));
      final bytes = await sheetPdf(t, info: SheetInfo(date: DateTime(2026, 11, 4), classes: [('Grade 8', 0x3E8E5E)], instructions: 'Choose the best answer.'));
      File('build/$name.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
  });

  // --- the note panel without its caption (ux-batch Task 15) ---
  /// The first copy's ink at the panel's top left corner: the note's panel, or the MARK caption when there is no note.
  Rect atPanelTop(Template t) => newInkMm.singleWhere((r) => r.left == panelX(t) && r.top == panelTop(t));

  test('a full-page panel is as tall as its note, and the MARK legend follows 3.5 mm below', () async {
    final t = Template.fromJson(layoutSheet(spec50()));
    await sheetPdf(t, info: const SheetInfo(instructions: note));
    final panel = atPanelTop(t);
    expect(panel.height, closeTo(2 * 9.75 * 1.4 / (72 / 25.4), .001)); // two lines, 9.63 mm
    final mark = newInkMm.singleWhere((r) => r.left == panelX(t) && r.top > panel.top && r.width == 9);
    expect(mark.top - panel.bottom, closeTo(3.5, .001));
  });

  test('a half-page panel is 2.9 mm a line, and ends at 44.9 or 47.8 mm', () async {
    final t = Template.fromJson(layoutSheet(halfSpec()));
    for (final (text, height, bottom) in [
      ('Use pencil.', 2.9, 44.9),
      ('W' * halfNoteLimit, 5.8, 47.8),
    ]) {
      await sheetPdf(t, info: SheetInfo(instructions: text));
      expect(atPanelTop(t).height, closeTo(height, .01), reason: text);
      expect(halfPanelBottomMm, closeTo(bottom, .01), reason: text);
    }
  });

  test('a blank note draws no panel, and the legend starts at the panel top', () async {
    for (final spec in [spec50(), halfSpec()]) {
      final t = Template.fromJson(layoutSheet(spec));
      await sheetPdf(t, info: const SheetInfo(instructions: ' \n '));
      expect(atPanelTop(t).size, const Size(9, 4)); // MARK
    }
  });

  test('a quiz named A still prints the A column header', () async {
    final bytes = await sheet({...spec50(), 'name': 'A'}, const SheetInfo());
    final file = File('build/test-name-a.pdf')..writeAsBytesSync(bytes);
    final text = (await Process.run('pdftotext', ['-layout', file.path, '-'])).stdout as String;
    expect(text, matches(RegExp(r'A\s+B\s+C\s+D')));
  });

  test('every question number gets a tick, and a tick keeps 7 mm from every bubble', () {
    final t = Template.fromJson(layoutSheet(spec50()));
    final ticks = sheetTicks(t, (n) => n.length * 1.6);
    expect(ticks, hasLength(50));
    for (final r in ticks) {
      for (final c in t.allCenters()) {
        final dx = [r.left - c.dx, c.dx - r.right, 0.0].reduce((a, b) => a > b ? a : b);
        final dy = [r.top - c.dy, c.dy - r.bottom, 0.0].reduce((a, b) => a > b ? a : b);
        expect(dx * dx + dy * dy, greaterThanOrEqualTo(49));
      }
    }
  });

  test('details on the sheet leave the layout, and so every bubble and marker, as it was', () {
    final plain = layoutSheet(spec50());
    final noted = layoutSheet({...spec50(), 'instructions': 'Show your work.'});
    expect(noted, plain);
    final t = Template.fromJson(plain);
    expect((t.question('student_id').centers.first.first.dx, t.question('student_id').centers.first.first.dy), (idX, idY));
    expect(t.markerSizeMm, 12);
    expect(t.bubbleDiameterMm, 4.5);
  });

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
