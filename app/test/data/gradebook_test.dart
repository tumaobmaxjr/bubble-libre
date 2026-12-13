import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/gradebook.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:bubblelibre/widgets/charts.dart' show shownPercent;
import 'package:flutter_test/flutter_test.dart';

import 'gradebook_fixture.dart';

void main() {
  late AppDb db;
  setUp(() => db = AppDb.memory());
  tearDown(() => db.close());

  GradebookRow row(ClassGradebook b, String last) => b.rows.singleWhere((r) => r.last == last);

  /// A class of one student, Ana.
  Future<(int cls, int ana)> oneStudent() async {
    final cls = await db.addClassList('Grade 8');
    return (cls, await student(db, cls, '004217', 'Ana Reyes'));
  }

  group('the board fixture', () {
    late ({int cls, int q1, int q2, int q3, int retake}) f;
    late ClassGradebook book;
    setUp(() async {
      f = await boardFixture(db);
      book = await classGradebook(db, f.cls);
    });

    test('board fixture', () {
      expect(book.rows.map((r) => r.last), ['Aquino', 'Bautista', 'Cruz', 'Dela Cruz', 'Garcia', 'Santos', 'Villanueva']);
      final aquino = row(book, 'Aquino');
      expect((aquino.first, aquino.studentId), ('Leo', '136512090014'));
      expect(aquino.cells.map((c) => c.score), [18, 16, 21]);
      expect(aquino.cells.map((c) => c.percent), [90, 80, 84]);
      expect((aquino.average, aquino.result, aquino.removed), (85, 'Passed', false));
      final bautista = row(book, 'Bautista');
      expect((bautista.cells[1].score, bautista.average, bautista.result), (17, 73, 'Below'));
      expect((bautista.cells[0].below, bautista.cells[1].below), (true, false));
      final missed = row(book, 'Dela Cruz').cells[1];
      expect((missed.kind, missed.score, missed.percent, missed.below), (GradeKind.missedZero, 0, 0, true));
      expect(row(book, 'Dela Cruz').average, 53);
      expect(row(book, 'Garcia').cells[0].kind, GradeKind.exempt);
      final santos = row(book, 'Santos');
      expect(santos.cells.take(2).map((c) => c.kind), [GradeKind.notOnList, GradeKind.notOnList]);
      expect((santos.average, santos.result), (88, 'Passed'));
      final cruz = row(book, 'Cruz');
      expect((cruz.cells[0].kind, cruz.cells[2].kind, cruz.cells[2].score), (GradeKind.excused, GradeKind.toCheck, null));
      expect((cruz.average, cruz.result), (null, 'To check'));
      final gone = row(book, 'Villanueva');
      expect((gone.removed, gone.cells[1].kind, gone.cells[2].kind), (true, GradeKind.empty, GradeKind.empty));
      expect((gone.average, gone.result), (70, 'Below'));
    });

    test('columns', () {
      expect(book.columns.map((c) => c.quiz.name), ['Math Quiz 1', 'Math Quiz 2', 'Math Quiz 3']);
      expect(book.columns.map((c) => c.status), ['Done', 'Done', '1 to check']);
      expect(book.columns.map((c) => c.retakeRule), [null, 'highest', null]);
      expect(book.columns.map((c) => c.outOf), [20, 20, 25]);
      expect(book.columns.first.date, DateTime(2026, 10, 24));
      expect(book.averageMark, '75%');
      expect(book.toCheck, {'Math Quiz 3': 1});
      expect([book.notTaken, book.unreadable, book.notMatched, book.noKey], [isEmpty, 0, isEmpty, isEmpty]);
    });

    test('matches the dashboard', () async {
      final dashboard = await loadDashboard(db, f.cls);
      for (final c in book.columns) {
        final e = dashboard.quizzes.singleWhere((e) => e.quiz.id == c.quiz.id);
        expect(c.status == 'Done', e.summary.done(newerQuizExists: e.newerExists), reason: c.quiz.name);
      }
    });

    test('openCells', () {
      final open = openCells([book]);
      expect((open.toCheck, open.noColumns), (1, false));
      expect(open.toCheckQuizzes, ['Math Quiz 3']);
      expect(open.noKey, isEmpty);
    });
  });

  test('open cell blocks the average', () async {
    final (cls, ana) = await oneStudent();
    for (var i = 1; i <= 3; i++) {
      await sheet(db, await quiz(db, 'Quiz $i', cls, DateTime(2026, 9, i)), cls, ana, 20);
    }
    await sheet(db, await quiz(db, 'Quiz 4', cls, DateTime(2026, 9, 4), key: false), cls, ana, 20);
    final book = await classGradebook(db, cls);
    final r = book.rows.single;
    expect((r.cells.last.kind, r.average, r.result), (GradeKind.noKey, null, 'To check'));
    expect([book.columns.last.status, book.columns.last.outOf, book.noKey], ['No key yet', null, ['Quiz 4']]);
    expect(openCells([book]).noKey, ['Quiz 4']);
  });

  test('a retake quiz with no key: the column is not Done, and the retake is the one named', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: q, key: false);
    await sheet(db, q, cls, ana, 18);
    await sheet(db, retake, cls, ana, 20);
    final book = await classGradebook(db, cls);
    expect((book.rows.single.cells.single.kind, book.columns.single.status), (GradeKind.noKey, 'No key yet'));
    expect(book.noKey, ['Quiz 1 retake']);
    expect(book.columns.single.retakeRule, 'latest');
  });

  test('retake try to check', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1), rule: 'highest');
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: q);
    await sheet(db, q, cls, ana, 18);
    await sheet(db, retake, cls, ana, 20, flagged: true);
    final r = (await classGradebook(db, cls)).rows.single;
    expect((r.cells.single.kind, r.cells.single.score, r.cells.single.percent), (GradeKind.toCheck, null, null));
    expect((r.average, r.result), (null, 'To check'));
  });

  test('retake of another length', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), questions: 25, retakeOf: q);
    await sheet(db, q, cls, ana, 10);
    await sheet(db, retake, cls, ana, 17);
    final r = (await classGradebook(db, cls)).rows.single;
    final c = r.cells.single;
    expect((c.kind, c.text, c.score, c.percent, c.below), (GradeKind.retakeOtherLength, '17/25 retake', null, 68, true));
    expect(r.average, 68);
  });

  test('just under the mark', () async {
    final (cls, ana) = await oneStudent();
    await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1), questions: 63), cls, ana, 47); // 74.6
    final r = (await classGradebook(db, cls)).rows.single;
    expect((r.cells.single.percent, r.cells.single.below, r.average, r.result), (74, true, 74, 'Below'));
  });

  test('an average of exactly the mark is Passed, whatever the floating point says', () async {
    final (cls, ana) = await oneStudent();
    // 100, 83.33… and 41.66… sum to 224.999…: exactly 75
    for (final (i, (questions, right)) in [(20, 20), (6, 5), (12, 5)].indexed) {
      await sheet(db, await quiz(db, 'Quiz ${i + 1}', cls, DateTime(2026, 9, i + 1), questions: questions), cls, ana, right);
    }
    final r = (await classGradebook(db, cls)).rows.single;
    expect((r.average, r.result), (75, 'Passed'));
    // the app's own number, which the Students tab and report show
    final app = (await studentReport(db, ana)).average!;
    expect((app, shownPercent(app, 75)), (75, 75));
  });

  test('not Done stays Not scanned', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1)), cls, ana, 20);
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2)), cls, ana, 16);
    await sheet(db, (await db.quizzesOfClass(cls)).first.id, cls, ben, 10);
    final book = await classGradebook(db, cls);
    final r = row(book, 'Cruz');
    expect((r.cells.last.kind, r.cells.last.percent, r.average), (GradeKind.notScanned, null, 50));
    expect(book.columns.map((c) => c.status), ['Done', 'In progress']);
  });

  test('different pass marks', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final q1 = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1), questions: 25, pass: 70);
    final q2 = await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2), pass: 80);
    await sheet(db, q1, cls, ana, 18); // 72
    await sheet(db, q2, cls, ana, 16); // 80
    await sheet(db, q1, cls, ben, 17); // 68
    await sheet(db, q2, cls, ben, 16);
    final book = await classGradebook(db, cls);
    expect(book.averageMark, "Each quiz's");
    expect((row(book, 'Reyes').average, row(book, 'Reyes').result), (76, 'Passed'));
    expect((row(book, 'Cruz').average, row(book, 'Cruz').result), (74, 'Below'));
    // the app's summary and report card hold the average to the same mark
    for (final r in await classReports(db, cls)) {
      expect(shownPercent(r.average!, r.averageMark), r.student.id == ana ? 76 : 74);
      expect(r.averageMark, 75);
    }
  });

  test('the average is held to the marks of the scored quizzes, not the latest quiz\'s', () async {
    final (cls, ana) = await oneStudent();
    await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1), questions: 63, pass: 73), cls, ana, 46); // 73.02
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2), questions: 32, pass: 80), cls, ana, 23); // 71.9
    final r = await studentReport(db, ana);
    final mine = (await classGradebook(db, cls)).rows.single;
    expect((r.averageMark, mine.average, shownPercent(r.average!, r.averageMark)), (77, 72, 72));
    expect(shownPercent(r.average!, 70), 72);
  });

  test('quiz not taken', () async {
    final (cls, ana) = await oneStudent();
    await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1)), cls, ana, 20);
    await quiz(db, 'Quiz 4', cls, DateTime(2026, 9, 4));
    final book = await classGradebook(db, cls);
    expect(book.columns.map((c) => c.quiz.name), ['Quiz 1']);
    expect(book.notTaken, ['Quiz 4']);
    expect(book.rows.single.cells, hasLength(1));
  });

  test('only marks: the quiz has a column, and is not Done', () async {
    final (cls, ana) = await oneStudent();
    await db.setMark(await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1)), ana, 'excused');
    final book = await classGradebook(db, cls);
    expect((book.columns.single.status, book.rows.single.result, book.rows.single.average), ('In progress', 'No scores yet', null));
  });

  test('no quiz', () async {
    final (cls, _) = await oneStudent();
    final book = await classGradebook(db, cls);
    expect([book.columns, book.averageMark], [isEmpty, null]);
    expect([book.rows.single.cells, book.rows.single.result], [isEmpty, 'No scores yet']);
    expect(openCells([book]).noColumns, isTrue);
  });

  test('unmatched sheet', () async {
    final (cls, ana) = await oneStudent();
    await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Math Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q, cls, ana, 20);
    await sheet(db, q, cls, null, 10);
    final book = await classGradebook(db, cls);
    expect(book.notMatched, {'Math Quiz 1': 1});
    expect(row(book, 'Cruz').cells.single.kind, GradeKind.toCheck);
    expect(book.columns.single.status, '1 to check');
  });

  test('a sheet to check that is nobody\'s cell still keeps the quiz from Done', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q, cls, ana, 20);
    await sheet(db, q, cls, null, 10);
    final book = await classGradebook(db, cls);
    expect(book.columns.single.status, 'In progress');
    final e = (await loadDashboard(db, cls)).quizzes.single;
    expect(e.summary.done(newerQuizExists: e.newerExists), isFalse);
  });

  test('an unreadable quiz and sheet are left out and counted', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    final bad = await sheet(db, q, cls, null, 1);
    await sheet(db, q, cls, ana, 20);
    final broken = await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2));
    await db.customStatement("UPDATE sheets SET flags_json = 'x' WHERE id = ?", [bad]);
    await db.customStatement("UPDATE quizzes SET template_json = 'x' WHERE id = ?", [broken]);
    final book = await classGradebook(db, cls);
    expect([book.columns.length, book.unreadable, book.unreadableSheets, book.notTaken], [1, 1, 1, isEmpty]);
    expect(book.columns.single.status, 'In progress');
  });

  Future<void> spoil(int sheet) => db.customStatement("UPDATE sheets SET flags_json = 'x' WHERE id = ?", [sheet]);

  test('an unreadable sheet makes its student To check, never a final average', () async {
    final (cls, ana) = await oneStudent();
    final bad = await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1)), cls, ana, 5);
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2)), cls, ana, 20);
    await spoil(bad);
    final book = await classGradebook(db, cls);
    final r = book.rows.single;
    expect((r.cells.first.kind, r.average, r.result), (GradeKind.toCheck, null, 'To check'));
    expect([book.columns.first.status, book.toCheck, book.unreadableSheets], ['1 to check', {'Quiz 1': 1}, 1]);
  });

  test('an unreadable sheet beside a readable try, and a removed student whose only sheet is unreadable', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q, cls, ana, 20);
    await spoil(await sheet(db, q, cls, ana, 10));
    await spoil(await sheet(db, q, cls, ben, 10));
    await db.removeStudent(ben);
    final book = await classGradebook(db, cls);
    for (final last in ['Reyes', 'Cruz']) {
      expect((row(book, last).cells.single.kind, row(book, last).result), (GradeKind.toCheck, 'To check'), reason: last);
    }
  });

  test('an unreadable unmatched sheet may be anyone\'s: whoever has no sheet there is To check', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final q1 = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q1, cls, ana, 20);
    await spoil(await sheet(db, q1, cls, null, 10));
    final q2 = await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2));
    await sheet(db, q2, cls, ana, 20);
    await sheet(db, q2, cls, ben, 20);
    final book = await classGradebook(db, cls);
    expect((row(book, 'Cruz').cells.first.kind, row(book, 'Cruz').average), (GradeKind.toCheck, null));
    expect((row(book, 'Reyes').cells.first.kind, row(book, 'Reyes').average), (GradeKind.score, 100));
  });

  test('a sheet on an unreadable retake quiz is an unreadable sheet of the column', () async {
    final (cls, ana) = await oneStudent();
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: q);
    await sheet(db, retake, cls, ana, 5);
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 3)), cls, ana, 20);
    await db.customStatement("UPDATE quizzes SET template_json = 'x' WHERE id = ?", [retake]);
    final book = await classGradebook(db, cls);
    expect(book.notTaken, isEmpty);
    expect((book.rows.single.cells.first.kind, book.rows.single.average), (GradeKind.toCheck, null));
  });

  test('an unreadable unmatched sheet whose ID reads clearly blocks only that student', () async {
    final (cls, ana) = await oneStudent();
    await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: q);
    await sheet(db, retake, cls, null, 5, read: '004217');
    await db.setMark(q, ana, 'excused');
    await db.customStatement("UPDATE quizzes SET template_json = 'x' WHERE id = ?", [retake]);
    final book = await classGradebook(db, cls);
    expect(row(book, 'Reyes').cells.single.kind, GradeKind.toCheck);
    expect(row(book, 'Cruz').cells.single.kind, isNot(GradeKind.toCheck));
    expect(book.toCheck, {'Quiz 1': 1});
  });

  test('an unreadable retake quiz with no sheet from the class holds nothing back', () async {
    final (cls, ana) = await oneStudent();
    await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q, cls, ana, 20);
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: q);
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 3)), cls, ana, 20);
    await db.customStatement("UPDATE quizzes SET template_json = 'x' WHERE id = ?", [retake]);
    final book = await classGradebook(db, cls);
    expect(book.columns.first.status, 'Done');
    expect(row(book, 'Cruz').cells.first.kind, GradeKind.missedZero);
  });

  test('matches the dashboard: a retake quiz that is its own column, once a newer quiz is scanned', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final other = await db.addClassList('Other');
    final original = await quiz(db, 'Quiz 1', other, DateTime(2026, 9, 1));
    final retake = await quiz(db, 'Quiz 1 retake', cls, DateTime(2026, 9, 2), retakeOf: original);
    await sheet(db, retake, cls, ana, 20);
    final q2 = await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 3));
    await sheet(db, q2, cls, ana, 20);
    await sheet(db, q2, cls, ben, 20);
    final book = await classGradebook(db, cls);
    final e = (await loadDashboard(db, cls)).quizzes.first;
    expect(e.summary.done(newerQuizExists: e.newerExists), isTrue);
    expect(book.columns.first.status, 'Done');
  });

  test('gradebooks: one class, or every class by name', () async {
    final b = await db.addClassList('B');
    await db.addClassList('A');
    expect((await gradebooks(db)).map((g) => g.list.name), ['A', 'B']);
    expect((await gradebooks(db, classListId: b)).map((g) => g.list.name), ['B']);
  });

  test('a typed score is a final score cell marked typed; a scanned one is not', () async {
    final (cls, ana) = await oneStudent();
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Quiz 3', cls, DateTime(2026, 11, 4));
    await sheet(db, q, cls, ben, 15);
    await db.addTypedSheet(quizId: q, classListId: cls, studentRowId: ana, score: 18, reason: 'oral');
    final book = await classGradebook(db, cls);
    final typed = row(book, 'Reyes').cells.single, scanned = row(book, 'Cruz').cells.single;
    expect((typed.score, typed.typed, typed.kind), (18, true, GradeKind.score));
    expect((scanned.score, scanned.typed), (15, false));
  });
}
