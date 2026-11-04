import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:flutter_test/flutter_test.dart';

const _sections = [{'type': 'options', 'options': 4, 'count': 20}];

Future<int> quizFor(AppDb db, String name, int classId, DateTime date, {int pass = 70, bool key = true}) async {
  final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections}, quizDate: date);
  if (key) {
    await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
  }
  await db.setPassPercent(id, pass);
  await db.setQuizClasses(id, [classId]);
  return id;
}

Future<int> sheetFor(AppDb db, int quiz, int classId, int? student, int right, {bool flagged = false, String? id = '004217', bool idFlagged = false}) => db.addSheet(
    quizId: quiz,
    classListId: classId,
    studentRowId: student,
    responsesJson: jsonEncode({'student_id': id, for (var q = 1; q <= 20; q++) 'q$q': q <= right ? 'A' : 'B'}),
    flagsJson: flagged
        ? jsonEncode([
            {'question': 'q7', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
          ])
        : idFlagged
            ? jsonEncode([
                {'question': 'student_id', 'reason': 'blank', 'cells': [[0, 0]], 'suggestion': null}
              ])
            : '[]',
    resolvedJson: '{}');

void main() {
  late AppDb db;
  late int cls, ana, ben;
  setUp(() async {
    db = AppDb.memory();
    cls = await db.addClassList('Grade 8 Malunggay');
    ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
  });
  tearDown(() => db.close());

  test('a student added after a quiz was scanned shows it as Missed and it is left out of the average', () async {
    final q1 = await quizFor(db, 'Math Quiz 1', cls, DateTime(2026, 9, 19));
    await sheetFor(db, q1, cls, ana, 16);
    final late = await db.addStudent(classListId: cls, studentId: '009999', name: 'Late Comer');
    final q2 = await quizFor(db, 'Math Quiz 2', cls, DateTime(2026, 10, 24));
    await sheetFor(db, q2, cls, ana, 18);
    await sheetFor(db, q2, cls, late, 10);

    final r = await studentReport(db, late);
    expect(r.rows.map((x) => (x.quiz.name, x.result)), [
      ('Math Quiz 1', ReportResult.missed),
      ('Math Quiz 2', ReportResult.below),
    ]);
    expect(r.rows.first.right, isNull); // no score, not a zero
    expect(r.rows.first.percent, isNull);
    expect(r.average, 50);
    expect(r.taken, 1);
    expect(r.assigned, 2);
  });

  test('every quiz the class is on, oldest first, each passed or below its own mark', () async {
    final q3 = await quizFor(db, 'Math Quiz 3', cls, DateTime(2026, 11, 4), pass: 70);
    final q1 = await quizFor(db, 'Math Quiz 1', cls, DateTime(2026, 9, 19), pass: 90);
    await sheetFor(db, q1, cls, ana, 16); // 80 at a 90 mark
    await sheetFor(db, q3, cls, ana, 18); // 90 at a 70 mark
    final other = await db.addClassList('Other');
    await quizFor(db, 'Not this class', other, DateTime(2026, 10, 1));

    final r = await studentReport(db, ana);
    expect(r.className, 'Grade 8 Malunggay');
    expect(r.rows.map((x) => x.quiz.name), ['Math Quiz 1', 'Math Quiz 3']);
    expect(r.rows.map((x) => x.result), [ReportResult.below, ReportResult.passed]);
    expect(r.rows.first.right, 16);
    expect(r.rows.first.total, 20);
    expect(r.rows.first.percent, 80);
    expect(r.average, 85);
    expect((r.taken, r.assigned), (2, 2));
    expect(r.passPercents, [70, 90]);
    expect(r.latest!.name, 'Math Quiz 3');
  });

  test('a sheet with an open check shows To check, counts as taken and stays out of the average', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    final q2 = await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2));
    await sheetFor(db, q1, cls, ana, 20);
    await sheetFor(db, q2, cls, ana, 2, flagged: true);
    final r = await studentReport(db, ana);
    expect(r.rows.last.result, ReportResult.toCheck);
    expect(r.rows.last.percent, isNull);
    expect(r.average, 100);
    expect((r.taken, r.assigned), (2, 2));
  });

  test('nobody in the class has a sheet yet: Not scanned yet, in neither the average nor the count', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q1, cls, ana, 20);
    await quizFor(db, 'Next week', cls, DateTime(2026, 12, 1), pass: 50);
    final r = await studentReport(db, ana);
    expect(r.rows.map((x) => x.result), [ReportResult.passed, ReportResult.notScanned]);
    expect(r.average, 100);
    expect((r.taken, r.assigned), (1, 1));
    expect(r.latest!.name, 'Q1'); // newest with a sheet, not next week's
    expect(r.passPercents, [70]);
  });

  test('another student\'s sheet is enough: Ben shows Missed, not Not scanned yet', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q1, cls, ana, 20);
    expect((await studentReport(db, ben)).rows.single.result, ReportResult.missed);
  });

  test('an unmatched sheet means the class was scanned', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q1, cls, null, 20);
    expect((await studentReport(db, ben)).rows.single.result, ReportResult.missed);
  });

  test('with different pass marks, a scored row names its mark; with one, it does not', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1), pass: 75);
    final q2 = await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2), pass: 60);
    await sheetFor(db, q1, cls, ana, 14); // 70 at 75
    await sheetFor(db, q2, cls, ben, 14);
    var r = await studentReport(db, ana);
    expect(r.resultLabel(r.rows[0]), 'Below pass (75%)');
    expect(r.resultLabel(r.rows[1]), 'Missed');
    final b = await studentReport(db, ben);
    expect(b.resultLabel(b.rows[1]), 'Passed (60%)');
    await db.setPassPercent(q2, 75);
    r = await studentReport(db, ana);
    expect(r.resultLabel(r.rows[0]), 'Below pass');
  });

  group('IDs with stripped leading zeros', () {
    const stored = [
      Student(id: 1, classListId: 1, studentId: '4217', name: 'Short'),
      Student(id: 2, classListId: 1, studentId: '004218', name: 'Long'),
    ];

    test('studentWithId ignores leading zeros both ways', () {
      expect(studentWithId(stored, '004217')?.id, 1);
      expect(studentWithId(stored, '4218')?.id, 2);
      expect(studentWithId(stored, '004219'), isNull);
      expect(studentWithId(stored, '42170'), isNull);
    });

    test('an exact ID wins; two only-similar IDs match nobody, never a guess', () {
      const both = [...stored, Student(id: 3, classListId: 1, studentId: '004217', name: 'Exact')];
      expect(studentWithId(both, '004217')?.id, 3);
      expect(studentWithId(both, '04217'), isNull);
    });

    test('a late enrollee typed as 4217 gets the sheet that reads 004217, and the ID stays as typed', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, null, 16, id: '009999');
      final late = await db.addStudent(classListId: cls, studentId: '9999', name: 'Late Comer');
      final r = await studentReport(db, late);
      expect(r.rows.single.percent, 80);
      expect(r.student.studentId, '9999');
    });

    test('an unmatched sheet reading their ID with zeros is not Missed for a student typed without', () async {
      final short = await db.addStudent(classListId: cls, studentId: '555', name: 'Short ID'); // on the list before the scan
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, null, 16, id: '000555');
      expect((await studentReport(db, short)).rows.single.result, ReportResult.notMatched);
      expect((await studentReport(db, ana)).rows.single.result, ReportResult.missed);
    });
  });

  group('a late enrollee', () {
    test('gets the sheet already scanned with their ID, and its score', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, ana, 20);
      final sheet = await sheetFor(db, q1, cls, null, 16, id: '009999');
      final late = await db.addStudent(classListId: cls, studentId: '009999', name: 'Late Comer');
      final r = await studentReport(db, late);
      expect(r.rows.single.result, ReportResult.passed);
      expect(r.rows.single.sheetId, sheet);
      expect(r.rows.single.percent, 80);
      expect(r.taken, 1);
    });

    test('a removed student added back gets their sheets back', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, ana, 16);
      await db.deleteStudent(ana);
      final back = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
      expect((await studentReport(db, back)).rows.single.percent, 80);
    });

    test('an ID the engine flagged, or another class\'s sheet, is not attached', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      final other = await db.addClassList('Other');
      final unclear = await sheetFor(db, q1, cls, null, 16, id: '009999', idFlagged: true);
      final elsewhere = await sheetFor(db, q1, other, null, 16, id: '009999');
      await db.addStudent(classListId: cls, studentId: '009999', name: 'Late Comer');
      for (final s in await db.sheetsFor(q1)) {
        if (s.id == unclear || s.id == elsewhere) expect(s.studentRowId, isNull);
      }
    });

    test('takes one sheet per quiz, the newest; the other stays unmatched for the teacher', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      final q2 = await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2));
      final older = await sheetFor(db, q1, cls, null, 4, id: '009999');
      final newer = await sheetFor(db, q1, cls, null, 16, id: '009999');
      final onQ2 = await sheetFor(db, q2, cls, null, 18, id: '009999');
      final late = await db.addStudent(classListId: cls, studentId: '009999', name: 'Late Comer');
      final rows = {for (final q in [q1, q2]) for (final s in await db.sheetsFor(q)) s.id: s.studentRowId};
      expect(rows, {older: null, newer: late, onQ2: late});
    });
  });

  group('no sheet for the student', () {
    test('the class has an unmatched sheet with an unclear ID: Sheet not matched, never Missed', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      final q2 = await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2));
      await sheetFor(db, q1, cls, ben, 20);
      await sheetFor(db, q2, cls, ben, 20);
      await sheetFor(db, q2, cls, null, 4, id: '00421', idFlagged: true);
      await sheetFor(db, q1, cls, ana, 20);
      final r = await studentReport(db, ana);
      expect(r.rows.last.result, ReportResult.notMatched);
      expect(r.rows.last.result.label, 'Sheet not matched');
      expect(r.rows.last.sheetId, isNull);
      expect(r.rows.last.percent, isNull);
      expect(r.average, 100);
      expect((r.taken, r.assigned), (1, 2));
      expect(r.hasOpenRows, isTrue);
    });

    test('a blank read ID is unclear too', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, null, 4, id: '');
      expect((await studentReport(db, ana)).rows.single.result, ReportResult.notMatched);
      final q2 = await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2));
      await sheetFor(db, q2, cls, null, 4, id: null);
      expect((await studentReport(db, ana)).rows.last.result, ReportResult.notMatched);
    });

    test('a classmate whose ID differs from every clear unmatched sheet shows Missed', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, null, 4, id: '009999');
      final r = await studentReport(db, ana);
      expect(r.rows.single.result, ReportResult.missed);
      expect(r.hasOpenRows, isFalse);
    });

    test('an unmatched sheet clearly reading their own ID, kept from before they were matched, is not Missed', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      await sheetFor(db, q1, cls, null, 4, id: '004217');
      expect((await studentReport(db, ana)).rows.single.result, ReportResult.notMatched);
      expect((await studentReport(db, ben)).rows.single.result, ReportResult.missed);
    });

    test('an unclear sheet from another class does not count', () async {
      final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
      final other = await db.addClassList('Other');
      await sheetFor(db, q1, other, null, 4, idFlagged: true);
      await sheetFor(db, q1, cls, ben, 20);
      expect((await studentReport(db, ana)).rows.single.result, ReportResult.missed);
    });
  });

  test('a sheet on a quiz with no key: No key yet, taken, out of the average', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1), key: false);
    await sheetFor(db, q1, cls, ana, 20);
    final r = await studentReport(db, ana);
    expect(r.rows.single.result, ReportResult.noKey);
    expect(r.average, isNull);
    expect((r.taken, r.assigned), (1, 1));
  });

  test('open checks on a keyless sheet show To check', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1), key: false);
    await sheetFor(db, q1, cls, ana, 20, flagged: true);
    expect((await studentReport(db, ana)).rows.single.result, ReportResult.toCheck);
  });

  test('no quiz has sheets: latest is the newest assigned', () async {
    await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    await quizFor(db, 'Q2', cls, DateTime(2026, 9, 2));
    expect((await studentReport(db, ana)).latest!.name, 'Q2');
  });

  test('a student with an all-digit ID keeps its leading zeros', () async {
    expect((await studentReport(db, ana)).student.studentId, '004217');
  });

  test('classReports gives every student by name, the same as each studentReport', () async {
    final q1 = await quizFor(db, 'Q1', cls, DateTime(2026, 9, 1));
    await sheetFor(db, q1, cls, ana, 14);
    final all = await classReports(db, cls);
    expect(all.map((r) => r.student.name), ['Ana Reyes', 'Ben Cruz']);
    expect(all.first.average, (await studentReport(db, ana)).average);
    expect(all.last.rows.single.result, ReportResult.missed);
  });

  test('matchesStudent finds by name or ID, leading zeros included, ignoring case', () {
    const s = Student(id: 1, classListId: 1, studentId: '004217', name: 'Ana Reyes');
    for (final q in ['0042', '004217', '4217', 'ana', 'REYES', ' ana ', '']) {
      expect(matchesStudent(s, q), isTrue, reason: q);
    }
    for (final q in ['0043', 'ben', '04217x']) {
      expect(matchesStudent(s, q), isFalse, reason: q);
    }
  });

  test('classImpact counts a class\'s students, its sheets on every quiz, and names the quizzes', () async {
    final q1 = await quizFor(db, 'Math Quiz 1', cls, DateTime(2026, 9, 1));
    final q2 = await quizFor(db, 'Math Quiz 2', cls, DateTime(2026, 9, 2));
    await quizFor(db, 'Math Quiz 3', cls, DateTime(2026, 9, 3));
    await sheetFor(db, q1, cls, ana, 14);
    await sheetFor(db, q1, cls, null, 14); // unmatched sheets go too
    await sheetFor(db, q2, cls, ben, 14);
    final other = await db.addClassList('Other');
    await sheetFor(db, q2, other, null, 14);
    final i = (await classImpact(db, cls))!;
    expect(i.name, 'Grade 8 Malunggay');
    expect(i.students, 2);
    expect(i.sheets, 3);
    expect(i.quizzes.map((q) => q.name), ['Math Quiz 1', 'Math Quiz 2', 'Math Quiz 3']);
    expect(i.scanned.map((q) => q.name), ['Math Quiz 1', 'Math Quiz 2']);
    expect(await classImpact(db, 999), isNull);
  });
}
