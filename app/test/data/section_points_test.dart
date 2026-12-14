import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDb db;
  setUp(() {
    db = AppDb.memory();
    addTearDown(db.close);
  });

  Future<Quiz> quizWith(List<Map<String, dynamic>> sections, Map<String, dynamic> questions) async {
    final id = await createQuiz(db, {'name': 'Quiz', 'sections': sections});
    await db.setKey(id, jsonEncode({'template_id': id, 'questions': questions}));
    return (await db.getQuiz(id))!;
  }

  test('keyOf fills each item from its section; an item value wins', () async {
    final quiz = await quizWith([
      {'type': 'options', 'options': 4, 'count': 2, 'points': 2},
      {'type': 'multi_select', 'options': 4, 'count': 1, 'scoring': 'partial_letters'},
    ], {
      'q1': {'answer': 'A'},
      'q2': {'answer': 'B', 'points': 3},
      'q3': {'answer': ['A', 'B']},
    });
    final q = keyOf(quiz)!['questions'] as Map;
    expect(q['q1'], {'answer': 'A', 'points': 2});
    expect(q['q2'], {'answer': 'B', 'points': 3});
    expect(q['q3'], {'answer': ['A', 'B'], 'scoring': 'partial_letters', 'options': 4});
    expect(maxScoreOf(keyOf(quiz)!), 6);
  });

  test('sectionOfQuestion follows the numbering of layout', () {
    final spec = {
      'sections': [
        {'type': 'options', 'options': 4, 'count': 3},
        {'type': 'numerical', 'digits': 2},
        {'type': 'true_false', 'count': 2},
      ]
    };
    expect([for (final q in ['q1', 'q3', 'q4', 'q5', 'q6', 'q7']) sectionOfQuestion(spec, q)], [0, 0, 1, 2, 2, null]);
  });

  test('keyOf leaves a key with no spec as stored', () async {
    final id = await createQuiz(db, {'name': 'Q', 'sections': [{'type': 'options', 'options': 4, 'count': 1}]});
    final t = jsonDecode((await db.getQuiz(id))!.templateJson) as Map<String, dynamic>..remove('spec');
    await db.updateQuiz(id, name: 'Q', templateJson: jsonEncode(t));
    await db.setKey(id, jsonEncode({'questions': {'q1': {'answer': 'A'}}}));
    expect(keyOf((await db.getQuiz(id))!)!['questions'], {'q1': {'answer': 'A'}});
  });

  test('typedScoreStep is 0.01 with the new partial rules', () {
    for (final rule in ['partial_right', 'partial_letters']) {
      expect(typedScoreStep({'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': ['A', 'B'], 'scoring': rule, 'options': 4}}}), 0.01);
    }
  });

  test('item analysis: Everyone and an accepted letter', () async {
    final quiz = await quizWith([{'type': 'options', 'options': 4, 'count': 2}], {
      'q1': {'scoring': 'everyone'},
      'q2': {'answer': ['A', 'C'], 'scoring': 'any_of'},
    });
    final list = await db.addClassList('P');
    for (final (sid, a) in [('1', 'A'), ('2', 'C'), ('3', 'B')]) {
      final s = await db.addStudent(classListId: list, studentId: sid, name: 'S$sid');
      await db.addSheet(
          quizId: quiz.id, classListId: list, studentRowId: s,
          responsesJson: jsonEncode({'student_id': sid, 'q1': null, 'q2': a}), flagsJson: '[]', resolvedJson: '{}');
    }
    final items = itemAnalysis(await sheetViews(db, quiz), templateOf(quiz));
    expect([for (final i in items) i.right], [3, 2]);
    expect(finding(items[0], quiz.keyJson).answer, 'Everyone');
    expect(finding(items[1], quiz.keyJson).answer, 'A or C');
  });

  test('keyOf still reads the key of a quiz whose template is unreadable', () async {
    await db.addQuiz(id: 98, name: 'Broken', templateJson: '{not json');
    await db.setKey(98, jsonEncode({'questions': {'q1': {'answer': 'A'}}}));
    expect(keyOf((await db.getQuiz(98))!)!['questions'], {'q1': {'answer': 'A'}});
  });

  test('a flag on an Everyone item holds no score and is nothing to check', () async {
    final quiz = await quizWith([{'type': 'options', 'options': 4, 'count': 2}], {
      'q1': {'scoring': 'everyone'},
      'q2': {'answer': 'A'},
    });
    final list = await db.addClassList('P');
    final s = await db.addStudent(classListId: list, studentId: '1', name: 'S1');
    await db.addSheet(
        quizId: quiz.id, classListId: list, studentRowId: s,
        responsesJson: jsonEncode({'student_id': '1', 'q1': null, 'q2': 'A'}),
        flagsJson: jsonEncode([{'question': 'q1', 'reason': 'multiple', 'cells': [[0, 1]], 'suggestion': null}]),
        resolvedJson: '{}');
    final v = (await sheetViews(db, quiz)).single;
    expect(v.toCheck, 0);
    expect(v.score, 2);
  });
}
