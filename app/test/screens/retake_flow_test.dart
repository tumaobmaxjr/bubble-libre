import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// Task 2: a second sheet for the same student on the same quiz can be saved as a retake, next to the first.
void main() {
  late AppDb db;
  late int math, malunggay;
  late Student ana;

  ScanOutcome sheet(String id, String answer) =>
      ScanOutcome(templateId: math, responses: {'student_id': id, 'q1': answer, 'q2': 'A', 'q3': 'A'}, flags: const []);

  Future<List<SheetRow>> rows() => db.sheetsFor(math);
  Future<String> q1(SheetRow r) async => jsonDecode(r.responsesJson)['q1'] as String;

  /// A saved sheet of Ana's, [days] days old.
  Future<int> seed(String answer, {int days = 0}) async {
    final id = await db.addSheet(
        quizId: math,
        classListId: malunggay,
        studentRowId: ana.id,
        responsesJson: jsonEncode({'student_id': '111111', 'q1': answer, 'q2': 'A', 'q3': 'A'}),
        flagsJson: '[]',
        resolvedJson: '{}');
    await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?',
        [DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch ~/ 1000, id]);
    return id;
  }

  setUp(() async {
    db = AppDb.memory();
    math = await createQuiz(db, {
      'name': 'Math Quiz 3',
      'paper': 'a4',
      'student_id_digits': 6,
      'sections': [{'type': 'options', 'options': 4, 'count': 3}],
    });
    await db.setKey(math, jsonEncode({'template_id': math, 'questions': {for (var i = 1; i <= 3; i++) 'q$i': {'answer': 'A'}}}));
    malunggay = await db.addClassList('Grade 8 Malunggay');
    await db.addStudent(classListId: malunggay, studentId: '111111', name: 'Reyes, Ana');
    await db.addStudent(classListId: malunggay, studentId: '222222', name: 'Cruz, Ben');
    ana = (await db.studentsIn(malunggay)).firstWhere((s) => s.studentId == '111111');
    await db.setQuizClasses(math, [malunggay]);
  });
  tearDown(() => db.close());

  ScanFlow flow() => ScanFlow(db, quizId: math, classId: malunggay);

  test('Save as retake keeps the first sheet and adds the new one as try 2', () async {
    final first = await seed('A', days: 7);
    final f = flow();
    await f.handle(sheet('111111', 'B'));
    final card = f.card as AlreadyScanned;
    expect((card.tries, card.canRetake), (1, true));
    await f.answer(ScanAnswer.saveRetake);
    final saved = await rows();
    expect(saved.map((r) => r.studentRowId), [ana.id, ana.id]);
    expect(saved.first.id, first);
    expect([for (final r in saved) await q1(r)], ['A', 'B']);
    expect((f.card as Saved).tryNo, 2);
  });

  test('with 2 tries, Replace replaces only the latest', () async {
    final first = await seed('A', days: 14);
    final second = await seed('B', days: 7);
    final f = flow();
    await f.handle(sheet('111111', 'C'));
    expect((f.card as AlreadyScanned).tries, 2);
    await f.answer(ScanAnswer.replace);
    final saved = await rows();
    expect(saved.map((r) => r.id), isNot(contains(second)));
    expect(saved.first.id, first);
    expect([for (final r in saved) await q1(r)], ['A', 'C']);
    expect(f.card, isA<Saved>());
    expect((f.card as Saved).tryNo, 2);
  });

  test('with 2 tries, Save as try 3 adds a third, and Don\'t save adds nothing', () async {
    await seed('A', days: 14);
    await seed('B', days: 7);
    final f = flow();
    await f.handle(sheet('111111', 'C'));
    await f.answer(ScanAnswer.keepFirst);
    expect(await rows(), hasLength(2));
    expect(f.card, isNull);
    await f.handle(sheet('111111', 'C'));
    await f.answer(ScanAnswer.saveRetake);
    expect([for (final r in await rows()) await q1(r)], ['A', 'B', 'C']);
    expect((f.card as Saved).tryNo, 3);
  });

  test('with one try, Keep first and Replace work as before', () async {
    final first = await seed('A');
    var f = flow();
    await f.handle(sheet('111111', 'B'));
    await f.answer(ScanAnswer.keepFirst);
    expect((await rows()).single.id, first);
    f = flow();
    await f.handle(sheet('111111', 'B'));
    await f.answer(ScanAnswer.replace);
    expect([for (final r in await rows()) await q1(r)], ['B']);
  });

  test('the date rule reads the first sheet (the latest with 2 tries) against the new sheet\'s day', () async {
    await seed('A', days: 7);
    final f = flow();
    await f.handle(sheet('111111', 'C'));
    final c = f.card as AlreadyScanned;
    expect(c.sameDay, isFalse); // 1 try: A is from 7 days ago
    await seed('B');
    final g = flow();
    await g.handle(sheet('111111', 'D'));
    expect((g.card as AlreadyScanned).sameDay, isTrue); // 2 tries: the latest, B, is from today
    final d = DateTime(2026, 11, 4, 9);
    expect(AlreadyScanned('x', d, d, DateTime(2026, 11, 4, 18), c.quiz, c.list, sheetSaved: true, tries: 1, canRetake: true).sameDay, isTrue);
    expect(AlreadyScanned('x', d, d, DateTime(2026, 11, 5, 1), c.quiz, c.list, sheetSaved: true, tries: 1, canRetake: true).sameDay, isFalse);
    expect(c.savedAt.day, DateTime.now().subtract(const Duration(days: 7)).day); // the line names the last one
  });

  test('tries follow createdAt, then id: Replace takes the newest by date, not the highest id', () async {
    await seed('A', days: 1); // lower id, newer
    await seed('B', days: 7); // higher id, older: try 1
    final f = flow();
    await f.handle(sheet('111111', 'C'));
    expect((f.card as AlreadyScanned).savedAt.day, DateTime.now().subtract(const Duration(days: 1)).day);
    await f.answer(ScanAnswer.replace);
    expect([for (final r in await rows()) await q1(r)], ['B', 'C']);
  });

  test('with no student, Replace replaces every copy that matched', () async {
    for (var i = 0; i < 2; i++) {
      await db.addSheet(
          quizId: math,
          classListId: malunggay,
          responsesJson: jsonEncode({'student_id': '999999', 'q1': 'A', 'q2': 'A', 'q3': 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}');
    }
    final f = flow();
    await f.handle(sheet('999999', 'B'));
    expect((f.card as AlreadyScanned).canRetake, isFalse);
    await f.answer(ScanAnswer.replace);
    expect([for (final r in await rows()) await q1(r)], ['B']);
  });

  test('a sheet with no student cannot be a retake: the card keeps its two choices', () async {
    final f = flow();
    await f.handle(sheet('999999', 'A')); // unknown ID: saved with no student
    await f.answer(ScanAnswer.leaveUnmatched);
    await f.handle(sheet('999999', 'A')); // the same ID again
    expect(f.card, isA<AlreadyScanned>());
    expect((f.card as AlreadyScanned).canRetake, isFalse);
  });

  group('Pick student on a saved sheet', () {
    Future<ScanFlow> picking() async {
      final f = flow();
      await f.handle(sheet('999999', 'Z'));
      expect(f.card, isA<UnknownId>());
      await f.answer(ana);
      return f;
    }

    test('Save as retake links the sheet and keeps the earlier ones', () async {
      await seed('A', days: 7);
      final f = await picking();
      expect(f.card, isA<AlreadyScanned>());
      await f.answer(ScanAnswer.saveRetake);
      expect([for (final r in await rows()) (await q1(r), r.studentRowId)], [('A', ana.id), ('Z', ana.id)]);
      expect((f.card as Saved).tryNo, 2);
    });

    test('Replace removes only the latest earlier one', () async {
      final first = await seed('A', days: 14);
      await seed('B', days: 7);
      final f = await picking();
      expect((f.card as AlreadyScanned).tries, 2);
      await f.answer(ScanAnswer.replace);
      final saved = await rows();
      expect(saved.first.id, first);
      expect([for (final r in saved) await q1(r)], ['A', 'Z']);
    });

    test('Keep first deletes the new sheet', () async {
      await seed('A');
      final f = await picking();
      await f.answer(ScanAnswer.keepFirst);
      expect([for (final r in await rows()) await q1(r)], ['A']);
    });
  });

  group('across a retake quiz', () {
    late int again;

    ScanOutcome onAgain(String a) =>
        ScanOutcome(templateId: again, responses: {'student_id': '111111', 'q1': a, 'q2': 'A', 'q3': 'A'}, flags: const []);

    Future<int> seedAgain(String answer, {int days = 0}) async {
      final id = await db.addSheet(
          quizId: again,
          classListId: malunggay,
          studentRowId: ana.id,
          responsesJson: jsonEncode({'student_id': '111111', 'q1': answer, 'q2': 'A', 'q3': 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}');
      await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?',
          [DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch ~/ 1000, id]);
      return id;
    }

    setUp(() async {
      again = await createQuiz(db, {
        'name': 'Math Quiz 3 retake',
        'paper': 'a4',
        'student_id_digits': 6,
        'sections': [{'type': 'options', 'options': 4, 'count': 3}],
      }, retakeOf: math);
      await db.setKey(again, jsonEncode({'template_id': again, 'questions': {for (var i = 1; i <= 3; i++) 'q$i': {'answer': 'A'}}}));
      await db.setQuizClasses(again, [malunggay]);
    });

    test('a sheet on the retake quiz is not "already scanned" because of the original, and is numbered try 2', () async {
      final first = await seed('A', days: 7);
      final f = ScanFlow(db, quizId: again, classId: malunggay);
      await f.handle(onAgain('B'));
      expect(f.card, isA<Saved>());
      expect((f.card as Saved).tryNo, 2);
      expect((await rows()).single.id, first); // the original's sheet is untouched
      expect(await db.sheetsFor(again), hasLength(1));
    });

    test('Pick student on the original: Replace takes its own try, never the one on the retake quiz', () async {
      await seed('A', days: 14);
      final second = await seedAgain('B', days: 7);
      final f = flow();
      await f.handle(sheet('999999', 'Z'));
      await f.answer(ana);
      expect((f.card as AlreadyScanned).replaceNo, 1);
      await f.answer(ScanAnswer.replace);
      expect((await db.sheetsFor(again)).single.id, second);
      expect([for (final r in await rows()) await q1(r)], ['Z']);
    });

    test('with a sheet on each quiz the card counts 2 tries, Replace takes the latest on this quiz, Save as try 3 adds one', () async {
      await seed('A', days: 14);
      final second = await seedAgain('B', days: 7);
      var f = ScanFlow(db, quizId: again, classId: malunggay);
      await f.handle(onAgain('C'));
      expect((f.card as AlreadyScanned).tries, 2);
      await f.answer(ScanAnswer.saveRetake);
      expect((f.card as Saved).tryNo, 3);
      expect(await db.sheetsFor(again), hasLength(2));

      // Replace on the original: its own latest try goes, never the one on the retake quiz
      f = ScanFlow(db, quizId: math, classId: malunggay);
      await f.handle(sheet('111111', 'D'));
      expect((f.card as AlreadyScanned).tries, 3);
      expect((f.card as AlreadyScanned).replaceNo, 1);
      await f.answer(ScanAnswer.replace);
      expect(await db.sheetsFor(again), hasLength(2));
      expect((await db.sheetsFor(again)).first.id, second);
      expect((await rows()).length, 1);
    });
  });
}
