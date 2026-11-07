import 'dart:io';

import 'package:bubblelibre/sheet/answer_key_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(String, int)> render(String name, List<KeyLine> lines, {String paper = 'a4'}) async {
    final pdf = await answerKeyPdf(
        quiz: 'Math Quiz 3', classes: 'Grade 8 Malunggay', day: DateTime(2026, 11, 4), spread: 'A6 · B5 · C5 · D4', lines: lines, paper: paper);
    final file = File('build/$name.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(pdf);
    final text = (await Process.run('pdftotext', ['-layout', file.path, '-'])).stdout as String;
    final pages = int.parse(RegExp(r'Pages:\s+(\d+)').firstMatch((await Process.run('pdfinfo', [file.path])).stdout as String)!.group(1)!);
    return (text, pages);
  }

  List<KeyLine> letters(int n) => [for (var i = 1; i <= n; i++) (number: '$i', answer: 'ABCD'[i % 4])];

  test('20 questions fit one page, with the header and footer of the board', () async {
    final (text, pages) = await render('test-key-20', letters(20));
    expect(pages, 1);
    for (final s in ['Answer key', 'Math Quiz 3 · 20 questions', 'Grade 8 Malunggay · Nov 4, 2026', 'Letters: A6 · B5 · C5 · D4', 'Q1', 'Q20', 'Share it only with school staff', 'Generated with BubbleLibre']) {
      expect(text, contains(s));
    }
  });

  for (final paper in ['a4', 'letter']) {
    test('60 questions flow onto a second $paper page and none is lost', () async {
      final (text, pages) = await render('test-key-60-$paper', letters(60), paper: paper);
      expect(pages, 2);
      for (var i = 1; i <= 60; i++) {
        expect(RegExp('Q$i\\b').hasMatch(text), isTrue, reason: 'Q$i');
      }
      expect('Generated with BubbleLibre'.allMatches(text), hasLength(2));
    });
  }

  test('many classes never cover the quiz name, and no letter line is printed for a quiz with no letters', () async {
    final pdf = await answerKeyPdf(
        quiz: 'Math Quiz 3',
        classes: [for (var i = 1; i <= 7; i++) 'Grade 8 Section $i'].join(', '),
        day: DateTime(2026, 11, 4),
        spread: '—',
        lines: letters(20),
        paper: 'a4');
    final file = File('build/test-key-classes.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(pdf);
    final text = (await Process.run('pdftotext', ['-layout', file.path, '-'])).stdout as String;
    expect(text, contains('Math Quiz 3 · 20 questions'));
    expect(text, contains('Section 7'));
    expect(text, isNot(contains('Letters:')));
    expect(RegExp('Q20').hasMatch(text), isTrue);
  });

  test('true/false, numeric, multi-select and ranking answers print in full', () async {
    final (text, _) = await render('test-key-mixed', [
      (number: '1', answer: 'A'),
      (number: '2', answer: 'True'),
      (number: '3', answer: '12.5'),
      (number: '4', answer: 'A, C, D'),
      (number: '5', answer: 'C, A, B'),
      (number: '6', answer: '—'),
    ]);
    for (final s in ['True', '12.5', 'A, C, D', 'C, A, B', '—']) {
      expect(text, contains(s));
    }
  });
}
