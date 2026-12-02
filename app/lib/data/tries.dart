/// Which try counts when a student has more than one sheet on a quiz, on the quiz itself or on its retake quizzes.
library;

import 'db.dart';
import 'quiz_data.dart';

/// One sheet of a student on a quiz or on one of its retake quizzes.
class Try {
  const Try({required this.sheetId, required this.quizId, required this.createdAt, this.percent, required this.settled});
  final int sheetId, quizId;
  final DateTime createdAt;

  /// Of the quiz it was scored on, so tries on quizzes of different lengths compare.
  final double? percent;

  /// Nothing left to check and a score: only a settled try can count.
  final bool settled;
}

Try tryOf(SheetView v) =>
    Try(sheetId: v.row.id, quizId: v.row.quizId, createdAt: v.row.createdAt, percent: v.percent, settled: v.toCheck == 0 && v.percent != null);

/// The try that counts under [rule] ('highest', else latest), or null if none is settled: a try still to check, or with no key
/// yet, never counts, and neither hides a finished one nor wins over it. A tie goes to the later try.
Try? countedTry(List<Try> tries, String? rule) {
  final done = [for (final t in tries) if (t.settled && t.percent != null) t];
  if (done.isEmpty) return null;
  return done.reduce((a, b) {
    // percents reached by different sums can differ in the last digits: that is still a tie
    final byScore = rule == 'highest' && (a.percent! - b.percent!).abs() > 1e-9 ? a.percent!.compareTo(b.percent!) : 0;
    final byTime = a.createdAt.compareTo(b.createdAt);
    return (byScore != 0 ? byScore : byTime != 0 ? byTime : a.sheetId.compareTo(b.sheetId)) >= 0 ? a : b;
  });
}

/// [sheets] in try order: oldest first, a tie by id, as [triesFor] lists them. Ids are random, so id alone is not the order.
List<SheetRow> inTryOrder(Iterable<SheetRow> sheets) => sheets.toList()
  ..sort((a, b) {
    final c = a.createdAt.compareTo(b.createdAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// The student's sheets in try order across the original of [quizId] (itself, if it is not a retake quiz) and all its retake quizzes.
Future<List<SheetRow>> sheetsOfStudent(AppDb db, int quizId, int studentRowId) async {
  final root = (await db.getQuiz(quizId))?.retakeOf ?? quizId;
  return inTryOrder([
    for (final id in [root, for (final q in await db.retakesOf(root)) q.id])
      for (final r in await db.sheetsFor(id))
        if (r.studentRowId == studentRowId) r
  ]);
}

/// The student's sheets on the quiz and on every quiz with `retake_of == quizId`, oldest first.
Future<List<Try>> triesFor(AppDb db, int quizId, int studentRowId) async {
  final student = await (db.select(db.students)..where((s) => s.id.equals(studentRowId))).getSingleOrNull();
  final quizzes = [?await db.getQuiz(quizId), ...await db.retakesOf(quizId)];
  final out = [
    for (final q in quizzes)
      for (final r in await db.sheetsFor(q.id))
        if (r.studentRowId == studentRowId) tryOf(SheetView(r, student, keyOf(q)))
  ];
  return out..sort((a, b) {
    final c = a.createdAt.compareTo(b.createdAt);
    return c != 0 ? c : a.sheetId.compareTo(b.sheetId);
  });
}

/// The quiz's sheets and those of its retake quizzes: every try of every student, for counting.
Future<List<SheetView>> triesOfQuiz(AppDb db, Quiz quiz, {int? classListId, Map<int, Student>? students, void Function(String)? onBad}) async {
  final byId = students ?? {for (final s in await db.allStudents(includeRemoved: true)) s.id: s};
  return [
    for (final q in [quiz, ...await db.retakesOf(quiz.id)]) ...await sheetViews(db, q, classListId: classListId, students: byId, onBad: onBad),
  ];
}

/// The sheet that counts for each student under [rule]. A student with nothing settled has none; sheets not matched to a student
/// have none either: they count for nobody.
List<SheetView> countedSheets(List<SheetView> sheets, String? rule) {
  final byStudent = <int, List<SheetView>>{};
  for (final s in sheets) {
    if (s.student case final st?) (byStudent[st.id] ??= []).add(s);
  }
  return [
    for (final mine in byStudent.values)
      if (countedTry([for (final s in mine) tryOf(s)], rule) case final t?) mine.firstWhere((s) => s.row.id == t.sheetId)
  ];
}

/// How many students on the list have a sheet: 2 tries are 1 scanned.
int scannedStudents(Iterable<SheetView> sheets) => {for (final s in sheets) if (s.onList) s.student!.id}.length;

/// Marked students of one class who count as marked on a quiz: on the list, with no sheet on it (a sheet overrides the mark).
int markedStudents(Map<int, String> marks, Iterable<Student> classStudents, Iterable<SheetView> sheets) {
  final withSheet = {for (final s in sheets) if (s.onList) s.student!.id};
  return classStudents.where((s) => s.removedAt == null && marks.containsKey(s.id) && !withSheet.contains(s.id)).length;
}
