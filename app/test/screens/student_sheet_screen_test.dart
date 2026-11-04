import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

// A 1x1 grey PNG, standing in for the photographed name.
final _crop = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGPYAAAAsgCxVQroKgAAAABJRU5ErkJggg==');
const _viewPhoto = 'View the photo of this sheet';
final _webp = base64Decode('UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA'); // 1x1

Future<(int, int)> _seed(WidgetTester tester, dynamic db, {bool flagged = false, bool crop = false, Uint8List? photo}) async {
  final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: {
    'questions': {for (var i = 1; i <= 3; i++) 'q$i': {'answer': 'A'}}
  });
  final sheet = (await tester.runAsync(() async {
    final l = await db.addClassList('Grade 8');
    final s = await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
    return db.addSheet(
        quizId: quiz,
        classListId: l,
        studentRowId: s,
        responsesJson: jsonEncode({'student_id': '004217', 'q1': 'A', 'q2': 'C', 'q3': 'A'}),
        flagsJson: flagged
            ? jsonEncode([
                {'question': 'q3', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A'}
              ])
            : '[]',
        resolvedJson: '{}',
        nameCrop: crop ? _crop : null,
        photo: photo);
  }))!;
  return (quiz, sheet as int);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('sheet: score, wrong answer with the key', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.text('Ana Reyes'), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);
    expect(find.text('Q2'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('wrong')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('right')), findsWidgets);
    expect(find.textContaining('Key: A'), findsOneWidget);
    expect(find.text('Fix'), findsNothing);
    await expectGuidelines(tester);
    semantics.dispose();
  });

  testWidgets('the percent is red below this quiz\'s own pass mark', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db); // 2/3, 66.67%
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    Color? color() => tester.widget<Text>(find.textContaining('%')).style!.color;
    final p = tester.element(find.byType(StudentSheetScreen)).palette;
    expect(color(), p.red); // the default, 70
    await tester.runAsync(() => db.setPassPercent(quiz, 60));
    await settle(tester);
    expect(color(), p.ink);
    await tester.runAsync(() => db.setPassPercent(quiz, 90));
    await settle(tester);
    expect(color(), p.red);
  });

  group('the percent never looks like a pass when the score is below the mark', () {
    Future<Text> shown(WidgetTester tester, int right, int total) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': total}], key: {
        'questions': {for (var i = 1; i <= total; i++) 'q$i': {'answer': 'A'}}
      });
      final sheet = (await tester.runAsync(() async {
        final l = await db.addClassList('P');
        return db.addSheet(
            quizId: quiz,
            classListId: l,
            studentRowId: await db.addStudent(classListId: l, studentId: '1', name: 'S'),
            responsesJson: jsonEncode({for (var i = 1; i <= total; i++) 'q$i': i <= right ? 'A' : 'B'}),
            flagsJson: '[]',
            resolvedJson: '{}');
      }))!;
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
      return tester.widget<Text>(find.textContaining('%'));
    }

    testWidgets('16/23 at a 70 mark is 69%, in red', (tester) async {
      final t = await shown(tester, 16, 23); // 69.57
      expect(t.data, '69%');
      expect(t.style!.color, tester.element(find.byType(StudentSheetScreen)).palette.red);
    });

    testWidgets('14/20 at a 70 mark is 70%, not red', (tester) async {
      final t = await shown(tester, 14, 20);
      expect(t.data, '70%');
      expect(t.style!.color, tester.element(find.byType(StudentSheetScreen)).palette.ink);
    });

    testWidgets('a score above the mark still rounds', (tester) async {
      expect((await shown(tester, 17, 23)).data, '74%'); // 73.9
    });
  });

  for (final b in Brightness.values) {
    testWidgets('sheet: the name crop sits on the page, with no box, ${b.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, sheet) = await _seed(tester, db, crop: true);
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), brightness: b);
      final image = find.byType(Image);
      expect(image, findsOneWidget);
      expect(find.ancestor(of: image, matching: find.byWidgetPredicate((w) => w is Container && w.decoration != null)), findsNothing);
      // Dark mode inverts the bright paper instead of glaring: dark page, light handwriting.
      expect(find.ancestor(of: image, matching: find.byType(ColorFiltered)), b == Brightness.dark ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sheet: the photo shows, and a tap opens it full screen to zoom', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db, photo: _webp);
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsNothing);
    await expectGuidelines(tester);
    semantics.dispose();

    await tester.tap(find.byTooltip(_viewPhoto));
    await settle(tester);
    expect(find.descendant(of: find.byType(InteractiveViewer), matching: find.byType(Image)), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.text('2/3'), findsOneWidget);
  });

  testWidgets('sheet: an old sheet without a photo shows nothing in its place', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.byTooltip(_viewPhoto), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('sheet: Fix opens the check', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db, flagged: true);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.text('needs review'), findsNWidgets(2)); // score status and the question pill
    await tester.tap(find.text('Fix'));
    await settle(tester);
    expect(find.byType(CheckScreen), findsOneWidget);
  });

  testWidgets('sheet: a missing sheet does not crash', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: 999));
    expect(tester.takeException(), isNull);
    expect(find.text('This sheet is gone.'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('sheet: text scale 2.0, $b', (tester) async {
      final db = testDb(tester);
      final (quiz, sheet) = await _seed(tester, db, flagged: true);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), brightness: b);
      expect(tester.takeException(), isNull);
      expect(find.text('Fix'), findsOneWidget);
    });
  }
}
