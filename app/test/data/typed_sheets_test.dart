import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _key(int n, {double last = 1}) =>
    {'questions': {for (var i = 1; i <= n; i++) 'q$i': {'answer': 'A', if (i == n && last != 1) 'points': last}}};

Map<String, Object?> _answers(int n, int right) => {for (var q = 1; q <= n; q++) 'q$q': q <= right ? 'A' : 'B'};

void main() {
  late AppDb db;
  late int cls, ana, quiz;

  Future<int> newQuiz(int questions, {int? retakeOf, String? rule}) async {
    final id = await createQuiz(db, {
      'name': 'Q',
      'paper': 'a4',
      'student_id_digits': 6,
      'sections': [
        {'type': 'options', 'options': 4, 'count': questions}
      ]
    });
    await db.setKey(id, jsonEncode(_key(questions)));
    if (retakeOf != null) await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(retakeOf: Value(retakeOf)));
    if (rule != null) await db.setRetakeRule(id, rule);
    return id;
  }

  Future<List<SheetView>> views(int quizId) async => sheetViews(db, (await db.getQuiz(quizId))!);

  setUp(() async {
    db = AppDb.memory();
    cls = await db.addClassList('A');
    ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Cruz');
    quiz = await newQuiz(20);
  });
  tearDown(() => db.close());

  test('typed answers grade like a scan', () async {
    final ben = await db.addStudent(classListId: cls, studentId: '2', name: 'Ben');
    await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ben, responsesJson: jsonEncode(_answers(20, 14)), flagsJson: '[]', resolvedJson: '{}');
    final typedId = await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, responses: _answers(20, 14), reason: 'lost');
    final vs = await views(quiz);
    final typed = vs.firstWhere((v) => v.row.id == typedId), scan = vs.firstWhere((v) => v.row.id != typedId);
    expect((typed.typed, scan.typed), (true, false));
    expect(typed.typedReason, 'lost');
    expect(typed.typedScore, isNull);
    expect(typed.score, scan.score);
    expect(typed.score, 14);
    expect(typed.toCheck, 0);
    expect(typed.row.flagsJson, '[]');
    expect(typed.row.resolvedJson, '{}');
    expect(await db.sheetPhoto(typedId), isNull);
  });

  group('a typed score', () {
    test('18 on a 20-point key: score 18, 90%', () async {
      await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
      final v = (await views(quiz)).single;
      expect((v.typed, v.typedScore, v.score, v.percent, v.toCheck, v.typedOverTotal), (true, 18, 18, 90, 0, false));
    });

    test('the key lowered to 15: no score, to check, over the total; raised to 30: 60%', () async {
      await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
      await db.setKey(quiz, jsonEncode(_key(15)));
      var v = (await views(quiz)).single;
      expect((v.score, v.toCheck, v.typedOverTotal, v.percent), (null, 1, true, null));
      await db.setKey(quiz, jsonEncode(_key(30)));
      v = (await views(quiz)).single;
      expect((v.score, v.toCheck, v.typedOverTotal, v.percent), (18, 0, false, 60));
    });

    test('item analysis skips it but counts typed answers', () async {
      final ben = await db.addStudent(classListId: cls, studentId: '2', name: 'Ben');
      await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
      await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ben, responses: _answers(20, 14));
      final items = itemAnalysis(await views(quiz), templateOf((await db.getQuiz(quiz))!));
      expect(items.first.counted, 1);
      expect(items.first.right, 1);
    });

    test('updateTypedSheet changes the score and the reason, and typedResultFor finds it', () async {
      expect(await db.typedResultFor(quiz, ana), isNull);
      final id = await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18, reason: 'oral');
      await db.updateTypedSheet(id, score: 12);
      final r = (await db.typedResultFor(quiz, ana))!;
      expect((r.id, r.typedScore, r.typedReason), (id, 12, null));
      expect((await db.sheetsFor(quiz)).length, 1); // editing never makes a new try
    });

    test('exactly one of answers and score', () async {
      expect(() => db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana), throwsArgumentError);
      expect(() => db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 1, responses: {}), throwsArgumentError);
    });
  });

  group('retake rule with a typed 18 and a scanned 15', () {
    Future<SheetView> counted(String rule) async {
      await db.setRetakeRule(quiz, rule);
      final retake = await newQuiz(20, retakeOf: quiz);
      final scan = await db.addSheet(
          quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: jsonEncode(_answers(20, 15)), flagsJson: '[]', resolvedJson: '{}');
      await db.customStatement('UPDATE sheets SET created_at = 1700000000 WHERE id = ?', [scan]);
      final typed = await db.addTypedSheet(quizId: retake, classListId: cls, studentRowId: ana, score: 18);
      await db.customStatement('UPDATE sheets SET created_at = 1700000100 WHERE id = ?', [typed]);
      return countedSheets(await triesOfQuiz(db, (await db.getQuiz(quiz))!), rule).single;
    }

    test('highest picks the typed 18', () async {
      expect((await counted('highest')).score, 18);
    });

    test('latest picks the later one', () async {
      expect((await counted('latest')).typed, isTrue);
    });

    test('latest picks the scan when it is later', () async {
      await db.setRetakeRule(quiz, 'latest');
      final typed = await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
      await db.customStatement('UPDATE sheets SET created_at = 1700000000 WHERE id = ?', [typed]);
      await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: jsonEncode(_answers(20, 15)), flagsJson: '[]', resolvedJson: '{}');
      expect(countedSheets(await triesOfQuiz(db, (await db.getQuiz(quiz))!), 'latest').single.score, 15);
    });
  });

  test('scannedStudents does not count typed sheets', () async {
    final ben = await db.addStudent(classListId: cls, studentId: '2', name: 'Ben');
    await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ben, responsesJson: jsonEncode(_answers(20, 14)), flagsJson: '[]', resolvedJson: '{}');
    await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
    expect(scannedStudents(await views(quiz)), 1);
  });

  test('addTypedSheet removes an Excused mark, on a retake quiz too', () async {
    expect(await db.setMark(quiz, ana, 'excused'), isTrue);
    await db.addTypedSheet(quizId: quiz, classListId: cls, studentRowId: ana, score: 18);
    expect(await db.marksFor(quiz), isEmpty);

    final ben = await db.addStudent(classListId: cls, studentId: '2', name: 'Ben');
    expect(await db.setMark(quiz, ben, 'exempt'), isTrue);
    final retake = await newQuiz(20, retakeOf: quiz);
    await db.addTypedSheet(quizId: retake, classListId: cls, studentRowId: ben, responses: _answers(20, 3));
    expect(await db.marksFor(quiz), isEmpty);
  });

  test('typedScoreStep is the smallest item weight', () {
    expect(typedScoreStep(_key(20)), 1);
    expect(typedScoreStep(_key(20, last: 0.5)), 0.5);
    expect(typedScoreStep({'questions': {'q1': {'answer': 'A', 'points': 2}, 'q2': {'answer': 'B', 'points': 3}}}), 2);
  });
}
