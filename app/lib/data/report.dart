/// One student's quizzes, for the report screen, the Students list and the printed card.
library;

import 'db.dart';
import 'quiz_data.dart';

enum ReportResult {
  passed('Passed'),
  below('Below pass'),
  missed('Missed'),
  toCheck('To check'),
  noKey('No key yet'),
  notMatched('Sheet not matched'),
  notScanned('Not scanned yet');

  const ReportResult(this.label);
  final String label;
}

class ReportRow {
  const ReportRow(this.quiz, this.result, {this.sheetId, this.right, this.total, this.percent});
  final Quiz quiz;
  final ReportResult result;
  final int? sheetId;
  final double? right, total, percent;

  DateTime? get date => quizDay(quiz);
}

class StudentReport {
  StudentReport(this.student, this.className, this.rows, this.latest);
  final Student student;
  final String className;

  /// Every quiz the class is on, oldest first.
  final List<ReportRow> rows;

  /// The newest quiz with a sheet from the class, else the newest on the class.
  final Quiz? latest;

  List<ReportRow> get _counted => [for (final r in rows) if (r.result != ReportResult.notScanned) r];

  /// Mean percent of the scored rows.
  double? get average {
    final p = [for (final r in rows) ?r.percent];
    return p.isEmpty ? null : p.reduce((a, b) => a + b) / p.length;
  }

  int get taken => rows.where((r) => r.sheetId != null).length;

  /// Quizzes the class has been scanned for: one nobody has a sheet on yet is not counted against anyone.
  int get assigned => _counted.length;

  /// The different pass marks of the counted quizzes, low to high.
  List<int> get passPercents => ({for (final r in _counted) r.quiz.passPercent}.toList()..sort());

  /// With different pass marks, a passed or below row says which mark it was held to.
  String resultLabel(ReportRow r) => passPercents.length > 1 && (r.result == ReportResult.passed || r.result == ReportResult.below)
      ? '${r.result.label} (${r.quiz.passPercent}%)'
      : r.result.label;

  bool get hasOpenRows => rows.any((r) => const {ReportResult.toCheck, ReportResult.noKey, ReportResult.notMatched}.contains(r.result));
}

ReportRow _row(Quiz quiz, Student student, List<SheetView> classSheets) {
  final s = classSheets.where((s) => s.row.studentRowId == student.id).lastOrNull;
  if (s == null) {
    if (classSheets.isEmpty) return ReportRow(quiz, ReportResult.notScanned);
    // An unmatched sheet that may be theirs: telling a parent "Missed" could be false.
    final maybeTheirs = classSheets.any((c) {
      final read = clearlyReadId(c.row);
      return c.row.studentRowId == null && (read == null || studentIdKey(read) == studentIdKey(student.studentId));
    });
    return ReportRow(quiz, maybeTheirs ? ReportResult.notMatched : ReportResult.missed);
  }
  final percent = s.percent;
  return ReportRow(
    quiz,
    s.toCheck > 0
        ? ReportResult.toCheck
        : percent == null
            ? ReportResult.noKey
            : percent >= quiz.passPercent
                ? ReportResult.passed
                : ReportResult.below,
    sheetId: s.row.id,
    right: s.score,
    total: s.score == null ? null : s.grade?.maxScore,
    percent: percent,
  );
}

/// Every student of the class, or just [only]. The class's students and sheets are read once, whatever the number of quizzes.
Future<List<StudentReport>> _reports(AppDb db, int classListId, {int? only, bool includeRemoved = false, void Function(String)? onBad}) async {
  final className = (await db.getClassList(classListId)).name;
  final quizzes = await db.quizzesOfClass(classListId);
  if (onBad != null) {
    quizzes.removeWhere((q) {
      final bad = !quizParses(q);
      if (bad) onBad('q${q.id}');
      return bad;
    });
  }
  int when(Quiz q) => quizDay(q)?.millisecondsSinceEpoch ?? 0;
  DateTime made(Quiz q) => q.createdAt ?? DateTime(0); // ids are random: made-order is createdAt
  quizzes.sort((a, b) {
    for (final c in [when(a).compareTo(when(b)), made(a).compareTo(made(b)), a.name.compareTo(b.name), a.id.compareTo(b.id)]) {
      if (c != 0) return c;
    }
    return 0;
  });
  final students = await db.studentsIn(classListId, includeRemoved: true);
  final byId = {for (final s in students) s.id: s};
  final keys = {for (final q in quizzes) q.id: keyOf(q)};
  final sheets = {for (final q in quizzes) q.id: <SheetView>[]};
  for (final r in await db.sheetsOfClass(classListId)) {
    if (!sheets.containsKey(r.quizId)) continue;
    if (sheetViewOrNull(r, byId[r.studentRowId], keys[r.quizId], onBad) case final v?) sheets[r.quizId]!.add(v);
  }
  final latest = quizzes.where((q) => sheets[q.id]!.isNotEmpty).lastOrNull ?? quizzes.lastOrNull;
  return [
    for (final s in students)
      if (only == null ? includeRemoved || s.removedAt == null : s.id == only)
        // A removed student was not on the list for later quizzes: only the ones they took.
        StudentReport(s, className, [for (final q in quizzes) _row(q, s, sheets[q.id]!)].where((r) => s.removedAt == null || r.sheetId != null).toList(), latest)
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
