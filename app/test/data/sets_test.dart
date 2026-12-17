// Sets of a quiz (spec 2026-12-18): Set A is the quiz itself; Set B to D share its layout under their own sheet number
// and have their own key.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/gradebook.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:flutter_test/flutter_test.dart';

String _key(String letters, {Map<String, num> points = const {}}) => jsonEncode({
      'questions': {for (final (i, l) in letters.split('').indexed) 'q${i + 1}': {'answer': l, 'points': ?points['q${i + 1}']}}
    });

void main() {
  late AppDb db;
  late int quiz, cls;
  setUp(() async {
    db = AppDb.memory()..random = Random(5);
    quiz = await createQuiz(db, {'name': 'Quiz', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 2}]});
    cls = await db.addClassList('7-A');
    await db.setQuizClasses(quiz, [cls]);
  });
  tearDown(() => db.close());

  Future<int> student(String name, String id) => db.addStudent(classListId: cls, studentId: id, name: name);
  Future<int> sheet(int? student, String letters, {String? set}) => db.addSheet(
      quizId: quiz, classListId: cls, studentRowId: student, setLetter: set,
      responsesJson: jsonEncode({for (final (i, l) in letters.split('').indexed) 'q${i + 1}': l}), flagsJson: '[]', resolvedJson: '{}');
  Future<Map<String, (String?, double?, double?)>> scores() async =>
      {for (final v in await sheetViews(db, (await db.getQuiz(quiz))!)) v.student!.name: (v.row.setLetter, v.score, v.grade?.maxScore)};

  test('a quiz has one set until the teacher asks for more; the sets have their own numbers', () async {
    expect(await db.setsOf(quiz), isEmpty);
    await db.setSetCount(quiz, 3);
    final sets = await db.setsOf(quiz);
    expect([for (final s in sets) (s.letter, s.keyJson)], [('B', null), ('C', null)]);
    final ids = [quiz, for (final s in sets) s.id];
    expect({for (final i in ids) i ~/ 250}, hasLength(3), reason: 'half of one set over half of another must not be a quiz');
    expect({for (final i in ids) i % 250}, hasLength(3));
    await db.setSetCount(quiz, 4); // more: the others stay as they are
    expect((await db.setsOf(quiz)).take(2), sets);
  });

  test("every sheet grades with its own set's key", () async {
    await db.setSetCount(quiz, 3);
    await db.setKey(quiz, _key('AB'));
    await db.setSetKey(quiz, 'B', _key('CD'));
    await sheet(await student('Ana', '1'), 'AB');
    await sheet(await student('Ben', '2'), 'AB', set: 'B');
    await sheet(await student('Cat', '3'), 'CD', set: 'B');
    await sheet(await student('Dan', '4'), 'AB', set: 'C');
    expect(await scores(), {'Ana': (null, 2, 2), 'Ben': ('B', 0, 2), 'Cat': ('B', 2, 2), 'Dan': ('C', null, null)});
    await db.setSetKey(quiz, 'C', _key('AA'));
    expect((await scores())['Dan'], ('C', 1, 2));
    await db.setSetKey(quiz, 'A', _key('BB')); // Set A is the quiz's own key
    expect((await scores())['Ana'], (null, 1, 2));
    expect((await db.getQuiz(quiz))!.keyJson, _key('BB'));
  });

  test('a letter with no set is never graded with the key of Set A', () async {
    await db.setKey(quiz, _key('AB'));
    await sheet(await student('Ana', '1'), 'AB', set: 'D');
    expect((await scores())['Ana'], ('D', null, null));
  });

  test("points and ways to score of the quiz's sections fill every set's key; a set's question may have its own", () async {
    await db.setSections(quiz, [{'type': 'options', 'options': 4, 'count': 2, 'points': 2}]);
    await db.setSetCount(quiz, 2);
    await db.setKey(quiz, _key('AB'));
    await db.setSetKey(quiz, 'B', _key('CD', points: {'q1': 5}));
    final keys = await keysOf(db, (await db.getQuiz(quiz))!);
    expect(keys.letters, ['A', 'B']);
    expect(keys.missing, isEmpty);
    expect((maxScoreOf(keys.of(null)!), maxScoreOf(keys.of('B')!)), (4, 7));
    expect(keys.total, isNull, reason: 'the sets do not agree');
    await db.setSetKey(quiz, 'B', _key('CD'));
    expect((await keysOf(db, (await db.getQuiz(quiz))!)).total, 4);
  });

  test("tries, the report and the gradebook use each sheet's set", () async {
    await db.setSetCount(quiz, 2);
    await db.setKey(quiz, _key('AB'));
    await db.setSetKey(quiz, 'B', _key('CD'));
    final ana = await student('Ana', '1'), ben = await student('Ben', '2');
    await sheet(ana, 'AC'); // 1 of 2
    await sheet(ana, 'CD', set: 'B'); // 2 of 2, the latest
    await sheet(ben, 'CD', set: 'B');
    expect([for (final t in await triesFor(db, quiz, ana)) t.percent], [50, 100]);
    expect([for (final e in (await triesList(db, quiz, ana))!.entries) e.sheet.score], [1, 2]);
    final reports = await classReports(db, cls);
    expect({for (final r in reports) r.student.name: r.rows.single.percent}, {'Ana': 100, 'Ben': 100});
    final book = await classGradebook(db, cls);
    expect((book.columns.single.outOf, book.columns.single.status), (2, 'Done'));
    expect(book.noKey, isEmpty);
  });

  test('where the totals differ the gradebook says By set, not that a key is missing', () async {
    await db.setSetCount(quiz, 2);
    await db.setKey(quiz, _key('AB'));
    await db.setSetKey(quiz, 'B', _key('CD', points: {'q1': 5}));
    await sheet(await student('Ana', '1'), 'AB');
    final book = await classGradebook(db, cls);
    expect((book.columns.single.outOf, book.columns.single.status), (null, 'Done'));
  });

  test('the gradebook waits only for a set that was used', () async {
    await db.setSetCount(quiz, 2);
    await db.setKey(quiz, _key('AB'));
    await sheet(await student('Ana', '1'), 'AB');
    expect((await classGradebook(db, cls)).noKey, isEmpty);
    await sheet(await student('Ben', '2'), 'AB', set: 'B');
    final book = await classGradebook(db, cls);
    expect(book.noKey, ['Quiz']);
    expect(book.columns.single.status, 'No key yet');
  });

  test('a set goes only while it has no sheet, and its number is never used again', () async {
    await db.setSetCount(quiz, 4);
    final [b, c, d] = await db.setsOf(quiz);
    await sheet(await student('Ana', '1'), 'AB', set: 'C');
    await expectLater(db.setSetCount(quiz, 2), throwsStateError);
    expect(await db.setsOf(quiz), [b, c, d], reason: 'all or nothing');
    await db.setSetCount(quiz, 3);
    expect(await db.setsOf(quiz), [b, c]);
    expect(await db.templateIdFree(d.id), isFalse);
    await db.deleteQuiz(quiz);
    expect(await db.allSets(), isEmpty);
    for (final id in [quiz, b.id, c.id, d.id]) {
      expect(await db.templateIdFree(id), isFalse);
      expect((await db.templateIdMemory()).$2, contains(id));
    }
  });

  test('a live set is never handed out as a new number', () async {
    await db.setSetCount(quiz, 4);
    for (final s in await db.setsOf(quiz)) {
      expect(await db.templateIdFree(s.id), isFalse);
      expect((await db.templateIdMemory()).$2, contains(s.id));
    }
  });

  test('the number on a sheet gives the quiz and its set', () async {
    await db.setSetCount(quiz, 2);
    final b = (await db.setsOf(quiz)).single;
    final (q, none) = (await db.quizOfSheet(quiz))!;
    expect((q.id, none), (quiz, null));
    final (q2, letter) = (await db.quizOfSheet(b.id))!;
    expect((q2.id, letter), (quiz, 'B'));
    expect(await db.quizOfSheet(b.id == 1 ? 2 : 1), isNull);
  });

  test("a new layout drops every set's key; a copy takes the sets and their keys", () async {
    await db.setSetCount(quiz, 2);
    await db.setKey(quiz, _key('AB'));
    await db.setSetKey(quiz, 'B', _key('CD'));
    final copy = await db.duplicateQuiz(quiz, name: 'Copy');
    final copied = (await db.setsOf(copy)).single;
    expect((copied.letter, copied.keyJson), ('B', _key('CD')));
    expect(copied.id, isNot((await db.setsOf(quiz)).single.id));
    await updateQuizSpec(db, quiz, {'name': 'Quiz', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 3}]});
    expect((await db.setsOf(quiz)).single.keyJson, isNull);
    expect((await db.setsOf(copy)).single.keyJson, isNotNull);
  });

  test('a set is a change to its quiz', () async {
    Future<void> changes(Future<void> Function() action) async {
      await db.customStatement('UPDATE quizzes SET changed_at = 5');
      await action();
      expect((await db.getQuiz(quiz))!.changedAt!.millisecondsSinceEpoch, greaterThan(5000));
    }
    await changes(() => db.setSetCount(quiz, 2));
    await changes(() => db.setSetKey(quiz, 'B', _key('CD')));
    await changes(() => db.setSetCount(quiz, 1));
  });

  test('a printed key sheet locks the layout but is not a print of the quiz', () async {
    await db.markKeySheet(quiz);
    final q = (await db.getQuiz(quiz))!;
    expect((q.printedAt, AppDb.isLocked(q, scanned: false)), (null, true));
    await db.unmarkKeySheet(quiz);
    expect(AppDb.isLocked((await db.getQuiz(quiz))!, scanned: false), isFalse);
  });

  test('a backup keeps the sets, their keys and whose sheet is which', () async {
    await db.setSetCount(quiz, 2);
    await db.setSetKey(quiz, 'B', _key('CD'));
    await sheet(await student('Ana', '1'), 'CD', set: 'B');
    final dir = Directory.systemTemp.createTempSync('bl_sets');
    addTearDown(() => dir.deleteSync(recursive: true));
    await db.backupTo('${dir.path}/b.sqlite');
    expect(await db.backupContents('${dir.path}/b.sqlite'), (quizzes: 1, sheets: 1));
    final back = AppDb.open(File('${dir.path}/b.sqlite'));
    addTearDown(back.close);
    expect((await back.setsOf(quiz)).single.keyJson, _key('CD'));
    expect((await sheetViews(back, (await back.getQuiz(quiz))!)).single.score, 2);
  });
}
