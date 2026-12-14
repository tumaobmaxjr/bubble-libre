import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/progress.dart';
import '../app_state.dart';
import '../data/class_dashboard.dart' show markable, markOf;
import '../data/db.dart' show lastFirst;
import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../sheet/report_card_pdf.dart';
import '../theme.dart';
import '../widgets/board_icons.dart';
import '../widgets/charts.dart';
import '../widgets/highlight.dart';
import '../widgets/mark_sheet.dart';
import '../widgets/status_pill.dart';
import '../widgets/type_score_sheet.dart' show typedReasons;
import '../widgets/tries_sheet.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'student_sheet_screen.dart';

/// One student's report card: only their own scores, never a class average.
class StudentReportScreen extends ConsumerStatefulWidget {
  const StudentReportScreen({super.key, required this.studentRowId});

  final int studentRowId;

  @override
  ConsumerState<StudentReportScreen> createState() => _StudentReportScreenState();
}

class _StudentReportScreenState extends ConsumerState<StudentReportScreen> {
  var _exporting = false; // a double tap must not open the print or share menu twice

  Future<void> _export(StudentReport r, String sendFailed, Future<void> Function(Uint8List pdf, String name) send) async {
    if (_exporting) return;
    _exporting = true;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final region = defaultPaper(View.of(context).platformDispatcher.locale);
    var failure = 'Could not make the PDF. Try again.';
    try {
      final paper = await ref.read(dbProvider).getPref('paper') ?? region;
      final school = await ref.read(dbProvider).getPref('backup_school') ?? '';
      final pdf = await withProgress(navigator, 'Making the report card…', () => reportCardPdf(r, paper: paper, school: school));
      failure = sendFailed;
      await send(pdf, '${lastFirst(r.student.name)} student summary'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-'));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    } finally {
      _exporting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) => studentReport(db, widget.studentRowId),
      builder: (context, StudentReport r) {
        final p = context.palette;
        return Scaffold(
          appBar: AppBar(),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Student summary', padding: EdgeInsets.fromLTRB(gutter, 6, gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text(lastFirst(r.student.name), style: pageTitle(p.ink)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text('ID ${r.student.studentId} · ${r.className}', style: sheetText(15, color: p.muted)),
                    ),
                    _strip(context, r),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 6),
                      child: Text('Quizzes', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
                    ),
                    RuledList(rows: [for (final q in r.rows) _row(context, r, q)]),
                    if (r.rows.any((q) => q.countsAsZero)) const InfoNote(missedZeroNote),
                    if (r.rows.any((q) => q.awaited)) const InfoNote('Not scanned becomes Missed, and counts as 0, once the quiz is Done.'),
                    if (r.rows.any((q) => q.result == ReportResult.toCheck)) _note(context, 'A quiz still to check is left out of the average.'),
                    if (r.rows.any((q) => q.result == ReportResult.noKey)) _note(context, 'A quiz with no answer key is left out of the average.'),
                    if (r.rows.any((q) => q.result == ReportResult.notMatched)) _note(context, 'A quiz with a sheet not matched yet is left out of the average.'),
                  ]),
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  Text('Exports include full student names and IDs. Share them only with school staff.',
                      style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
                  Row(spacing: 10, children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56)),
                        onPressed: () => _export(r, 'Could not open the share menu. Try again.', (pdf, name) => ref.read(sharePdfProvider)(pdf, '$name.pdf')),
                        child: const Text('Share PDF'),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _export(r, 'Could not open printing. Try again.', (pdf, name) => ref.read(printPdfProvider)(pdf, name)),
                        child: const Text('Print'),
                      ),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _note(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
        child: Text(text, style: sheetText(13, color: context.palette.muted).copyWith(height: 1.45)),
      );

  /// Average, quizzes taken and the latest quiz's pass mark.
  Widget _strip(BuildContext context, StudentReport r) {
    final p = context.palette;
    final big = sheetText(28, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.56);
    final average = r.average, latest = r.latest;
    final none = Text('—', semanticsLabel: 'None yet', style: big);
    Widget cell(String label, Widget value, EdgeInsets padding) => Expanded(
          child: MergeSemantics(
            child: Padding(
              padding: padding,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(label, style: sheetText(12, color: p.muted)),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
              ]),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 20, gutter, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          cell('Average', average == null ? none : AverageText(average, passPercent: r.averageMark, size: 28),
              const EdgeInsets.fromLTRB(0, 12, 10, 12)),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          cell('Quizzes taken', Text('${r.taken} of ${r.assigned}', style: big), const EdgeInsets.fromLTRB(10, 12, 10, 12)),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          cell('Pass mark', latest == null ? none : Text(r.passPercents.length > 1 ? 'Varies' : '${latest.passPercent}%', style: big),
              const EdgeInsets.fromLTRB(10, 12, 0, 12)),
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, StudentReport r, ReportRow q) {
    final p = context.palette;
    final d = q.shownDate; // the counted try's, with tries
    final tries = q.tries > 1 ? q.tries : 0;
    final detail = switch (q.result) {
      ReportResult.passed || ReportResult.below => '${fmtNum(q.right!)} of ${fmtNum(q.total!)} right',
      ReportResult.missed => 'no sheet scanned',
      ReportResult.toCheck => 'sheet needs a check',
      ReportResult.noKey => 'answer key not set',
      ReportResult.notMatched => 'a sheet here has an unclear ID',
      ReportResult.notScanned => q.notOnList ? 'not on the list yet' : 'not scanned',
      ReportResult.excused => 'excused',
      ReportResult.exempt => 'exempt',
    };
    final percent = q.percent, sheetId = q.sheetId;
    final below = q.result == ReportResult.below;
    final scored = q.result == ReportResult.passed || below;
    final marked = markOf(q.result) != null;
    final zero = q.countsAsZero;
    final label = r.resultLabel(q);
    final tint = zero ? p.missed : below ? p.red : p.ink;
    // a row with no sheet and no mark that is not Missed: a pill, as on Results
    final waiting = q.awaited || q.result == ReportResult.notScanned;
    final big = largeText(context);
    Widget dateLine(String text) => tries == 0
        ? Text(text, style: sheetText(13, color: p.muted))
        : Text.rich(TextSpan(style: sheetText(13, color: p.muted), children: [
            TextSpan(text: '$text · '),
            WidgetSpan(alignment: PlaceholderAlignment.middle, child: TriesMark(tries, size: 13)),
          ]));
    final result = Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.end, spacing: 2, children: [
          percent == null
              ? Text('—', semanticsLabel: 'No score', style: sheetText(20, weight: FontWeight.w800, color: p.muted))
              : Text.rich(
                  TextSpan(style: sheetText(20, weight: FontWeight.w800, color: tint), children: [
                    TextSpan(text: fmtNum(q.right!)),
                    TextSpan(text: '/${fmtNum(q.total!)}', style: sheetText(14, color: p.muted)),
                  ]),
                  semanticsLabel: '${fmtNum(q.right!)} of ${fmtNum(q.total!)}',
                ),
          marked
              ? StatusChip(markStatus(markOf(q.result)!))
              : waiting
              ? StatusChip(q.notOnList ? Status.notOnList : Status.notScanned)
              : q.result == ReportResult.toCheck || q.result == ReportResult.notMatched
              ? Highlight(child: Text(label, style: sheetText(12, weight: FontWeight.w800)))
              : Text((scored || zero) && percent != null ? '${shownPercent(percent, q.quiz.passPercent)}% · $label' : label,
                  style: sheetText(12, weight: FontWeight.w700, color: zero ? p.missed : below ? p.red : scored ? p.passed : p.muted)),
          if (q.typed) TypedTag(reason: typedReasons[q.typedReason]),
        ]),
        if (sheetId != null) BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2) else if (marked || q.result == ReportResult.missed || waiting) const SizedBox(width: 17),
      ]);
    return RuledRow(
      vertical: 13,
      subtitleGap: 2,
      title: Text(q.quiz.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
      // A scored row's detail is in its number ("16/20"), so its subtitle is the date alone.
      subtitle: big
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [dateLine(d == null ? detail : '${months[d.month - 1]} ${d.day}'), result])
          : (scored || marked || zero) && d == null && tries == 0
              ? null
              : dateLine(d == null ? detail : scored || marked || zero ? '${months[d.month - 1]} ${d.day}' : '${months[d.month - 1]} ${d.day} · $detail'),
      trailing: big ? null : result,
      tapHint: sheetId == null && markable(q) ? 'Mark excused or exempt' : null,
      // a row with no sheet is where a student is marked; one with a sheet opens it
      onTap: sheetId == null
          ? markable(q) ? () => showMarkSheet(context, ref.read(dbProvider), quiz: q.quiz, student: r.student, mark: markOf(q.result), summary: false) : null
          : q.tries > 1
              ? () => showTriesSheet(context, quizId: q.quiz.id, studentRowId: r.student.id) // each try opens its own sheet from there
              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: q.sheetQuizId ?? q.quiz.id, sheetId: sheetId))),
    );
  }
}
