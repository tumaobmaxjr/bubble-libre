/// One student's quizzes, for the report screen, the Students list and the printed card.
library;

import 'class_dashboard.dart' show missedCountsAsZero, summarize;
import 'db.dart';
import 'quiz_data.dart';
import 'tries.dart';

enum ReportResult {
  passed('Passed'),
  below('Below pass'),
  missed('Missed'),
  toCheck('To check'),
  noKey('No key yet'),
  notMatched('Sheet not matched'),
  notScanned('Not scanned'),

  /// Marked by the teacher, with no sheet: nothing is left to do, and the quiz is not held against the student.
  excused('Excused'),
  exempt('Exempt');

  const ReportResult(this.label);
  final String label;
}

/// A class's quizzes in order: oldest first, a tie by the order they were made.
int compareQuizzes(Quiz a, Quiz b) {
  final c = (quizDay(a)?.millisecondsSinceEpoch ?? 0).compareTo(quizDay(b)?.millisecondsSinceEpoch ?? 0);
  return c != 0 ? c : compareMade(a, b);
}

/// A quiz newer than [quiz] is among [scanned], the class's quizzes with an [isOwnScan]: the class has moved on.
bool hasNewer(Quiz quiz, Iterable<Quiz> scanned) => scanned.any((o) => compareQuizzes(o, quiz) > 0);

class ReportRow {
  const ReportRow(this.quiz, this.result, {this.sheetId, this.right, this.total, this.percent, this.tries = 0, this.sheetQuizId, this.asPercent = false, this.countedAt, this.notOnList = false, this.typed = false, this.typedReason});
  final Quiz quiz;
  final ReportResult result;

  /// The counted try's sheet, or the sheet to check; null with no sheet.
  final int? sheetId;
  final double? right, total, percent;

  /// Sheets the student has on the quiz and its retake quizzes.
  final int tries;

  /// The quiz [sheetId] is on: the quiz, or one of its retake quizzes.
  final int? sheetQuizId;

  /// The counted try is on a retake quiz of a different length, so its count can't share a column: show a percent.
  final bool asPercent;

  /// When the counted try was scanned; null with no counted try.
  final DateTime? countedAt;

  /// What the summary shows as the row's date: the counted try's when there are tries, else the quiz's.
  DateTime? get shownDate => tries > 1 && countedAt != null ? countedAt : date;

  DateTime? get date => quizDay(quiz);

  /// No sheet, and added after the class took the quiz: a mark still shows, but they are in none of the quiz's numbers.
  final bool notOnList;

  /// The counted try was typed by the teacher, not scanned; [typedReason] is lost, oral or other, if given.
  final bool typed;
  final String? typedReason;

  /// Missed on a quiz that is Done for the class: [right] and [percent] are 0.
  bool get countsAsZero => result == ReportResult.missed && percent != null;

  /// No sheet from a student the class took the quiz with, and not Done yet: the sheet may still come, so no screen says
  /// Missed. It still counts in "Quizzes taken N of M".
  bool get awaited => result == ReportResult.missed && percent == null;
}

class StudentReport {
  StudentReport(this.student, this.className, this.rows, this.latest, [this.doneQuizzes = const {}]);
  final Student student;
  final String className;

  /// Every quiz the class is on, oldest first.
  final List<ReportRow> rows;

  /// The newest quiz with a sheet from the class, else the newest on the class.
  final Quiz? latest;

  List<ReportRow> get _counted =>
      [for (final r in rows) if (r.result != ReportResult.notScanned && r.result != ReportResult.excused && r.result != ReportResult.exempt) r];

  /// The quizzes Done for the class by the dashboard's rule, never one with an unreadable sheet or retake.
  final Set<int> doneQuizzes;

  /// The rows in the average; no key yet: the score may still change.
  List<ReportRow> get _scored => [for (final r in rows) if (r.result != ReportResult.noKey && r.percent != null) r];

  /// The pass mark the average is held to: the mean of the marks of the quizzes in it, 0 with none.
  int get averageMark => _scored.isEmpty ? 0 : (_scored.fold(0, (a, r) => a + r.quiz.passPercent) / _scored.length).round();

  /// Mean percent of the scored rows.
  double? get average {
    final p = [for (final r in _scored) r.percent!];
    // to 1e-9: a mean of exactly the pass mark can come out a hair under it in floating point
    return p.isEmpty ? null : (p.reduce((a, b) => a + b) / p.length * 1e9).round() / 1e9;
  }

  int get taken => rows.where((r) => r.sheetId != null).length;

  /// Quizzes the class has been scanned for: one nobody has a sheet on yet is not counted against anyone, and neither is an excused or exempt one.
  int get assigned => _counted.length;

  /// The different pass marks of the counted quizzes, low to high.
  List<int> get passPercents => ({for (final r in _counted) r.quiz.passPercent}.toList()..sort());

  /// With different pass marks, a passed or below row says which mark it was held to.
  String resultLabel(ReportRow r) => passPercents.length > 1 && (r.result == ReportResult.passed || r.result == ReportResult.below)
      ? '${r.result.label} (${r.quiz.passPercent}%)'
      : r.notOnList && r.result == ReportResult.notScanned
          ? 'Not on the list yet'
          : r.awaited
              ? ReportResult.notScanned.label
              : r.result.label;

  bool get hasOpenRows => rows.any((r) => const {ReportResult.toCheck, ReportResult.noKey, ReportResult.notMatched}.contains(r.result));
}

/// [classSheets] are every try of the class on the quiz and its retake quizzes; [mark] is the student's, ignored while they have a sheet.
/// [zeroOf] is the quiz's max score when a Missed student counts as 0 on it, else null.
ReportRow _row(Quiz quiz, Student student, List<SheetView> classSheets, String? mark, Map<int, int> sizes, double? zeroOf) {
  final mine = classSheets.where((s) => s.row.studentRowId == student.id).toList()
    ..sort((a, b) => a.row.createdAt != b.row.createdAt ? a.row.createdAt.compareTo(b.row.createdAt) : a.row.id.compareTo(b.row.id));
  if (mine.isEmpty) {
    final marked = mark == 'excused' ? ReportResult.excused : mark == 'exempt' ? ReportResult.exempt : null;
    // Only sheets moved in from another quiz or class: the class is not really on this quiz, so nobody else missed it.
    if (classSheets.isEmpty || classSheets.every((c) => c.row.movedFrom != null)) return ReportRow(quiz, marked ?? ReportResult.notScanned);
    // An unmatched sheet that may be theirs: telling a parent "Missed" could be false.
    final there = wasOnList(quiz, student, classSheets);
    final result = mayBeTheirs(classSheets, student) ? ReportResult.notMatched : marked ?? (there ? ReportResult.missed : ReportResult.notScanned);
    return result == ReportResult.missed && zeroOf != null
        ? ReportRow(quiz, result, right: 0, total: zeroOf, percent: 0)
        : ReportRow(quiz, result, notOnList: !there);
  }
  final counted = countedTry(mine.map(tryOf).toList(), quiz.retakeRule);
  final shown = counted == null ? null : mine.firstWhere((s) => s.row.id == counted.sheetId);
  // A try to check shows first, but the score stays the finished tries'. Its sheet is the one to open.
  final toCheck = mine.where((s) => s.toCheck > 0).lastOrNull;
  final percent = counted?.percent;
  return ReportRow(
    quiz,
    toCheck != null
        ? ReportResult.toCheck
        // a try waiting for a key is open too, as in the dashboard: the counted score may still change
        : percent == null || mine.any((s) => s.toCheck == 0 && s.percent == null)
            ? ReportResult.noKey
            : percent >= quiz.passPercent
                ? ReportResult.passed
                : ReportResult.below,
    sheetId: (toCheck ?? shown ?? mine.last).row.id,
    sheetQuizId: (toCheck ?? shown ?? mine.last).row.quizId,
    asPercent: shown != null && shown.row.quizId != quiz.id && sizes[shown.row.quizId] != sizes[quiz.id],
    countedAt: shown?.row.createdAt,
    right: shown?.score,
    total: shown?.score == null ? null : shown!.grade?.maxScore,
    percent: percent,
    tries: mine.length,
    typed: shown?.typed ?? false,
    typedReason: shown?.typedReason,
  );
}

/// How many questions the quiz has, 0 if its template can't be read (then no try of it can be a percent).
int questionsOf(Quiz q) {
  try {
    return questionCount(templateOf(q));
  } catch (_) {
    return 0;
  }
}

/// The class's quizzes that are columns: a retake quiz is not one, its sheets are tries on its original, if the class is on that too.
List<Quiz> columnQuizzes(List<Quiz> onClass) => [for (final q in onClass) if (q.retakeOf == null || !onClass.any((o) => o.id == q.retakeOf)) q];

/// Every student of the class, or just [only]. The class's students and sheets are read once, whatever the number of quizzes.
Future<List<StudentReport>> _reports(AppDb db, int classListId, {int? only, bool includeRemoved = false, void Function(String)? onBad}) async {
  final className = (await db.getClassList(classListId)).name;
  final onClass = await db.quizzesOfClass(classListId);
  final quizzes = columnQuizzes(onClass);
  final retakes = [for (final q in onClass) if (!quizzes.contains(q)) q];
  if (onBad != null) {
    bool bad(Quiz q) {
      final unreadable = !quizParses(q);
      if (unreadable) onBad('q${q.id}');
      return unreadable;
    }

    quizzes.removeWhere(bad);
    retakes.removeWhere(bad);
  }
  quizzes.sort(compareQuizzes);
  final students = await db.studentsIn(classListId, includeRemoved: true);
  final byId = {for (final s in students) s.id: s};
  final keys = await keysOfAll(db, [...quizzes, ...retakes]);
  // each quiz's sheets and its retake quizzes': the tries
  final home = {for (final q in quizzes) q.id: q.id, for (final q in retakes) q.id: q.retakeOf!};
  final sheets = {for (final q in quizzes) q.id: <SheetView>[]};
  // quizzes with a sheet of the class that is left out as unreadable: it may be anyone's, so nobody there counts as 0
  final classSheets = await db.sheetsOfClass(classListId);
  final unsure = <int>{
    for (final q in onClass)
      if (!quizzes.contains(q) && !retakes.contains(q) && classSheets.any((s) => s.quizId == q.id)) ?q.retakeOf
  };
  for (final r in classSheets) {
    final into = sheets[home[r.quizId]]; // null: a quiz the class is not on, or one that can't be read
    if (into == null) continue;
    if (sheetViewOrNull(r, byId[r.studentRowId], keys[r.quizId]!.of(r.setLetter), onBad) case final v?) {
      into.add(v);
    } else {
      unsure.add(home[r.quizId]!);
    }
  }
  final marks = await db.marksOfClass(classListId);
  final sizes = {for (final q in [...quizzes, ...retakes]) q.id: questionsOf(q)};
  final latest = quizzes.where((q) => sheets[q.id]!.isNotEmpty).lastOrNull ?? quizzes.lastOrNull;
  final active = [for (final s in students) if (s.removedAt == null) s];
  final scanned = [for (final q in quizzes) if (sheets[q.id]!.any((s) => isOwnScan(s, q))) q];
  final done = <int>{};
  double? zeroOf(Quiz q) {
    final k = keys[q.id]!;
    if (k.none || unsure.contains(q.id)) return null;
    final there = [for (final s in active) if (wasOnList(q, s, sheets[q.id]!)) s];
    final marked = markedStudents({for (final s in there) s.id: ?marks[(q.id, s.id)]}, there, sheets[q.id]!);
    final summary = summarize(sheets[q.id]!, there.length, q.passPercent, marked: marked, rule: q.retakeRule, retake: q.retakeOf != null);
    final newer = hasNewer(q, scanned);
    if (summary.done(newerQuizExists: newer)) done.add(q.id);
    return missedCountsAsZero(summary, newerQuizExists: newer) ? k.total ?? maxScoreOf(k.letters.map(k.of).nonNulls.first) : null; // 0 of any set is 0%
  }

  final zeros = {for (final q in quizzes) q.id: zeroOf(q)};
  return [
    for (final s in students)
      if (only == null ? includeRemoved || s.removedAt == null : s.id == only)
        // A removed student was not on the list for later quizzes: only the ones they took.
        StudentReport(s, className, [for (final q in quizzes) _row(q, s, sheets[q.id]!, marks[(q.id, s.id)], sizes, zeros[q.id])].where((r) => s.removedAt == null || r.sheetId != null).toList(), latest, done)
  ];
}

Future<StudentReport> studentReport(AppDb db, int studentRowId) async {
  final s = await (db.select(db.students)..where((r) => r.id.equals(studentRowId))).getSingle();
  return (await _reports(db, s.classListId, only: s.id)).single;
}

/// Every student of the class by name, read in one go for the Students list.
Future<List<StudentReport>> classReports(AppDb db, int classListId, {bool includeRemoved = false, void Function(String)? onBad}) =>
    _reports(db, classListId, includeRemoved: includeRemoved, onBad: onBad);

/// By name, ignoring case and accents, or ID, as text: "0042" finds 004217.
bool matchesStudent(Student s, String query) {
  final q = foldName(query.trim());
  return foldName(s.name).contains(q) || s.studentId.contains(q);
}

/// What deleting a class takes with it; null if it is gone. [scanned] are the [quizzes] holding its sheets.
Future<({String name, int students, int sheets, List<Quiz> quizzes, List<Quiz> scanned})?> classImpact(AppDb db, int classListId) async {
  final list = await (db.select(db.classLists)..where((c) => c.id.equals(classListId))).getSingleOrNull();
  if (list == null) return null;
  final sheets = await (db.select(db.sheets)..where((s) => s.classListId.equals(classListId))).get();
  final ids = {for (final s in sheets) s.quizId};
  final quizzes = await db.quizzesOfClass(classListId);
  return (
    name: list.name,
    students: (await db.studentsIn(classListId)).length,
    sheets: sheets.length,
    quizzes: quizzes,
    scanned: [for (final q in quizzes) if (ids.contains(q.id)) q],
  );
}
