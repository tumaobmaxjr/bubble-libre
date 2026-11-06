import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'check_screen.dart';
import 'student_report_screen.dart';
import 'student_sheet_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/status_pill.dart';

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
  var _reveal = false; // "Show scores" lasts this visit only

  Future<void> _save(Quiz quiz, ClassList list, List<SheetView> sheets) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      await ref.read(shareCsvProvider)(resultsCsv(sheets, templateOf(quiz)), '$name.csv');
      messenger.showSnackBar(const SnackBar(content: Text('Saved as CSV')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save the CSV. Try again.')));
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
        final scores = ref.watch(showScoresProvider) || _reveal;
        final st = classStats(sheets, quiz.passPercent);
        final matched = sheets.where((s) => s.onList).length;
        final withSheet = {for (final s in sheets) s.row.studentRowId};
        final missing = [for (final s in students) if (!withSheet.contains(s.id)) s];
        return Scaffold(
          appBar: AppBar(actions: [
            IconButton(
              tooltip: 'Export results',
              icon: BoardIcons.export(),
              onPressed: sheets.isEmpty ? null : () => _save(quiz, list, sheets),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Results', padding: EdgeInsets.fromLTRB(gutter, 6, gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text(quiz.name, style: pageTitle(p.ink)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                          ClassDot(list),
                          Flexible(child: Text(list.name, style: sheetText(15, weight: FontWeight.w700, color: p.ink))),
                        ]),
                        Semantics(
                          label: '$matched of ${students.length} sheets scanned',
                          excludeSemantics: true,
                          child: Text('$matched/${students.length}', style: sheetText(15, color: p.muted)),
                        ),
                      ]),
                    ),
                    if (sheets.isNotEmpty) _strip(context, quiz, st, sheets.where((s) => s.toCheck > 0).length),
                    if (st.counted > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
                        child: ScoreBands(bands: st.resultBands, passPercent: quiz.passPercent),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 4),
                      child: Wrap(spacing: 8, children: [
                        _chip('A–Z', _View.byName, say: 'By name'),
                        if (scores) _chip('Score', _View.byScore, say: 'By score'),
                        _chip('${missing.length} missing', _View.notScanned, say: 'Not scanned ${missing.length}'),
                        if (!scores)
                          OutlinedButton.icon(
                            style: const ButtonStyle(
                                minimumSize: WidgetStatePropertyAll(Size(0, 40)), tapTargetSize: MaterialTapTargetSize.padded),
                            icon: const Icon(Icons.visibility_outlined, size: 18),
                            label: const Text('Show scores'),
                            onPressed: () => setState(() => _reveal = true),
                          ),
                      ]),
                    ),
                    RuledList(
                      rows: switch (_view) {
                        _View.byName => [for (final s in byName(sheets)) _row(context, s, quiz.passPercent, scores)],
                        _View.byScore => [for (final s in byScore(sheets)) _row(context, s, quiz.passPercent, scores)],
                        _View.notScanned => [
                            for (final s in missing)
                              RuledRow(
                                title: _title(context, s.name),
                                subtitle: Text(s.studentId),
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
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                child: Row(spacing: 8, children: [
                  Icon(Icons.shield_outlined, size: 18, color: p.muted),
                  Expanded(
                    child: Text('Exports show names and IDs. Staff only.',
                        semanticsLabel: 'Exports include full student names and IDs. Share them only with school staff.',
                        style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _chip(String label, _View view, {required String say}) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 15)),
      tapTargetSize: MaterialTapTargetSize.padded,
      textStyle: WidgetStatePropertyAll(sheetText(14, weight: FontWeight.w700)),
    );
    final selected = view == _view;
    return Semantics(
      selected: selected,
      label: say,
      child: selected
          ? FilledButton(style: style, onPressed: () {}, child: ExcludeSemantics(child: Text(label)))
          : OutlinedButton(style: style, onPressed: () => setState(() => _view = view), child: ExcludeSemantics(child: Text(label))),
    );
  }

  /// Average, passed out of the sheets with a final score, and sheets to check.
  Widget _strip(BuildContext context, Quiz quiz, ClassStats st, int toCheck) {
    final p = context.palette;
    final big = sheetText(28, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.5);
    final mps = st.mps;
    Widget cell(String label, BoardIcon icon, Widget value, {EdgeInsets padding = const EdgeInsets.fromLTRB(10, 12, 10, 12)}) => MergeSemantics(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
              Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                icon(size: 14, color: p.muted),
                Flexible(child: Text(label, style: sheetText(12, color: p.muted))),
              ]),
              value,
            ]),
          ),
        );
    final say = '${plural(toCheck, 'sheet')} to check';
    final none = Text('—', semanticsLabel: 'None yet', style: big);
    final check = cell(
      'Check',
      BoardIcons.flag,
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$toCheck', style: big),
        if (toCheck > 0) BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 20, gutter, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: cell(
              'Average',
              BoardIcons.bars,
              mps == null ? none : AverageText(mps, passPercent: quiz.passPercent, size: 28),
              padding: const EdgeInsets.fromLTRB(0, 12, 10, 12),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: cell(
              'Passed',
              BoardIcons.circleCheck,
              mps == null
                  ? none
                  : Text.rich(
                      TextSpan(text: '${st.passed}', children: [
                        TextSpan(text: '/${st.counted}', style: sheetText(16, color: p.muted)),
                      ]),
                      style: big,
                    ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: toCheck == 0
                ? Semantics(label: '0 sheets to check', excludeSemantics: true, child: check)
                : Tooltip(
                    message: say,
                    excludeFromSemantics: true,
                    child: Semantics(
                      button: true,
                      label: say,
                      excludeSemantics: true,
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

  Widget _row(BuildContext context, SheetView s, int passPercent, bool scores) {
    final p = context.palette;
    final score = s.score, percent = s.percent, student = s.student;
    final below = scores && percent != null && percent < passPercent;
    // No key yet: no score, and nothing for the teacher to check on this sheet. Hidden scores hide pass and fail too.
    final status = s.toCheck > 0 ? 'needs a check' : !scores || percent == null ? null : below ? 'below pass' : 'passed';
    final id = s.studentId.isEmpty ? 'No Student ID' : s.studentId;
    return RuledRow(
      leading: status == null
          ? const SizedBox(width: 20)
          : Semantics(
              label: switch (status) { 'needs a check' => 'Needs a check', 'below pass' => 'Below pass', _ => 'Passed' },
              excludeSemantics: true,
              child: (switch (status) { 'needs a check' => BoardIcons.flag, 'below pass' => BoardIcons.close, _ => BoardIcons.check })(
                  size: 20, color: below ? p.red : p.ink),
            ),
      title: _title(context, s.name),
      subtitle: Text(id, style: sheetText(13, color: p.muted, tabular: true)),
      trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        if (student?.removedAt != null) const StatusPill('Removed', strong: true, muted: true),
        if (s.row.movedFrom != null) StatusPill('Moved here', icon: BoardIcons.arrowRight, strong: true),
        if (s.toCheck > 0)
          Semantics(label: '${s.toCheck} to check', excludeSemantics: true, child: ToCheckPill(s.toCheck, text: 'Check'))
        else if (score != null && !scores)
          Semantics(
            label: 'Score hidden',
            excludeSemantics: true,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
              BoardIcons.eyeOff(size: 15, color: p.muted),
              Text('••', style: sheetText(15, weight: FontWeight.w800, color: p.muted)),
            ]),
          )
        else if (score != null)
          Text(
            '${fmtNum(score)}/${fmtNum(s.grade!.maxScore)}',
            style: sheetText(17, weight: FontWeight.w800, tabular: true, color: below ? p.red : p.ink),
          ),
        BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
      gap: 12,
      // An unknown student has no report yet: their sheet is where it gets matched.
      onTap: student != null
          ? () => _openReport(student.id)
          : () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: widget.quizId, sheetId: s.row.id))),
    );
  }
}
