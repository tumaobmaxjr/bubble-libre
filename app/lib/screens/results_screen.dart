import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/report.dart' show classReports, questionsOf;
import '../data/stats.dart';
import '../data/tries.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/class_dot.dart';
import '../widgets/mark_sheet.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/search_field.dart';
import 'check_screen.dart';
import 'key_screen.dart';
import 'student_report_screen.dart';
import 'student_sheet_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/status_pill.dart';
import '../widgets/tries_sheet.dart';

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

enum _View { byName, toCheck, notScanned }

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
  bool? _reveal; // "Show / Hide scores" lasts this visit only; null follows the setting
  var _query = '';

  Future<void> _save(Quiz quiz, Quiz root, ClassList list, List<SheetView> sheets, List<SheetView> tries) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      final status = await ref.read(shareCsvProvider)(resultsCsv(sheets, templateOf(quiz), family: tries, rule: root.retakeRule), '$name.csv');
      final said = csvSharedMessage(status);
      if (said != null) messenger.showSnackBar(SnackBar(content: Text(said)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save the CSV. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        // Results are of the family: the original, its retake quizzes, one row per student. Marks and the rule live on the original.
        final root = quiz.retakeOf == null ? quiz : (await db.getQuiz(quiz.retakeOf!)) ?? quiz;
        final tries = await triesOfQuiz(db, root, classListId: widget.classListId);
        return (
          quiz,
          root,
          await db.getClassList(widget.classListId),
          tries,
          [for (final s in await db.studentsIn(widget.classListId)) if (wasOnList(root, s, tries)) s], // a later joiner is not Missed
          await db.marksFor(root.id),
          {for (final q in [root, ...await db.retakesOf(root.id)]) q.id: questionsOf(q)}, // to tell a try of another length
          // Missed students who count as 0, as their summaries say
          (await classReports(db, widget.classListId)).where((r) => r.rows.any((x) => x.quiz.id == root.id && x.countsAsZero)).length,
        );
      },
      builder: (context, (Quiz, Quiz, ClassList, List<SheetView>, List<Student>, Map<int, String>, Map<int, int>, int) data) {
        final (quiz, root, list, tries, allStudents, marks, sizes, zeros) = data;
        final p = context.palette;
        final bool scores = _reveal ?? ref.watch(showScoresProvider);
        final v = resultsOf(tries, allStudents, marks, root.retakeRule);
        final sheets = [for (final t in tries) if (t.row.quizId == quiz.id) t]; // the CSV: this quiz's own sheets, on its own questions
        final st = classStats(v.counted, root.passPercent, zeros: zeros);
        final matched = v.scanned, students = v.students, marked = v.marked, missing = v.missing;
        final q = foldName(_query.trim());
        bool found(String name, String id) => foldName(name).contains(q) || id.contains(q);
        final checking = [for (final r in v.rows) if (r.check != null) r];
        final toCheck = tries.where((s) => s.toCheck > 0).length; // sheets, as Home and the dashboard count; the rows are students
        return Scaffold(
          appBar: AppBar(actions: [
            IconButton(
              tooltip: 'Answer key and print',
              icon: BoardIcons.key(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: widget.quizId))),
            ),
            IconButton(
              tooltip: 'Export results',
              icon: BoardIcons.export(),
              onPressed: sheets.isEmpty ? null : () => _save(quiz, root, list, sheets, tries),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Results', padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text(quiz.name, style: pageTitle(p.ink)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                      child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                          decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                            ClassDot(list),
                            Flexible(child: Text(list.name, style: sheetText(14, weight: FontWeight.w700, color: p.ink))),
                          ]),
                        ),
                        Semantics(
                          label: '$matched of ${students.length} sheets scanned',
                          excludeSemantics: true,
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                            BoardIcons.scan(size: 16, color: p.muted),
                            Text('$matched/${students.length}', style: sheetText(14, color: p.muted)),
                          ]),
                        ),
                      ]),
                    ),
                    if (quiz.retakeOf != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                        child: Text('With ${root.name}: every try counts there.', style: sheetText(14, color: p.muted)),
                      ),
                    if (tries.isNotEmpty) _strip(context, root, st, checking, toCheck, quiz),
                    if (zeros > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
                        child: Text('Missed counts as 0 in the average. Mark Excused if there was a good reason.', style: sheetText(13, color: p.muted).copyWith(height: 1.45)),
                      ),
                    if (st.counted > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                        child: ScoreBands(bands: st.resultBands, passPercent: root.passPercent),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
                      child: Row(spacing: 8, children: [
                        Expanded(child: SearchField(hint: 'Name or ID', height: 40, label: 'Find a student by name or ID', onChanged: (v) => setState(() => _query = v))),
                        Semantics(
                          toggled: scores,
                          child: OutlinedButton(
                            style: ButtonStyle(
                              minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
                              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              textStyle: WidgetStatePropertyAll(sheetText(13, weight: FontWeight.w700)),
                            ),
                            onPressed: () => setState(() => _reveal = !scores),
                            child: Text(scores ? 'Hide scores' : 'Show scores'),
                          ),
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 1),
                      child: Wrap(spacing: 8, children: [
                        _chip('Last name', _View.byName, BoardIcons.sort, say: 'Sorted by last name'),
                        _chip('To check $toCheck', _View.toCheck, BoardIcons.flag, say: 'Only the sheets to check, $toCheck'),
                        _chip('Missing ${missing.length}', _View.notScanned, BoardIcons.person, say: 'Not scanned ${missing.length}'),
                      ]),
                    ),
                    Builder(builder: (_) {
                      final rows = switch (_view) {
                        _View.byName => [for (final r in v.rows) if (found(r.shown.name, r.shown.studentId)) _row(context, quiz, r, root, scores, sizes)],
                        _View.toCheck => [for (final r in checking) if (found(r.shown.name, r.shown.studentId)) _row(context, quiz, r, root, scores, sizes)],
                        _View.notScanned => [
                            for (final s in missing)
                              if (found(s.name, s.studentId)) _markRow(context, root, s, null),
                          ],
                      };
                      final markedRows = _view == _View.notScanned ? [for (final s in marked) if (found(s.name, s.studentId)) _markRow(context, root, s, marks[s.id])] : const <Widget>[];
                      if (markedRows.isNotEmpty) {
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (rows.isNotEmpty) RuledList(rows: rows),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 6),
                            child: Text('Excused or exempt · ${marked.length}', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
                          ),
                          RuledList(rows: markedRows),
                        ]);
                      }
                      return rows.isNotEmpty
                          ? RuledList(rows: rows)
                          : EmptyNote(_query.trim().isNotEmpty
                              ? 'No student matches.'
                              : _view == _View.toCheck
                                  ? 'Nothing to check.'
                                  : _view == _View.notScanned
                                      ? 'Everyone is scanned.'
                                      : 'No sheets yet.');
                    }),
                  ]),
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                child: Row(spacing: 8, children: [
                  BoardIcons.shield(size: 16, color: p.muted),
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

  Widget _chip(String label, _View view, BoardIcon icon, {required String say}) {
    final p = context.palette;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 11)),
      tapTargetSize: MaterialTapTargetSize.padded,
      textStyle: WidgetStatePropertyAll(sheetText(13, weight: FontWeight.w700)),
    );
    final selected = view == _view;
    Widget content(Color c) => ExcludeSemantics(child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [icon(size: 14, color: c), Text(label)]));
    return Semantics(
      selected: selected,
      label: say,
      child: selected
          ? FilledButton(style: style, onPressed: () {}, child: content(p.paper))
          : OutlinedButton(style: style, onPressed: () => setState(() => _view = view), child: content(p.ink)),
    );
  }

  /// Average, passed out of the sheets with a final score, and sheets to check.
  Widget _strip(BuildContext context, Quiz quiz, ClassStats st, List<ResultRow> checking, int toCheck, Quiz viewed) {
    final p = context.palette;
    final big = sheetText(26, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.52);
    final mps = st.mps;
    Widget cell(String label, BoardIcon icon, Widget value, {EdgeInsets padding = const EdgeInsets.fromLTRB(10, 11, 10, 11)}) => MergeSemantics(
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
      margin: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: cell(
              'Average',
              BoardIcons.bars,
              mps == null ? none : AverageText(mps, passPercent: quiz.passPercent, size: 26),
              padding: const EdgeInsets.fromLTRB(0, 11, 10, 11),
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
                        TextSpan(text: '/${st.counted}', style: sheetText(15, color: p.muted)),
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
                        // the Check screen goes through one quiz's sheets: a try on a retake quiz is checked from its row
                        onTap: checking.every((r) => r.check!.row.quizId == viewed.id)
                            ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: widget.classListId)))
                            : () => setState(() => _view = _View.toCheck),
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

  /// A student with no try: the row opens their summary, and a 48 by 48 button marks them. Marks live on the original, [root], whichever
  /// quiz of the family this is.
  Widget _markRow(BuildContext context, Quiz root, Student s, String? mark) {
    final p = context.palette;
    return Row(children: [
      Expanded(
        child: InkWell(
          onTap: () => _openReport(s.id),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(gutter, 11, 0, 11),
            child: Row(spacing: 12, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _title(context, lastFirst(s.name)),
                  Text(s.studentId, style: sheetText(12, color: p.muted)),
                ]),
              ),
              if (mark != null) StatusChip(markStatus(mark)),
            ]),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Mark ${lastFirst(s.name)} excused or exempt',
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        padding: EdgeInsets.zero,
        onPressed: () => showMarkSheet(context, ref.read(dbProvider), quiz: root, student: s, mark: mark),
        icon: BoardIcons.moreVertical(size: 20, color: p.ink),
      ),
      const SizedBox(width: 8),
    ]);
  }

  Widget _title(BuildContext context, String name) =>
      Text(name, style: sheetText(17, weight: FontWeight.w700, color: context.palette.ink));

  /// One student: the try that counts, Check if a try waits, and "N tries" when there are more. The row opens the summary, or the sheet to check.
  Widget _row(BuildContext context, Quiz viewed, ResultRow r, Quiz root, bool scores, Map<int, int> sizes) {
    final passPercent = root.passPercent;
    final p = context.palette;
    final s = r.shown, check = r.check;
    final score = check == null ? s.score : null, percent = check == null ? s.percent : null, student = s.student;
    final below = scores && percent != null && percent < passPercent;
    // the counted try is on a retake quiz of another length: its count can't share a list with the rest, so a percent, as in the cell
    final asPercent = s.row.quizId != root.id && sizes[s.row.quizId] != sizes[root.id];
    final id = s.studentId.isEmpty ? 'No Student ID' : s.studentId;
    return RuledRow(
      vertical: 11,
      title: _title(context, s.name),
      subtitle: Text(id, style: sheetText(12, color: p.muted, tabular: true)),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.6),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
          // the pills wrap onto a second line at big text, with the chevron kept apart
          Flexible(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (student?.removedAt != null) const StatusPill('Removed', strong: true, muted: true),
              if (s.row.movedFrom != null) StatusPill('Moved here', icon: BoardIcons.arrowRight, strong: true),
              if (check != null)
                Semantics(label: '${check.toCheck} to check', excludeSemantics: true, child: ToCheckPill(check.toCheck, text: 'Check'))
              else if (r.noKey)
                const StatusPill('No key yet', strong: true, muted: true)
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
                Semantics(
                  label: '${asPercent ? '${shownPercent(percent!, passPercent)} percent' : '${fmtNum(score)} out of ${fmtNum(s.grade!.maxScore)}'}${below ? ', below pass' : ''}',
                  excludeSemantics: true,
                  child: Text(
                    asPercent ? '${shownPercent(percent!, passPercent)}%' : '${fmtNum(score)}/${fmtNum(s.grade!.maxScore)}',
                    style: sheetText(17, weight: FontWeight.w800, tabular: true, color: below ? p.red : p.ink),
                  ),
                ),
            ]),
            if (student != null && r.tries > 1)
              TriesMark(r.tries, size: 13, onTap: () => showTriesSheet(context, quizId: viewed.id, studentRowId: student.id)),
            ]),
          ),
          BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
        ]),
      ),
      gap: 12,
      actions: student != null && r.tries > 1
          ? {CustomSemanticsAction(label: 'Show ${r.tries} tries'): () => showTriesSheet(context, quizId: viewed.id, studentRowId: student.id)}
          : null,
      // Something to check, or an unknown student with no report yet: the sheet is where it gets fixed or matched.
      onTap: student != null && check == null
          ? () => _openReport(student.id)
          : () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: (check ?? s).row.quizId, sheetId: (check ?? s).row.id))),
    );
  }
}
