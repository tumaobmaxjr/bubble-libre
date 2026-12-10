import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:bubblelibre/sheet/report_card_pdf.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' show TtfParser;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<StudentReport> sample(AppDb db) async {
    final cls = await db.addClassList('Grade 8 Malunggay');
    final ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    final ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
    Future<int> quiz(String name, DateTime date) async {
      final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 20}]}, quizDate: date);
      await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}}));
      await db.setQuizClasses(id, [cls]);
      return id;
    }
    Future<void> sheet(int q, int? student, int right) => db.addSheet(quizId: q, classListId: cls, studentRowId: student, flagsJson: '[]', resolvedJson: '{}',
        responsesJson: jsonEncode({'student_id': '009999', for (var i = 1; i <= 20; i++) 'q$i': i <= right ? 'A' : 'B'}));
    final q1 = await quiz('Math Quiz 1', DateTime(2026, 9, 19));
    await sheet(q1, ana, 16);
    await sheet(q1, ben, 7);
    await sheet(await quiz('Math Quiz 2', DateTime(2026, 10, 24)), null, 1);
    await sheet(await quiz('Math Quiz 3', DateTime(2026, 11, 4)), ana, 18);
    return studentReport(db, ana);
  }

  Future<String> textOf(List<int> pdf, String name) async {
    final file = File('build/$name.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(pdf);
    final out = await Process.run('pdftotext', ['-layout', file.path, '-']);
    expect(out.exitCode, 0, reason: '${out.stderr}');
    return out.stdout as String;
  }

  /// Each word run of a PDF textOf wrote, bold ones wrapped in <b>.
  Future<String> xmlOf(String name) async => (await Process.run('pdftohtml', ['-xml', '-i', '-stdout', 'build/$name.pdf'])).stdout as String;

  test('the report card PDF has the student, each quiz, and no class average', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final bytes = await reportCardPdf(await sample(db), paper: 'a4', issued: DateTime(2026, 11, 4));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    final text = await textOf(bytes, 'test-report-card');
    for (final s in [
      'Student summary', 'Reyes, Ana', '004217', 'Grade 8 Malunggay', 'S.Y. 2026–2027 · Issued Nov 4, 2026', 'Generated with BubbleLibre', 'Quizzes',
      'Math Quiz 1', 'Sep 19, 2026', '16 / 20', '80%', 'Passed',
      'Math Quiz 2', 'Oct 24, 2026', 'Not scanned',
      'Math Quiz 3', 'Nov 4, 2026', '18 / 20', '90%',
      'Average: 85%', 'Quizzes taken: 2 of 3', 'Pass mark: 70%',
      "Teacher's remarks", "Adviser's signature", "Parent or guardian's signature",
    ]) {
      expect(text, contains(s));
    }
    expect(text.toLowerCase(), isNot(contains('class average')));
    expect(text, isNot(contains('counts as 0'))); // Math Quiz 2's class is not Done
    expect(text, isNot(contains('Missed')));
    // Not scanned is not a result yet: plain, never bold like Below or a Missed 0.
    expect(await xmlOf('test-report-card'), allOf(contains('>Not scanned<'), isNot(contains('<b>Not scanned</b>'))));
    for (final other in ['Cruz, Ben', '004218', '7 / 20', '35%', '1 / 20']) {
      expect(text, isNot(contains(other)));
    }
    // Written on by hand: lines, not bracketed placeholders.
    expect(text, isNot(contains('[')));
    // The bold weight is embedded, so headings are not the regular face.
    expect((await Process.run('pdffonts', ['build/test-report-card.pdf'])).stdout as String, contains('ExtraBold'));
  });

  test('a Missed 0 prints 0 / 20, 0% and Missed, is in the average, and the card says so', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('Grade 8 Malunggay');
    final ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    final ben = await db.addStudent(classListId: cls, studentId: '004218', name: 'Ben Cruz');
    for (final (i, who) in [(1, ben), (2, ana)]) {
      final q = await createQuiz(db, {'name': 'Math Quiz $i', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 20}]}, quizDate: DateTime(2026, 9, i));
      await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var n = 1; n <= 20; n++) 'q$n': {'answer': 'A'}}}));
      await db.setQuizClasses(q, [cls]);
      await db.addSheet(quizId: q, classListId: cls, studentRowId: who, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({'student_id': 'x', for (var n = 1; n <= 20; n++) 'q$n': n <= 18 ? 'A' : 'B'}));
    }
    final text = await textOf(await reportCardPdf(await studentReport(db, ana), paper: 'a4', issued: DateTime(2026, 11, 4)), 'test-report-card-missed');
    for (final s in ['0 / 20', '0%', 'Missed', 'Average: 45%', 'Missed counts as 0.']) {
      expect(text, contains(s));
    }
    expect(await xmlOf('test-report-card-missed'), contains('<b>Missed</b>'));
  });

  test('the school from Settings prints in the header, and the school year starts in June', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final r = await sample(db);
    final text = await textOf(await reportCardPdf(r, paper: 'a4', issued: DateTime(2027, 3, 2), school: 'Rizal High'), 'test-report-card-school');
    expect(text, contains('Rizal High'));
    expect(text, contains('S.Y. 2026–2027 · Issued Mar 2, 2027'));
  });

  test('Letter from Settings makes a Letter page, A4 an A4 page', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final r = await sample(db);
    for (final (paper, size) in [('a4', '(A4)'), ('letter', '(letter)')]) {
      final file = File('build/test-report-card-$paper.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(await reportCardPdf(r, paper: paper, issued: DateTime(2026, 11, 4)));
      final info = await Process.run('pdfinfo', [file.path]);
      expect(info.stdout as String, contains(size));
    }
  });

  test('different pass marks on the card are all named, one quiz\'s mark does not stand for all', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final r = await sample(db);
    await db.setPassPercent(r.rows.first.quiz.id, 85);
    final text = await textOf(await reportCardPdf(await studentReport(db, r.student.id), paper: 'a4', issued: DateTime(2026, 11, 4)), 'test-report-card-marks');
    expect(text, contains('Pass marks: 70%, 85%'));
    expect(text, contains('Below pass (85%)'));
    expect(text, contains('Passed (70%)'));
  });

  test('39/56 = 69.64% at a 70 mark prints 69%, never 70%', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('C');
    final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
    final q = await createQuiz(db, {'name': 'Long', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 56}]}, quizDate: DateTime(2026, 9, 1));
    await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 56; i++) 'q$i': {'answer': 'A'}}}));
    await db.addSheet(quizId: q, classListId: cls, studentRowId: ana, flagsJson: '[]', resolvedJson: '{}',
        responsesJson: jsonEncode({for (var i = 1; i <= 56; i++) 'q$i': i <= 39 ? 'A' : 'B'}));
    final text = await textOf(await reportCardPdf(await studentReport(db, ana), paper: 'a4', issued: DateTime(2026, 11, 4)), 'test-report-card-floor');
    expect(text, contains('39 / 56'));
    expect(text, contains('Below pass'));
    expect(text, contains('Average: 69%'));
    expect('%'.allMatches(text.replaceFirst('Pass mark: 70%', '')).length, 2); // the row and the average...
    expect(text.replaceFirst('Pass mark: 70%', ''), isNot(contains('70%'))); // ...neither rounds up
  });

  test('a sheet not matched prints that, with a note, and never Missed', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final r = await sample(db);
    await db.addSheet(quizId: r.rows[1].quiz.id, classListId: r.student.classListId, resolvedJson: '{}', responsesJson: '{"student_id":""}', flagsJson: '[]');
    final text = await textOf(await reportCardPdf(await studentReport(db, r.student.id), paper: 'a4', issued: DateTime(2026, 11, 4)), 'test-report-card-unmatched');
    expect(text, contains('Sheet not matched'));
    expect(text, isNot(contains('Missed')));
    expect(text, contains('Quizzes taken: 2 of 3'));
    expect(text, contains('Average: 85%'));
    expect(text, contains('A quiz still to check, with no answer key or with a sheet not matched is left out of the average.'));
  });

  test('the bundled font has ñ, for the app and the PDF alike', () async {
    final data = await rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf');
    expect(TtfParser(data).charToGlyphIndexMap[0xF1], isNotNull);
  });

  test('Peña and a long unbroken name print readably and stay out of the next column', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('Grade 8');
    const long = 'Wolfeschlegelsteinhausenbergerdorffwelchevoralternwaren Peña';
    final s = await db.addStudent(classListId: cls, studentId: '004217', name: long);
    final bytes = await reportCardPdf(await studentReport(db, s), paper: 'a4', issued: DateTime(2026, 11, 4));
    final text = await textOf(bytes, 'test-report-card-long-name');
    expect(text, contains('Peña'));
    expect(text, contains('Wolfeschlegelsteinhausen')); // the first of the lines it breaks onto
    expect(text, contains('004217'));
  });

  test('a very long list of scored quizzes runs on over more pages, signatures included', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('C');
    final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
    for (var i = 0; i < 40; i++) {
      final id = await createQuiz(db, {'name': 'Quiz $i', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 5}]}, quizDate: DateTime(2026, 1, 1 + i));
      await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var q = 1; q <= 5; q++) 'q$q': {'answer': 'A'}}}));
      await db.setQuizClasses(id, [cls]);
      await db.addSheet(quizId: id, classListId: cls, studentRowId: ana, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({for (var q = 1; q <= 5; q++) 'q$q': 'A'}));
    }
    final bytes = await reportCardPdf(await studentReport(db, ana), paper: 'a4', issued: DateTime(2026, 11, 4));
    final text = await textOf(bytes, 'test-report-card-long');
    expect(RegExp(r'5\s*/\s*5').allMatches(text).length, 40); // every row scored
    expect(text, contains('Quiz 39'));
    expect(text, contains("Parent or guardian's signature"));
    final info = await Process.run('pdfinfo', ['build/test-report-card-long.pdf']);
    expect(info.stdout as String, matches(RegExp(r'Pages:\s+2\b')));
  });

  test('a typed result says Typed and its reason on the card', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('Grade 8');
    final ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    final q = await createQuiz(db, {'name': 'Math Quiz 3', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 20}]}, quizDate: DateTime(2026, 11, 4));
    await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var n = 1; n <= 20; n++) 'q$n': {'answer': 'A'}}}));
    await db.setQuizClasses(q, [cls]);
    await db.addTypedSheet(quizId: q, classListId: cls, studentRowId: ana, score: 18, reason: 'oral');
    final text = await textOf(await reportCardPdf(await studentReport(db, ana), paper: 'a4', issued: DateTime(2026, 11, 4)), 'test-report-card-typed');
    expect(text, allOf(contains('18 / 20'), contains('Typed'), contains('Oral or make-up')));
  });
}
