/// Missed counts as 0 once the class's quiz is Done (quick wins design, section 5).
library;

import 'dart:io';

import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart' show wereThere;
import 'report_test.dart' show joinsTomorrow, quizFor, sheetFor;

void main() {
  late AppDb db;
  late int cls, ana, ben, cy, q1;

  setUp(() async {
    db = AppDb.memory();
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
    cy = await db.addStudent(classListId: cls, studentId: '004219', name: 'Cy Lim');
    q1 = await quizFor(db, 'Math Quiz 1', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q1, cls, ana, 16); // 80, passed
    await sheetFor(db, q1, cls, ben, 10); // 50, below
  });
  tearDown(() => db.close());

  /// A newer quiz with a sheet from the class: Math Quiz 1 is Done.
  Future<int> newer({int? classId, int? student}) async {
    final q = await quizFor(db, 'Math Quiz 2', classId ?? cls, DateTime(2026, 9, 2));
    await sheetFor(db, q, classId ?? cls, student ?? ana, 20);
    return q;
  }

  Future<ReportRow> rowOf(int student, int quiz) async => (await studentReport(db, student)).rows.singleWhere((r) => r.quiz.id == quiz);
  Future<(ClassQuizSummary, bool)> dash(int quiz, [int? classId]) async {
    final e = (await loadDashboard(db, classId ?? cls)).quizzes.singleWhere((e) => e.quiz.id == quiz);
    return (e.summary, e.newerExists);
  }

  test('not Done: Missed is left out of the student average, the class average and the passed count', () async {
    final r = await studentReport(db, cy);
    expect(r.rows.single.result, ReportResult.missed);
    expect((r.rows.single.countsAsZero, r.rows.single.percent, r.average), (false, null, null));
    final (s, n) = await dash(q1);
    expect((s.zeros(newerQuizExists: n), s.passed, s.passedOutOf(newerQuizExists: n)), (0, 1, 2));
    expect(s.average(newerQuizExists: n), 65);
  });

  test('Done: Missed is 0 of the max score, in the student and class averages, and below pass in "passed of"', () async {
    await newer();
    final row = await rowOf(cy, q1);
    expect(row.result, ReportResult.missed);
    expect((row.countsAsZero, row.right, row.total, row.percent), (true, 0, 20, 0));
    expect((await studentReport(db, cy)).average, 0);
    final (s, n) = await dash(q1);
    expect((s.zeros(newerQuizExists: n), s.passed, s.passedOutOf(newerQuizExists: n)), (1, 1, 3));
    expect(s.average(newerQuizExists: n), closeTo(130 / 3, 1e-9));
    expect(s.below, 1); // the bar keeps absent in its own segment
    expect(s.notScanned, 1);
  });

  test('classStats takes the zeros into the average, the count, the bands and so below pass', () async {
    final sheets = await sheetViews(db, (await db.getQuiz(q1))!);
    final st = classStats(sheets, 70, zeros: 2);
    expect((st.passed, st.counted, st.mps), (1, 4, 32.5));
    expect(st.resultBands, [2, 1, 0, 1, 0]);
  });

  test('Excused and Exempt are never a 0, Done or not', () async {
    for (final mark in ['excused', 'exempt']) {
      await db.setMark(q1, cy, mark);
      expect((await rowOf(cy, q1)).countsAsZero, isFalse);
      expect((await studentReport(db, cy)).average, isNull);
    }
    await newer();
    expect((await rowOf(cy, q1)).countsAsZero, isFalse);
    final (s, n) = await dash(q1);
    expect((s.zeros(newerQuizExists: n), s.average(newerQuizExists: n)), (0, 65));
  });

  test('a shared quiz: only the Done class counts its Missed as 0', () async {
    final other = await db.addClassList('Grade 9');
    final dee = await db.addStudent(classListId: other, studentId: '004300', name: 'Dee Tan');
    final eve = await db.addStudent(classListId: other, studentId: '004301', name: 'Eve Uy');
    await db.setQuizClasses(q1, [cls, other]);
    await sheetFor(db, q1, other, dee, 20);
    await newer();
    expect((await rowOf(cy, q1)).countsAsZero, isTrue);
    expect((await rowOf(eve, q1)).countsAsZero, isFalse);
    final (s, n) = await dash(q1, other);
    expect((s.zeros(newerQuizExists: n), s.average(newerQuizExists: n)), (0, 100));
  });

  test('Missed then scanned: the score replaces the 0; a make-up still to check takes the others out again', () async {
    final dee = await db.addStudent(classListId: cls, studentId: '004220', name: 'Dee Tan');
    await wereThere(db);
    await newer();
    expect((await rowOf(dee, q1)).countsAsZero, isTrue);
    final late = await sheetFor(db, q1, cls, cy, 18, flagged: true);
    expect((await rowOf(dee, q1)).countsAsZero, isFalse);
    expect((await studentReport(db, dee)).average, isNull);
    await db.deleteSheet(late);
    await sheetFor(db, q1, cls, cy, 18);
    expect((await rowOf(cy, q1)).percent, 90);
    expect((await rowOf(dee, q1)).countsAsZero, isTrue);
  });

  test('Excused later takes the 0 out, and clearing the mark brings it back', () async {
    await newer();
    await db.setMark(q1, cy, 'excused');
    expect((await studentReport(db, cy)).average, isNull);
    await db.setMark(q1, cy, null);
    expect((await studentReport(db, cy)).average, 0);
  });

  test('a removed student has no row and no 0; removing the last unscanned one makes the quiz Done with nobody Missed', () async {
    await db.removeStudent(cy);
    final (s, n) = await dash(q1);
    expect((s.done(newerQuizExists: n), s.zeros(newerQuizExists: n)), (true, 0));
    await newer();
    final removed = (await classReports(db, cls, includeRemoved: true)).singleWhere((r) => r.student.id == cy);
    expect(removed.rows, isEmpty);
  });

  test('a retake quiz never makes a 0, and a try on it means not Missed on the original', () async {
    final retake = await quizFor(db, 'Retake 1', cls, DateTime(2026, 9, 1, 1));
    await (db.update(db.quizzes)..where((q) => q.id.equals(retake))).write(QuizzesCompanion(retakeOf: Value(q1)));
    await sheetFor(db, retake, cls, cy, 20);
    await newer();
    expect((await rowOf(cy, q1)).result, ReportResult.passed);

    // a class on the retake but not its original: the retake is a column of its own, and never Done on its own
    final other = await db.addClassList('Grade 9');
    final dee = await db.addStudent(classListId: other, studentId: '004300', name: 'Dee Tan');
    final eve = await db.addStudent(classListId: other, studentId: '004301', name: 'Eve Uy');
    await db.setQuizClasses(retake, [other]);
    await sheetFor(db, retake, other, dee, 20);
    await newer(classId: other, student: dee);
    expect((await rowOf(eve, retake)).countsAsZero, isFalse);
    final (s, n) = await dash(retake, other);
    expect(s.zeros(newerQuizExists: n), 0);
  });

  test('Home and the dashboard agree on "newer" for two quizzes of the same day', () async {
    final q2 = await quizFor(db, 'Math Quiz 2', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q2, cls, ana, 20);
    expect((await rowOf(cy, q1)).countsAsZero, isTrue);
    final all = await quizSummaries(db);
    expect(doneOnHome(all.singleWhere((q) => q.quiz.id == q1), all), isTrue);
  });

  test('a database written before this change opens, with averages by the new rule', () async {
    await newer();
    final dir = Directory.systemTemp.createTempSync('missed_zero');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/old.sqlite');
    await db.backupTo(file.path); // same version 7 file: nothing about Missed = 0 is stored
    final old = AppDb.open(file);
    addTearDown(old.close);
    expect((await studentReport(old, cy)).average, 0);
  });

  test('a late joiner is never a 0: a dash, out of that quiz\'s total on the dashboard and Home', () async {
    final dee = await db.addStudent(classListId: cls, studentId: '004220', name: 'Dee Tan');
    await joinsTomorrow(db, dee);
    await newer();
    final row = await rowOf(dee, q1);
    expect((row.result, row.notOnList, row.countsAsZero), (ReportResult.notScanned, true, false));
    expect((await studentReport(db, dee)).average, isNull);
    final (s, n) = await dash(q1);
    expect((s.total, s.zeros(newerQuizExists: n), s.passedOutOf(newerQuizExists: n)), (3, 1, 3));
    var all = await quizSummaries(db);
    var home = all.singleWhere((q) => q.quiz.id == q1);
    expect((home.classes.single.total, doneOnHome(home, all)), (3, true));
    // everyone who was there has a sheet: Done with no newer quiz needed, and nobody Missed
    await sheetFor(db, q1, cls, cy, 18);
    all = await quizSummaries(db);
    home = all.singleWhere((q) => q.quiz.id == q1);
    expect((home.classes.single.total, home.classes.single.left), (3, 0));
    // a make-up sheet counts like anyone's
    await sheetFor(db, q1, cls, dee, 20);
    expect((await rowOf(dee, q1)).percent, 100);
    expect((await dash(q1)).$1.total, 4);
  });

  test('a late joiner\'s mark is kept and counted in neither number', () async {
    final dee = await db.addStudent(classListId: cls, studentId: '004220', name: 'Dee Tan');
    await joinsTomorrow(db, dee);
    await db.setMark(q1, dee, 'excused');
    expect((await rowOf(dee, q1)).result, ReportResult.excused);
    final (s, _) = await dash(q1);
    expect((s.total, s.marked), (3, 0));
    expect((await quizSummaries(db)).single.classes.single.total, 3);
  });

  /// Cy joined on [joined], the class took Math Quiz 1 on Sep 1, Cy was removed on [removed] and is added again now.
  Future<void> rejoins({required DateTime joined, required DateTime removed}) async {
    await db.update(db.sheets).write(SheetsCompanion(createdAt: Value(DateTime(2026, 9, 1, 10))));
    await (db.update(db.students)..where((s) => s.id.equals(cy))).write(StudentsCompanion(addedAt: Value(joined)));
    await db.removeStudent(cy);
    await (db.update(db.students)..where((s) => s.id.equals(cy))).write(StudentsCompanion(removedAt: Value(removed)));
    expect(await db.addStudent(classListId: cls, studentId: '004219', name: 'Cy Lim'), cy);
    final back = (await db.studentsIn(cls)).singleWhere((s) => s.id == cy);
    expect((back.addedAt, back.leftAt, back.backAt != null), (joined, removed, true));
    await newer();
  }

  test('removed, then added again: a quiz taken before the removal keeps its 0', () async {
    await rejoins(joined: DateTime(2026, 8, 1), removed: DateTime(2026, 9, 10));
    expect((await rowOf(cy, q1)).countsAsZero, isTrue);
    expect((await dash(q1)).$1.total, 3);
  });

  test('removed, then added again: not on the list for a quiz taken while away', () async {
    await rejoins(joined: DateTime(2026, 8, 1), removed: DateTime(2026, 8, 15));
    expect((await rowOf(cy, q1)).notOnList, isTrue);
    expect((await dash(q1)).$1.total, 2);
    // a quiz taken after coming back counts again
    final back = (await db.studentsIn(cls)).singleWhere((s) => s.id == cy);
    final q = await quizFor(db, 'Math Quiz 3', cls, DateTime(2026, 9, 3));
    final sheet = await sheetFor(db, q, cls, ana, 20);
    await (db.update(db.sheets)..where((s) => s.id.equals(sheet))).write(SheetsCompanion(createdAt: Value(back.backAt!.add(const Duration(days: 1)))));
    final quiz = (await db.getQuiz(q))!;
    expect(wasOnList(quiz, back, await sheetViews(db, quiz)), isTrue);
  });

  test('a late joiner removed and added again is still not on the list for the quiz taken before they joined', () async {
    await rejoins(joined: DateTime(2026, 9, 5), removed: DateTime(2026, 9, 10));
    expect((await rowOf(cy, q1)).notOnList, isTrue);
    expect((await dash(q1)).$1.total, 2);
  });

  test('a roster added after scanning: the class\'s first roster was there all along', () async {
    final late = await db.addClassList('Grade 9');
    final a = await quizFor(db, 'Quiz A', late, DateTime(2026, 9, 1));
    await sheetFor(db, a, late, null, 20, id: '004300');
    final b = await quizFor(db, 'Quiz B', late, DateTime(2026, 9, 2));
    await sheetFor(db, b, late, null, 20, id: '004300');
    await db.update(db.sheets).write(SheetsCompanion(createdAt: Value(DateTime(2026, 9, 3)))); // scanned well before the import
    final ids = await db.addStudents(late, [(studentId: '004300', name: 'Dee Tan'), (studentId: '004301', name: 'Eve Uy'), (studentId: '004302', name: 'Fay Go')]);
    expect((await rowOf(ids[0], a)).percent, 100);
    for (final absent in ids.skip(1)) {
      expect((await rowOf(absent, a)).countsAsZero, isTrue);
    }
    final (s, n) = await dash(a, late);
    expect((s.total, s.zeros(newerQuizExists: n)), (3, 2));
    // the next one added to that roster is a late joiner
    final gil = await db.addStudent(classListId: late, studentId: '004303', name: 'Gil Sy');
    expect((await db.studentsIn(late)).singleWhere((s) => s.id == gil).addedAt, isNotNull);
  });

  test('only moved-in sheets: the class has not taken the quiz, so a student added after its day is in its total', () async {
    await db.update(db.sheets).write(const SheetsCompanion(movedFrom: Value('class')));
    final dee = await db.addStudent(classListId: cls, studentId: '004220', name: 'Dee Tan');
    await (db.update(db.students)..where((s) => s.id.equals(dee))).write(StudentsCompanion(addedAt: Value(DateTime(2026, 9, 2))));
    expect((await quizSummaries(db)).single.classes.single.total, 4);
  });

  test('a student from before addedAt (null) was there', () async {
    await (db.update(db.sheets)).write(SheetsCompanion(createdAt: Value(DateTime(2020))));
    await db.update(db.students).write(const StudentsCompanion(addedAt: Value(null)));
    await newer();
    expect((await rowOf(cy, q1)).countsAsZero, isTrue);
  });

  test('when the class took the quiz: its first own sheet, else the quiz day', () async {
    Student added(DateTime at) => Student(id: 99, classListId: cls, studentId: '1', name: 'X', addedAt: at);
    final quiz = (await db.getQuiz(q1))!;
    await (db.update(db.sheets)..where((s) => s.studentRowId.equals(ana))).write(SheetsCompanion(createdAt: Value(DateTime(2026, 9, 3))));
    await (db.update(db.sheets)..where((s) => s.studentRowId.equals(ben))).write(SheetsCompanion(createdAt: Value(DateTime(2026, 9, 5))));
    final own = await sheetViews(db, quiz);
    expect(wasOnList(quiz, added(DateTime(2026, 9, 3)), own), isTrue);
    expect(wasOnList(quiz, added(DateTime(2026, 9, 4)), own), isFalse);
    final retake = await quizFor(db, 'Retake 1', cls, DateTime(2026, 9, 6));
    await sheetFor(db, retake, cls, ana, 20);
    final tries = await sheetViews(db, (await db.getQuiz(retake))!); // no own sheet on quiz 1: its day, Sep 1
    expect(wasOnList(quiz, added(DateTime(2026, 8, 31)), tries), isTrue);
    expect(wasOnList(quiz, added(DateTime(2026, 9, 2)), tries), isFalse);
    expect(wasOnList(quiz, added(DateTime(2026, 9, 2)), const []), isTrue); // not taken yet
  });

  test('a newer quiz holding only moved-in sheets does not make an older one Done, anywhere', () async {
    final q2 = await newer();
    await (db.update(db.sheets)..where((s) => s.quizId.equals(q2))).write(const SheetsCompanion(movedFrom: Value('class')));
    expect((await rowOf(cy, q1)).countsAsZero, isFalse);
    final (s, n) = await dash(q1);
    expect((n, s.zeros(newerQuizExists: n)), (false, 0));
    final all = await quizSummaries(db);
    expect(doneOnHome(all.singleWhere((q) => q.quiz.id == q1), all), isFalse);
    // one sheet of its own is enough
    await sheetFor(db, q2, cls, ben, 20);
    expect((await rowOf(cy, q1)).countsAsZero, isTrue);
  });

  test('addedAt, leftAt and backAt go through the Excel backup and back', () async {
    await db.removeStudent(cy);
    await db.addStudent(classListId: cls, studentId: '004219', name: 'Cy Lim');
    final added = (await db.studentsIn(cls)).singleWhere((s) => s.id == cy).addedAt;
    expect(added, isNotNull);
    await (db.update(db.students)..where((s) => s.id.equals(ben))).write(const StudentsCompanion(addedAt: Value(null)));
    final dir = Directory.systemTemp.createTempSync('added_at');
    addTearDown(() => dir.deleteSync(recursive: true));
    await writeBackupXlsx(db, '${dir.path}/b.xlsx');
    expect(await extractBackupDb('${dir.path}/b.xlsx', '${dir.path}/r.sqlite'), isTrue);
    expect(await db.backupContents('${dir.path}/r.sqlite'), isNotNull);
    final restored = AppDb.open(File('${dir.path}/r.sqlite'));
    addTearDown(restored.close);
    final gap = (await db.studentsIn(cls)).last;
    expect((gap.id, gap.leftAt != null, gap.backAt != null), (cy, true, true));
    expect({for (final s in await restored.studentsIn(cls)) s.id: (s.addedAt, s.leftAt, s.backAt)},
        {ana: (null, null, null), ben: (null, null, null), cy: (added, gap.leftAt, gap.backAt)});
  });
}
