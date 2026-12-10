/// The rules behind the class dashboard: cell states, Done, absent, Missing and the summary bar.
/// Plain Dart, no Flutter: each rule is tested on its own.
library;

import 'db.dart' show compareNames, lastNameKey;
import 'quiz_data.dart' show QuizSummary, SheetView, isOwnScan;
import 'report.dart';
import 'stats.dart';
import 'tries.dart';

/// By last name, then by the whole name, then by id (List.sort is not stable).
List<StudentReport> byLastName(Iterable<StudentReport> reports) => [...reports]
  ..sort((a, b) {
    final c = lastNameKey(a.student.name).compareTo(lastNameKey(b.student.name));
    if (c != 0) return c;
    final n = compareNames(a.student.name, b.student.name);
    return n != 0 ? n : a.student.id.compareTo(b.student.id);
  });

/// How a list is sorted: by name ([scoreOf] null), or by the score on the quiz with that id. [down] is Z to A or highest first.
typedef ColumnSort = ({int? scoreOf, bool down});

/// Sorted by Student, A to Z: how every list opens.
const ColumnSort defaultSort = (scoreOf: null, down: false);

/// [items] by [sort], ties in No. order (by last name, as given). A row with no name ([name] null) or no score comes last, both ways.
List<T> sortStudents<T>(Iterable<T> items, ColumnSort sort, ({String? name, num? score}) Function(T) of) {
  int byName(String? a, String? b) {
    if (a == null || b == null) return a == b ? 0 : (a == null ? 1 : -1);
    final c = lastNameKey(a).compareTo(lastNameKey(b));
    return c != 0 ? c : compareNames(a, b);
  }

  final byScore = sort.scoreOf != null;
  final list = [for (final (i, item) in items.indexed) (i: i, item: item, keys: of(item))];
  list.sort((a, b) {
    final x = a.keys.score, y = b.keys.score;
    var c = 0;
    if (!byScore) {
      c = byName(a.keys.name, b.keys.name);
      if (c != 0 && a.keys.name != null && b.keys.name != null && sort.down) c = -c;
    } else if (x == null || y == null) {
      c = x == y ? 0 : (x == null ? 1 : -1); // no score last, both ways
    } else {
      c = x.compareTo(y);
      if (sort.down) c = -c;
    }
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
    int? withResult,
    required this.toCheck,
    required this.counted,
    required this.passed,
    required this.unscored,
    this.onlyMoved = false,
    this.scoredAverage,
    this.marked = 0,
    this.retake = false,
  }) : withResult = withResult ?? scanned;

  /// Students on the class list, less the [marked] ones.
  final int total;

  /// Students excused or exempt with no sheet: in neither [total] nor [scanned].
  final int marked;

  /// Students on the list with a scanned sheet: the "N of M scanned" counter.
  final int scanned;

  /// Students on the list with a result, scanned or typed: Not scanned, Done and absent count from it.
  final int withResult;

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

  int get notScanned => total > withResult ? total - withResult : 0;

  /// Done: nothing left to check, nothing waiting for a key, a sheet from someone, and either every student has
  /// a sheet or a newer quiz with a sheet from the class exists, so the rest are absent.
  bool done({required bool newerQuizExists}) =>
      !onlyMoved && toCheck == 0 && unscored == 0 && withResult > 0 && (notScanned == 0 || newerQuizExists);

  /// "Absent" is only said of a Done quiz.
  int absent({required bool newerQuizExists}) => done(newerQuizExists: newerQuizExists) ? notScanned : 0;

  /// Students with a typed result and no scan.
  int get typed => typedOnly(withResult, scanned);

  /// "40 of 40 scanned", or "38 scanned, 2 absent" once Done.
  String scannedText({required bool newerQuizExists}) {
    final gone = absent(newerQuizExists: newerQuizExists);
    return gone > 0 ? '$scanned scanned, $gone absent${typedSuffix(typed)}' : '$scanned of $total scanned${typedSuffix(typed)}';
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
    scanned: byStudent.values.where((t) => t.any((s) => !s.typed)).length,
    withResult: byStudent.length,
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
