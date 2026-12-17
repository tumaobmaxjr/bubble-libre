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
  final keys = await keysOfAll(db, quizzes);
  final out = [
    for (final q in quizzes)
      for (final r in await db.sheetsFor(q.id))
        if (r.studentRowId == studentRowId) tryOf(SheetView(r, student, keys[q.id]!.of(r.setLetter)))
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
      // a try waiting for a key could be the higher one, so the student has no counted score yet (0 silent errors)
      if (!mine.any((s) => s.toCheck == 0 && s.percent == null))
        if (countedTry([for (final s in mine) tryOf(s)], rule) case final t?) mine.firstWhere((s) => s.row.id == t.sheetId)
  ];
}

/// How many students on the list have a scanned sheet: 2 tries are 1 scanned, and a typed result is not a scan.
int scannedStudents(Iterable<SheetView> sheets) => {for (final s in sheets) if (s.onList && !s.typed) s.student!.id}.length;

/// How many students on the list have a result, scanned or typed.
int studentsWithResult(Iterable<SheetView> sheets) => {for (final s in sheets) if (s.onList) s.student!.id}.length;

/// Students with a typed result and no scan, from the two counts: what " · n typed" says after a scanned counter.
int typedOnly(int withResult, int scanned) => withResult > scanned ? withResult - scanned : 0;

/// " · 2 typed", or nothing: said after every "N of M scanned" counter, which counts scans only.
String typedSuffix(int typed) => typed > 0 ? ' · $typed typed' : '';

/// May this unmatched sheet be [s]'s: unread or read as their ID? The report then says "Sheet not matched", not "Missed" or marked.
bool mayBeTheirs(Iterable<SheetView> classSheets, Student s) => classSheets.any((c) {
      final read = clearlyReadId(c.row);
      return c.row.studentRowId == null && (read == null || studentIdKey(read) == studentIdKey(s.studentId));
    });

/// Marked students of one class whose mark holds on a quiz, as the report reads it: on the list, with no sheet of their own (a sheet
/// overrides the mark) and no unmatched sheet that may be theirs. [sheets] are every try of the class on the quiz and its retake quizzes.
Set<int> markedIds(Map<int, String> marks, Iterable<Student> classStudents, Iterable<SheetView> sheets) {
  final all = sheets.toList();
  final withSheet = {for (final s in all) s.row.studentRowId};
  final onlyMoved = all.isNotEmpty && all.every((s) => s.row.movedFrom != null); // the class is not really on the quiz: nobody else missed it
  return {
    for (final s in classStudents)
      if (s.removedAt == null && marks.containsKey(s.id) && !withSheet.contains(s.id) && (onlyMoved || !mayBeTheirs(all, s))) s.id
  };
}

int markedStudents(Map<int, String> marks, Iterable<Student> classStudents, Iterable<SheetView> sheets) =>
    markedIds(marks, classStudents, sheets).length;

/// One student's row on Results: the try that counts (else the latest) and the try to check, if any: Check wins the row.
/// [noKey]: a try waits for a key, so no score shows: it could be the higher one.
typedef ResultRow = ({SheetView shown, SheetView? check, int tries, bool noKey});

/// What Results shows for a class on a quiz family, counted by student and never by sheet.
typedef ResultsView = ({
  List<ResultRow> rows,
  List<SheetView> counted,
  List<Student> students,
  List<Student> missing,
  List<Student> marked,
  int scanned,
});

/// [tries] are every sheet of the class on the original and its retake quizzes; [marks] are the original's.
ResultsView resultsOf(List<SheetView> tries, List<Student> classStudents, Map<int, String> marks, String? rule) {
  bool waitsForKey(SheetView s) => s.toCheck == 0 && s.percent == null;
  final noKey = {for (final s in tries) if (s.student != null && waitsForKey(s)) s.student!.id};
  // a student with a try waiting for a key has no score, as in the report: it is left out of the stats too
  final counted = [for (final c in countedSheets(tries, rule)) if (!noKey.contains(c.student!.id)) c];
  final markedSet = markedIds(marks, classStudents, tries);
  final students = [for (final s in classStudents) if (!markedSet.contains(s.id)) s];
  final withSheet = {for (final s in tries) s.row.studentRowId};
  final mine = <int, List<SheetView>>{};
  for (final s in tries) {
    if (s.student case final st?) (mine[st.id] ??= []).add(s);
  }
  final rows = <ResultRow>[
    for (final list in mine.values)
      () {
        final ordered = [...list]..sort((a, b) => a.row.createdAt != b.row.createdAt ? a.row.createdAt.compareTo(b.row.createdAt) : a.row.id.compareTo(b.row.id));
        final id = ordered.first.student!.id;
        final count = counted.where((c) => c.student!.id == id).firstOrNull;
        return (shown: count ?? ordered.last, check: ordered.where((s) => s.toCheck > 0).lastOrNull, tries: ordered.length, noKey: noKey.contains(id));
      }(),
    for (final s in tries) if (s.student == null) (shown: s, check: s, tries: 1, noKey: false), // a sheet no student owns yet: it has to be checked
  ];
  final order = byLastName([for (final r in rows) r.shown]);
  return (
    rows: [for (final s in order) rows.firstWhere((r) => r.shown.row.id == s.row.id)],
    counted: counted,
    students: students,
    missing: _byLastName([for (final s in students) if (!withSheet.contains(s.id)) s]),
    marked: _byLastName([for (final s in classStudents) if (markedSet.contains(s.id)) s]),
    scanned: scannedStudents(tries),
  );
}

/// "Last, First" order, as the rows show names; ties by the whole name, then id.
List<Student> _byLastName(List<Student> students) => students
  ..sort((a, b) {
    final c = lastNameKey(a.name).compareTo(lastNameKey(b.name));
    if (c != 0) return c;
    final n = compareNames(a.name, b.name);
    return n != 0 ? n : a.id.compareTo(b.id);
  });

/// One try in the tries list.
typedef TryEntry = ({int number, SheetView sheet, Quiz quiz, bool counts});

/// A student's tries on a quiz family, oldest first, numbered across the quizzes.
typedef TriesList = ({Student student, Quiz original, String? rule, List<TryEntry> entries});

Future<TriesList?> triesList(AppDb db, int quizId, int studentRowId) async {
  final student = await (db.select(db.students)..where((s) => s.id.equals(studentRowId))).getSingleOrNull();
  final root = (await db.getQuiz(quizId))?.retakeOf ?? quizId;
  final original = await db.getQuiz(root);
  if (student == null || original == null) return null;
  final quizzes = {for (final q in [original, ...await db.retakesOf(root)]) q.id: q};
  final sheets = await sheetsOfStudent(db, root, studentRowId);
  final keys = await keysOfAll(db, quizzes.values);
  final views = [for (final r in sheets) SheetView(r, student, keys[r.quizId]!.of(r.setLetter))];
  final counted = countedTry([for (final v in views) tryOf(v)], original.retakeRule);
  return (
    student: student,
    original: original,
    rule: original.retakeRule,
    entries: [for (final (i, v) in views.indexed) (number: i + 1, sheet: v, quiz: quizzes[v.row.quizId]!, counts: v.row.id == counted?.sheetId)],
  );
}
