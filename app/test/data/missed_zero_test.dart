/// Missed counts as 0 once the class's quiz is Done (quick wins design, section 5).
library;

import 'dart:io';

import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'report_test.dart' show quizFor, sheetFor;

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
}
