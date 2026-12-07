import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('digit runs go by value', () {
    expect(compareNames('Grade 7', 'Grade 10'), isNegative);
    expect(compareNames('Quiz 10', 'Quiz 2'), isPositive);
    expect(compareNames('Grade 7 Rizal', 'Grade 10 Dona Nunez'), isNegative);
    expect(compareNames('10-2', '10-10'), isNegative);
  });

  test('case and accents are folded, as before', () {
    expect(compareNames('a', 'A'), 0);
    expect(compareNames('Nuñez', 'nunez'), 0);
    expect(compareNames('Ángel', 'Zoe'), isNegative);
  });

  test('equal numbers spelled differently still have one order', () {
    expect(compareNames('Grade 07', 'Grade 7'), isNegative);
    expect(compareNames('Grade 7', 'Grade 07'), isPositive);
    expect(compareNames('Grade 07', 'Grade 8'), isNegative);
    expect(compareNames('Grade 07 B', 'Grade 7 A'), isPositive);
  });

  test('empty and long', () {
    expect(compareNames('', ''), 0);
    expect(compareNames('', 'a'), isNegative);
    expect(compareNames('1', ''), isPositive);
    expect(compareNames('9' * 30, '1${'0' * 30}'), isNegative);
  });

  test('classes and same-second quizzes come out of the database in this order', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final ten = await db.addClassList('Grade 10');
    final seven = await db.addClassList('Grade 7');
    expect([for (final c in await db.allClassLists()) c.name], ['Grade 7', 'Grade 10']);

    Future<int> quiz(String name) => createQuiz(db, {
          'name': name,
          'paper': 'a4',
          'student_id_digits': 6,
          'sections': [
            {'type': 'options', 'options': 4, 'count': 5}
          ]
        });
    final of = await quiz('Quiz 1');
    final q10 = await quiz('Quiz 10');
    final q2 = await quiz('Quiz 2');
    await db.customStatement('UPDATE quizzes SET created_at = 0, retake_of = CASE WHEN id = $of THEN NULL ELSE $of END');
    for (final id in [of, q10, q2]) {
      await db.setQuizClasses(id, [ten]);
    }
    expect([for (final q in await db.allQuizzes()) q.name], ['Quiz 10', 'Quiz 2', 'Quiz 1']); // newest first
    expect([for (final q in await db.quizzesOfClass(ten)) q.name], ['Quiz 1', 'Quiz 2', 'Quiz 10']);
    expect([for (final q in await db.retakesOf(of)) q.name], ['Quiz 2', 'Quiz 10']);
    expect(([for (final id in [q10, q2]) (await db.getQuiz(id))!]..sort(compareMade)).first.name, 'Quiz 2');

    for (final c in [ten, seven]) {
      await db.addSheet(quizId: of, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    }
    final summary = await quizSummaries(db, only: await db.getQuiz(of));
    expect(summary.single.classNames, ['Grade 7', 'Grade 10']);
  });
}
