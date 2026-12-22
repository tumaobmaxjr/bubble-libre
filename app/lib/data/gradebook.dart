/// The gradebook: a class's students by its quizzes, from the same rows the Students tab shows.
library;

import '../widgets/charts.dart' show shownPercent;
import 'class_dashboard.dart' show byLastName;
import 'db.dart';
import 'quiz_data.dart' hide byLastName;
import 'report.dart';

enum GradeKind { score, missedZero, notScanned, notOnList, excused, exempt, toCheck, noKey, retakeOtherLength, empty }

/// [score] and [percent] as shown, null unless final; [text] only for a retake of another length.
/// [typed]: the counted try was typed by the teacher.
typedef GradeCell = ({GradeKind kind, num? score, num? percent, bool below, String? text, bool typed});

class GradebookColumn {
  const GradebookColumn({required this.quiz, this.date, this.outOf, required this.passPercent, this.retakeRule, required this.status});
  final Quiz quiz;
  final DateTime? date;
  final num? outOf;
  final int passPercent;

  /// 'highest' or 'latest'; null with no retake quiz.
  final String? retakeRule;

  /// Done, In progress, {n} to check or No key yet.
  final String status;
}

class GradebookRow {
  const GradebookRow({required this.last, required this.first, required this.studentId, required this.cells, this.average, required this.result, required this.removed});
  final String last, first, studentId;
  final List<GradeCell> cells;
  final num? average;

  /// Passed, Below, To check or No scores yet.
  final String result;
  final bool removed;
}

class ClassGradebook {
  const ClassGradebook({
    required this.list,
    required this.columns,
    required this.rows,
    this.averageMark,
    required this.notTaken,
    required this.unreadable,
    required this.unreadableSheets,
    required this.toCheck,
    required this.notMatched,
    required this.noKey,
  });
  final ClassList list;
  final List<GradebookColumn> columns;

  /// Students on the list, then the removed ones with a sheet.
  final List<GradebookRow> rows;

  /// The Average's pass mark, '75%', or "Each quiz's" when the columns differ; null with no column.
  final String? averageMark;

  /// Quizzes on the class with no sheet and no mark.
  final List<String> notTaken;

  /// Quizzes and sheets left out because they can't be read.
  final int unreadable, unreadableSheets;

  /// Cells to check and sheets not matched, by quiz name in column order.
  final Map<String, int> toCheck, notMatched;

  /// Quizzes with no answer key: a column, or a retake quiz whose tries wait for one.
  final List<String> noKey;
}

const GradeCell _empty = (kind: GradeKind.empty, score: null, percent: null, below: false, text: null, typed: false);

GradeCell _word(GradeKind kind) => (kind: kind, score: null, percent: null, below: false, text: null, typed: false);

GradeCell _cell(ReportRow r) {
  switch (r.result) {
    case ReportResult.passed || ReportResult.below:
      final percent = shownPercent(r.percent!, r.quiz.passPercent);
      final below = r.result == ReportResult.below;
      return r.asPercent
          ? (kind: GradeKind.retakeOtherLength, score: null, percent: percent, below: below, text: '${fmtNum(r.right!)}/${fmtNum(r.total!)} retake', typed: r.typed)
          : (kind: GradeKind.score, score: num.parse(fmtNum(r.right!)), percent: percent, below: below, text: null, typed: r.typed);
    case ReportResult.missed:
      return r.countsAsZero ? (kind: GradeKind.missedZero, score: 0, percent: 0, below: true, text: null, typed: false) : _word(GradeKind.notScanned);
    case ReportResult.notScanned:
      return _word(r.notOnList ? GradeKind.notOnList : GradeKind.notScanned);
    case ReportResult.excused:
      return _word(GradeKind.excused);
    case ReportResult.exempt:
      return _word(GradeKind.exempt);
    case ReportResult.toCheck || ReportResult.notMatched:
      return _word(GradeKind.toCheck);
    case ReportResult.noKey:
      return _word(GradeKind.noKey);
  }
}

/// [unread] are the quizzes where a sheet that can't be read is, or may be, this student's: no score there is final.
GradebookRow _studentRow(StudentReport report, List<Quiz> quizzes, Set<int> unread) {
  final rows = {for (final r in report.rows) r.quiz.id: r};
  final cells = [
    for (final q in quizzes)
      if (unread.contains(q.id)) _word(GradeKind.toCheck) else if (rows[q.id] case final r?) _cell(r) else _empty
  ];
  final name = lastFirst(report.student.name);
  final comma = name.indexOf(',');
  num? average;
  var result = 'No scores yet';
  if (cells.any((c) => c.kind == GradeKind.toCheck || c.kind == GradeKind.noKey)) {
    result = 'To check';
  } else if (report.average case final mean?) {
    average = shownPercent(mean, report.averageMark);
    result = average >= report.averageMark ? 'Passed' : 'Below';
  }
  return GradebookRow(
    last: comma < 0 ? name : name.substring(0, comma).trim(),
    first: comma < 0 ? '' : name.substring(comma + 1).trim(),
    studentId: report.student.studentId,
    cells: cells,
    average: average,
    result: result,
    removed: report.student.removedAt != null,
  );
}

Future<ClassGradebook> classGradebook(AppDb db, int classListId) async {
  final list = await db.getClassList(classListId);
  final bad = <String>{};
  final reports = await classReports(db, classListId, includeRemoved: true, onBad: bad.add);
  final onClass = await db.quizzesOfClass(classListId);
  final sheets = await db.sheetsOfClass(classListId);
  final marks = await db.marksOfClass(classListId);

  final quizzes = <Quiz>[];
  final notTaken = <String>[];
  final tries = <int, List<SheetRow>>{};
  final retakes = <int, List<Quiz>>{};
  for (final q in columnQuizzes(onClass).where(quizParses).toList()..sort(compareQuizzes)) {
    retakes[q.id] = [for (final o in onClass) if (o.retakeOf == q.id && quizParses(o)) o];
    // an unreadable retake quiz's sheets too: they are sheets of this column that can't be read
    final ids = {q.id, for (final o in onClass) if (o.retakeOf == q.id) o.id};
    tries[q.id] = [for (final s in sheets) if (ids.contains(s.quizId)) s];
    if (tries[q.id]!.isEmpty && !marks.keys.any((k) => k.$1 == q.id)) {
      notTaken.add(q.name);
    } else {
      quizzes.add(q);
    }
  }

  final lost = {
    for (final q in quizzes) q.id: [for (final s in tries[q.id]!) if (bad.contains('s${s.id}') || bad.contains('q${s.quizId}')) s]
  };
  String? readId(SheetRow x) {
    try {
      return clearlyReadId(x);
    } catch (_) {
      return null; // the part that can't be read: it may be anyone's
    }
  }

  // theirs, or unmatched and so maybe that of anyone on the list who has no sheet there, unless its ID reads as another
  bool mayBeLost(SheetRow x, Student s, int quiz) {
    if (x.studentRowId != null) return x.studentRowId == s.id;
    if (s.removedAt != null || tries[quiz]!.any((t) => t.studentRowId == s.id)) return false;
    final read = readId(x);
    return read == null || studentIdKey(read) == studentIdKey(s.studentId);
  }

  Set<int> unreadOf(Student s) => {for (final q in quizzes) if (lost[q.id]!.any((x) => mayBeLost(x, s, q.id))) q.id};
  final sorted = byLastName(reports);
  final rows = [
    for (final removed in [false, true])
      for (final r in sorted)
        if ((r.student.removedAt != null) == removed)
          // a removed student with no sheet on any column has nothing to show
          if (unreadOf(r.student) case final unread
              when !removed || unread.isNotEmpty || r.rows.any((x) => quizzes.any((q) => q.id == x.quiz.id)))
            _studentRow(r, quizzes, unread)
  ];

  final columns = <GradebookColumn>[];
  final toCheck = <String, int>{}, notMatched = <String, int>{};
  final noKey = <String>[];
  final keys = await keysOfAll(db, onClass.where(quizParses));
  for (final (i, q) in quizzes.indexed) {
    final key = keys[q.id]!;
    final cells = [for (final r in rows) r.cells[i]];
    final open = cells.where((c) => c.kind == GradeKind.toCheck).length;
    final waiting = key.none || cells.any((c) => c.kind == GradeKind.noKey);
    if (waiting) {
      // the quiz or retake quiz with a sheet that waits: a set nobody used needs no key here
      final unkeyed = [
        for (final o in [q, ...retakes[q.id]!])
          if (tries[q.id]!.any((s) => s.quizId == o.id && keys[o.id]!.of(s.setLetter) == null)) o.name
      ];
      noKey.addAll(key.none || unkeyed.isEmpty ? [q.name] : unkeyed);
    }
    if (open > 0) toCheck[q.name] = (toCheck[q.name] ?? 0) + open;
    final unmatched = tries[q.id]!.where((s) => s.studentRowId == null).length;
    if (unmatched > 0) notMatched[q.name] = (notMatched[q.name] ?? 0) + unmatched;

    columns.add(GradebookColumn(
      quiz: q,
      date: quizDay(q),
      outOf: switch (key.total) { null => null, final t => num.parse(fmtNum(t)) },
      passPercent: q.passPercent,
      retakeRule: retakes[q.id]!.isEmpty ? null : q.retakeRule == 'highest' ? 'highest' : 'latest',
      status: waiting ? 'No key yet' : open > 0 ? '$open to check' : reports.any((r) => r.doneQuizzes.contains(q.id)) ? 'Done' : 'In progress',
    ));
  }

  final passMarks = {for (final q in quizzes) q.passPercent};
  return ClassGradebook(
    list: list,
    columns: columns,
    rows: rows,
    averageMark: passMarks.isEmpty ? null : passMarks.length == 1 ? '${passMarks.single}%' : "Each quiz's",
    notTaken: notTaken,
    unreadable: bad.where((b) => b.startsWith('q')).length,
    unreadableSheets: bad.where((b) => b.startsWith('s')).length,
    toCheck: toCheck,
    notMatched: notMatched,
    noKey: noKey,
  );
}

/// One class, or every class by name.
Future<List<ClassGradebook>> gradebooks(AppDb db, {int? classListId}) async => [
      for (final id in classListId != null ? [classListId] : [for (final c in await db.allClassLists()) c.id]) await classGradebook(db, id)
    ];

/// What the confirm sheet says is not final, across every tab: a quiz shared by classes is named once.
({int toCheck, List<String> toCheckQuizzes, List<String> noKey, bool noColumns}) openCells(List<ClassGradebook> books) => (
      toCheck: books.expand((b) => b.toCheck.values).fold(0, (a, b) => a + b),
      toCheckQuizzes: {for (final b in books) ...b.toCheck.keys}.toList(),
      noKey: {for (final b in books) ...b.noKey}.toList(),
      noColumns: books.every((b) => b.columns.isEmpty),
    );
