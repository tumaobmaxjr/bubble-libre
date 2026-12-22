/// The gradebook as a workbook: one tab per class, scores then percents, nothing a teacher can't paste.
library;

import 'dart:isolate';

import 'package:archive/archive.dart';

import 'gradebook.dart';
import 'quiz_data.dart' show plural;
import 'xlsx_writer.dart';

const _legend = "Each score is the try that counts. Missed counts as 0 once the class's quiz is Done. "
    'Excused, Exempt and Not on the list yet are left out of the average. '
    'A cell that is To check or No key yet has no score, and that student has no average yet.';
const _lockedNote = 'Made by BubbleLibre. To change a score, change it in the app; this file is rewritten each time.';
const _removed = 'Removed from the class: only quizzes with their sheet are shown';

String _day(DateTime d) => '${monthName(d.month).substring(0, 3)} ${d.day}, ${d.year}';

/// The rows under the title block that say what is not final or not in the file.
List<List<Object?>> _problems(ClassGradebook b) {
  List<Object?> line(String label, String text) => [XCell(label, xLabel), XCell(text, xLabel)];
  final open = b.toCheck.values.fold(0, (a, n) => a + n);
  final where = b.toCheck.length == 1 ? b.toCheck.keys.single : '${b.toCheck.length} quizzes';
  return [
    if (b.columns.isEmpty) ['No quiz has sheets from this class yet.'],
    if (open > 0)
      line('To check', '${plural(open, 'score')} on $where ${open == 1 ? 'is' : 'are'} still to check. Check ${open == 1 ? 'it' : 'them'} in the app, then export again for final grades.'),
    for (final quiz in b.noKey) line('No key yet', '$quiz has no answer key yet, so it has no scores. Add the key in the app.'),
    for (final MapEntry(key: quiz, value: n) in b.notMatched.entries)
      line('Not matched', '${plural(n, 'sheet')} on $quiz ${n == 1 ? 'is' : 'are'} not matched to a student yet. Match ${n == 1 ? 'it' : 'them'} in the app.'),
    if (b.notTaken.isNotEmpty) line('Left out', '${b.notTaken.join(', ')}: no sheets from this class yet.'),
    if (b.unreadable > 0) line('Left out', '${plural(b.unreadable, 'quiz', 'quizzes')} could not be read. They are still in the app.'),
    if (b.unreadableSheets > 0) line('Left out', '${plural(b.unreadableSheets, 'sheet')} could not be read. They are still in the app.'),
  ];
}

/// Quiz date, Out of, Pass mark, Retake (only with a retake quiz) and Status, above their columns.
List<List<Object?>> _info(ClassGradebook b) {
  XCell? text(String? v) => v == null ? null : XCell(v, v == 'No key yet' || v.endsWith(' to check') ? xYellowRight : xRight);
  List<Object?> row(String label, Object? Function(GradebookColumn) cell, {bool percents = true, Object? average}) =>
      [XCell(label, xLabel), null, null, for (final c in b.columns) cell(c), for (final c in b.columns) percents ? cell(c) : null, average];
  final mark = b.columns.map((c) => c.passPercent).toSet();
  return [
    row('Quiz date', (c) => text(c.date == null ? null : _day(c.date!))),
    row('Out of', (c) => c.outOf ?? text(c.status == 'No key yet' ? c.status : 'By set'), percents: false),
    row('Pass mark', (c) => XCell(c.passPercent, xPercent), average: mark.length == 1 ? XCell(mark.single, xPercent) : text(b.averageMark)),
    if (b.columns.any((c) => c.retakeRule != null))
      row('Retake', (c) => text(switch (c.retakeRule) { 'highest' => 'Highest try', 'latest' => 'Latest try', _ => null })),
    row('Status', (c) => text(c.status)),
  ];
}

/// A cell in the table, with the banded variant of its style on every other row.
class _Looks {
  const _Looks(this.banded);
  final bool banded;

  XCell plain(Object? v) => XCell(v, banded ? xBanded : xCell);
  XCell number(Object? v, bool below) => XCell(v, below ? (banded ? xBandedRed : xRed) : (banded ? xBanded : xCell));
  XCell percent(num v, bool below) => XCell(v, below ? (banded ? xBandedRedPercent : xRedPercent) : (banded ? xBandedPercent : xPercent));
  XCell word(String v) => v == 'To check' || v == 'No key yet' ? XCell(v, xYellow) : XCell(v, banded ? xBandedGreyWord : xGreyWord);

  XCell cell(GradeCell c, {required bool percents}) => switch (c.kind) {
        GradeKind.score || GradeKind.retakeOtherLength => percents ? percent(c.percent!, c.below) : number(c.score ?? c.text, c.below),
        GradeKind.missedZero => percents ? percent(0, true) : XCell(0, banded ? xBandedMissedZero : xMissedZero),
        GradeKind.notScanned => word('Not scanned'),
        GradeKind.notOnList => word('Not on the list yet'),
        GradeKind.excused => word('Excused'),
        GradeKind.exempt => word('Exempt'),
        GradeKind.toCheck => word('To check'),
        GradeKind.noKey => word('No key yet'),
        GradeKind.empty => plain(null),
      };

  List<Object?> row(GradebookRow r, bool hasColumns) => [
        plain(r.last),
        plain(r.first.isEmpty ? null : r.first),
        plain(r.studentId),
        if (hasColumns) ...[
          for (final c in r.cells) cell(c, percents: false),
          for (final c in r.cells) cell(c, percents: true),
          r.average != null ? percent(r.average!, r.result == 'Below') : word(r.result),
          switch (r.result) { 'Passed' => plain(r.result), 'Below' => number(r.result, true), _ => word(r.result) },
        ],
      ];
}

XlsxTab _tab(ClassGradebook b, String? school, String? teacher, DateTime now, bool locked) {
  final quizzes = b.columns.length;
  final top = <List<Object?>>[
    [b.list.name],
    ['School', school],
    ['Teacher', teacher],
    ['Exported on', '${monthName(now.month)} ${now.day}, ${now.year}'],
    [const XCell('Notes', xLabel), _legend],
    ..._problems(b),
    [],
    if (quizzes > 0) ..._info(b),
  ];
  final header = [
    for (final t in ['Last name', 'First name', 'Student ID']) XCell(t, xHeading),
    if (quizzes > 0) ...[
      for (final c in b.columns) XCell(c.quiz.name, xHeadWrap),
      for (final c in b.columns) XCell('${c.quiz.name} %', xHeadWrap),
      const XCell('Average', xHeadWrap),
      const XCell('Result', xHeading),
    ],
  ];
  List<List<Object?>> table(bool removed) => [
        for (final (i, r) in b.rows.where((r) => r.removed == removed).indexed) _Looks(i.isOdd).row(r, quizzes > 0),
      ];
  final gone = table(true);
  final typed = [
    for (final r in b.rows)
      for (final (i, c) in r.cells.indexed)
        if (c.typed) '${r.first.isEmpty ? r.last : '${r.last}, ${r.first}'} (${b.columns[i].quiz.name})'
  ];
  double fit(Iterable<String> names) => names.fold(12, (w, n) => n.length > w ? n.length : w).clamp(12, 30).toDouble();
  return XlsxTab(
    [
      ...top,
      header,
      ...table(false),
      // the cells stay plain numbers, so a typed one is named here
      if (typed.isNotEmpty) ...[[], [XCell('\u270E Typed: ${typed.join(', ')}', xLabel)]],
      if (gone.isNotEmpty) ...[
        [],
        [const XCell(_removed, xLabel)],
        ...gone,
      ],
    ],
    head: top.length,
    freezeCols: 3,
    widths: [
      fit(b.rows.map((r) => r.last)),
      fit(b.rows.map((r) => r.first)),
      15,
      if (quizzes > 0) ...[for (var i = 0; i < quizzes * 2; i++) 12, 10, 10],
    ],
    headHeight: 30,
    // the whole block above the students is frozen: Excel's own row height keeps it short
    topHeight: 15,
    textColumn: 2,
    locked: locked,
    note: locked ? _lockedNote : null,
  );
}

/// [name] cut to [max] characters, never between the halves of a surrogate pair.
String _cut(String name, int max) {
  if (name.length <= max) return name;
  return name.substring(0, (name.codeUnitAt(max - 1) & 0xFC00) == 0xD800 ? max - 1 : max);
}

final _forbidden = RegExp(r'[\[\]:*?/\\]');

/// The class names as Excel takes them for tabs: no []:*?/\, at most 31 characters, no apostrophe at either end,
/// never empty, never "History" (Excel keeps it), and no two alike ignoring case.
List<String> tabNames(List<String> classNames) {
  final used = {'history'};
  return [
    for (final raw in classNames)
      () {
        final clean = raw.replaceAll(RegExp(r'[\x00-\x1f]'), ' ');
        final base = clean.replaceAll(_forbidden, '').trim().isEmpty ? 'Class' : clean.replaceAll(_forbidden, '-').trim();
        for (var n = 1;; n++) {
          final suffix = n == 1 ? '' : ' ($n)';
          final name = '${_cut(base, 31 - suffix.length)}$suffix'.replaceAll(RegExp(r"^'|'$"), '-');
          if (used.add(name.toLowerCase())) return name;
        }
      }()
  ];
}

/// [className] null is every class.
String gradebookFileName(String? className, DateTime now) {
  final who = className?.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-') ?? 'All classes';
  return '$who gradebook ${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}.xlsx';
}

// A function of its own, so the isolate's closure holds the tabs and nothing else.
Future<List<int>> _zip(Map<String, XlsxTab> tabs) => Isolate.run(() {
      final archive = Archive();
      workbookParts(tabs).forEach((name, xml) => archive.addFile(ArchiveFile.string(name, xml)));
      return ZipEncoder().encodeBytes(archive);
    });

/// The workbook's bytes. [locked]: every tab is protected and says where to change a score. [school] and [teacher] go at the top of each tab; blank is left empty. [books] must not be empty.
Future<List<int>> gradebookXlsx(List<ClassGradebook> books, {String? school, String? teacher, required DateTime now, bool locked = false}) {
  String? blank(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
  final names = tabNames([for (final b in books) b.list.name]);
  return _zip({for (final (i, b) in books.indexed) names[i]: _tab(b, blank(school), blank(teacher), now, locked)});
}
