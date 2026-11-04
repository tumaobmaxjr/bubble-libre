import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

QuizSummary q(int id, {DateTime? date, DateTime? created, DateTime? printed, String? key, List<SheetView> sheets = const [], latestClass}) =>
    QuizSummary(Quiz(id: id, name: 'Q$id', templateJson: '{}', keyJson: key, printedAt: printed, quizDate: date, createdAt: created, passPercent: 70), 0, const [], sheets,
        latestClass: latestClass);

void main() {
  final today = DateTime(2026, 11, 4);

  test('homeSections splits on today and orders each side', () {
    final a = q(1, date: DateTime(2026, 11, 10, 9));
    final b = q(2, date: DateTime(2026, 11, 4, 23, 59));
    final c = q(3, date: DateTime(2026, 10, 28));
    final d = q(4);
    final s = homeSections([c, d, a, b], today);
    expect(s.comingUp.map((x) => x.quiz.id), [2, 1]);
    expect(s.done.map((x) => x.quiz.id), [3, 4]);
  });

  test('day falls back to createdAt, date only', () {
    expect(q(1, created: DateTime(2026, 3, 2, 17)).day, DateTime(2026, 3, 2));
    expect(q(1).day, isNull);
  });

  test('todo covers each branch', () {
    expect(todo(q(1)), 'Not printed yet');
    expect(todo(q(1, printed: today)), 'Answer key not set');
    expect(todo(q(1, printed: today, key: '{}')), 'Printed, key set');
  });

  test('quizSummaries counts only matched sheets of the latest class', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {
      'name': 'Quiz',
      'sections': [
        {'type': 'options', 'options': 4, 'count': 2},
      ],
    });
    await db.markPrinted(id);
    await db.setKey(id, '{"questions":{}}');
    final list = await db.addClassList('P');
    int? last;
    for (var i = 0; i < 40; i++) {
      last = await db.addStudent(classListId: list, studentId: '$i', name: 'S$i');
      if (i < 38) {
        await db.addSheet(quizId: id, classListId: list, studentRowId: last, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      }
    }
    await db.addSheet(quizId: id, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    final s = (await quizSummaries(db)).single;
    expect(s.latestClass, (name: 'P', scanned: 38, total: 40));
    expect(todo(s), '38 of 40 scanned');
  });
}
