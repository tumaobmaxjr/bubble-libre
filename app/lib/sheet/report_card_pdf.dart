/// The printable report card: one student's scores, their average and the pass mark. Never a class
/// average. School, adviser, school year and remarks are left blank to write on by hand.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../widgets/charts.dart' show shownPercent;

const _ink = PdfColor.fromInt(0xFF1B1E21);
const _muted = PdfColor.fromInt(0xFF5A5F65);
const _rule = PdfColor.fromInt(0xFFC9CCD0);
const _red = PdfColor.fromInt(0xFFB3261E);
const _longMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

Future<Uint8List> reportCardPdf(StudentReport r, {required String paper, DateTime? issued}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
  final day = issued ?? DateTime.now();
  final doc = pw.Document(title: '${r.student.name} report card');

  pw.TextStyle style(double size, [PdfColor color = _ink]) => pw.TextStyle(font: font, fontSize: size, color: color);
  pw.Widget text(String s, {double size = 12, PdfColor color = _ink, pw.TextAlign? align}) =>
      pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 6), child: pw.Text(s, style: style(size, color), textAlign: align));
  pw.Widget writeOn({double? width}) => pw.Container(
      width: width, height: 16, decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: .75))));
  pw.TableRow row(List<pw.Widget> cells, {PdfColor line = _rule, double width = .5, bool top = false}) => pw.TableRow(
        decoration: pw.BoxDecoration(
            border: pw.Border(
                bottom: pw.BorderSide(color: line, width: width),
                top: top ? const pw.BorderSide(color: _ink, width: 1.5) : pw.BorderSide.none)),
        children: cells,
      );
  String shortDate(DateTime? d) => d == null ? '' : '${months[d.month - 1]} ${d.day}, ${d.year}';

  final average = r.average, latest = r.latest;
  final marks = r.passPercents;
  doc.addPage(pw.MultiPage(
    pageFormat: (paper == 'letter' ? PdfPageFormat.letter : PdfPageFormat.a4).copyWith(
        marginLeft: 54, marginRight: 54, marginTop: 54, marginBottom: 54),
    build: (_) => [
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 1.5))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            writeOn(width: 220),
            pw.Text('School name', style: style(9, _muted)),
            pw.SizedBox(height: 4),
            pw.Text('Report card', style: style(24)),
          ]),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('School year ', style: style(12, _muted)),
              writeOn(width: 70),
            ]),
            pw.SizedBox(height: 4),
            pw.Text('Issued ${_longMonths[day.month - 1]} ${day.day}, ${day.year}', style: style(12, _muted)),
          ]),
        ]),
      ),
      pw.SizedBox(height: 12),
      pw.Table(columnWidths: const {
        0: pw.FlexColumnWidth(24), 1: pw.FlexColumnWidth(30), 2: pw.FlexColumnWidth(16), 3: pw.FlexColumnWidth(30),
      }, children: [
        pw.TableRow(children: [text('Student', color: _muted), text(r.student.name), text('Student ID', color: _muted), text(r.student.studentId)]),
        pw.TableRow(children: [
          text('Grade and section', color: _muted),
          text(r.className),
          text('Adviser', color: _muted),
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6), child: writeOn()),
        ]),
      ]),
      pw.SizedBox(height: 16),
      pw.Table(columnWidths: const {
        0: pw.FlexColumnWidth(32), 1: pw.FlexColumnWidth(20), 2: pw.FlexColumnWidth(14), 3: pw.FlexColumnWidth(12), 4: pw.FlexColumnWidth(22),
      }, children: [
        row([
          text('Quiz'), text('Date'), text('Score', align: pw.TextAlign.right), text('Percent', align: pw.TextAlign.right), text('Result', align: pw.TextAlign.right),
        ], line: _ink, width: .75, top: true),
        for (final (i, q) in r.rows.indexed)
          row([
            text(q.quiz.name),
            text(shortDate(q.date)),
            text(q.right == null ? '—' : '${fmtNum(q.right!)} / ${fmtNum(q.total!)}', align: pw.TextAlign.right),
            text(q.percent == null ? '—' : '${shownPercent(q.percent!, q.quiz.passPercent)}%', align: pw.TextAlign.right),
            text(r.resultLabel(q),
                align: pw.TextAlign.right, color: q.result == ReportResult.below || q.result == ReportResult.missed ? _red : _ink),
          ], line: i == r.rows.length - 1 ? _ink : _rule, width: i == r.rows.length - 1 ? .75 : .5),
      ]),
      pw.SizedBox(height: 8),
      pw.Wrap(spacing: 20, runSpacing: 4, children: [
        pw.Text('Average of quizzes taken: ${average == null ? '—' : '${shownPercent(average, latest?.passPercent ?? 0)}%'}', style: style(12)),
        pw.Text('Quizzes taken: ${r.taken} of ${r.assigned}', style: style(12)),
        pw.Text(
            marks.length > 1
                ? 'Pass marks: ${marks.map((m) => '$m%').join(', ')}'
                : 'Pass mark: ${latest == null ? '—' : '${latest.passPercent}%'}',
            style: style(12)),
      ]),
      if (r.hasOpenRows)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Text('A quiz still to check, with no answer key or with a sheet not matched is left out of the average.', style: style(10, _muted)),
        ),
      pw.SizedBox(height: 18),
      pw.Text("Teacher's remarks", style: style(15)),
      pw.SizedBox(height: 6),
      pw.Container(
        height: 110,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _rule, width: .75), borderRadius: pw.BorderRadius.circular(3)),
      ),
      pw.SizedBox(height: 44),
      pw.Row(children: [
        for (final (i, who) in ["Adviser's signature", "Parent or guardian's signature"].indexed) ...[
          if (i > 0) pw.SizedBox(width: 36),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.only(top: 5),
              decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _ink, width: .75))),
              child: pw.Text(who, style: style(10.5, _muted)),
            ),
          ),
        ],
      ]),
    ],
  ));
  return doc.save();
}
