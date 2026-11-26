import 'package:csv/csv.dart';

import '../sheet/template.dart';
import 'quiz_data.dart';
import 'stats.dart';

// A text cell starting with = + - @ tab or CR runs as a formula in a spreadsheet; an apostrophe keeps it text.
String _text(String v) => v.startsWith(RegExp('[=+\\-@\t\r]')) ? "'$v" : v;

/// Results as CSV: one row per sheet, then one column per question. Score and percent stay blank
/// while a sheet needs review, and an unchecked answer is written as REVIEW.
String resultsCsv(List<SheetView> sheets, Template t) {
  final questions = [for (final q in t.questions) if (q.answerType != 'code') q.id];
  String cell(Object? r) => _text(switch (r) { null => '', List l => l.join('|'), _ => '$r' });
  return Csv().encode([
    ['name', 'student_id', 'score', 'max_score', 'percent', 'status', ...questions],
    for (final s in byName(sheets))
      [
        _text(s.student == null ? '' : s.name),
        _text(s.studentId),
        s.score == null ? '' : fmtNum(s.score!),
        s.grade == null ? '' : fmtNum(s.grade!.maxScore),
        s.percent == null ? '' : fmtNum((s.percent! * 10).round() / 10),
        s.status,
        for (final q in questions) s.openFlags.any((f) => f.questionId == q) ? 'REVIEW' : cell(s.responses[q]),
      ]
  ]);
}

/// Item analysis as CSV: one row per question, then one column per answer any sheet gave, blanks last.
String itemAnalysisCsv(List<ItemStat> items, String? keyJson) {
  final choices = {for (final i in items) ...i.picks.keys}.toList()..sort();
  if (choices.remove(blank)) choices.add(blank);
  return Csv().encode([
    ['question', 'answer', 'right', 'total', 'percent', ...choices.map(_text)],
    for (final i in items)
      [
        i.label,
        _text(keyAnswer(keyJson, i.questionId)),
        i.right,
        i.counted,
        fmtNum((i.percent * 10).round() / 10),
        for (final c in choices) i.picks[c] ?? 0,
      ],
  ]);
}
