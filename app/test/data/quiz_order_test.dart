// New quiz ids are random, so "the order they were made" has to come from createdAt, then name, then id.
// One test per place that orders quizzes: if any of them falls back to the id, it fails.
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDb db;
  setUp(() => db = AppDb.memory());
  tearDown(() => db.close());

  // made in this order, with ids that run the other way round or shuffled
  const ids = [40000, 300, 21000, 9000];
  final t0 = DateTime(2026, 11, 4, 10);

  Future<void> make(int id, String name, DateTime at, {DateTime? day}) => db.into(db.quizzes).insert(
      QuizzesCompanion.insert(id: Value(id), name: name, templateJson: '{}', quizDate: Value(day), createdAt: Value(at)));

  Future<void> makeAll({DateTime? day}) async {
    for (final (i, id) in ids.indexed) {
      await make(id, 'Made ${i + 1}', t0.add(Duration(minutes: i)), day: day);
    }
  }

  test('allQuizzes is newest first by when they were made, not by id', () async {
    await makeAll();
    expect((await db.allQuizzes()).map((q) => q.name), ['Made 4', 'Made 3', 'Made 2', 'Made 1']);
  });

  test('quizzes made in the same second tie by name, then id, the same way every time', () async {
    await make(300, 'B', t0);
    await make(40000, 'A', t0);
    await make(21000, 'A', t0);
    final c = await db.into(db.classLists).insert(ClassListsCompanion.insert(name: 'C'));
    for (final id in [300, 40000, 21000]) {
      await db.setQuizClasses(id, [c]);
    }
    expect((await db.quizzesOfClass(c)).map((q) => q.id), [21000, 40000, 300]);
    expect((await db.allQuizzes()).map((q) => q.id), [300, 40000, 21000]);
  });

  test('quizzesOfClass lists the quizzes in the order they were made', () async {
    await makeAll();
    final c = await db.into(db.classLists).insert(ClassListsCompanion.insert(name: 'C'));
    for (final id in ids) {
      await db.setQuizClasses(id, [c]);
    }
    expect((await db.quizzesOfClass(c)).map((q) => q.name), ['Made 1', 'Made 2', 'Made 3', 'Made 4']);
  });

  test('a class report lists same-day quizzes in the order they were made', () async {
    final day = DateTime(2026, 11, 4);
    await makeAll(day: day);
    final c = await db.addClassList('C');
    await db.addStudent(classListId: c, studentId: '1', name: 'Ana');
    for (final id in ids) {
      await db.setQuizClasses(id, [c]);
    }
    final r = (await classReports(db, c)).single;
    expect(r.rows.map((x) => x.quiz.name), ['Made 1', 'Made 2', 'Made 3', 'Made 4']);
  });
}
