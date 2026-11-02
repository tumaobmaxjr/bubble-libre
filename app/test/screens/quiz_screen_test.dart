import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('Print sends the sheet PDF and locks the quiz', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    final printed = <(Uint8List, String)>[];
    await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        printed.add((pdf, name));
        return true;
      }),
    ]);
    expect(find.text('Math Quiz 3'), findsOneWidget);
    expect(find.text('20 questions, A4'), findsOneWidget);
    expect(find.text('Print one copy, then photocopy the rest.'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    await expectGuidelines(tester);

    await tester.tap(find.text('Print'));
    await settle(tester);
    expect(printed.single.$2, 'Math Quiz 3');
    expect(String.fromCharCodes(printed.single.$1.take(4)), '%PDF');
    expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('20 questions, A4, printed'), findsOneWidget);

    await tester.tap(find.text('Edit a copy'));
    await settle(tester);
    expect(find.byType(SectionsEditorScreen), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget); // name field prefilled
  });

  for (final (what, printer) in [
    ('returns false', (Uint8List pdf, String name) async => false),
    ('throws', (Uint8List pdf, String name) async => throw Exception('no printer')),
  ]) {
    testWidgets('a print that $what still locks the quiz: the sheet may have reached a printer', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [printPdfProvider.overrideWithValue(printer)]);
      await tester.tap(find.text('Print'));
      await settle(tester);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
      expect(find.text('Edit a copy'), findsOneWidget);
    });
  }

  testWidgets('a quiz with a saved key is locked', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}], key: {'questions': {}});
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    expect(find.text('Edit a copy'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
  });

  testWidgets('Edit on an unprinted quiz saves over the same quiz', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 900);
    await tester.tap(find.text('Edit'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Quiz name'), 'Quiz 2');
    await tester.ensureVisible(find.text('Save quiz'));
    await tester.tap(find.text('Save quiz'));
    await settle(tester);
    final all = (await tester.runAsync(db.allQuizzes))!;
    expect(all.single.name, 'Quiz 2');
    expect(questionCount(templateOf(all.single)), 5);
  });

  test('a quiz with a saved key or a scanned sheet cannot be edited, only copied', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final keyed = await createQuiz(db, {'name': 'Quiz', 'sections': [{...abcd, 'count': 5}]});
    await db.setKey(keyed, '{"questions": {"q1": {"answer": "A"}}}');
    expect(() => updateQuizSpec(db, keyed, {'name': 'Quiz', 'sections': [{...abcd, 'count': 15}]}), throwsStateError);

    final scanned = await createQuiz(db, {'name': 'Quiz', 'sections': [{...abcd, 'count': 5}]});
    await db.addSheet(
        quizId: scanned, classListId: await db.addClassList('P'), responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    expect(() => updateQuizSpec(db, scanned, {'name': 'Quiz', 'sections': [{...abcd, 'count': 15}]}), throwsStateError);
  });
}
