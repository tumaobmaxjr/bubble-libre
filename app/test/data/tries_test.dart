import 'dart:convert';

import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 4, 9);

Try _try(int id, double? percent, {int minutes = 0, bool settled = true, int quiz = 1}) =>
    Try(sheetId: id, quizId: quiz, createdAt: _t0.add(Duration(minutes: minutes)), percent: percent, settled: settled && percent != null);

Future<int> _quiz(AppDb db, String name, int classId, DateTime date, {int questions = 20, int? retakeOf, String? rule}) async {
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
      quizDate: date);
  await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= questions; i++) 'q$i': {'answer': 'A'}}}));
  await db.setQuizClasses(id, [classId]);
  if (retakeOf != null) await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(retakeOf: Value(retakeOf)));
  if (rule != null) await db.setRetakeRule(id, rule);
  return id;
}

Future<int> _sheet(AppDb db, int quiz, int cls, int? student, int right, {int questions = 20, bool flagged = false, DateTime? at}) async {
  final id = await db.addSheet(
      quizId: quiz,
      classListId: cls,
      studentRowId: student,
      responsesJson: jsonEncode({'student_id': '004217', for (var q = 1; q <= questions; q++) 'q$q': q <= right ? 'A' : 'B'}),
      flagsJson: flagged
          ? jsonEncode([
              {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
            ])
          : '[]',
      resolvedJson: '{}');
  if (at != null) await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?', [at.millisecondsSinceEpoch ~/ 1000, id]);
  return id;
}

Future<int> _mark(AppDb db, int quiz, int student, String mark) =>
    db.into(db.studentMarks).insert(StudentMarksCompanion.insert(quizId: quiz, studentRowId: student, mark: mark));

void main() {
  group('countedTry', () {
    test('no tries, or none settled: nothing counts', () {
      expect(countedTry([], 'latest'), isNull);
      expect(countedTry([_try(1, null, settled: false)], 'highest'), isNull);
    });

    test('one try counts under either rule, and a null rule means latest', () {
      final one = _try(1, 60);
      for (final rule in ['highest', 'latest', null]) {
        expect(countedTry([one], rule), same(one));
      }
      final tries = [_try(1, 90), _try(2, 50, minutes: 5)];
      expect(countedTry(tries, null)!.sheetId, 2);
    });

    test('three tries: highest takes the best, latest the newest, whatever the order of the list', () {
      final tries = [_try(2, 90, minutes: 5), _try(3, 70, minutes: 9), _try(1, 50)];
      expect(countedTry(tries, 'highest')!.sheetId, 2);
      expect(countedTry(tries, 'latest')!.sheetId, 3);
    });

    test('a tie goes to the later try, by time and then by sheet id', () {
      expect(countedTry([_try(1, 80), _try(2, 80, minutes: 3)], 'highest')!.sheetId, 2);
      expect(countedTry([_try(2, 80, minutes: 3), _try(1, 80)], 'highest')!.sheetId, 2);
      expect(countedTry([_try(1, 80, minutes: 3), _try(2, 80, minutes: 3)], 'highest')!.sheetId, 2);
      // the same fraction reached by different sums is still a tie
      expect(countedTry([_try(1, 60.00000000001), _try(2, 60.0, minutes: 1)], 'highest')!.sheetId, 2);
    });

    test('a try still to check never counts: not as the latest, and not as the highest either', () {
      final tries = [_try(1, 60), _try(2, null, minutes: 5, settled: false)];
      expect(countedTry(tries, 'latest')!.sheetId, 1);
      expect(countedTry(tries, 'highest')!.sheetId, 1);
      // even with a percent on it, an unsettled try is skipped
      final unchecked = Try(sheetId: 3, quizId: 1, createdAt: _t0.add(const Duration(minutes: 9)), percent: 100, settled: false);
      expect(countedTry([_try(1, 60), unchecked], 'highest')!.sheetId, 1);
      expect(countedTry([_try(1, 60), unchecked], 'latest')!.sheetId, 1);
    });

    test('percents compare across quizzes of different lengths', () {
      // 17 of 20 is 85%, 21 of 25 is 84%
      final tries = [_try(1, 100 * 17 / 20), _try(2, 100 * 21 / 25, minutes: 4, quiz: 2)];
      expect(countedTry(tries, 'highest')!.quizId, 1);
      expect(countedTry(tries, 'latest')!.quizId, 2);
    });
  });

  group('tries of a student', () {
    late AppDb db;
    late int cls, ana, ben, q1, retake;
    setUp(() async {
      db = AppDb.memory();
      cls = await db.addClassList('Grade 8');
      ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
      q1 = await _quiz(db, 'Math Quiz 1', cls, DateTime(2026, 11, 4), rule: 'highest');
      retake = await _quiz(db, 'Math Quiz 1 retake', cls, DateTime(2026, 11, 18), questions: 25, retakeOf: q1);
    });
    tearDown(() => db.close());

    test('triesFor: sheets on the quiz and on its retake quizzes, oldest first, only the student\'s', () async {
      final a = await _sheet(db, q1, cls, ana, 14, at: DateTime(2026, 11, 4));
      await _sheet(db, q1, cls, ben, 20);
      final b = await _sheet(db, q1, cls, ana, 16, at: DateTime(2026, 11, 5));
      final c = await _sheet(db, retake, cls, ana, 21, questions: 25, at: DateTime(2026, 11, 18));
      final tries = await triesFor(db, q1, ana);
      expect(tries.map((t) => t.sheetId), [a, b, c]);
      expect(tries.map((t) => t.quizId), [q1, q1, retake]);
      expect(tries.map((t) => t.percent), [70, 80, 84]);
      expect(tries.every((t) => t.settled), isTrue);
      expect(countedTry(tries, 'highest')!.sheetId, c);
      // asked from the retake quiz's side, nothing is found: tries hang off the original
      expect(await triesFor(db, retake, ana), hasLength(1));
    });

    test('a try with a flag left, or on a quiz with no key, is not settled', () async {
      await _sheet(db, q1, cls, ana, 20, flagged: true);
      final noKey = await _quiz(db, 'No key', cls, DateTime(2026, 11, 20), retakeOf: q1);
      await db.customStatement('UPDATE quizzes SET key_json = NULL WHERE id = ?', [noKey]);
      await _sheet(db, noKey, cls, ana, 20);
      final tries = await triesFor(db, q1, ana);
      expect(tries.map((t) => t.settled), [false, false]);
      expect(countedTry(tries, 'highest'), isNull);
    });

    test('the report counts a student once: the counted try, "2 tries", and an unchecked one wins the row', () async {
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4)); // 90
      await _sheet(db, retake, cls, ana, 15, questions: 25, at: DateTime(2026, 11, 18)); // 60
      final r = await studentReport(db, ana);
      expect(r.rows.map((x) => x.quiz.name), ['Math Quiz 1']); // the retake quiz is not a column
      expect(r.rows.single.result, ReportResult.passed);
      expect(r.rows.single.percent, 90); // highest
      expect(r.rows.single.tries, 2);
      expect((r.taken, r.assigned), (1, 1));
      expect(r.average, 90);

      await _sheet(db, q1, cls, ana, 20, flagged: true, at: DateTime(2026, 11, 19));
      final open = await studentReport(db, ana);
      expect(open.rows.single.result, ReportResult.toCheck);
      expect(open.rows.single.percent, 90); // the finished tries still give the score
      expect(open.rows.single.tries, 3);
    });

    test('latest rule: the newest finished try counts even when lower', () async {
      await db.setRetakeRule(q1, 'latest');
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 15, questions: 25, at: DateTime(2026, 11, 18));
      expect((await studentReport(db, ana)).rows.single.percent, 60);
    });

    test('a retake quiz whose original is not on the class stays a column of its own', () async {
      final other = await db.addClassList('Other');
      final solo = await _quiz(db, 'Solo retake', other, DateTime(2026, 11, 2), retakeOf: q1);
      final zed = await db.addStudent(classListId: other, studentId: '1', name: 'Zed');
      await _sheet(db, solo, other, zed, 10);
      expect((await studentReport(db, zed)).rows.map((x) => x.quiz.name), ['Solo retake']);
    });

    test('a try waiting for a key keeps the row open, as Done is held back: the 80% is not final', () async {
      final noKey = await _quiz(db, 'No key', cls, DateTime(2026, 11, 20), retakeOf: q1);
      await db.customStatement('UPDATE quizzes SET key_json = NULL WHERE id = ?', [noKey]);
      await _sheet(db, q1, cls, ana, 16, at: DateTime(2026, 11, 4)); // 80
      await _sheet(db, noKey, cls, ana, 20, at: DateTime(2026, 11, 20));
      final r = await studentReport(db, ana);
      expect(r.rows.single.result, ReportResult.noKey);
      expect(r.hasOpenRows, isTrue);
      expect((await loadDashboard(db, cls)).quizzes.single.summary.done(newerQuizExists: false), isFalse);
      // nor is it in any average yet
      expect(r.average, isNull);
      expect((await loadDashboard(db, cls)).quizzes.single.summary.average(newerQuizExists: false), isNull);
    });

    test('a quiz\'s own screens count only its own sheets; the retake quiz\'s join its tries', () async {
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 20, questions: 25, flagged: true, at: DateTime(2026, 11, 18));
      final q = (await quizSummaries(db)).firstWhere((q) => q.quiz.id == q1);
      expect(q.sheets, hasLength(2));
      expect(q.own.map((s) => s.row.quizId), [q1]);
      expect(q.toCheck, 0); // the retake quiz's sheet to check is its own row's
      expect(homeLine(q), contains('1 sheet'));
      expect(homeLine(q), isNot(contains('to check')));
    });

    test('item analysis of a quiz takes the sheets that count there, not every try', () async {
      await _sheet(db, q1, cls, ana, 10, at: DateTime(2026, 11, 4)); // 50
      await _sheet(db, retake, cls, ana, 25, questions: 25, at: DateTime(2026, 11, 18)); // 100 counts
      final d = await loadDashboard(db, cls);
      expect(d.hard[q1]!.top, isNull);
      expect(d.hard[retake], isNull); // not a column
    });

    test('Home: a retake quiz is not a newer quiz that makes the originals absent Done', () async {
      await db.setPassPercent(q1, 50);
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, retake, cls, ana, 18, questions: 25); // ben has no sheet
      final all = await quizSummaries(db);
      expect(doneOnHome(all.firstWhere((q) => q.quiz.id == q1), all), isFalse);
    });

    test('Home: a student with a mark and a sheet still counts in the total', () async {
      await _sheet(db, q1, cls, ben, 10);
      await _mark(db, q1, ben, 'excused');
      final c = (await quizSummaries(db)).firstWhere((q) => q.quiz.id == q1).classes.single;
      expect((c.scanned, c.total), (1, 2));
    });

    test('markedStudents: a removed student is not counted', () async {
      await _mark(db, q1, ben, 'exempt');
      await db.removeStudent(ben);
      final students = await db.allStudents(includeRemoved: true);
      expect(markedStudents(await db.marksFor(q1), students, const []), 0);
    });

    test('Home: a retake quiz newest in a class does not crash the card of an unfinished original', () async {
      final other = await db.addClassList('Grade 9');
      await db.addStudent(classListId: other, studentId: '004299', name: 'Cy Lim');
      await db.setQuizClasses(q1, [cls, other]);
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, q1, cls, ben, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 20, questions: 25, at: DateTime(2026, 11, 18));
      await _sheet(db, retake, cls, ben, 20, questions: 25, at: DateTime(2026, 11, 19)); // the retake is finished, the original is not
      final card = inProgress(await quizSummaries(db));
      expect((card!.quiz.quiz.id, card.cls.id), (q1, other));
    });

    test('dashboard: 2 tries make 1 scanned, the class average counts the counted try once', () async {
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 5));
      await _sheet(db, retake, cls, ana, 20, questions: 25, at: DateTime(2026, 11, 18)); // 80
      await _sheet(db, q1, cls, ben, 10, at: DateTime(2026, 11, 4));
      final d = await loadDashboard(db, cls);
      final s = d.quizzes.single.summary;
      expect((s.total, s.scanned), (2, 2));
      expect(s.scanned, lessThanOrEqualTo(s.total));
      expect((s.counted, s.passed, s.below), (2, 1, 1));
      expect(s.average(newerQuizExists: false), (90 + 50) / 2);
      expect(s.done(newerQuizExists: false), isTrue);
      expect(s.scannedText(newerQuizExists: false), '2 of 2 scanned');
      expect(d.hard[q1]!.sheets, 3); // the sheets on this quiz itself, as before
    });

    test('Home: the quiz sees its retakes\' sheets, the progress counts students, and no retake quiz is ever Done', () async {
      await db.setPassPercent(q1, 70);
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, q1, cls, ana, 16);
      await _sheet(db, retake, cls, ana, 20, questions: 25);
      await _sheet(db, q1, cls, ben, 10);
      await _sheet(db, retake, cls, ben, 10, questions: 25);
      final all = await quizSummaries(db);
      final original = all.firstWhere((q) => q.quiz.id == q1);
      expect(original.sheets, hasLength(5));
      expect((original.classes.single.scanned, original.classes.single.total), (2, 2));
      expect((original.latestClass!.scanned, original.latestClass!.total), (2, 2));
      expect(doneOnHome(original, all), isTrue);
      expect(doneOnHome(all.firstWhere((q) => q.quiz.id == retake), all), isFalse);
      expect(classStats(countedSheets(original.sheets, original.quiz.retakeRule), 70).mps, 70); // highest: Ana 90, Ben 50
    });
  });

  group('marks', () {
    late AppDb db;
    late int cls, ana, ben, cy, q1;
    setUp(() async {
      db = AppDb.memory();
      cls = await db.addClassList('Grade 8');
      ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
      cy = await db.addStudent(classListId: cls, studentId: '004219', name: 'Cy Lim');
      q1 = await _quiz(db, 'Math Quiz 1', cls, DateTime(2026, 11, 4));
    });
    tearDown(() => db.close());

    test('a marked student is not Missing or absent, and is left out of the totals and Done', () async {
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, q1, cls, ben, 14);
      await _mark(db, q1, cy, 'excused');
      final r = await studentReport(db, cy);
      expect(r.rows.single.result, ReportResult.excused);
      expect(isMissing(r), isFalse);
      expect((r.taken, r.assigned), (0, 0));
      expect(r.average, isNull);

      final s = (await loadDashboard(db, cls)).quizzes.single.summary;
      expect((s.total, s.scanned, s.notScanned), (2, 2, 0));
      expect(s.done(newerQuizExists: false), isTrue);
      expect(s.absent(newerQuizExists: true), 0);
      expect(s.scannedText(newerQuizExists: false), '2 of 2 scanned');
    });

    test('Exempt reads the same, and a mark before any scan shows the mark, not Not scanned yet', () async {
      await _mark(db, q1, cy, 'exempt');
      expect((await studentReport(db, cy)).rows.single.result, ReportResult.exempt);
      expect((await studentReport(db, ana)).rows.single.result, ReportResult.notScanned);
    });

    test('40 students, 2 marked: "36 of 38 scanned", then "37 scanned, 1 absent"', () async {
      final big = await db.addClassList('Big');
      final ids = [for (var i = 0; i < 40; i++) await db.addStudent(classListId: big, studentId: '${100 + i}', name: 'Student $i')];
      final q = await _quiz(db, 'Big quiz', big, DateTime(2026, 11, 5));
      await _mark(db, q, ids[38], 'excused');
      await _mark(db, q, ids[39], 'exempt');
      for (final id in ids.take(36)) {
        await _sheet(db, q, big, id, 15);
      }
      var s = (await loadDashboard(db, big)).quizzes.single.summary;
      expect(s.scannedText(newerQuizExists: false), '36 of 38 scanned');
      await _sheet(db, q, big, ids[36], 15);
      s = (await loadDashboard(db, big)).quizzes.single.summary;
      expect(s.scannedText(newerQuizExists: true), '37 scanned, 1 absent');
      expect(s.done(newerQuizExists: false), isFalse);
    });

    test('a try overrides the mark, and clearing the sheet brings the mark back', () async {
      await _sheet(db, q1, cls, ana, 18);
      await _mark(db, q1, cy, 'excused');
      final sheet = await _sheet(db, q1, cls, cy, 16);
      final r = await studentReport(db, cy);
      expect(r.rows.single.result, ReportResult.passed);
      expect((r.taken, r.assigned), (1, 1));
      final s = (await loadDashboard(db, cls)).quizzes.single.summary;
      expect((s.total, s.scanned), (3, 2));
      expect(s.scanned, lessThanOrEqualTo(s.total));

      await db.deleteSheet(sheet);
      expect((await studentReport(db, cy)).rows.single.result, ReportResult.excused);
      expect((await loadDashboard(db, cls)).quizzes.single.summary.total, 2);
    });

    test('Home counts a marked student out of the class total', () async {
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, q1, cls, ben, 14);
      await _mark(db, q1, cy, 'exempt');
      final all = await quizSummaries(db);
      final c = all.single.classes.single;
      expect((c.scanned, c.total, c.unfinished), (2, 2, false));
      expect(doneOnHome(all.single, all), isTrue);
    });

    test('removing a student keeps their mark; deleting the quiz, the student\'s class or the original removes it', () async {
      await _mark(db, q1, cy, 'excused');
      await db.removeStudent(cy);
      expect(await db.marksFor(q1), {cy: 'excused'});
      await db.deleteQuiz(q1);
      expect(await db.select(db.studentMarks).get(), isEmpty);

      final q2 = await _quiz(db, 'Q2', cls, DateTime(2026, 11, 6));
      await _mark(db, q2, ana, 'exempt');
      await db.deleteClassList(cls);
      expect(await db.select(db.studentMarks).get(), isEmpty);
    });
  });

  group('deleting quizzes with retakes', () {
    late AppDb db;
    late int cls, ana, q1, retake;
    setUp(() async {
      db = AppDb.memory();
      cls = await db.addClassList('Grade 8');
      ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      q1 = await _quiz(db, 'Math Quiz 1', cls, DateTime(2026, 11, 4), rule: 'highest');
      retake = await _quiz(db, 'Math Quiz 1 retake', cls, DateTime(2026, 11, 18), retakeOf: q1);
      await _sheet(db, q1, cls, ana, 10);
      await _sheet(db, retake, cls, ana, 18);
    });
    tearDown(() => db.close());

    test('deleting a retake quiz leaves the original with its own tries', () async {
      await db.deleteQuiz(retake);
      expect((await triesFor(db, q1, ana)).map((t) => t.quizId), [q1]);
      expect((await studentReport(db, ana)).rows.single.tries, 1);
    });

    test('deleting the original frees its retake quiz as a quiz of its own: no orphan tries, no broken report', () async {
      await db.deleteQuiz(q1);
      final r = (await db.getQuiz(retake))!;
      expect((r.retakeOf, r.retakeRule), (null, 'highest')); // the rule its tries were counted under
      final report = await studentReport(db, ana);
      expect(report.rows.map((x) => (x.quiz.name, x.result, x.tries)), [('Math Quiz 1 retake', ReportResult.passed, 1)]);
      expect(await db.sheetsFor(retake), hasLength(1));
    });
  });
}
