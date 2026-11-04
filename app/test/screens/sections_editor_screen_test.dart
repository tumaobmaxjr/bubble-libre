import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  setUpAll(loadBundledFont);

  testWidgets('build a quiz from sections with a live preview', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SectionsEditorScreen(paper: 'letter'), height: 900);
    expect(find.byType(SheetPreview), findsOneWidget);
    expect(find.text('Questions 1–20'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    await expectGuidelines(tester);

    await tester.enterText(field('Quiz name'), 'Unit 4');
    await tester.tap(find.text('Add section'));
    await settle(tester);
    expect(find.text('Questions 21–30'), findsOneWidget);
    await tester.tap(find.byTooltip('More Student ID digits'));
    await settle(tester);
    expect(find.text('7'), findsOneWidget);

    await tester.ensureVisible(find.text('Save quiz'));
    await tester.tap(find.text('Save quiz'));
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
    final q = (await tester.runAsync(() => db.getQuiz(1)))!;
    final t = templateOf(q);
    expect(q.name, 'Unit 4');
    expect(questionCount(t), 30);
    expect(t.widthMm, 215.9); // Letter
    expect(t.question('student_id').colLabels, hasLength(7));
    expect(specOf(q)!['sections'], hasLength(2));
  });

  testWidgets('the sections editor meets the guidelines in dark mode', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SectionsEditorScreen(paper: 'letter'), height: 900, brightness: Brightness.dark);
    await expectGuidelines(tester);
  });

  testWidgets('a section that does not fit says so under it, and Save quiz waits', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SectionsEditorScreen(paper: 'a4'), height: 900);
    await tester.enterText(field('Quiz name'), 'Too long');
    await tester.enterText(field('Questions'), '400');
    await settle(tester);
    expect(find.text('Does not fit on one page'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save quiz')).onPressed, isNull);

    await tester.enterText(field('Questions'), '40');
    await settle(tester);
    expect(find.text('Does not fit on one page'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save quiz')).onPressed, isNotNull);
  });

  testWidgets('changing a section type shows that type\'s fields', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SectionsEditorScreen(paper: 'a4'), height: 900);
    await tester.tap(find.text('Choose one'));
    await settle(tester);
    await tester.tap(find.text('Number').last);
    await settle(tester);
    expect(field('Digits'), findsOneWidget);
    expect(find.text('Question 1'), findsOneWidget);
  });

  testWidgets('number fields take digits only, at most 3', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SectionsEditorScreen(paper: 'a4'), height: 900);
    await tester.enterText(field('Questions'), '');
    await tester.enterText(field('Questions'), '-12345');
    await settle(tester);
    expect(find.widgetWithText(TextField, '123'), findsOneWidget);
  });
}
