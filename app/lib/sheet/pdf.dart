/// Render a template as a printable one-page PDF: the app's counterpart of
/// engine/bubblelibre/render.py, drawn as vectors. engine/tests/test_app_pdf.py scans it back with
/// the reference engine.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show Matrix4;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';

import 'layout.dart' show textMm, yTop;
import 'template.dart';
import 'text_widths.dart';

import '../data/dates.dart' show months;

const _fontAsset = 'assets/fonts/AtkinsonHyperlegibleNext.ttf';
const _boldAsset = 'assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf';
const _arucoAsset = 'assets/aruco_5x5_1000.json';

List<String>? _arucoBits;

/// What the sheet shows besides the template: the quiz date, its class and the teacher's instructions.
class SheetInfo {
  const SheetInfo({this.date, this.classes = const [], this.instructions = ''});
  final DateTime? date;

  /// Name and 0xRRGGBB colour of each class taking the quiz; one is printed, several leave a line to write on.
  final List<(String, int)> classes;
  final String instructions;
}

/// Left edge (mm) of the side panel right of the ID block. New ink stays at least 7 mm from any bubble centre
/// (the engine reads up to about 6 mm out), so the panel starts 8 mm past the last ID bubble.
double panelX(Template t) {
  final id = t.questions.where((q) => q.id == 'student_id');
  final last = id.isEmpty ? 0.0 : id.first.centers.expand((r) => r).map((c) => c.dx).reduce(math.max);
  return math.max(86.0, last + 8);
}

/// Whether [t] has questions beside the ID block (a half page, or a full page laid out beside it, spec
/// 2026-12-06-sheet-100): its panel then lives in the narrow band above them.
bool topBand(Template t) =>
    t.perPage > 1 || t.questions.any((q) => q.id != 'student_id' && q.centers.any((row) => row.any((c) => c.dy < yTop)));

/// Top (mm) of the side panel: a top-band sheet has the Name field's rule at 36 and room down to 51 only.
double panelTop(Template t) => topBand(t) ? 37.0 : 42.0;

/// Longest teacher's note (characters) for 2 per page: two lines at 2.0 mm cap or more fit 60 W at 12 digits, and no letter,
/// digit or plain punctuation but % is wider than W. Use [halfNoteFits] for the exact answer.
const halfNoteLimit = 60;

/// Bottom (mm) of the last panel drawn: a half page's must stay at or above 51, clear of the section title at y 55.
@visibleForTesting
double halfPanelBottomMm = 0;

/// Cap height (mm) the last half-page note was printed at.
@visibleForTesting
double halfNoteCapMm = 0;

/// Boxes (mm) of the ink added by the last [sheetPdf] call, so a test can check they keep clear of the bubbles.
@visibleForTesting
final newInkMm = <Rect>[];

/// The sheet for [t] as PDF bytes, page size = the template's (A4 or Letter). [keySheet]: the teacher's copy to shade
/// as the answer key. Its bubbles are where the answer sheet has them; only the top differs (spec 2026-12-18).
Future<Uint8List> sheetPdf(Template t, {SheetInfo info = const SheetInfo(), bool keySheet = false}) =>
    sheetsPdf([(t, null)], info: info, keySheet: keySheet);

/// The sheets of every set of a quiz, each with its letter (null for a quiz with one set). An answer sheet's page holds
/// one set; key sheets share a page, as one of each is enough.
Future<Uint8List> sheetsPdf(List<(Template, String?)> sets, {SheetInfo info = const SheetInfo(), bool keySheet = false}) async {
  final shape = sets.first.$1, perPage = shape.perPage; // the sets differ only in their number
  final pages = keySheet
      ? [for (var i = 0; i < sets.length; i += perPage) [for (var k = 0; k < perPage; k++) sets[(i + k) % sets.length]]]
      : [for (final s in sets) List.filled(perPage, s)];
  newInkMm.clear();
  // DICT_5X5_1000 inner bits per marker id, row by row, '1' = white (engine/tools/export_app_fixtures.py).
  final bits = _arucoBits ??= (jsonDecode(await rootBundle.loadString(_arucoAsset)) as List).cast<String>();
  final doc = PdfDocument();
  final font = PdfTtfFont(doc, await rootBundle.load(_fontAsset));
  final bold = PdfTtfFont(doc, await rootBundle.load(_boldAsset));
  // Template space is mm from the top-left of a cut sheet; PDF space is points from the bottom-left of the page.
  // A multi-up page (A4) holds perPage cut sheets, each moved by a PDF translation.
  final cols = perPage == 4 ? 2 : 1;
  final pageH = perPage > 1 ? 297.0 : shape.heightMm;
  double px(double xMm) => xMm * PdfPageFormat.mm;
  double py(double yMm) => (pageH - yMm) * PdfPageFormat.mm;
  for (final page in pages) {
    final g = PdfPage(doc, pageFormat: perPage > 1 ? PdfPageFormat.a4 : PdfPageFormat(shape.widthMm * PdfPageFormat.mm, shape.heightMm * PdfPageFormat.mm)).getGraphics();
    final ink = <Rect>[], before = newInkMm.length;
    for (var copy = 0; copy < perPage; copy++) {
      final (sheet, letter) = page[copy];
      final nameLine = sheet.nameBox;
      final t = keySheet ? sheet.withoutStudentId : sheet;
      final ox = copy % cols * t.widthMm, oy = copy ~/ cols * t.heightMm;
      if (t.perPage > 1) {
        g.saveContext();
        g.setTransform(Matrix4.translationValues(px(ox), -px(oy), 0));
      }

      // Markers: a 7×7 cell square (black border cell around the 5×5 bits), as cv2.aruco draws it.
      g.setFillColor(PdfColors.black);
      final ids = t.markerIds();
      for (final MapEntry(key: corner, value: sq) in t.markerSquaresMm().entries) {
        final x0 = sq[0].dx, y0 = sq[0].dy, cell = t.markerSizeMm / 7;
        g.drawRect(px(x0), py(y0 + t.markerSizeMm), px(t.markerSizeMm), px(t.markerSizeMm));
        g.fillPath();
        g.setFillColor(PdfColors.white);
        final b = bits[ids[corner]!];
        for (var r = 0; r < 5; r++) {
          // one rectangle per run of white cells, so no seams show between neighbouring cells
          var c = 0;
          while (c < 5) {
            if (b[r * 5 + c] != '1') {
              c++;
              continue;
            }
            final start = c;
            while (c < 5 && b[r * 5 + c] == '1') {
              c++;
            }
            g.drawRect(px(x0 + (start + 1) * cell), py(y0 + (r + 2) * cell), px((c - start) * cell), px(cell));
          }
        }
        g.fillPath();
        g.setFillColor(PdfColors.black);
      }

      g.setStrokeColor(PdfColors.black);
      g.setLineWidth(px(0.25));
      final r = px(t.bubbleDiameterMm / 2);
      for (final q in t.questions) {
        for (final row in q.centers) {
          for (final c in row) {
            g.drawEllipse(px(c.dx), py(c.dy), r, r);
            g.strokePath(close: true);
          }
        }
      }
      for (final b in t.boxes) {
        g.drawRect(px(b.x), py(b.y + b.h), px(b.w), px(b.h));
        g.strokePath();
      }

      final texts = [...t.texts];
      final nb = t.nameBox;
      if (nb != null) {
        g.drawLine(px(nb.x), py(nb.y + nb.h), px(nb.x + nb.w), py(nb.y + nb.h));
        g.strokePath();
      }

      // Sizes are cap heights in mm, like render.py; y is the vertical centre of the text.
      final capPerPt = font.stringMetrics('H').height;
      const grey = PdfColor.fromInt(0xFF5A5F65);
      for (final txt in texts) {
        if (txt.text == t.name && txt.align == 'center' && txt.size == 4.5) continue; // the title, drawn in the header below
        var size = textSizePt(font, txt);
        var w = font.stringMetrics(txt.text).advanceWidth * size;
        final caption = txt.text == 'Student ID' && txt.align == 'left';
        if (caption) {
          size = 9; // the board's 12 px caps caption, letter-spaced
          w = _spacedWidth(bold, 'STUDENT ID', size);
          newInkMm.add(Rect.fromLTWH(txt.x, txt.y - 1.5, w / PdfPageFormat.mm, 3));
        }
        g.setFillColor(caption || txt.size == 2.6 ? grey : PdfColors.black); // column heads and digit labels are grey
        var x = px(txt.x);
        if (txt.align == 'right') {
          x -= w;
        } else if (txt.align == 'center') {
          x -= w / 2;
        }
        if (caption) {
          _spaced(g, bold, size, 'STUDENT ID', x, py(txt.y) - px(txt.size) / 2);
        } else {
          g.drawString(font, size, txt.text, x, py(txt.y) - px(txt.size) / 2);
        }
      }
      g.setFillColor(PdfColors.black);
      for (final r in sheetTicks(t, (n) => font.stringMetrics(n).advanceWidth * textSizePt(font, SheetText(0, 0, n, 2.8)) / PdfPageFormat.mm)) {
        g.drawRect(px(r.left), py(r.bottom), px(r.width), px(r.height));
        g.fillPath();
        newInkMm.add(r);
      }
      if (nb != null) {
        g.setFillColor(grey);
        _spaced(g, bold, 9, 'NAME', px(nb.x), py(nb.y + 3.4));
        g.setFillColor(PdfColors.black);
        newInkMm.add(Rect.fromLTWH(nb.x, nb.y, 11, 4));
      }
      if (letter != null) _setLabel(g, nameLine!, letter, bold, px, py);
      _header(g, t, info, font, bold, px, py, capPerPt, keySheet: keySheet);
      if (keySheet) {
        _keyTop(g, nameLine!, font, bold, px, py);
      } else {
        _panel(g, t, info, font, bold, px, py);
      }

      // small footer so a printed sheet can be traced back to its template
      g.setFillColor(const PdfColor(90 / 255, 90 / 255, 90 / 255));
      g.drawString(font, px(2.0) / capPerPt, 'BubbleLibre template ${t.id}', px(t.widthMm / 2 - 20),
          py(t.heightMm - t.markerMarginMm - 2));
      if (t.perPage > 1) g.restoreContext();
      if (copy == 0) {
        ink.addAll(newInkMm.skip(before));
      } else {
        newInkMm.length = before + ink.length; // the copies are identical: record the first, moved, below
      }
    }
    if (perPage > 1) {
      _cutLines(g, shape, font, px, py);
      for (var copy = 1; copy < perPage; copy++) {
        newInkMm.addAll(ink.map((r) => r.shift(Offset(copy % cols * shape.widthMm, copy ~/ cols * shape.heightMm))));
      }
    }
  }
  return doc.save();
}

/// AS11: a short bar left of every question number (mm). The longest bar of 2 mm or 1.2 mm that keeps every bar 7 mm
/// from every bubble centre, the same on every row; if none does, none, so a sheet never looks half done.
List<Rect> sheetTicks(Template t, double Function(String number) widthMm) {
  final rows = [
    for (final txt in t.texts)
      if (txt.size == 2.8 && txt.align == 'right' && t.questions.any((q) => q.answerType != 'code' && q.label == txt.text && (q.centers.first.first.dy - txt.y).abs() < .01))
        (txt.x - widthMm(txt.text) - 1, txt.y)
  ];
  final centers = t.allCenters().toList();
  bool clear(Rect r) => centers.every((c) {
        final dx = math.max(math.max(r.left - c.dx, c.dx - r.right), 0), dy = math.max(math.max(r.top - c.dy, c.dy - r.bottom), 0);
        return math.sqrt(dx * dx + dy * dy) >= 7;
      });
  for (final len in [2.0, 1.2]) {
    final ticks = [for (final (right, y) in rows) Rect.fromLTWH(right - len, y - .4, len, .8)];
    if (ticks.every(clear)) return ticks;
  }
  return [];
}

/// The half page's note as (font size in pt, at most two lines), or null when it cannot fit two lines at 2.0 mm cap.
/// It shrinks from 2.2 mm cap to the floor; at the floor, a note word-wrapping cannot fit in two lines breaks at characters.
(double, List<String>)? _halfNote(PdfFont f, String note, double room) {
  final capPerPt = f.stringMetrics('H').height;
  final big = 2.2 * PdfPageFormat.mm / capPerPt, floor = 2.0 * PdfPageFormat.mm / capPerPt;
  var size = big;
  var lines = _wrapWords(f, note, size, room);
  while (lines.length > 2 && size > floor + 1e-9) {
    size = math.max(floor, size - .25);
    lines = _wrapWords(f, note, size, room);
  }
  if (lines.length > 2) lines = _wrapChars(f, note, size, room);
  return lines.length > 2 ? null : (size, lines);
}

/// Whether [instructions] prints on [t]'s half page at 2.0 mm cap or more. The New quiz counter asks this (and stops at
/// [halfNoteLimit]); a note that does not fit is refused in the form, never at print time. Wide glyphs such as % or ‰
/// are wider than W, so a few notes of [halfNoteLimit] characters do not fit.
Future<bool> halfNoteFits(Template t, String instructions) async {
  final font = PdfTtfFont(PdfDocument(), await rootBundle.load(_fontAsset));
  final note = _printable(font, instructions).replaceAll(RegExp(r'\s+'), ' ').trim();
  return note.isEmpty || _halfNote(font, note, (t.widthMm - 20 - panelX(t) - 2.65) * PdfPageFormat.mm) != null;
}

/// [note] word-wrapped to [room] points; a word wider than a line breaks where it fits.
List<String> _wrapWords(PdfFont f, String note, double size, double room) {
  final lines = <String>[];
  var line = '';
  for (var word in note.split(' ')) {
    while (_width(f, word, size) > room) {
      var n = word.length - 1;
      while (n > 1 && _width(f, word.substring(0, n), size) > room) {
        n--;
      }
      if (line.isNotEmpty) lines.add(line);
      lines.add(word.substring(0, n));
      line = '';
      word = word.substring(n);
    }
    final next = line.isEmpty ? word : '$line $word';
    if (line.isNotEmpty && _width(f, next, size) > room) {
      lines.add(line);
      line = word;
    } else {
      line = next;
    }
  }
  return [...lines, line];
}

/// [note] filled line by line, breaking at any character: the fewest lines the note can take.
List<String> _wrapChars(PdfFont f, String note, double size, double room) {
  final lines = <String>[];
  var line = '';
  for (final ch in note.split('')) {
    if (line.isNotEmpty && _width(f, line + ch, size) > room) {
      lines.add(line.trimRight());
      line = ch == ' ' ? '' : ch;
    } else {
      line += ch;
    }
  }
  return [...lines, line];
}

/// [s] without the characters the font has no glyph for, which would print as other letters.
String _printable(PdfFont f, String s) => String.fromCharCodes(s.runes.where(f.isRuneSupported));

/// Caps captions have 0.08 em between letters; the pdf package has no character spacing, so each letter is placed.
double _spacedWidth(PdfFont f, String s, double size) => _width(f, s, size) + size * .08 * s.length;

void _spaced(PdfGraphics g, PdfFont f, double size, String s, double x, double y) {
  for (final ch in s.split('')) {
    g.drawString(f, size, ch, x, y);
    x += _width(f, ch, size) + size * .08;
  }
}

/// The line under the mark: "20 items · A–D · Nov 4, 2026". A–D shows only if every question has the same choices.
String sheetMeta(Template t, SheetInfo info) {
  final qs = t.questions.where((q) => q.answerType != 'code').toList();
  final sets = {for (final q in qs) q.colLabels.join(',')};
  final cols = qs.isEmpty ? <String>[] : qs.first.colLabels;
  final d = info.date;
  return [
    '${qs.length} ${qs.length == 1 ? 'item' : 'items'}',
    if (sets.length == 1 && cols.length > 1) '${cols.first}–${cols.last}',
    if (d != null) '${months[d.month - 1]} ${d.day}, ${d.year}',
  ].join(' · ');
}

double _width(PdfFont f, String s, double size) => f.stringMetrics(s).advanceWidth * size;

/// [s] cut with "…" so that it is at most [room] points wide.
String _fit(PdfFont f, String s, double size, double room) {
  if (_width(f, s, size) <= room) return s;
  var n = s.length;
  while (n > 1 && _width(f, '${s.substring(0, n)}…', size) > room) {
    n--;
  }
  return '${s.substring(0, n)}…';
}

/// The board's header (AS2 to AS5, AS7): mark and meta line, quiz name, class, and the rule under them.
void _header(PdfGraphics g, Template t, SheetInfo info, PdfFont font, PdfFont bold, double Function(double) px, double Function(double) py,
    double capPerPt, {bool keySheet = false}) {
  const grey = PdfColor.fromInt(0xFF5A5F65);
  final right = t.widthMm - 22;
  double baseline(double centre, double size) => py(centre) - size * capPerPt / 2;

  // the mark, small geometry (4.2 mm is under 32 px): graphite tile, a yellow and a paper bubble, two paper rings
  const x0 = 22.0, y0 = 8.9, tile = 4.2, k = tile / 44;
  double mx(double u) => px(x0 + u * k);
  double my(double v) => py(y0 + v * k);
  g.setFillColor(const PdfColor.fromInt(0xFF1B1E21));
  g.drawRRect(mx(0), my(44), px(tile), px(tile), px(11 * k), px(11 * k));
  g.fillPath();
  g.setFillColor(const PdfColor.fromInt(0xFFFFE14D));
  g.drawEllipse(mx(14), my(15), px(4.9 * k), px(4.9 * k));
  g.fillPath();
  g.setFillColor(const PdfColor.fromInt(0xFFFBFBF8));
  g.drawEllipse(mx(30), my(30), px(4.9 * k), px(4.9 * k));
  g.fillPath();
  g.setStrokeColor(const PdfColor.fromInt(0xFFFBFBF8));
  g.setLineWidth(px(3 * k));
  for (final (cx, cy) in [(30.0, 15.0), (14.0, 30.0)]) {
    g.drawEllipse(mx(cx), my(cy), px(4.8 * k - 1.5 * k), px(4.8 * k - 1.5 * k));
    g.strokePath();
  }
  newInkMm.add(Rect.fromLTWH(x0, y0, tile, tile));

  final meta = sheetMeta(t, info);
  g.setFillColor(grey);
  g.drawString(font, 9, meta, px(x0 + tile + 1.6), baseline(y0 + tile / 2, 9));
  newInkMm.add(Rect.fromLTWH(x0, y0, tile + 1.6 + _width(font, meta, 9) / PdfPageFormat.mm, tile));

  // class at the right, quiz name left of it, both on the line y = 17
  var classLeft = right;
  g.setFillColor(PdfColors.black);
  final name = _printable(bold, t.name);
  final nameW = _width(bold, name, 16.5) / PdfPageFormat.mm;
  if (info.classes.isNotEmpty) {
    final one = info.classes.length == 1;
    // one key serves every class: a key sheet says how many, where a student writes theirs
    final cls = one ? _printable(bold, info.classes.first.$1) : keySheet ? 'All ${info.classes.length} classes' : 'Class';
    var label = _fit(bold, cls, 9.75, px(62));
    // a long name takes the room first: the class gets 40 mm, not 62, so the name stays readable
    if (22 + nameW + 4 + _width(bold, label, 9.75) / PdfPageFormat.mm + 4.45 > right) label = _fit(bold, cls, 9.75, px(40));
    final w = _width(bold, label, 9.75) / PdfPageFormat.mm;
    final lineW = one || keySheet ? 0.0 : 32.0;
    final swatch = one ? 2.6 + 1.85 : 0.0;
    classLeft = right - w - swatch - lineW - (lineW == 0 ? 0 : 1.5);
    g.drawString(bold, 9.75, label, px(right - w - lineW), baseline(17, 9.75));
    if (one) {
      final c = info.classes.first.$2;
      g.setFillColor(PdfColor.fromInt(0xFF000000 | c));
      g.drawRect(px(classLeft), py(17 + 1.3), px(2.6), px(2.6));
      g.fillPath();
    } else if (!keySheet) {
      g.setStrokeColor(PdfColors.black);
      g.setLineWidth(px(0.25));
      g.drawLine(px(right - lineW), py(18.4), px(right), py(18.4));
      g.strokePath();
    }
    newInkMm.add(Rect.fromLTRB(classLeft, 14.5, right, 19.5));
  }
  var size = 16.5;
  final room = px(classLeft - 4 - 22);
  if (_width(bold, name, size) > room) size *= room / _width(bold, name, size);
  g.setFillColor(PdfColors.black);
  g.drawString(bold, size, name, px(22), baseline(17, size));
  newInkMm.add(Rect.fromLTWH(22, 14.5, _width(bold, name, size) / PdfPageFormat.mm, 5));

  g.setStrokeColor(PdfColors.black);
  g.setLineWidth(px(0.4));
  g.drawLine(px(20), py(22), px(t.widthMm - 20), py(22));
  g.strokePath();
  newInkMm.add(Rect.fromLTRB(20, 21.8, t.widthMm - 20, 22.2));
}

/// "SET B" at the right end of the Name line [b], on answer sheets and key sheets alike.
void _setLabel(PdfGraphics g, Box b, String letter, PdfFont bold, double Function(double) px, double Function(double) py) {
  const size = 16.5;
  final text = 'SET $letter', w = _width(bold, text, size) / PdfPageFormat.mm, mid = b.y + b.h / 2;
  g.setFillColor(PdfColors.black);
  g.drawString(bold, size, text, px(b.x + b.w - w), py(mid) - size * bold.stringMetrics('H').height / 2);
  newInkMm.add(Rect.fromLTWH(b.x + b.w - w, mid - 2.5, w, 5));
}

/// A key sheet's top, on the Name line [b] and where the Student ID was. The solid square is how the engine knows it
/// (scan.py `key_square`): keep its place and size.
void _keyTop(PdfGraphics g, Box b, PdfFont font, PdfFont bold, double Function(double) px, double Function(double) py) {
  final mid = b.y + b.h / 2, capPerPt = font.stringMetrics('H').height;
  void line(PdfFont f, double size, String s, double x, double centre) {
    g.drawString(f, size, s, px(x), py(centre) - size * capPerPt / 2);
    newInkMm.add(Rect.fromLTWH(x, centre - 2, _width(f, s, size) / PdfPageFormat.mm, 4));
  }

  g.setFillColor(PdfColors.black);
  g.drawRect(px(b.x), py(mid + keySquareMm / 2), px(keySquareMm), px(keySquareMm));
  g.fillPath();
  newInkMm.add(Rect.fromLTWH(b.x, mid - keySquareMm / 2, keySquareMm, keySquareMm));
  line(bold, 16.5, 'KEY SHEET', b.x + keySquareMm + 2.5, mid);
  g.setStrokeColor(PdfColors.black);
  g.setLineWidth(px(.25));
  g.drawLine(px(b.x), py(b.y + b.h), px(b.x + b.w), py(b.y + b.h));
  g.strokePath();
  line(font, 9.75, 'For the teacher. Shade the right answers, then scan this in Answer key.', b.x, b.y + b.h + 4.5);
  g.setFillColor(const PdfColor.fromInt(0xFF5A5F65));
  line(font, 9.75, 'No name or ID needed. Keep it away from students.', b.x, b.y + b.h + 9.5);
  g.setFillColor(PdfColors.black);
}

/// The side panel right of the ID block (AS6, AS10): the teacher's note, then how to mark.
void _panel(PdfGraphics g, Template t, SheetInfo info, PdfFont font, PdfFont bold, double Function(double) px, double Function(double) py) {
  const grey = PdfColor.fromInt(0xFF5A5F65), green = PdfColor.fromInt(0xFF3E8E5E), red = PdfColor.fromInt(0xFFB3261E);
  final x0 = panelX(t), right = t.widthMm - 20;
  final half = topBand(t);
  var y = panelTop(t); // top of the panel; the questions start at 124
  double cap(double size) => size * font.stringMetrics('H').height / PdfPageFormat.mm;

  void label(String s, double x, double yTop) {
    g.setFillColor(grey);
    _spaced(g, bold, 9, s, px(x), py(yTop + cap(9)));
  }

  // icon strokes live on a 24-unit grid of [size] mm at (ox, oy)
  void strokes(double ox, double oy, double size, PdfColor c, double w, void Function(double Function(double), double Function(double)) draw) {
    g.setStrokeColor(c);
    g.setLineWidth(px(w * size / 24));
    g.setLineCap(PdfLineCap.round);
    g.setLineJoin(PdfLineJoin.round);
    draw((u) => px(ox + u * size / 24), (v) => py(oy + v * size / 24));
    g.strokePath();
  }

  void check(double ox, double oy, double size, PdfColor c, double w) => strokes(ox, oy, size, c, w, (X, Y) {
        g.moveTo(X(8), Y(12.5));
        g.lineTo(X(10.8), Y(15.3));
        g.lineTo(X(16.5), Y(9.5));
      });
  void cross(double ox, double oy, double size, PdfColor c, double w, {double a = 6, double b = 18}) => strokes(ox, oy, size, c, w, (X, Y) {
        g.moveTo(X(a), Y(a));
        g.lineTo(X(b), Y(b));
        g.moveTo(X(b), Y(a));
        g.lineTo(X(a), Y(b));
      });
  void badge(double ox, double oy, PdfColor c, bool ok) {
    const s = 3.7;
    strokes(ox, oy, s, c, 2.2, (X, Y) => g.drawEllipse(X(12), Y(12), px(9 * s / 24), px(9 * s / 24)));
    if (ok) {
      check(ox, oy, s, c, 2.2);
    } else {
      cross(ox, oy, s, c, 2.2, a: 9, b: 15);
    }
  }

  final note = _printable(font, info.instructions).replaceAll(RegExp(r'\s+'), ' ').trim(); // line breaks would push the legend onto the bubbles
  if (note.isNotEmpty && half) {
    // 14 mm hold two note lines and the legend's mark row. The note shrinks to fit two lines, never below
    // 2.0 mm cap; at the floor, a note that word-wrapping cannot fit in two lines breaks at characters instead.
    const inset = 2.65, pitch = 2.9;
    final room = px(right - x0 - inset);
    final fit = _halfNote(font, note, room);
    if (fit == null) throw StateError('The note is too long for 2 per page: ask halfNoteFits first');
    final (size, lines) = fit;
    halfNoteCapMm = cap(size);
    final h = lines.length * pitch;
    g.setFillColor(PdfColors.black);
    g.drawRect(px(x0), py(y + h), px(.53), px(h));
    g.fillPath();
    for (final (i, l) in lines.indexed) {
      g.drawString(font, size, l, px(x0 + inset), py(y + pitch * i + pitch / 2 + cap(size) / 2));
    }
    newInkMm.add(Rect.fromLTRB(x0, y, right, y + h));
    y += h + .2;
  } else if (note.isNotEmpty) {
    const inset = 2.65, textSize = 9.75, lineH = textSize * 1.4 / PdfPageFormat.mm;
    final room = px(right - x0 - inset);
    final lines = <String>[];
    for (final para in note.split('\n')) {
      var line = '';
      for (var word in para.split(' ')) {
        while (_width(font, word, textSize) > room) {
          var n = word.length - 1; // a word wider than the panel breaks where it fits
          while (n > 1 && _width(font, word.substring(0, n), textSize) > room) {
            n--;
          }
          if (line.isNotEmpty) lines.add(line);
          lines.add(word.substring(0, n));
          line = '';
          word = word.substring(n);
        }
        final next = line.isEmpty ? word : '$line $word';
        if (line.isNotEmpty && _width(font, next, textSize) > room) {
          lines.add(line);
          line = word;
        } else {
          line = next;
        }
      }
      lines.add(line);
    }
    final h = lines.length * lineH;
    g.setFillColor(PdfColors.black);
    g.drawRect(px(x0), py(y + h), px(.53), px(h));
    g.fillPath();
    for (final (i, l) in lines.indexed) {
      g.drawString(font, textSize, l, px(x0 + inset), py(y + i * lineH + lineH / 2 + cap(textSize) / 2));
    }
    newInkMm.add(Rect.fromLTRB(x0, y, right, y + h));
    y += h + 3.5;
  }

  // legend: MARK, five examples, then the words
  label('MARK', x0, y + .9);
  newInkMm.add(Rect.fromLTWH(x0, y, 9, 4));
  const d = 4.5, r = d / 2;
  var x = x0 + 12.2;
  final cy = y + 2.5;
  g.setLineWidth(px(.25));
  for (var i = 0; i < 5; i++) {
    final cx = x + r;
    g.setStrokeColor(PdfColors.black);
    g.setLineWidth(px(.25));
    g.setLineCap(PdfLineCap.butt);
    g.drawEllipse(px(cx), py(cy), px(r), px(r));
    g.strokePath(close: true);
    g.setFillColor(PdfColors.black);
    switch (i) {
      case 0:
        g.drawEllipse(px(cx), py(cy), px(r - .26), px(r - .26));
        g.fillPath();
      case 1:
        check(cx - r, cy - r, d, PdfColors.black, 2.6);
      case 2:
        cross(cx - r, cy - r, d, PdfColors.black, 2.6);
      case 3:
        g.saveContext();
        g.drawEllipse(px(cx), py(cy), px(r), px(r));
        g.clipPath();
        g.drawRect(px(cx - r), py(cy + r), px(d), px(d * .45));
        g.fillPath();
        g.restoreContext();
      case 4:
        g.drawEllipse(px(cx), py(cy), px(.65), px(.65));
        g.fillPath();
    }
    badge(x + d + .8, cy - 3.7 / 2, i == 0 ? green : red, i == 0);
    x += d + .8 + 3.7 + 3.2;
  }
  newInkMm.add(Rect.fromLTRB(x0 + 12.2, y, x - 3.2, y + (half ? 4.8 : 5)));
  final multi = t.questions.any((q) => q.readRule == 'multi');
  // no pen or pencil named: teachers use what they have (owner, 2026-12-09); the half page has no room for the words
  if (!half && !multi) {
    g.setFillColor(grey);
    g.drawString(font, 9, 'One per row', px(x0), py(y + 5 + 3.4 + cap(9) / 2));
    newInkMm.add(Rect.fromLTWH(x0, y + 5 + 3.4 - 1.6, 40, 3.2));
  }
  halfPanelBottomMm = y + (half ? 4.8 : 5);
  g.setFillColor(PdfColors.black);
}

/// Font size in points for [txt]: its cap height, shrunk when Atkinson's width would pass the width
/// the layout budgeted from the text width table, so no label runs into its neighbours.
double textSizePt(PdfFont font, SheetText txt) {
  final size = txt.size * PdfPageFormat.mm / font.stringMetrics('H').height;
  if (!textWidths.containsKey('${txt.size}')) return size; // sizes the layout does not budget
  final width = font.stringMetrics(txt.text).advanceWidth * size;
  final budget = textMm(txt.text, txt.size) * PdfPageFormat.mm;
  return width > budget ? size * budget / width : size;
}

/// Dashed cut lines between the copies, each with scissors and "Cut here" centred on it (drawn last, over a white gap).
void _cutLines(PdfGraphics g, Template t, PdfFont font, double Function(double) px, double Function(double) py) {
  const grey = PdfColor.fromInt(0xFF5A5F65);
  final cols = t.perPage == 4 ? 2 : 1;
  final cuts = [for (var k = 1; k < 2; k++) k * t.heightMm];
  g.setStrokeColor(grey);
  g.setLineWidth(px(0.4));
  g.setLineDashPattern([px(3), px(2)]);
  for (final y in cuts) {
    g.drawLine(px(0), py(y), px(210), py(y));
    g.strokePath();
  }
  if (cols == 2) {
    g.drawLine(px(t.widthMm), py(0), px(t.widthMm), py(2 * t.heightMm));
    g.strokePath();
  }
  g.setLineDashPattern();
  for (final y in cuts) {
    g.setFillColor(PdfColors.white);
    g.drawRect(px(105 - 13), py(y + 2.2), px(26), px(4.4));
    g.fillPath();
    g.setFillColor(grey);
    final capPerPt = font.stringMetrics('H').height;
    const size = 2.2, icon = 4.3, gap = 1.0; // the scissors span cx-1.4 to cx+2.9
    final pt = size * PdfPageFormat.mm / capPerPt;
    final w = font.stringMetrics('Cut here').advanceWidth * pt / PdfPageFormat.mm;
    final left = 105 - (icon + gap + w) / 2; // scissors and text together are centred in the white gap
    g.drawString(font, pt, 'Cut here', px(left + icon + gap), py(y) - px(size) / 2);
    // scissors: two blades crossing, a ring at each handle
    g.setStrokeColor(grey);
    g.setLineWidth(px(0.3));
    final cx = left + 1.4, cy = y;
    g.drawLine(px(cx - 1.4), py(cy - 1.0), px(cx + 1.4), py(cy + 1.0));
    g.drawLine(px(cx - 1.4), py(cy + 1.0), px(cx + 1.4), py(cy - 1.0));
    g.strokePath();
    for (final dy in [-1.0, 1.0]) {
      g.drawEllipse(px(cx + 1.7), py(cy + dy), px(.6), px(.6));
      g.strokePath();
    }
  }
}
