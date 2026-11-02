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

  testWidgets('a cancelled print leaves the quiz editable', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id),
        overrides: [printPdfProvider.overrideWithValue((pdf, name) async => false)]);
    await tester.tap(find.text('Print'));
    await settle(tester);
    expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNull);
    expect(find.text('Edit'), findsOneWidget);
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

  test('editing a quiz drops its answer key: the key belongs to the old layout', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {'name': 'Quiz', 'sections': [{...abcd, 'count': 5}]});
    await db.setKey(id, '{"questions": {"q1": {"answer": "A"}}}');
    await updateQuizSpec(db, id, {'name': 'Quiz', 'sections': [{...abcd, 'count': 15}]});
    expect((await db.getQuiz(id))!.keyJson, isNull);
  });
}
