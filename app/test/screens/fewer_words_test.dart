import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Finder _name() => find.byKey(const ValueKey('quiz-name'));
Finder _note() => find.byKey(const ValueKey('quiz-instructions'));
const _noFit = "100 won't fit: A to E fits up to 78 on A4. Pick fewer choices or a custom number.";

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await settle(tester);
}

Future<AppDb> _open(WidgetTester tester, {String paper = 'a4', List<String> classes = const [], Brightness brightness = Brightness.light, double height = 1800}) async {
  final db = testDb(tester);
  await tester.runAsync(() async {
    await db.setPref('paper', paper);
    for (final c in classes) {
      await db.addClassList(c);
    }
  });
  await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 11)), height: height, brightness: brightness);
  return db;
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the labels, the placeholder, the pass helper and the key lines are the short ones', (tester) async {
    await _open(tester);
    for (final label in ['Quiz name', 'Questions', 'Choices', 'Pass mark', 'Classes', 'Answer key', 'More options']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    final tops = [for (final l in ['Quiz name', 'Questions', 'Choices', 'Pass mark', 'Classes']) tester.getTopLeft(find.text(l)).dy];
    expect(tops, [...tops]..sort(), reason: 'the board\'s order');
    expect(find.text('For example, Math Quiz 4'), findsOneWidget);
    expect(find.text('14 of 20 to pass'), findsOneWidget);
    expect(find.text('Mix question types'), findsNothing); // inside More options
    await _tap(tester, 'Answer key');
    for (final line in ['Tap each right answer', 'Fill in one sheet, then scan it', 'Add it before you scan']) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });

  testWidgets('the footer names no class, the one class, or how many', (tester) async {
    await _open(tester, classes: ['Grade 8 Malunggay', 'Grade 8 Narra']);
    expect(find.text('20 questions · no class yet · 1 per A4 page'), findsOneWidget);
    await _tap(tester, 'Classes');
    await _tap(tester, 'Grade 8 Malunggay');
    expect(find.text('20 questions · Grade 8 Malunggay · 1 per A4 page'), findsOneWidget);
    await _tap(tester, 'Grade 8 Narra');
    expect(find.text('20 questions · 2 classes · 1 per A4 page'), findsOneWidget);
  });

  testWidgets('the footer and the closed More options follow the sheets per page', (tester) async {
    await _open(tester);
    expect(find.text('Wed, Nov 11 · 6 ID digits · 1 per page'), findsOneWidget);
    await _tap(tester, 'More options');
    await _tap(tester, 'cut in half');
    expect(find.text('20 questions · no class yet · 2 per A4 page'), findsOneWidget);
    await _tap(tester, 'More options');
    expect(find.text('Wed, Nov 11 · 6 ID digits · 2 per page'), findsOneWidget);
  });

  testWidgets('More options holds the rare settings in order, with Mix question types last', (tester) async {
    await _open(tester, height: 2200);
    await _tap(tester, 'More options');
    expect(find.text('Columns on the sheet'), findsOneWidget);
    expect(find.text('Prints on every sheet'), findsOneWidget);
    expect(find.text('Different choices in one quiz'), findsOneWidget);
    final tops = [
      for (final t in ['Student ID digits', 'Date', 'Sheets per A4 page', 'Instructions', 'Mix question types']) tester.getTopLeft(find.text(t)).dy,
    ];
    expect(tops, [...tops]..sort());
    await _tap(tester, 'Mix question types');
    expect(find.byType(SectionsEditorScreen), findsOneWidget);
    await _tap(tester, 'Add a section');
    await _tap(tester, 'Use these sections');
    expect(find.text('Mix question types'), findsNothing); // the sections row in the main list stands for it
    expect(find.text('Edit sections'), findsOneWidget);
  });

  testWidgets('on Letter the control is named for Letter', (tester) async {
    await _open(tester, paper: 'letter');
    await _tap(tester, 'More options');
    expect(find.text('Sheets per Letter page'), findsOneWidget);
    expect(find.text('20 questions · no class yet · 1 per Letter page'), findsOneWidget);
  });

  testWidgets('a greyed count keeps the count and says why until the next change', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, 'A to E'); // A to D now fits 100 on A4
    expect(tester.getSemantics(find.text('100')).hint, _noFit); // heard without a tap
    await _tap(tester, '100');
    expect(find.text(_noFit), findsOneWidget);
    expect(tester.widget<Text>(find.text(_noFit)).style?.color, Palette.light.muted);
    expect(tester.getSemantics(find.text(_noFit)).flagsCollection.isLiveRegion, isTrue);
    expect(find.text('20 questions · no class yet · 1 per A4 page'), findsOneWidget);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    expect(find.text(_noFit), findsNothing);
    await _tap(tester, '100');
    await _tap(tester, '20'); // the count already chosen
    expect(find.text(_noFit), findsNothing);
    await _tap(tester, '100');
    await _tap(tester, '80%');
    expect(find.text(_noFit), findsNothing);
    await _tap(tester, '70%'); // back to how it was: the line stays gone
    expect(find.text(_noFit), findsNothing);
    handle.dispose();
  });

  testWidgets('an invalid pass mark shows its reason, never an old count or the helper', (tester) async {
    await _open(tester);
    await _tap(tester, 'Custom'); // the pass mark's: the last one
    expect(find.text('14 of 20 to pass\nAny number from 1 to 100'), findsOneWidget);
    for (final bad in ['0', '', '101']) {
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), bad);
      await settle(tester);
      expect(find.text('Type a number from 1 to 100.'), findsOneWidget, reason: '"$bad"');
      expect(find.text('Any number from 1 to 100'), findsNothing, reason: 'the reason replaces the helper: "$bad"');
      expect(find.textContaining('to pass'), findsNothing, reason: '"$bad"');
    }
  });

  testWidgets('a note too long for 2 per page: red counter, the line, and More options opens on the tap', (tester) async {
    final db = await _open(tester);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'More options');
    await tester.enterText(_note(), 'x' * 84);
    await settle(tester);
    expect(tester.widget<Text>(find.text('84 / 160')).style?.color, Palette.light.muted);
    await _tap(tester, 'cut in half');
    const line = 'Shorten it to 60 characters to fit 2 per page.';
    expect(find.text(line), findsOneWidget);
    expect(tester.widget<Text>(find.text('84 / 60')).style?.color, Palette.light.red);
    await _tap(tester, 'More options');
    expect(_note(), findsNothing);
    await _tap(tester, 'Save draft');
    expect(find.text(line), findsOneWidget);
    expect(await tester.runAsync(db.allQuizzes), isEmpty);
  });

  testWidgets('a quiz laid out beside the ID has the two-line note: 60 characters, said with its question count', (tester) async {
    await _open(tester);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'More options');
    await tester.enterText(_note(), 'x' * 85); // the field stops growing past its limit, so type first
    await settle(tester);
    await _tap(tester, '100');
    expect(tester.widget<Text>(find.text('85 / 60')).style?.color, Palette.light.red);
    expect(find.text('Shorten it to 60 characters to fit 100 questions.'), findsOneWidget);
    expect(saveBlocked(tester), isTrue);
  });

  testWidgets('a note that passes the length but not the band says so; the same note at 50 questions is fine', (tester) async {
    await _open(tester);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'More options');
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('More ID digits')); // 12 digits leave the least room beside the ID block
      await settle(tester);
    }
    await tester.enterText(_note(), '%' * 60); // wider than W: 60 of them do not fit two lines
    await _tap(tester, '50');
    await settle(tester);
    expect(find.textContaining("doesn't fit"), findsNothing);
    await _tap(tester, '100');
    await settle(tester);
    expect(find.text("This note doesn't fit beside 100 questions. Shorten it, or use fewer questions."), findsOneWidget);
    expect(saveBlocked(tester), isTrue);
    await _tap(tester, '50');
    await settle(tester);
    expect(find.textContaining("doesn't fit"), findsNothing);
    expect(saveBlocked(tester), isFalse);
  });

  testWidgets('an old note over 160 on 1 per page says to shorten it', (tester) async {
    final db = testDb(tester);
    final from = (await tester.runAsync(() async {
      final id = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'instructions': 'x' * 170, 'sections': [{...abcd, 'count': 10}]});
      return (await db.getQuiz(id))!;
    }))!;
    await pumpScreen(tester, db, NewQuizScreen(from: from), height: 1800);
    await _tap(tester, 'More options');
    expect(find.text('Shorten it to 160 characters.'), findsOneWidget);
    expect(tester.widget<Text>(find.text('170 / 160')).style?.color, Palette.light.red);
    expect(saveBlocked(tester), isTrue);
    // one backspace takes one character: the formatter must not cut the teacher's last 9 at once
    await tester.enterText(_note(), 'x' * 169);
    await settle(tester);
    expect(find.text('169 / 160'), findsOneWidget);
    // and it can't grow while over
    await tester.enterText(_note(), 'x' * 175);
    await settle(tester);
    expect(find.text('169 / 160'), findsOneWidget);
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('new_quiz_why$suffix', (tester) async {
      await _open(tester, brightness: brightness);
      await tester.enterText(_name(), 'Math Quiz 4');
      await _tap(tester, 'More options');
      await tester.enterText(_note(), 'Choose the best answer. Show your solutions on the back page, and write your section.');
      await _tap(tester, 'cut in half');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await _tap(tester, 'A to E'); // A to D now fits 100 on A4
      await _tap(tester, '100');
      // no textContrastGuideline: it reads this 13 px muted line's soft edges as its colour; contrast_test holds muted on paper
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_why$suffix.png'));
    });
  }
}
