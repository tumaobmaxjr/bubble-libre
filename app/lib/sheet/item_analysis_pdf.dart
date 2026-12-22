/// The printable item analysis of one class on one quiz, or one set of it: every question in order, with its key, how many
/// got it right and the wrong answer most chose. No names.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _ink = PdfColor.fromInt(0xFF1B1E21);
const _muted = PdfColor.fromInt(0xFF5A5F65);
const _hair = PdfColor.fromInt(0xFFC9CCD0);

/// One question as it prints: "Q7", "C", "9 of 14", "64%", "A (5)".
typedef ItemLine = ({String question, String answer, String right, String percent, String wrong});

/// [facts] is the line under the title: the class, the day, how many sheets and their average.
Future<Uint8List> itemAnalysisPdf({required String quiz, required String facts, required String mostMissed, required List<ItemLine> lines, required String paper}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
  final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf'));
  pw.TextStyle style(double size, {bool bold = false, PdfColor color = _ink}) => pw.TextStyle(font: bold ? boldFont : font, fontSize: size, color: color);
  final doc = pw.Document(title: '$quiz item analysis');
  const widths = {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(2), 2: pw.FlexColumnWidth(2), 3: pw.FlexColumnWidth(1.2), 4: pw.FlexColumnWidth(3)};
  pw.Widget cell(String s, {bool bold = false, PdfColor color = _ink}) =>
      pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4), child: pw.Text(s, style: style(10.5, bold: bold, color: color)));
  doc.addPage(pw.MultiPage(
    pageFormat: (paper == 'letter' ? PdfPageFormat.letter : PdfPageFormat.a4).copyWith(marginLeft: 54, marginRight: 54, marginTop: 48, marginBottom: 36),
    footer: (c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Generated with BubbleLibre', style: style(8.25)),
        if (c.pagesCount > 1) pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: style(8.25)),
      ]),
    ),
    build: (_) => [
      pw.Text('Item analysis', style: style(16.5, bold: true)),
      pw.SizedBox(height: 3),
      pw.Text(quiz, maxLines: 2, style: style(12, bold: true)),
      pw.SizedBox(height: 3),
      pw.Text(facts, style: style(10.5)),
      if (mostMissed.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text('Most missed: $mostMissed', style: style(10.5, bold: true))),
      pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text('This page shows the answers. Share it only with school staff.', style: style(8.25))),
      pw.SizedBox(height: 12),
      pw.Table(
        columnWidths: widths,
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _hair, width: .75), bottom: pw.BorderSide(color: _hair, width: .75)),
        children: [
          pw.TableRow(
            repeat: true,
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: .75))),
            children: [for (final h in ['', 'Answer', 'Got it right', '', 'Most chosen wrong']) cell(h, color: _muted)],
          ),
          for (final l in lines) pw.TableRow(children: [cell(l.question, bold: true), cell(l.answer, bold: true), cell(l.right), cell(l.percent, bold: true), cell(l.wrong)]),
        ],
      ),
    ],
  ));
  return doc.save();
}
