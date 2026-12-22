import 'dart:io';

import 'package:bubblelibre/sheet/item_analysis_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> text(List<ItemLine> lines, {String paper = 'a4'}) async {
    final dir = Directory.systemTemp.createTempSync('bl_item');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/i.pdf')
      ..writeAsBytesSync(await itemAnalysisPdf(quiz: 'Math Quiz 4 Set B', facts: 'Grade 8 Rizal · Dec 18, 2026 · 14 sheets · average 72%', mostMissed: 'Q7, Q12', lines: lines, paper: paper));
    return Process.runSync('pdftotext', ['-layout', f.path, '-']).stdout as String;
  }

  test('every question is on it, with its answer, how many got it right and the wrong answer most chose', () async {
    final t = await text([
      (question: 'Q1', answer: 'B', right: '14 of 14', percent: '100%', wrong: ''),
      (question: 'Q7', answer: 'A or C', right: '9 of 14', percent: '64%', wrong: 'D (5)'),
    ]);
    for (final s in ['Item analysis', 'Math Quiz 4 Set B', 'average 72%', 'Most missed: Q7, Q12', 'Got it right', 'This page shows the answers']) {
      expect(t, contains(s));
    }
    expect(t, matches(RegExp(r'Q7\s+A or C\s+9 of 14\s+64%\s+D \(5\)')));
    expect(t, isNot(matches(RegExp('easy|hard|reteach', caseSensitive: false))));
  });

  test('100 questions flow onto more pages, with the heads again and none lost', () async {
    final t = await text([for (var n = 1; n <= 100; n++) (question: 'Q$n', answer: 'A', right: '1 of 2', percent: '50%', wrong: 'B (1)')], paper: 'letter');
    expect(RegExp(r'^\s*Q\d+\s', multiLine: true).allMatches(t).length, 100);
    expect('Got it right'.allMatches(t).length, greaterThan(1));
    expect(t, contains('Page 2 of'));
  });
}
