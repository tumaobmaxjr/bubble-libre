import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Value;

/// A quiz of [questions] A–D items, every answer A, on [classId].
Future<int> quiz(AppDb db, String name, int classId, DateTime date, {int questions = 20, int pass = 75, bool key = true, int? retakeOf, String? rule}) async {
  final id = await createQuiz(
      db,
      {
        'name': name,
        'paper': 'a4',
        'student_id_digits': 6,
        'sections': [
          {'type': 'options', 'options': 4, 'count': questions}
        ]
      },
      quizDate: date,
      retakeOf: retakeOf);
  if (key) await setAllA(db, id, questions);
  await db.setPassPercent(id, pass);
  await db.setQuizClasses(id, [classId]);
  if (rule != null) await db.setRetakeRule(id, rule);
  return id;
}

Future<void> setAllA(AppDb db, int id, int questions) =>
    db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= questions; i++) 'q$i': {'answer': 'A'}}}));

/// A sheet with [right] right answers, scanned on [at] (else the quiz's day).
Future<int> sheet(AppDb db, int quiz, int classId, int? student, int right, {bool flagged = false, String? read, DateTime? at}) async {
  final q = (await db.getQuiz(quiz))!;
  final id = await db.addSheet(
      quizId: quiz,
      classListId: classId,
      studentRowId: student,
      responsesJson: jsonEncode({'student_id': ?read, for (var i = 1; i <= questionCount(templateOf(q)); i++) 'q$i': i <= right ? 'A' : 'B'}),
      flagsJson: flagged
          ? jsonEncode([
              {'question': 'q1', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
            ])
          : '[]',
      resolvedJson: '{}');
  await (db.update(db.sheets)..where((s) => s.id.equals(id))).write(SheetsCompanion(createdAt: Value(at ?? q.quizDate!)));
  return id;
}

/// A student who was on the list from the start (no added date).
Future<int> student(AppDb db, int classId, String studentId, String name, {DateTime? added}) async {
  final id = await db.addStudent(classListId: classId, studentId: studentId, name: name);
  await (db.update(db.students)..where((s) => s.id.equals(id))).write(StudentsCompanion(addedAt: Value(added)));
  return id;
}

/// The class on the GradebookExcel board: Grade 8 Rizal.
Future<({int cls, int q1, int q2, int q3, int retake})> boardFixture(AppDb db) async {
  final cls = await db.addClassList('Grade 8 Rizal');
  final aquino = await student(db, cls, '136512090014', 'Aquino, Leo');
  final bautista = await student(db, cls, '036512090021', 'Bautista, Rosa');
  final cruz = await student(db, cls, '136512090033', 'Cruz, Jomar');
  final delaCruz = await student(db, cls, '136512090045', 'Dela Cruz, Ana');
  final garcia = await student(db, cls, '136512090057', 'Garcia, Mia');
  final santos = await student(db, cls, '136512090069', 'Santos, Paolo', added: DateTime(2026, 11, 10));
  final villanueva = await student(db, cls, '136512090081', 'Villanueva, Carlo');
  final q1 = await quiz(db, 'Math Quiz 1', cls, DateTime(2026, 10, 24));
  final q2 = await quiz(db, 'Math Quiz 2', cls, DateTime(2026, 11, 4), rule: 'highest');
  final retake = await quiz(db, 'Math Quiz 2 retake', cls, DateTime(2026, 11, 6), retakeOf: q2);
  final q3 = await quiz(db, 'Math Quiz 3', cls, DateTime(2026, 11, 18), questions: 25);

  for (final (s, right) in [(aquino, 18), (bautista, 12), (delaCruz, 16), (villanueva, 14)]) {
    await sheet(db, q1, cls, s, right);
  }
  await db.setMark(q1, cruz, 'excused');
  await db.setMark(q1, garcia, 'exempt');
  for (final (s, right) in [(aquino, 16), (bautista, 11), (cruz, 15), (garcia, 18)]) {
    await sheet(db, q2, cls, s, right);
  }
  await sheet(db, retake, cls, bautista, 17);
  for (final (s, right) in [(aquino, 21), (bautista, 19), (delaCruz, 20), (garcia, 23), (santos, 22)]) {
    await sheet(db, q3, cls, s, right);
  }
  await sheet(db, q3, cls, cruz, 20, flagged: true);
  await db.removeStudent(villanueva);
  return (cls: cls, q1: q1, q2: q2, q3: q3, retake: retake);
}
