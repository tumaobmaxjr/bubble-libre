import 'package:csv/csv.dart';

import '../sheet/template.dart';
import 'quiz_data.dart';
import 'tries.dart';
import 'stats.dart';

// A text cell starting with = + - @ tab or CR runs as a formula in a spreadsheet; an apostrophe keeps it text.
String _text(String v) => v.startsWith(RegExp('[=+\\-@\t\r]')) ? "'$v" : v;

/// Results as CSV: one row per sheet, then one column per question. Score and percent stay blank
/// while a sheet needs review, and an unchecked answer is written as REVIEW. [family] is every try of the quiz and its retake quizzes
/// (default [sheets]): "try" numbers a sheet across it, and "counts" says whether it is the one that counts under [rule].
String resultsCsv(List<SheetView> sheets, Template t, {List<SheetView>? family, String? rule}) {
  final all = family ?? sheets;
  final number = <int, int>{};
  for (final s in all) {
    final mine = all.where((o) => s.student != null ? o.student?.id == s.student!.id : o.row.id == s.row.id);
    number[s.row.id] = inTryOrder([for (final o in mine) o.row]).indexWhere((r) => r.id == s.row.id) + 1;
  }
  final counted = {for (final s in countedSheets(all, rule)) s.row.id};
  final questions = [for (final q in t.questions) if (q.answerType != 'code') q.id];
  final sets = sheets.any((s) => s.set != null); // the column only where there are sets
  String cell(Object? r) => _text(switch (r) { null => '', List l => l.join('|'), _ => '$r' });
  return Csv().encode([
    ['name', 'student_id', 'score', 'max_score', 'percent', 'status', 'try', 'counts', ...questions, 'Typed', if (sets) 'Set'],
    for (final s in byName(sheets))
      [
        _text(s.student == null ? '' : s.name),
        _text(s.studentId),
        s.score == null ? '' : fmtNum(s.score!),
        s.grade == null ? '' : fmtNum(s.grade!.maxScore),
        s.percent == null ? '' : fmtNum((s.percent! * 10).round() / 10),
        s.status,
        number[s.row.id] ?? 1,
        counted.contains(s.row.id) ? 'yes' : 'no',
        for (final q in questions) s.openFlags.any((f) => f.questionId == q) ? 'REVIEW' : cell(s.responses[q]),
        s.typed ? 'yes' : '',
        if (sets) s.set ?? '',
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
