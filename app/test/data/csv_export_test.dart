import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/export_csv.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

void main() {
  test('needs review: blank score and percent, status says so, unchecked answer is REVIEW', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final quizId = await createQuiz(db, {
      'name': 'Quiz',
      'sections': [
        {'type': 'options', 'options': 4, 'count': 2},
        {'type': 'multi_select', 'options': 4, 'count': 1},
      ],
    });
    await db.setKey(quizId, jsonEncode({
      'questions': {
        'q1': {'answer': 'A'},
        'q2': {'answer': 'B'},
        'q3': {'answer': ['A', 'C']},
      }
    }));
    final list = await db.addClassList('Period 3');
    final ana = await db.addStudent(classListId: list, studentId: '004217', name: 'Ana Reyes');
    final ben = await db.addStudent(classListId: list, studentId: '004218', name: 'Ben Cruz');
    final dan = await db.addStudent(classListId: list, studentId: '004220', name: 'Dan Lim');
    Future<void> sheet(int? student, Map<String, Object?> r, {List<Map<String, Object?>> flags = const [], Map<String, Object?> resolved = const {}}) =>
        db.addSheet(
            quizId: quizId,
            classListId: list,
            studentRowId: student,
            responsesJson: jsonEncode(r),
            flagsJson: jsonEncode(flags),
            resolvedJson: jsonEncode(resolved));
    await sheet(ana, {'student_id': '004217', 'q1': 'A', 'q2': 'B', 'q3': ['A', 'C']});
    await sheet(ben, {'student_id': '004218', 'q1': 'A', 'q2': null, 'q3': ['C']}, flags: [
      {'question': 'q2', 'reason': 'multiple', 'cells': [[0, 1], [0, 2]], 'suggestion': null}
    ]);
    // A checked flag counts like any answer: Dan's q2 was fixed to B by the teacher.
    await sheet(dan, {'student_id': '004220', 'q1': 'C', 'q2': null, 'q3': []}, flags: [
      {'question': 'q2', 'reason': 'erased', 'cells': [[0, 1]], 'suggestion': 'B'}
    ], resolved: {'q2': 'B'});
    await sheet(null, {'student_id': '009999', 'q1': 'A', 'q2': 'B', 'q3': ['A', 'C']});

    final quiz = (await db.getQuiz(quizId))!;
    final rows = Csv().decode(resultsCsv(await sheetViews(db, quiz), templateOf(quiz)));
    expect(rows, [
      ['name', 'student_id', 'score', 'max_score', 'percent', 'status', 'try', 'counts', 'q1', 'q2', 'q3', 'Typed'],
      ['Cruz, Ben', '004218', '', '3', '', 'needs review', '1', 'no', 'A', 'REVIEW', 'C', ''],
      ['Lim, Dan', '004220', '1', '3', '33.3', 'ok', '1', 'yes', 'C', 'B', '', ''],
      ['Reyes, Ana', '004217', '3', '3', '100', 'ok', '1', 'yes', 'A', 'B', 'A|C', ''],
      ['', '009999', '', '3', '', 'needs review', '1', 'no', 'A', 'B', 'A|C', ''],
    ]);
  });

  test('text cells a spreadsheet would run as formulas get a leading apostrophe; numbers do not', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final quizId = await createQuiz(db, {
      'name': 'Quiz',
      'sections': [
        {'type': 'options', 'options': 4, 'count': 2},
      ],
    });
    await db.setKey(quizId, jsonEncode({'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'B'}}}));
    final list = await db.addClassList('P');
    final evil = await db.addStudent(classListId: list, studentId: '004217', name: '=HYPERLINK("http://x","y")');
    await db.addSheet(
        quizId: quizId,
        classListId: list,
        studentRowId: evil,
        responsesJson: jsonEncode({'student_id': '004217', 'q1': 'A', 'q2': '-B'}),
        flagsJson: '[]',
        resolvedJson: '{}');
    final quiz = (await db.getQuiz(quizId))!;
    final rows = Csv().decode(resultsCsv(await sheetViews(db, quiz), templateOf(quiz)));
    expect(rows[1], ["'=HYPERLINK(\"http://x\",\"y\")", '004217', '1', '2', '50', 'ok', '1', 'yes', 'A', "'-B", '']);
  });

  test('a shared CSV starts with a UTF-8 BOM, stays readable after the share menu, and the next export removes it',
      () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    late List<int> sent;
    late String first;
    await shareCsvFile('name\nJosé\n', 'Quiz.csv', dir: dir, share: (p) async {
      first = p;
      sent = File(p).readAsBytesSync();
      return ShareResultStatus.success;
    });
    expect(sent.take(3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(sent.skip(3).toList()), 'name\nJosé\n');
    // the receiving app (mail, Drive) may read the file after share() returns
    expect(File(first).existsSync(), isTrue);
    await shareCsvFile('name\n', 'Other.csv', dir: dir, share: (_) async => ShareResultStatus.success);
    expect(File(first).existsSync(), isFalse); // at most one shared copy is ever left behind
  });

  test('the Typed column says yes for a typed result and is empty for a scan', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final quizId = await createQuiz(db, {'name': 'Quiz', 'sections': [{'type': 'options', 'options': 4, 'count': 2}]});
    await db.setKey(quizId, jsonEncode({'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'B'}}}));
    final list = await db.addClassList('Period 3');
    final ana = await db.addStudent(classListId: list, studentId: '1', name: 'Ana Reyes');
    final ben = await db.addStudent(classListId: list, studentId: '2', name: 'Ben Cruz');
    await db.addSheet(quizId: quizId, classListId: list, studentRowId: ben, responsesJson: jsonEncode({'q1': 'A', 'q2': 'B'}), flagsJson: '[]', resolvedJson: '{}');
    await db.addTypedSheet(quizId: quizId, classListId: list, studentRowId: ana, score: 1);
    final quiz = (await db.getQuiz(quizId))!;
    final rows = Csv().decode(resultsCsv(await sheetViews(db, quiz), templateOf(quiz)));
    final col = rows[0].length - 1;
    expect(rows[0].last, 'Typed'); // last, so every older column keeps its place
    expect({for (final r in rows.skip(1)) r[0]: r[col]}, {'Reyes, Ana': 'yes', 'Cruz, Ben': ''});
  });
}
