import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

const _abcd = {'type': 'options', 'options': 4, 'count': 5};

/// Two classes and two quizzes, one sheet, and `changed_at` zeroed, so the seconds don't matter: a call that changes
/// something sets the stamp to non-zero, and everything else stays at 0.
class _World {
  late AppDb db;
  late int a, b, studentA, studentB, q1, q2, sheet;

  Future<void> build() async {
    db = AppDb.memory();
    a = await db.addClassList('Class A');
    b = await db.addClassList('Class B');
    studentA = await db.addStudent(classListId: a, studentId: '111', name: 'Ana');
    studentB = await db.addStudent(classListId: b, studentId: '222', name: 'Ben');
    q1 = await createQuiz(db, {'name': 'Quiz 1', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
    q2 = await createQuiz(db, {'name': 'Quiz 2', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
    await db.setQuizClasses(q1, [a]);
    await db.setQuizClasses(q2, [b]);
    sheet = await db.addSheet(
        quizId: q1, classListId: a, studentRowId: studentA, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    await zero();
  }

  // WHERE: a row already at 0 would fire its own trigger again (0 IS 0), and the test would stamp what it must leave
  Future<void> zero() async {
    await db.customStatement('UPDATE class_lists SET changed_at = 0 WHERE changed_at IS NOT 0');
    await db.customStatement('UPDATE quizzes SET changed_at = 0 WHERE changed_at IS NOT 0');
  }

  Future<Set<int>> stamped(String table) async => {
        for (final r in await db.customSelect('SELECT id FROM $table WHERE changed_at != 0').get()) r.read<int>('id'),
      };
}

void main() {
  late _World w;
  setUp(() async {
    w = _World();
    await w.build();
  });
  tearDown(() => w.db.close());

  // each call, and the classes and quizzes it must stamp: and no others
  final cases = <(String, Future<void> Function(_World), Set<String> Function(_World))>[
    ('renameClassList', (w) => w.db.renameClassList(w.a, 'Class A2'), (w) => {'c${w.a}'}),
    ('addStudent', (w) => w.db.addStudent(classListId: w.a, studentId: '333', name: 'Cy'), (w) => {'c${w.a}'}),
    ('addStudents', (w) => w.db.addStudents(w.b, [(studentId: '444', name: 'Di')]), (w) => {'c${w.b}'}),
    ('updateStudent', (w) => w.db.updateStudent(w.studentA, name: 'Ana R', studentId: '111'), (w) => {'c${w.a}'}),
    ('removeStudent', (w) => w.db.removeStudent(w.studentB), (w) => {'c${w.b}'}),
    ('a student moved between classes', (w) => w.db.customStatement('UPDATE students SET class_list_id = ${w.b} WHERE id = ${w.studentA}'),
        (w) => {'c${w.a}', 'c${w.b}'}),
    ('renameQuiz', (w) => w.db.renameQuiz(w.q2, 'Quiz 2b'), (w) => {'q${w.q2}'}),
    ('updateQuiz', (w) async => w.db.updateQuiz(w.q2, name: 'Quiz 2c', templateJson: (await w.db.getQuiz(w.q2))!.templateJson), (w) => {'q${w.q2}'}),
    ('markPrinted', (w) => w.db.markPrinted(w.q2), (w) => {'q${w.q2}'}),
    ('setQuizDate', (w) => w.db.setQuizDate(w.q2, DateTime(2026, 12, 8)), (w) => {'q${w.q2}'}),
    ('setKey', (w) => w.db.setKey(w.q2, jsonEncode({'questions': {}})), (w) => {'q${w.q2}'}),
    ('setPassPercent', (w) => w.db.setPassPercent(w.q2, 60), (w) => {'q${w.q2}'}),
    ('setRetakeRule', (w) => w.db.setRetakeRule(w.q2, 'highest'), (w) => {'q${w.q2}'}),
    ('setQuizClasses', (w) => w.db.setQuizClasses(w.q2, [w.a, w.b]), (w) => {'q${w.q2}'}),
    // a scan for a class moves the class too (owner's answer, 2026-12-06)
    ('addSheet', (w) => w.db.addSheet(quizId: w.q2, classListId: w.b, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}'),
        (w) => {'q${w.q2}', 'c${w.b}'}),
    ('setResolved', (w) => w.db.setResolved(w.sheet, '{"q1":"A"}'), (w) => {'q${w.q1}', 'c${w.a}'}),
    ('setSheetStudent', (w) => w.db.setSheetStudent(w.sheet, w.studentB), (w) => {'q${w.q1}', 'c${w.a}'}),
    ('setSheetClass', (w) => w.db.setSheetClass(w.sheet, w.b, studentRowId: w.studentB), (w) => {'q${w.q1}', 'c${w.a}', 'c${w.b}'}),
    ('deleteSheet', (w) => w.db.deleteSheet(w.sheet), (w) => {'q${w.q1}', 'c${w.a}'}),
  ];

  for (final (name, run, expected) in cases) {
    test('$name stamps what it changed and nothing else', () async {
      await run(w);
      final want = expected(w);
      expect({for (final id in await w.stamped('class_lists')) 'c$id', for (final id in await w.stamped('quizzes')) 'q$id'}, want);
    });
  }

  test('addClassList and addQuiz stamp the new row', () async {
    final c = await w.db.addClassList('New class');
    await w.db.addQuiz(id: 12345, name: 'New quiz', templateJson: '{}');
    expect(await w.stamped('class_lists'), {c});
    expect(await w.stamped('quizzes'), {12345});
  });

  test('updateQuiz finishes: the trigger does not loop, and the stamp is the time of the write', () async {
    final before = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await w.db.renameQuiz(w.q2, 'Again');
    final at = (await w.db.customSelect('SELECT changed_at FROM quizzes WHERE id = ?', variables: [Variable.withInt(w.q2)]).getSingle())
        .read<int>('changed_at');
    expect(at, inInclusiveRange(before, before + 5));
  });

  test('two edits in the same second finish: a stamp that writes the value it had cannot loop either', () async {
    // the 2nd stamp leaves changed_at as it was (NEW IS OLD); only SQLite's recursive_triggers, off, stops a re-run
    for (var i = 0; i < 3; i++) {
      await w.db.renameQuiz(w.q2, 'Again $i');
      await w.db.renameClassList(w.a, 'Class A$i');
    }
    expect(await w.db.customSelect('PRAGMA recursive_triggers').getSingle().then((r) => r.data.values.single), 0);
    expect(await w.stamped('quizzes'), {w.q2});
    expect(await w.stamped('class_lists'), {w.a});
  });

  test('a class and a quiz that nothing touched keep their stamp', () async {
    await w.db.renameClassList(w.a, 'Class A3');
    expect(await w.stamped('class_lists'), {w.a});
    expect(await w.stamped('quizzes'), isEmpty);
  });
}
