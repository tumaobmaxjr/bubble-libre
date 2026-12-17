import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

// A 1x1 grey PNG, standing in for the photographed name.
final _crop = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGPYAAAAsgCxVQroKgAAAABJRU5ErkJggg==');
const _viewPhoto = 'View the photo of this sheet';
final _webp = base64Decode('UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA'); // 1x1

Future<(int, int)> _seed(WidgetTester tester, dynamic db, {bool flagged = false, bool crop = false, bool flagCrop = false, Uint8List? photo}) async {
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
                {'question': 'q3', 'reason': 'erased', 'cells': [[0, 0]], 'suggestion': 'A', if (flagCrop) 'crop_png': base64Encode(_crop)}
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

  testWidgets('a check shows its close-up beside the choices, so the paper is not needed', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db, flagged: true, flagCrop: true);
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.byType(Image), findsOneWidget); // no photo of the whole sheet here: this is the close-up
    expect(find.bySemanticsLabel(RegExp('Close-up of the marks')), findsOneWidget);
    expect(find.text('Look at the close-up, then pick what the student meant.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('sheet: score, wrong answer with the key', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('SCANNED SHEET · QUIZ'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
    expect(find.bySemanticsLabel('Question 2: wrong'), findsOneWidget);
    expect(find.bySemanticsLabel('Question 1: right'), findsOneWidget);
    expect(find.text('key A'), findsOneWidget);
    expect(find.text('Fix'), findsNothing);
    await expectGuidelines(tester);
    semantics.dispose();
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
    expect(find.text('Photo of the sheet'), findsOneWidget);
  });

  testWidgets('sheet: an old sheet without a photo shows nothing in its place', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.byTooltip(_viewPhoto), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('sheet: fixing an answer waits for Save and re-score, and leaving first changes nothing', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db, flagged: true);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.textContaining('Question 3'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save and re-score');
    await tester.tap(find.text('A').first);
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.resolvedJson, '{}'); // nothing written yet
    await tester.tap(save);
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.resolvedJson, jsonEncode({'q3': 'A'}));
  });

  testWidgets('sheet: an unmatched sheet offers Choose student, which opens the check', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db);
    final sheet = (await tester.runAsync(() async {
      final l = (await db.allClassLists()).single.id;
      return db.addSheet(quizId: quiz, classListId: l, responsesJson: jsonEncode({'q1': 'A'}), flagsJson: '[]', resolvedJson: '{}');
    }))!;
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    await tester.tap(find.text('Choose student'));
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
      expect(find.text('Save and re-score'), findsOneWidget);
    });
  }

  testWidgets('sheet: leaving without saving changes nothing, and the choice is gone on reopening', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db, flagged: true);
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: quiz, sheetId: sheet))),
      child: const Text('Open'),
    )));
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.tap(find.text('A').first);
    await settle(tester);
    await tester.pageBack();
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.resolvedJson, '{}');
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.text('Leave blank (no point)'), findsOneWidget); // nothing chosen yet
  });

  testWidgets('sheet: with nothing to check there is no Save and re-score', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.text('Save and re-score'), findsNothing);
  });

  testWidgets('sheet: an old sheet without a photo still offers Rescan', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await _seed(tester, db);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet));
    expect(find.text('Rescan'), findsOneWidget);
    expect(find.text('View'), findsNothing);
  });

  testWidgets('sheet: ticking then unticking a select-all answer does not clear the check', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'multi_select', 'options': 4, 'count': 2}], key: {
      'questions': {'q1': {'answer': ['A']}, 'q2': {'answer': ['B']}}
    });
    final sheet = (await tester.runAsync(() async {
      final l = await db.addClassList('G');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana');
      return db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: s,
          responsesJson: jsonEncode({'q1': ['A'], 'q2': ['B']}),
          flagsJson: jsonEncode([{'question': 'q2', 'reason': 'ambiguous', 'cells': [[0, 1]], 'suggestion': ['B']}]),
          resolvedJson: '{}');
    }))!;
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), height: 900);
    await tester.tap(find.text('C').first);
    await settle(tester);
    await tester.tap(find.text('C').first);
    await settle(tester);
    await tester.tap(find.text('B').first); // B was read, so it came with the first tap
    await settle(tester);
    await tester.tap(find.text('Save and re-score'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.resolvedJson, '{}');
  });

  /// A select-all quiz scored by each right answer (key A and C), and Ana's sheet.
  Future<(int, int)> selectAll(WidgetTester tester, AppDb db, Map<String, Object?> responses, {List<Map<String, Object?>> flags = const []}) async {
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'multi_select', 'options': 4, 'count': 3, 'scoring': 'partial_right'}], key: {
      'questions': {for (var i = 1; i <= 3; i++) 'q$i': {'answer': ['A', 'C']}}
    });
    final sheet = (await tester.runAsync(() async {
      final l = await db.addClassList('G');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana');
      return db.addSheet(quizId: quiz, classListId: l, studentRowId: s, responsesJson: jsonEncode(responses), flagsJson: jsonEncode(flags), resolvedJson: '{}');
    }))!;
    return (quiz, sheet);
  }

  testWidgets('sheet: fixing a faint letter of a select-all keeps the letters that were read', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await selectAll(tester, db, {'q1': ['A', 'C'], 'q2': null, 'q3': ['A', 'C']}, flags: [
      {'question': 'q2', 'reason': 'ambiguous', 'cells': [[0, 2]], 'suggestion': ['A']}
    ]);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), height: 900);
    await tester.tap(find.text('C').first);
    await settle(tester);
    await tester.tap(find.text('Save and re-score'));
    await settle(tester);
    expect(jsonDecode((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.resolvedJson), {'q2': ['A', 'C']});
  });

  testWidgets('sheet: a partly right answer is not called wrong, and the score is said', (tester) async {
    final db = testDb(tester);
    final (quiz, sheet) = await selectAll(tester, db, {'q1': ['A', 'C'], 'q2': ['A'], 'q3': ['B']});
    await tester.runAsync(() => db.customStatement('UPDATE sheets SET created_at = ${DateTime(2026, 11, 4, 9, 47).millisecondsSinceEpoch ~/ 1000}'));
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), height: 900);
    expect(find.bySemanticsLabel('Wrong\n1'), findsOneWidget);
    expect(find.text('1 partly right. 1.5 of 3 points.'), findsOneWidget);
    expect(find.bySemanticsLabel('Question 2: partly right, 0.5 of 1 point'), findsOneWidget);
    expect(find.text('0.5 of 1\nkey A, C'), findsOneWidget);
    await expectGuidelines(tester);
    await expectLater(find.byType(StudentSheetScreen), matchesGoldenFile('goldens/student_sheet_partly.png'));
    handle.dispose();
  });

  testWidgets('sheet: at 2x text 12 questions keep their numbers and letters whole', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 12}], key: {
      'questions': {for (var i = 1; i <= 12; i++) 'q$i': {'answer': 'A'}}
    });
    final sheet = (await tester.runAsync(() async {
      final l = await db.addClassList('G');
      final s = await db.addStudent(classListId: l, studentId: '1', name: 'Ana');
      return db.addSheet(
          quizId: quiz,
          classListId: l,
          studentRowId: s,
          responsesJson: jsonEncode({for (var i = 1; i <= 12; i++) 'q$i': i.isEven ? 'B' : 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}');
    }))!;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: sheet), height: 3000);
    for (final label in ['10', '11', '12']) {
      final t = tester.renderObject<RenderParagraph>(find.text(label));
      expect(t.size.height, lessThan(t.text.style!.fontSize! * 2 * 1.6), reason: 'question $label is on one line');
    }
    expect(tester.takeException(), isNull);
  });
}
