/// The printable report card: one student's scores, their average and the pass mark. Never a class
/// average. Adviser and remarks are left blank to write on by hand; school is blank unless Settings has one.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/db.dart' show lastFirst;
import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../widgets/charts.dart' show shownPercent;
import '../widgets/type_score_sheet.dart' show typedReasons;

const _ink = PdfColor.fromInt(0xFF1B1E21);

Future<Uint8List> reportCardPdf(StudentReport r, {required String paper, DateTime? issued, String school = ''}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
  final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf'));
  final day = issued ?? DateTime.now();
  final doc = pw.Document(title: '${lastFirst(r.student.name)} student summary');

  // Board sizes are CSS px at 0.75 pt each: 15 px body = 11.25 pt, 14 px = 10.5 pt.
  pw.TextStyle style(double size, {bool bold = false}) => pw.TextStyle(font: bold ? boldFont : font, fontSize: size, color: _ink);
  pw.Widget text(String s, {bool bold = false, pw.TextAlign? align, double pad = 4.5}) =>
      pw.Padding(padding: pw.EdgeInsets.symmetric(vertical: pad), child: pw.Text(s, style: style(11.25, bold: bold), textAlign: align));
  pw.Widget writeOn({double? width}) => pw.Container(
      width: width, height: 16, decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: .75))));
  pw.Widget heading(String s) => pw.Padding(padding: const pw.EdgeInsets.only(top: 15, bottom: 4.5), child: pw.Text(s, style: style(12.75, bold: true)));
  pw.TableRow row(List<pw.Widget> cells, {bool last = false, bool head = false}) => pw.TableRow(
        decoration: pw.BoxDecoration(
            border: pw.Border(
                bottom: pw.BorderSide(color: _ink, width: .75, style: head || last ? pw.BorderStyle.solid : pw.BorderStyle.dotted),
                top: head ? const pw.BorderSide(color: _ink, width: .75) : pw.BorderSide.none)),
        children: cells,
      );
  pw.Widget stat(String label, String value) => pw.RichText(
      text: pw.TextSpan(style: style(11.25), children: [pw.TextSpan(text: '$label: '), pw.TextSpan(text: value, style: style(11.25, bold: true))]));
  String shortDate(DateTime? d) => d == null ? '' : '${months[d.month - 1]} ${d.day}, ${d.year}';
  final startYear = day.month >= 6 ? day.year : day.year - 1; // the school year starts in June

  final average = r.average, latest = r.latest;
  final marks = r.passPercents;
  doc.addPage(pw.MultiPage(
    pageFormat: (paper == 'letter' ? PdfPageFormat.letter : PdfPageFormat.a4).copyWith(
        marginLeft: 54, marginRight: 54, marginTop: 48, marginBottom: 16.5),
    footer: (_) => pw.SizedBox(
        height: 31.5, child: pw.Align(alignment: pw.Alignment.bottomCenter, child: pw.Text('Generated with BubbleLibre', style: style(8.25)))),
    build: (_) => [
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: .75))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('Student summary', style: style(16.5, bold: true)),
              pw.SizedBox(width: 10.5),
              pw.Expanded(child: school.trim().isEmpty ? writeOn() : pw.Text(school.trim(), style: style(10.5))),
            ]),
          ),
          pw.SizedBox(width: 10.5),
          pw.Text('S.Y. $startYear–${startYear + 1} · Issued ${shortDate(day)}', style: style(10.5)),
        ]),
      ),
      pw.SizedBox(height: 7.5),
      pw.Table(columnWidths: const {
        0: pw.FlexColumnWidth(22), 1: pw.FlexColumnWidth(30), 2: pw.FlexColumnWidth(22), 3: pw.FlexColumnWidth(26),
      }, children: [
        pw.TableRow(children: [text('Student', pad: 3), text(lastFirst(r.student.name), bold: true, pad: 3), text('Student ID', pad: 3), text(r.student.studentId, bold: true, pad: 3)]),
        pw.TableRow(children: [
          text('Grade and section', pad: 3),
          text(r.className, bold: true, pad: 3),
          text('Adviser', pad: 3),
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: writeOn()),
        ]),
      ]),
      heading('Quizzes'),
      pw.Table(columnWidths: const {
        0: pw.FlexColumnWidth(32), 1: pw.FlexColumnWidth(20), 2: pw.FlexColumnWidth(14), 3: pw.FlexColumnWidth(12), 4: pw.FlexColumnWidth(22),
      }, children: [
        row([
          for (final (h, a) in [('Quiz', null), ('Date', null), ('Score', pw.TextAlign.right), ('Percent', pw.TextAlign.right), ('Result', pw.TextAlign.right)])
            text(h, bold: true, align: a, pad: 3.75),
        ], head: true),
        for (final (i, q) in r.rows.indexed)
          row([
            text(q.quiz.name),
            text(shortDate(q.date)),
            text(q.right == null ? '—' : '${fmtNum(q.right!)} / ${fmtNum(q.total!)}', align: pw.TextAlign.right),
            text(q.percent == null ? '—' : '${shownPercent(q.percent!, q.quiz.passPercent)}%', align: pw.TextAlign.right),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              text(r.resultLabel(q), align: pw.TextAlign.right, bold: q.result == ReportResult.below || q.countsAsZero),
              // the font has no pencil, so the word alone, and the reason small under it
              if (q.typed) pw.Text(['Typed', ?typedReasons[q.typedReason]].join(' · '), style: style(9.75), textAlign: pw.TextAlign.right),
            ]),
          ], last: i == r.rows.length - 1),
      ]),
      pw.SizedBox(height: 6),
      pw.Wrap(spacing: 21, runSpacing: 4, children: [
        stat('Average', average == null ? '—' : '${shownPercent(average, r.averageMark)}%'),
        stat('Quizzes taken', '${r.taken} of ${r.assigned}'),
        marks.length > 1
            ? stat('Pass marks', marks.map((m) => '$m%').join(', '))
            : stat('Pass mark', latest == null ? '—' : '${latest.passPercent}%'),
      ]),
      if (r.hasOpenRows)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Text('A quiz still to check, with no answer key or with a sheet not matched is left out of the average.', style: style(10)),
        ),
      if (r.rows.any((q) => q.countsAsZero)) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text('Missed counts as 0.', style: style(10))),
      heading("Teacher's remarks"),
      pw.Container(
        height: 110,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: .75, style: pw.BorderStyle.dotted)),
      ),
      pw.SizedBox(height: 30),
      pw.Row(children: [
        for (final (i, who) in ["Adviser's signature", "Parent or guardian's signature"].indexed) ...[
          if (i > 0) pw.SizedBox(width: 36),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.only(top: 4.5),
              decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _ink, width: .75))),
              child: pw.Text(who, style: style(10.5)),
            ),
          ),
        ],
      ]),
    ],
  ));
  return doc.save();
}
