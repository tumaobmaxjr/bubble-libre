import 'package:flutter/material.dart';

import '../data/dates.dart' show months;
import '../data/db.dart';
import '../data/quiz_data.dart' show quizDay;
import '../screens/student_report_screen.dart';
import '../screens/type_answers_screen.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'page.dart';
import 'status_pill.dart';
import 'type_score_sheet.dart';

/// The mark sheet: Excused or Exempt for a student with no sheet on [quiz], or Clear mark when they have one ([mark]).
/// It also types the student's answers or score, which saves a typed result.
/// Saves its choice itself; the screens behind follow the database.
/// [typeOnly] offers only the typed results: for a student who has a try on another quiz of the family, not on [quiz].
/// [summary] adds See summary at its foot: left off where the summary is already the screen behind.
Future<void> showMarkSheet(BuildContext context, AppDb db, {required Quiz quiz, required Student student, String? mark, bool summary = true, bool typeOnly = false}) =>
    showPaperSheet<void>(context, (_) => _MarkSheet(db, quiz, student, mark, summary, typeOnly));

class _MarkSheet extends StatelessWidget {
  const _MarkSheet(this.db, this.quiz, this.student, this.mark, this.summary, this.typeOnly);

  final AppDb db;
  final Quiz quiz;
  final Student student;
  final String? mark;
  final bool summary;
  final bool typeOnly;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final day = quizDay(quiz);
    Widget line(String title, String note, Widget? end, VoidCallback onTap) => MergeSemantics(
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
              child: Row(spacing: 12, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    Text(title, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                    Text(note, style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
                  ]),
                ),
                ?end,
              ]),
            ),
          ),
        );
    // each mark shows the pill it will make
    Widget row(String title, String note, String? to) => line(title, note, to == null ? null : ExcludeSemantics(child: StatusChip(markStatus(to))), () async {
            final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
            try {
              // false: a sheet came in since this opened, so the mark is refused. Say so and leave things as they are.
              final ok = await db.setMark(quiz.id, student.id, to);
              nav.pop(); // close first: the screen's snackbar would sit hidden behind the sheet
              if (!ok) messenger.showSnackBar(SnackBar(content: Text("${lastFirst(student.name)} has a sheet now, so it can't be marked.")));
            } catch (_) {
              nav.pop();
              messenger.showSnackBar(const SnackBar(content: Text("Couldn't do that. Try again.")));
            }
          });
    // closes first: the pushed screen and the sheet go on the navigator, which outlives this sheet
    void type(bool answers) {
      final nav = Navigator.of(context)..pop();
      answers
          ? nav.push(MaterialPageRoute(builder: (_) => TypeAnswersScreen(quiz: quiz, student: student, mark: mark)))
          : showTypeScoreSheet(nav.context, db, quiz: quiz, student: student, mark: mark);
    }
    final given = lastFirst(student.name).split(',').last.trim();
    const excusedNote = 'Missed it for a good reason. May still hand in a make-up.', exemptNote = "Doesn't have to take this quiz.";
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
      Padding(
        padding: const EdgeInsets.only(left: gutter),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
              Eyebrow(day == null ? quiz.name : '${quiz.name} · ${months[day.month - 1]} ${day.day}', padding: EdgeInsets.zero),
              Semantics(header: true, child: Text(lastFirst(student.name), style: sheetText(23, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.23))),
              typeOnly ? Text('No sheet on this quiz', style: sheetText(14, color: p.muted)) : mark == null ? Text('No sheet scanned', style: sheetText(14, color: p.muted)) : Align(alignment: Alignment.centerLeft, child: StatusChip(markStatus(mark!))),
            ]),
          ),
          IconButton(
            tooltip: 'Close',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => Navigator.pop(context),
            icon: BoardIcons.close(size: 22, color: p.ink, stroke: 2.2),
          ),
        ]),
      ),
      Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (typeOnly) ...[] else if (mark == null) ...[
            row('Mark excused', excusedNote, 'excused'),
            row('Mark exempt', exemptNote, 'exempt'),
          ] else ...[
            row('Clear mark', 'Back to Missed: counts as 0 once the quiz is Done.', null),
            mark == 'excused' ? row('Mark exempt instead', exemptNote, 'exempt') : row('Mark excused instead', excusedNote, 'excused'),
          ],
          line('Type answers', 'Fill in their bubbles from the paper.', null, () => type(true)),
          line('Type a score', 'Only the total, e.g. 18 out of 20.', null, () => type(false)),
          if (summary)
            line('See summary', "All of $given's quizzes", BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2), () {
              final nav = Navigator.of(context)..pop();
              nav.push(MaterialPageRoute(builder: (_) => StudentReportScreen(studentRowId: student.id)));
            }),
        ]),
      ),
      if (!typeOnly) Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
        child: Text('Excused and exempt students are not missing or absent, and are left out of the average. If a sheet is scanned later, it counts.',
            style: sheetText(13, color: p.muted).copyWith(height: 1.45)),
      ),
    ]);
  }
}
