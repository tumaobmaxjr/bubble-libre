/// Render a template as a printable one-page PDF: the app's counterpart of
/// engine/bubblelibre/render.py, drawn as vectors. engine/tests/test_app_pdf.py scans it back with
/// the reference engine.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';

import 'layout.dart' show textMm;
import 'template.dart';
import 'text_widths.dart';

const _fontAsset = 'assets/fonts/AtkinsonHyperlegibleNext.ttf';
const _arucoAsset = 'assets/aruco_5x5_1000.json';

List<String>? _arucoBits;

/// The sheet for [t] as PDF bytes, page size = the template's (A4 or Letter).
Future<Uint8List> sheetPdf(Template t) async {
  // DICT_5X5_1000 inner bits per marker id, row by row, '1' = white (engine/tools/export_app_fixtures.py).
  final bits = _arucoBits ??= (jsonDecode(await rootBundle.loadString(_arucoAsset)) as List).cast<String>();
  final doc = PdfDocument();
  final font = PdfTtfFont(doc, await rootBundle.load(_fontAsset));
  final page = PdfPage(doc, pageFormat: PdfPageFormat(t.widthMm * PdfPageFormat.mm, t.heightMm * PdfPageFormat.mm));
  final g = page.getGraphics();

  // Template space is mm from the top-left; PDF space is points from the bottom-left.
  double px(double xMm) => xMm * PdfPageFormat.mm;
  double py(double yMm) => (t.heightMm - yMm) * PdfPageFormat.mm;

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
    texts.add(SheetText(nb.x, nb.y + nb.h - 2.5, 'Name:', 3.2));
  }

  // Sizes are cap heights in mm, like render.py; y is the vertical centre of the text.
  final capPerPt = font.stringMetrics('H').height;
  for (final txt in texts) {
    var size = textSizePt(font, txt);
    var w = font.stringMetrics(txt.text).advanceWidth * size;
    // The quiz name shares a row with the top markers: shrink it to fit between them, never wider.
    if (txt.text == t.name && txt.align == 'center') {
      final room = px(t.widthMm - 2 * (t.markerMarginMm + t.markerSizeMm + 2));
      if (w > room) {
        size *= room / w;
        w = room;
      }
    }
    var x = px(txt.x);
    if (txt.align == 'right') {
      x -= w;
    } else if (txt.align == 'center') {
      x -= w / 2;
    }
    g.drawString(font, size, txt.text, x, py(txt.y) - px(txt.size) / 2);
  }

  // small footer so a printed sheet can be traced back to its template
  g.setFillColor(const PdfColor(90 / 255, 90 / 255, 90 / 255));
  g.drawString(font, px(2.0) / capPerPt, 'BubbleLibre template ${t.id}', px(t.widthMm / 2 - 20),
      py(t.heightMm - t.markerMarginMm - 2));
  return doc.save();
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
