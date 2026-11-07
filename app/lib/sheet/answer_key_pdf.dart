/// The printable answer key, as the AnswerKeyPrint board draws it: title, quiz, class and date, the letter spread, then
/// each question with its answer in a filled circle, in two columns. A long quiz flows onto more pages. It shows
/// answers, so it carries the staff-only note.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/dates.dart';

const _ink = PdfColor.fromInt(0xFF1B1E21);
const _hair = PdfColor.fromInt(0xFFC9CCD0);

/// One question of the key: "1" and its answer as it reads on paper ("C", "A, C", "12.5").
typedef KeyLine = ({String number, String answer});

Future<Uint8List> answerKeyPdf({
  required String quiz,
  required String classes,
  required DateTime day,
  required String spread,
  required List<KeyLine> lines,
  required String paper,
}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
  final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf'));
  final format = (paper == 'letter' ? PdfPageFormat.letter : PdfPageFormat.a4).copyWith(marginLeft: 54, marginRight: 54, marginTop: 48, marginBottom: 16.5);
  final doc = pw.Document(title: '$quiz answer key');

  // Board px are 0.75 pt: 14 px = 10.5 pt, a 34 px row = 25.5 pt.
  pw.TextStyle style(double size, {bool bold = false}) => pw.TextStyle(font: bold ? boldFont : font, fontSize: size, color: _ink);
  const rowHeight = 25.5, headerBlock = 150.0; // the title (two lines at most), the class line, the letters and the note, with room to spare
  final perColumn = ((format.availableHeight - headerBlock) / rowHeight).floor();
  final perPage = perColumn * 2;
  final date = '${months[day.month - 1]} ${day.day}, ${day.year}';
  final shownClasses = classes.length > 200 ? '${classes.substring(0, 197)}…' : classes; // a page's header, not the class register
  final classLine = shownClasses.isEmpty ? date : '$shownClasses · $date';
  final longClasses = classLine.length > 36; // about 190 pt: more would crowd the title

  // One character is the board's 26 px circle; a longer answer ("A, C", "12.5") is a pill as wide as it needs.
  pw.Widget answer(String a) {
    final text = pw.Text(a, style: style(9.75, bold: true).copyWith(color: PdfColors.white));
    final decoration = pw.BoxDecoration(color: _ink, borderRadius: pw.BorderRadius.circular(9.75));
    return a.runes.length <= 1
        ? pw.Container(width: 19.5, height: 19.5, alignment: pw.Alignment.center, decoration: decoration, child: text)
        : pw.Container(height: 19.5, padding: const pw.EdgeInsets.symmetric(horizontal: 7), alignment: pw.Alignment.center, decoration: decoration, child: text);
  }
  pw.Widget column(List<KeyLine> part) => pw.Expanded(
        child: pw.Column(children: [
          for (final l in part)
            pw.Container(
              height: rowHeight,
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _hair, width: .75))),
              child: pw.Row(children: [
                pw.SizedBox(width: 27, child: pw.Text('Q${l.number}', style: style(10.5, bold: true))),
                pw.SizedBox(width: 7.5),
                pw.Align(alignment: pw.Alignment.centerLeft, child: answer(l.answer)),
              ]),
            ),
        ]),
      );

  final pages = [for (var i = 0; i < lines.length || i == 0; i += perPage) lines.skip(i).take(perPage).toList()];
  for (final (n, page) in pages.indexed) {
    final half = (page.length + 1) ~/ 2;
    doc.addPage(pw.Page(
      pageFormat: format,
      build: (_) => pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 6),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: .75))),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Expanded(
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                  pw.Text('Answer key', style: style(16.5, bold: true)),
                  pw.SizedBox(width: 10.5),
                  pw.Expanded(
                      child: pw.Text('$quiz · ${lines.length} ${lines.length == 1 ? 'question' : 'questions'}${pages.length > 1 ? ' · page ${n + 1} of ${pages.length}' : ''}',
                          maxLines: 2, style: style(10.5))),
                ]),
              ),
              // beside the title as the board draws it, while it is short enough not to cover it
              if (!longClasses) pw.Padding(padding: const pw.EdgeInsets.only(left: 10.5), child: pw.Text(classLine, style: style(10.5))),
            ]),
          ),
          if (longClasses) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(classLine, maxLines: 3, style: style(10.5))),
          if (spread != '—')
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 9),
              child: pw.RichText(
                  text: pw.TextSpan(style: style(10.5), children: [pw.TextSpan(text: 'Letters: '), pw.TextSpan(text: spread, style: style(10.5, bold: true))])),
            ),
          pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: pw.Text('This page shows the answers. Share it only with school staff.', style: style(8.25))),
          pw.SizedBox(height: 13.5),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            column(page.sublist(0, half)),
            pw.SizedBox(width: 30),
            column(page.sublist(half)),
          ]),
        ]),
        pw.Text('Generated with BubbleLibre', style: style(8.25)),
      ]),
    ));
  }
  return doc.save();
}
