import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

Future<int> _quiz(AppDb db, String name, int cls, {int? retakeOf}) async {
  final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]},
      quizDate: DateTime(2026, 11, 4));
  await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
  await db.setQuizClasses(id, [cls]);
  if (retakeOf != null) await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(retakeOf: Value(retakeOf)));
  return id;
}

Future<int> _sheet(AppDb db, int quiz, int cls, int student, int right) => db.addSheet(
    quizId: quiz,
    classListId: cls,
    studentRowId: student,
    responsesJson: jsonEncode({'student_id': 'x', for (var q = 1; q <= 10; q++) 'q$q': q <= right ? 'A' : 'B'}),
    flagsJson: '[]',
    resolvedJson: '{}');

void main() {
  late AppDb db;
  late int cls, ana, ben, q1;

  setUp(() async {
    db = AppDb.memory();
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
    q1 = await _quiz(db, 'Q1', cls);
  });
  tearDown(() => db.close());

  test('setMark saves, switches and clears a mark', () async {
    expect(await db.setMark(q1, ana, 'excused'), isTrue);
    expect(await db.marksFor(q1), {ana: 'excused'});
    expect(await db.setMark(q1, ana, 'exempt'), isTrue);
    expect(await db.marksFor(q1), {ana: 'exempt'});
    expect(await db.setMark(q1, ana, null), isTrue);
    expect(await db.marksFor(q1), isEmpty);
  });

  test('only excused or exempt are marks', () async {
    expect(() => db.setMark(q1, ana, 'late'), throwsArgumentError);
  });

  test('a retake quiz takes no mark: marks live on the original', () async {
    final r = await _quiz(db, 'Q1 retake', cls, retakeOf: q1);
    expect(await db.setMark(r, ana, 'excused'), isFalse);
    expect(await db.select(db.studentMarks).get(), isEmpty);
  });

  test('a student with a try, on the quiz or on a retake quiz, takes no mark', () async {
    await _sheet(db, q1, cls, ana, 8);
    expect(await db.setMark(q1, ana, 'excused'), isFalse);
    final r = await _quiz(db, 'Q1 retake', cls, retakeOf: q1);
    await _sheet(db, r, cls, ben, 8);
    expect(await db.setMark(q1, ben, 'exempt'), isFalse);
    expect(await db.select(db.studentMarks).get(), isEmpty);
  });

  // Review Focus 4: Excused, then a make-up sheet, then the sheet deleted.
  test('Excused, then a make-up sheet shows the score, then the sheet deleted brings the mark back', () async {
    await db.setMark(q1, ana, 'excused');
    Future<ReportResult> now() async => (await studentReport(db, ana)).rows.single.result;
    expect(await now(), ReportResult.excused);
    final sheet = await _sheet(db, q1, cls, ana, 9);
    final row = (await studentReport(db, ana)).rows.single;
    expect((row.result, row.right), (ReportResult.passed, 9));
    // the mark stays stored while the sheet overrides it
    expect(await db.marksFor(q1), {ana: 'excused'});
    final q = (await db.getQuiz(q1))!;
    expect((await sheetViews(db, q, classListId: cls)).length, 1);
    await db.deleteSheet(sheet);
    expect(await now(), ReportResult.excused);
  });
}
