import 'dart:convert';

import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

final _webp = base64Decode('UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA'); // 1x1

/// The Scanned sheet at the board's 390 wide, with a photo, wrong answers and one open check.
void main() {
  setUpAll(loadBundledFont);

  for (final b in Brightness.values) {
    testWidgets('scanned sheet, ${b.name}', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: {
        'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': i.isEven ? 'B' : 'A'}}
      });
      final sheet = (await tester.runAsync(() async {
        final l = await db.addClassList('Grade 8 Malunggay');
        final s = await db.addStudent(classListId: l, studentId: '20260107', name: 'Cruz, Ben');
        return db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: s,
          responsesJson: jsonEncode({'student_id': '20260107', for (var i = 1; i <= 20; i++) 'q$i': (i == 3 || i == 12) ? 'C' : (i.isEven ? 'B' : 'A')}),
          flagsJson: jsonEncode([
            {'question': 'q9', 'reason': 'multiple', 'cells': [[0, 0], [0, 1]], 'suggestion': 'A'}
          ]),
          resolvedJson: '{}',
          photo: _webp,
        );
      }))!;
      // The card says when it was scanned: fix the time so the golden does not change by the minute.
      await tester.runAsync(() => db.customStatement('UPDATE sheets SET created_at = ?', [DateTime(2026, 11, 4, 9, 47).millisecondsSinceEpoch ~/ 1000]));
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), brightness: b);
      tester.view.physicalSize = const Size(390, 1240);
      await settle(tester);
      await expectLater(find.byType(StudentSheetScreen), matchesGoldenFile('goldens/student_sheet_screen${b == Brightness.dark ? '_dark' : ''}.png'));
    });
  }
}
