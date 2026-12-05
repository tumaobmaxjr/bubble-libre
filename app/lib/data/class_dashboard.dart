/// The rules behind the class dashboard: cell states, Done, absent, Missing and the summary bar.
/// Plain Dart, no Flutter: each rule is tested on its own.
library;

import 'db.dart' show foldName, lastFirst, lastNameKey, studentIdKey;
import 'quiz_data.dart' show QuizSummary, SheetView, isOwnScan;
import 'report.dart';
import 'stats.dart';
import 'tries.dart';

/// By last name, then by the whole name, then by id (List.sort is not stable).
List<StudentReport> byLastName(Iterable<StudentReport> reports) => [...reports]
  ..sort((a, b) {
    final c = lastNameKey(a.student.name).compareTo(lastNameKey(b.student.name));
    if (c != 0) return c;
    final n = foldName(a.student.name).compareTo(foldName(b.student.name));
    return n != 0 ? n : a.student.id.compareTo(b.student.id);
  });

/// What the teacher can sort a list of students by. [score] is only offered on one quiz, with scores shown.
enum StudentSort { lastName, firstName, id, score }

/// "Reyes" of "Ana Reyes".
String surname(String name) => lastFirst(name).split(',').first.trim();

/// "Ana" of "Ana Reyes"; a name of one word is itself.
String givenName(String name) {
  final shown = lastFirst(name);
  final comma = shown.indexOf(',');
  return comma < 0 ? shown : shown.substring(comma + 1).trim();
}

/// [items] by [sort], ties by last name, then as given. A sheet with no student ([name] null) comes last by name, and
/// an item with no ID or no score comes last by those. Scores are lowest first.
List<T> sortStudents<T>(Iterable<T> items, StudentSort sort, ({String? name, String id, num? score}) Function(T) of) {
  int byName(String? a, String? b) {
    if (a == null || b == null) return a == b ? 0 : (a == null ? 1 : -1);
    final c = lastNameKey(a).compareTo(lastNameKey(b));
    return c != 0 ? c : foldName(a).compareTo(foldName(b));
  }

  int lastWhen(bool a, bool b) => a == b ? 0 : (a ? 1 : -1);
  int bySort(({String? name, String id, num? score}) a, ({String? name, String id, num? score}) b) {
    switch (sort) {
      case StudentSort.lastName:
        return 0;
      case StudentSort.firstName:
        final x = a.name, y = b.name;
        return x == null || y == null ? 0 : foldName(givenName(x)).compareTo(foldName(givenName(y)));
      case StudentSort.id:
        if (a.id.isEmpty || b.id.isEmpty) return lastWhen(a.id.isEmpty, b.id.isEmpty);
        final x = studentIdKey(a.id), y = studentIdKey(b.id); // as numbers: the shorter is the lower
        return x.length != y.length ? x.length - y.length : x.compareTo(y);
      case StudentSort.score:
        final x = a.score, y = b.score;
        return x == null || y == null ? lastWhen(x == null, y == null) : x.compareTo(y);
    }
  }

  final list = [for (final (i, item) in items.indexed) (i: i, item: item, keys: of(item))];
  list.sort((a, b) {
    var c = bySort(a.keys, b.keys);
    if (c == 0) c = byName(a.keys.name, b.keys.name);
    return c != 0 ? c : a.i - b.i; // List.sort is not stable
  });
  return [for (final e in list) e.item];
}

/// The No. column: each student's 1-based place in the class by last name, whatever a search shows.
Map<int, int> classNumbers(Iterable<StudentReport> reports) => {for (final (i, r) in byLastName(reports).indexed) r.student.id: i + 1};

/// A column header for a quiz: "Math Quiz 3" is "Quiz 3", "Intro Quiz" is "Intro". The full name goes in the tooltip.
String shortQuizName(String name) {
  final n = name.trim();
  final numbered = RegExp(r'(\S+\s+\d+)$').firstMatch(n);
  if (numbered != null) return numbered.group(1)!;
  final generic = RegExp(r'^(.+?)\s+(quiz|test|exam)$', caseSensitive: false).firstMatch(n);
  return generic?.group(1) ?? n;
}

/// What a table cell draws.
enum Cell {
  /// A check: there is a sheet, scores are hidden.
  check,

  /// The score, red when [CellView.below].
  score,

  /// The yellow flag tile: something on the sheet is left to check, or it is not matched.
  tile,

  /// "Missed": no sheet.
  missed,

  /// A muted dash: nothing to show.
  dash,

  /// A soft pill, "Excused" or "Exempt": nothing is left to do.
  excused,
  exempt,
}

typedef CellView = ({Cell cell, bool below});

/// The cell for a result. Not scanned (nobody in the class yet) is a dash. No key is a check when scores are
/// hidden and a dash when shown. Not matched is the yellow tile.
CellView cellOf(ReportResult r, {required bool scores}) => switch (r) {
      ReportResult.passed => (cell: scores ? Cell.score : Cell.check, below: false),
      ReportResult.below => (cell: scores ? Cell.score : Cell.check, below: scores),
      ReportResult.toCheck || ReportResult.notMatched => (cell: Cell.tile, below: false),
      ReportResult.missed => (cell: Cell.missed, below: false),
      ReportResult.noKey => (cell: scores ? Cell.dash : Cell.check, below: false),
      ReportResult.notScanned => (cell: Cell.dash, below: false),
      ReportResult.excused => (cell: Cell.excused, below: false),
      ReportResult.exempt => (cell: Cell.exempt, below: false),
    };

/// 'excused' or 'exempt' for a marked result, else null.
String? markOf(ReportResult r) => r == ReportResult.excused ? 'excused' : r == ReportResult.exempt ? 'exempt' : null;

/// A cell the teacher can mark: no sheet and nothing to wait for. A student with a try has a score, a check or a tile there instead.
/// Marks live on the original, so a retake-quiz column (a class on the retake but not its original) is not markable.
bool markable(ReportRow row) =>
    row.quiz.retakeOf == null &&
    (row.result == ReportResult.missed || row.result == ReportResult.notScanned || row.result == ReportResult.excused || row.result == ReportResult.exempt);

/// To check: a to-check or not-matched result among the class's quizzes.
bool needsCheck(StudentReport r) => r.rows.any((x) => x.result == ReportResult.toCheck || x.result == ReportResult.notMatched);

/// Missing: a Missed result among the class's quizzes.
bool isMissing(StudentReport r) => r.rows.any((x) => x.result == ReportResult.missed);

/// A class's Missed students on a quiz count as 0 once that class's quiz is Done. The only place this is decided.
/// A retake quiz is never Done on its own, so it never makes a 0.
bool missedCountsAsZero(ClassQuizSummary s, {required bool newerQuizExists}) => !s.retake && s.done(newerQuizExists: newerQuizExists);

/// How far one class has got on one quiz, from counts alone.
class ClassQuizSummary {
  const ClassQuizSummary({
    required this.total,
    required this.scanned,
    required this.toCheck,
    required this.counted,
    required this.passed,
    required this.unscored,
    this.onlyMoved = false,
    this.scoredAverage,
    this.marked = 0,
    this.retake = false,
  });

  /// Students on the class list, less the [marked] ones.
  final int total;

  /// Students excused or exempt with no sheet: in neither [total] nor [scanned].
  final int marked;

  /// Sheets matched to a student on the list.
  final int scanned;

  /// Sheets with something left to check, which have no score yet.
  final int toCheck;

  /// Sheets with a final score, and the ones at the pass mark or above.
  final int counted, passed;

  /// Matched sheets with nothing to check and no score: the quiz has no key.
  final int unscored;

  /// Every sheet of the class on this quiz was moved in from another quiz or class: the class is not on it, so it is not Done.
  final bool onlyMoved;

  /// Mean percent of the scored sheets.
  final double? scoredAverage;

  /// The quiz is a retake quiz.
  final bool retake;

  /// The absent students who count as 0.
  int zeros({required bool newerQuizExists}) => missedCountsAsZero(this, newerQuizExists: newerQuizExists) ? notScanned : 0;

  /// The M of "N of M passed": a Missed 0 is below pass.
  int passedOutOf({required bool newerQuizExists}) => counted + zeros(newerQuizExists: newerQuizExists);

  /// The class average: the scored sheets and the Missed 0s.
  double? average({required bool newerQuizExists}) {
    final mean = scoredAverage;
    return mean == null ? null : mean * counted / passedOutOf(newerQuizExists: newerQuizExists);
  }

  int get below => counted - passed;

  int get notScanned => total > scanned ? total - scanned : 0;

  /// Done: nothing left to check, nothing waiting for a key, a sheet from someone, and either every student has
  /// a sheet or a newer quiz with a sheet from the class exists, so the rest are absent.
  bool done({required bool newerQuizExists}) =>
      !onlyMoved && toCheck == 0 && unscored == 0 && scanned > 0 && (notScanned == 0 || newerQuizExists);

  /// "Absent" is only said of a Done quiz.
  int absent({required bool newerQuizExists}) => done(newerQuizExists: newerQuizExists) ? notScanned : 0;

  /// "40 of 40 scanned", or "38 scanned, 2 absent" once Done.
  String scannedText({required bool newerQuizExists}) {
    final gone = absent(newerQuizExists: newerQuizExists);
    return gone > 0 ? '$scanned scanned, $gone absent' : '$scanned of $total scanned';
  }
}

/// The summary of a class's [sheets] (every try, on the quiz and its retake quizzes) for a quiz with [passPercent] and retake [rule],
/// among [total] students, [marked] of whom are excused or exempt with no sheet: they are in neither number.
/// Students are counted once however many tries they have, and the score is their counted try's.
ClassQuizSummary summarize(List<SheetView> sheets, int total, int passPercent, {int marked = 0, String? rule, bool retake = false}) {
  final st = classStats(countedSheets(sheets, rule), passPercent);
  final byStudent = <int, List<SheetView>>{};
  for (final s in sheets) {
    if (s.onList) (byStudent[s.student!.id] ??= []).add(s);
  }
  return ClassQuizSummary(
    total: total - marked,
    marked: marked,
    scanned: byStudent.length,
    toCheck: sheets.where((s) => s.toCheck > 0).length,
    counted: st.counted,
    passed: st.passed,
    // a sheet with nothing to check and no score, so its quiz has no key yet: it holds Done back even if another try is scored
    unscored: byStudent.values.where((t) => t.any((s) => s.toCheck == 0 && s.percent == null)).length,
    onlyMoved: sheets.isNotEmpty && sheets.every((s) => s.row.movedFrom != null),
    scoredAverage: st.mps,
    retake: retake,
  );
}

/// Done on Home: every class on the quiz is finished by the dashboard's rule. [all] are the quizzes, for the
/// "newer quiz with a sheet from that class" part; a quiz with no sheet at all is not done.
bool doneOnHome(QuizSummary q, List<QuizSummary> all) {
  if (q.classes.isEmpty || q.quiz.retakeOf != null) return false;
  for (final c in q.classes) {
    final mine = q.sheets.where((s) => s.row.classListId == c.id).toList();
    // the dashboard's columns of this class: a retake quiz is one only when the class is not on its original
    final scanned = [
      for (final o in all)
        if (o.classes.any((x) => x.id == c.id) &&
            !all.any((r) => r.quiz.id == o.quiz.retakeOf && r.classes.any((x) => x.id == c.id)) &&
            o.own.any((s) => s.row.classListId == c.id && isOwnScan(s, o.quiz)))
          o.quiz
    ];
    final s = summarize(mine, c.total, q.quiz.passPercent, rule: q.quiz.retakeRule); // c.total has the marks out already
    if (!s.done(newerQuizExists: hasNewer(q.quiz, scanned))) return false;
  }
  return true;
}
