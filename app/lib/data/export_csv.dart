import 'package:csv/csv.dart';

import '../sheet/template.dart';
import 'quiz_data.dart';
import 'stats.dart';

/// Results as CSV: one row per sheet, then one column per question. Score and percent stay blank
/// while a sheet needs review, and an unchecked answer is written as REVIEW.
String resultsCsv(List<SheetView> sheets, Template t) {
  final questions = [for (final q in t.questions) if (q.answerType != 'code') q.id];
  // A text cell starting with = + - @ tab or CR runs as a formula in a spreadsheet; an apostrophe keeps it text.
  String text(String v) => v.startsWith(RegExp('[=+\\-@\t\r]')) ? "'$v" : v;
  String cell(Object? r) => text(switch (r) { null => '', List l => l.join('|'), _ => '$r' });
  return Csv().encode([
    ['name', 'student_id', 'score', 'max_score', 'percent', 'status', ...questions],
    for (final s in byName(sheets))
      [
        text(s.student?.name ?? ''),
        text(s.studentId),
        s.score == null ? '' : fmtNum(s.score!),
        s.grade == null ? '' : fmtNum(s.grade!.maxScore),
        s.percent == null ? '' : fmtNum((s.percent! * 10).round() / 10),
        s.status,
        for (final q in questions) s.openFlags.any((f) => f.questionId == q) ? 'REVIEW' : cell(s.responses[q]),
      ]
  ]);
}

/// Item analysis as CSV: one row per question.
String itemAnalysisCsv(List<ItemStat> items) => Csv().encode([
      ['question', 'percent correct', 'most picked wrong answer', 'count'],
      for (final i in items) [i.label, fmtNum((i.percent * 10).round() / 10), i.topWrong ?? '', i.topWrongCount],
    ]);
