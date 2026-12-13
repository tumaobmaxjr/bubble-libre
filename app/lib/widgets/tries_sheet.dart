import 'package:flutter/material.dart';

import '../data/dates.dart' show months;
import '../data/db.dart';
import '../data/quiz_data.dart' show fmtNum;
import '../data/report.dart' show questionsOf;
import '../data/tries.dart';
import '../screens/student_sheet_screen.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'charts.dart' show shownPercent;
import 'page.dart';
import 'ruled.dart';
import 'status_pill.dart';
import 'type_score_sheet.dart' show typedReasons;

/// The tries list: every try of a student on a quiz and its retake quizzes, each opening its own sheet. [quizId] may be the original
/// or a retake quiz.
Future<void> showTriesSheet(BuildContext context, {required int quizId, required int studentRowId}) =>
    showPaperSheet<void>(context, (_) => _TriesSheet(quizId, studentRowId));

class _TriesSheet extends StatelessWidget {
  const _TriesSheet(this.quizId, this.studentRowId);

  final int quizId, studentRowId;

  @override
  Widget build(BuildContext context) => Live(
        load: (db) => triesList(db, quizId, studentRowId),
        builder: (context, TriesList? l) {
          if (l == null) return const Padding(padding: EdgeInsets.only(bottom: 26), child: EmptyNote('No tries to show.'));
          final p = context.palette;
          final rule = l.rule == 'highest' ? 'Highest' : 'Latest'; // no rule yet means the latest
          final size = questionsOf(l.original);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
            Padding(
              padding: const EdgeInsets.only(left: gutter),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                    Eyebrow('${lastFirst(l.student.name)} · ${l.original.name}', padding: EdgeInsets.zero),
                    Semantics(header: true, child: Text('${l.entries.length} tries', style: sheetTitle(p.ink))),
                    Text('$rule counts. Change it in Edit quiz.', style: sheetText(14, color: p.muted)),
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
            // newest first, as the board has it
            RuledList(rows: [for (final e in l.entries.reversed) _row(context, e, size, l.original.passPercent)]),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
              child: Text("Each try is scored on its own quiz's key and compared by percent. A tie goes to the newer try.",
                  style: sheetText(13, color: p.muted).copyWith(height: 1.45)),
            ),
          ]);
        },
      );

  Widget _row(BuildContext context, TryEntry e, int originalSize, int passPercent) {
    final p = context.palette;
    final s = e.sheet, d = s.row.createdAt;
    final questions = questionsOf(e.quiz);
    final score = s.score, percent = s.percent, below = percent != null && percent < passPercent;
    final checking = s.toCheck > 0;
    final say = '${e.quiz.name}${questions != originalSize ? ' · $questions questions' : ''}';
    final waiting = checking ? "Doesn't count until checked" : score == null ? 'Answer key not set' : null;
    return RuledRow(
      vertical: 12,
      subtitleGap: 2,
      title: Text('Try ${e.number} · ${months[d.month - 1]} ${d.day}', style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(say, style: sheetText(13, color: p.muted)),
        if (s.typed) Align(alignment: Alignment.centerLeft, child: TypedTag(reason: typedReasons[s.typedReason])),
        if (waiting != null) Text(waiting, style: sheetText(13, color: p.muted)),
        if (e.counts)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                BoardIcons.check(size: 14, color: p.paper, stroke: 2.4),
                Text('Counts', style: sheetText(12, weight: FontWeight.w800, color: p.paper)),
              ]),
            ),
          ),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        if (checking)
          Semantics(label: '${s.toCheck} to check', excludeSemantics: true, child: ToCheckPill(s.toCheck, text: 'Check'))
        else if (score != null && percent != null)
          Column(crossAxisAlignment: CrossAxisAlignment.end, spacing: 2, children: [
            Text.rich(
              TextSpan(style: sheetText(20, weight: FontWeight.w800, color: below ? p.red : p.ink), children: [
                TextSpan(text: fmtNum(score)),
                TextSpan(text: '/${fmtNum(s.grade!.maxScore)}', style: sheetText(14, color: p.muted)),
              ]),
              semanticsLabel: '${fmtNum(score)} out of ${fmtNum(s.grade!.maxScore)}',
            ),
            Text('${shownPercent(percent, passPercent)}% · ${below ? 'Below pass' : 'Passed'}',
                style: sheetText(12, weight: FontWeight.w700, color: below ? p.red : p.passed)),
          ]),
        BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: e.quiz.id, sheetId: s.row.id))),
    );
  }
}
