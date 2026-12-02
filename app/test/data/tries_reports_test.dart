import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:bubblelibre/screens/class_dashboard/load.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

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

Future<int> _sheet(AppDb db, int quiz, int cls, int? student, int right,
    {int questions = 20, bool flagged = false, DateTime? at, String? read = '004217'}) async {
  final id = await db.addSheet(
      quizId: quiz,
      classListId: cls,
      studentRowId: student,
      responsesJson: jsonEncode({if (read != null) 'student_id': read, for (var q = 1; q <= questions; q++) 'q$q': q <= right ? 'A' : 'B'}),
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
  late AppDb db;
  late int cls, ana, ben, cy, q1, retake;
  setUp(() async {
    db = AppDb.memory();
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
    cy = await db.addStudent(classListId: cls, studentId: '004219', name: 'Cy Lim');
    q1 = await _quiz(db, 'Math Quiz 1', cls, DateTime(2026, 11, 4), rule: 'highest');
    retake = await _quiz(db, 'Math Quiz 1 retake', cls, DateTime(2026, 11, 18), questions: 25, retakeOf: q1);
  });
  tearDown(() => db.close());

  group('a report row with tries', () {
    test('the counted try is on a retake quiz of another length: percent in the cell, and the sheet opens on its own quiz', () async {
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4)); // 60
      await _sheet(db, retake, cls, ana, 21, questions: 25, at: DateTime(2026, 11, 18)); // 84
      final row = (await studentReport(db, ana)).rows.single;
      expect((row.tries, row.asPercent, row.sheetQuizId), (2, true, retake));
      expect(row.countedAt, DateTime(2026, 11, 18));
    });

    test('the counted try is on the quiz, or on a retake of the same length: a count, not a percent', () async {
      await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 5));
      var row = (await studentReport(db, ana)).rows.single;
      expect((row.asPercent, row.sheetQuizId, row.countedAt), (false, q1, DateTime(2026, 11, 4)));
      final same = await _quiz(db, 'Math Quiz 1 retake 2', cls, DateTime(2026, 11, 20), retakeOf: q1);
      await _sheet(db, same, cls, ben, 19, at: DateTime(2026, 11, 20));
      row = (await studentReport(db, ben)).rows.single;
      expect((row.asPercent, row.sheetQuizId), (false, same));
    });

    test('a try to check has its own sheet to open, and no counted date moves the score', () async {
      final a = await _sheet(db, q1, cls, ana, 18, at: DateTime(2026, 11, 4));
      final b = await _sheet(db, retake, cls, ana, 21, questions: 25, flagged: true, at: DateTime(2026, 11, 18));
      final row = (await studentReport(db, ana)).rows.single;
      expect((row.result, row.sheetId, row.sheetQuizId, row.tries), (ReportResult.toCheck, b, retake, 2));
      expect(row.percent, 90);
      expect(a, isNot(b));
    });
  });

  group('marks and unmatched sheets', () {
    test('Home and the dashboard agree: a marked student with no sheet and an unmatched sheet that may be theirs is not marked', () async {
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, q1, cls, null, 15, read: null); // nobody's yet: it may be Cy's
      await _mark(db, q1, cy, 'excused');
      final home = (await quizSummaries(db)).firstWhere((q) => q.quiz.id == q1).classes.single;
      final dash = (await loadDashboard(db, cls)).quizzes.single.summary;
      expect((await studentReport(db, cy)).rows.single.result, ReportResult.notMatched);
      expect((home.total, dash.total), (3, 3));
    });

    test('an unmatched sheet that is clearly someone else\'s does not undo the mark', () async {
      await _sheet(db, q1, cls, ana, 18);
      await _sheet(db, q1, cls, null, 15, read: '004218'); // Ben's
      await _mark(db, q1, cy, 'exempt');
      final home = (await quizSummaries(db)).firstWhere((q) => q.quiz.id == q1).classes.single;
      final dash = (await loadDashboard(db, cls)).quizzes.single.summary;
      expect((await studentReport(db, cy)).rows.single.result, ReportResult.exempt);
      expect((home.total, dash.total), (2, 2));
    });
  });

  group('Results of a family', () {
    Future<ResultsView> view(int quizId, {String? rule = 'highest'}) async {
      final root = (await db.getQuiz(quizId))!.retakeOf ?? quizId;
      final tries = await triesOfQuiz(db, (await db.getQuiz(root))!, classListId: cls);
      return resultsOf(tries, await db.studentsIn(cls), await db.marksFor(root), rule);
    }

    test('one row per student, the counted try shown, "N tries", and scanned never above the total', () async {
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4));
      await _sheet(db, q1, cls, ana, 14, at: DateTime(2026, 11, 5));
      await _sheet(db, retake, cls, ana, 22, questions: 25, at: DateTime(2026, 11, 18));
      await _sheet(db, q1, cls, ben, 10);
      final v = await view(q1);
      expect(v.rows.map((r) => (r.shown.student!.id, r.tries)), [(ben, 1), (ana, 3)]); // by last name: Cruz, Reyes
      expect(v.rows.last.shown.percent, 88);
      expect((v.scanned, v.students.length), (2, 3));
      expect(v.missing.map((s) => s.id), [cy]);
    });

    test('a student whose only try is on the retake quiz is not Missing, and a marked one with a retake try leaves the section', () async {
      await _mark(db, q1, ana, 'excused');
      await _mark(db, q1, ben, 'exempt');
      await _sheet(db, retake, cls, ana, 20, questions: 25, at: DateTime(2026, 11, 18));
      final v = await view(q1);
      expect(v.rows.map((r) => r.shown.student!.id), [ana]);
      expect(v.marked.map((s) => s.id), [ben]);
      expect(v.missing.map((s) => s.id), [cy]);
      expect((v.scanned, v.students.length), (1, 2));
    });

    test('the Results of the retake quiz use the original\'s marks and the same family', () async {
      await _mark(db, q1, cy, 'excused');
      await _sheet(db, q1, cls, ana, 18);
      final v = await view(retake);
      expect(v.marked.map((s) => s.id), [cy]);
      expect(v.missing.map((s) => s.id), [ben]);
      expect(v.rows.map((r) => r.shown.student!.id), [ana]);
    });

    test('a try to check wins the row and never counts; the score stays the finished tries\'', () async {
      final done = await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4));
      final wait = await _sheet(db, retake, cls, ana, 24, questions: 25, flagged: true, at: DateTime(2026, 11, 18));
      final v = await view(q1);
      final r = v.rows.single;
      expect((r.tries, r.check!.row.id, r.shown.row.id), (2, wait, done));
      expect(v.counted.map((s) => s.row.id), [done]);
    });

    test('an unmatched sheet has its own row, and is no student\'s try', () async {
      await _sheet(db, q1, cls, null, 15, read: null);
      final v = await view(q1);
      expect(v.rows.single.shown.student, isNull);
      expect(v.scanned, 0);
      expect(v.counted, isEmpty);
    });
  });

  group('the tries list', () {
    test('every try numbered across the quizzes, its own count and quiz, the counted one flagged', () async {
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 21, questions: 25, at: DateTime(2026, 11, 18));
      await _sheet(db, q1, cls, ben, 10);
      final l = (await triesList(db, retake, ana))!; // from the retake quiz, the list is the same
      expect((l.original.id, l.rule), (q1, 'highest'));
      expect(l.entries.map((e) => (e.number, e.sheet.row.quizId, e.counts)), [(1, q1, false), (2, retake, true)]);
      expect(l.entries.map((e) => e.sheet.grade!.maxScore), [20, 25]);
    });

    test('a try to check is listed and never counts, and neither does one with no key', () async {
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 24, questions: 25, flagged: true, at: DateTime(2026, 11, 18));
      final l = (await triesList(db, q1, ana))!;
      expect(l.entries.map((e) => (e.counts, e.sheet.toCheck > 0)), [(true, false), (false, true)]);
    });

    test('no student, no list', () async {
      expect(await triesList(db, q1, 9999), isNull);
    });
  });

  group('Excel', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('tries_xlsx'));
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<List<String>> scores() async {
      final path = '${tmp.path}/b.xlsx';
      await writeBackupXlsx(db, path);
      final parts = {for (final f in ZipDecoder().decodeBytes(File(path).readAsBytesSync())) f.name: utf8.decode(f.readBytes()!, allowMalformed: true)};
      return [parts['xl/worksheets/sheet5.xml']!, parts['xl/worksheets/sheet1.xml']!];
    }

    String rowOf(String xml, String last) {
      final row = RegExp(r'<row\b.*?</row>', dotAll: true).allMatches(xml).map((m) => m[0]!).firstWhere((r) => r.contains('>$last<'));
      return RegExp(r'(?:<t xml:space="preserve">|<v>)(.*?)</(?:t|v)>').allMatches(row).map((m) => m[1]!).join('|');
    }

    test('the counted try of another length shows its own "out of", and Excused and Exempt are written', () async {
      await _sheet(db, q1, cls, ana, 12, at: DateTime(2026, 11, 4));
      await _sheet(db, retake, cls, ana, 21, questions: 25, at: DateTime(2026, 11, 18)); // 84%
      await _mark(db, q1, ben, 'excused');
      await _mark(db, q1, cy, 'exempt');
      final out = await scores();
      expect(rowOf(out[0], 'Reyes'), endsWith('|21|25|84|Passed'));
      expect(rowOf(out[0], 'Cruz'), endsWith('Excused'));
      expect(rowOf(out[0], 'Lim'), endsWith('Exempt'));
    });

    test('the Read me says what Excused and Exempt mean', () async {
      expect((await scores())[1], contains('Excused or Exempt'));
    });
  });
}
