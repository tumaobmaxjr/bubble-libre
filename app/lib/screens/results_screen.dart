import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'check_screen.dart';
import 'student_report_screen.dart';
import 'student_sheet_screen.dart';

/// Results export one class at a time: opens the only class with sheets, or asks which of [classes].
Future<void> openResultsToExport(BuildContext context, int quizId, List<ClassProgress> classes) async {
  final nav = Navigator.of(context);
  final classListId = classes.length == 1
      ? classes.single.id
      : await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Export which class?'),
            children: [
              for (final c in classes)
                SimpleDialogOption(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  onPressed: () => Navigator.pop(context, c.id),
                  child: Text(c.name),
                ),
            ],
          ),
        );
  if (classListId != null) {
    nav.push(MaterialPageRoute(builder: (_) => ResultsScreen(quizId: quizId, classListId: classListId)));
  }
}

enum _View { byName, byScore, notScanned }

/// The class's gradebook for one quiz, and Export.
class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.quizId, required this.classListId});

  final int quizId;
  final int classListId;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  var _view = _View.byName;

  Future<void> _save(Quiz quiz, ClassList list, List<SheetView> sheets) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      await ref.read(shareCsvProvider)(resultsCsv(sheets, templateOf(quiz)), '$name.csv');
      messenger.showSnackBar(const SnackBar(content: Text('Saved as CSV')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save the CSV: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        return (
          quiz,
          await db.getClassList(widget.classListId),
          await sheetViews(db, quiz, classListId: widget.classListId),
          await db.studentsIn(widget.classListId),
        );
      },
      builder: (context, (Quiz, ClassList, List<SheetView>, List<Student>) data) {
        final (quiz, list, sheets, students) = data;
        final p = context.palette;
        final st = classStats(sheets, quiz.passPercent);
        final matched = sheets.where((s) => s.student != null).length;
        final withSheet = {for (final s in sheets) s.row.studentRowId};
        final missing = [for (final s in students) if (!withSheet.contains(s.id)) s]
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return Scaffold(
          appBar: AppBar(actions: [
            OutlinedButton(
              onPressed: sheets.isEmpty ? null : () => _save(quiz, list, sheets),
              child: const Text('Export'),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Results', padding: EdgeInsets.fromLTRB(18, 6, 18, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text(quiz.name, style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.3, height: 1.15)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text('${list.name} · $matched of ${students.length} sheets scanned', style: sheetText(15, color: p.muted)),
                    ),
                    if (sheets.isNotEmpty) _strip(context, quiz, st, sheets.where((s) => s.toCheck > 0).length),
                    if (st.counted > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                        child: ScoreBands(bands: st.resultBands, passPercent: quiz.passPercent),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
                      child: Wrap(spacing: 8, children: [
                        _chip('By name', _View.byName),
                        _chip('By score', _View.byScore),
                        _chip('Not scanned ${missing.length}', _View.notScanned),
                      ]),
                    ),
                    RuledList(
                      rows: switch (_view) {
                        _View.byName => [for (final s in byName(sheets)) _row(context, s, quiz.passPercent)],
                        _View.byScore => [for (final s in byScore(sheets)) _row(context, s, quiz.passPercent)],
                        _View.notScanned => [
                            for (final s in missing)
                              RuledRow(
                                title: _title(context, s.name),
                                subtitle: Text('ID ${s.studentId}'),
                                trailing: Icon(Icons.chevron_right, size: 17, color: p.muted),
                                onTap: () => _openReport(s.id),
                              ),
                          ],
                      },
                    ),
                  ]),
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                child: Text('Exports include full student names and IDs. Share them only with school staff.',
                    style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _chip(String label, _View view) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 15)),
      tapTargetSize: MaterialTapTargetSize.padded,
      textStyle: WidgetStatePropertyAll(sheetText(14, weight: FontWeight.w700)),
    );
    final selected = view == _view;
    return Semantics(
      selected: selected,
      child: selected
          ? FilledButton(style: style, onPressed: () {}, child: Text(label))
          : OutlinedButton(style: style, onPressed: () => setState(() => _view = view), child: Text(label)),
    );
  }

  /// Class average, passed out of the sheets with a final score, and sheets to check.
  Widget _strip(BuildContext context, Quiz quiz, ClassStats st, int toCheck) {
    final p = context.palette;
    final big = sheetText(28, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.5);
    final mps = st.mps;
    Widget cell(String label, Widget value, {EdgeInsets padding = const EdgeInsets.fromLTRB(10, 12, 10, 12)}) => MergeSemantics(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
              Text(label, style: sheetText(12, color: p.muted)),
              value,
            ]),
          ),
        );
    final none = Text('—', semanticsLabel: 'None yet', style: big);
    final check = cell(
      'To check',
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$toCheck', style: big),
        if (toCheck > 0) Icon(Icons.chevron_right, size: 18, color: p.muted),
      ]),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 20, 18, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: cell(
              'Class average',
              mps == null ? none : AverageText(mps, passPercent: quiz.passPercent, size: 28),
              padding: const EdgeInsets.fromLTRB(0, 12, 10, 12),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: cell(
              'Passed',
              mps == null
                  ? none
                  : Text.rich(
                      TextSpan(text: '${st.passed}', children: [
                        TextSpan(text: ' / ${st.counted}', style: sheetText(16, color: p.muted)),
                      ]),
                      style: big,
                    ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: toCheck == 0
                ? check
                : Tooltip(
                    message: 'Check',
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: widget.classListId))),
                        child: check,
                      ),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }

  void _openReport(int studentRowId) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => StudentReportScreen(studentRowId: studentRowId)));

  Widget _title(BuildContext context, String name) =>
      Text(name, style: sheetText(17, weight: FontWeight.w700, color: context.palette.ink));

  Widget _row(BuildContext context, SheetView s, int passPercent) {
    final p = context.palette;
    final score = s.score, percent = s.percent, student = s.student;
    final below = percent != null && percent < passPercent;
    // No key yet: no score, and nothing for the teacher to check on this sheet.
    final status = s.toCheck > 0 ? 'needs a check' : percent == null ? null : below ? 'below pass' : 'passed';
    final id = s.studentId.isEmpty ? 'No Student ID' : 'ID ${s.studentId}';
    return RuledRow(
      title: _title(context, s.name),
      subtitle: Text(status == null ? id : '$id · $status', style: below ? sheetText(13, weight: FontWeight.w700, color: p.red) : null),
      trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        if (s.toCheck > 0)
          Highlight(child: Text('${s.toCheck} to check', style: sheetText(12, weight: FontWeight.w800)))
        else if (score != null)
          Text(
            '${fmtNum(score)}/${fmtNum(s.grade!.maxScore)}',
            style: sheetText(17, weight: FontWeight.w800, color: below ? p.red : p.ink),
          ),
        Icon(Icons.chevron_right, size: 17, color: p.muted),
      ]),
      // An unknown student has no report yet: their sheet is where it gets matched.
      onTap: student != null
          ? () => _openReport(student.id)
          : () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: widget.quizId, sheetId: s.row.id))),
    );
  }
}
