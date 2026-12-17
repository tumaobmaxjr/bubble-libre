import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/quiz_form.dart' show sectionsLine;
import 'package:bubblelibre/widgets/section_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Finder _count(int section) => find.byKey(ValueKey('section-count-$section'));

/// The switch's row.
final _selectAll = find.text('Select all that apply');

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

/// Taps the trash and says yes to the warning.
Future<void> _remove(WidgetTester tester, String tooltip) async {
  await _tap(tester, find.byTooltip(tooltip));
  expect(find.text('$tooltip?'), findsOneWidget);
  await _tap(tester, find.text('Remove'));
}

/// The cards alone, holding [sections]; returns what they hold now.
Future<List<Map<String, dynamic>> Function()> _cards(WidgetTester tester, List<Map<String, dynamic>> sections) async {
  var now = sections;
  await pumpScreen(tester, testDb(tester), StatefulBuilder(
    builder: (context, setState) => Scaffold(
      body: SingleChildScrollView(child: SectionCards(sections: now, onChanged: (s) => setState(() => now = s))),
    ),
  ), height: 1600);
  return () => now;
}

void main() {
  setUpAll(loadBundledFont);

  group('New quiz', () {
    testWidgets('one tap adds a section, and the quiz is made with both', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
      await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Mixed');
      await settle(tester);
      expect(find.text('Section 1'), findsOneWidget);
      await _tap(tester, find.text('Add section'));
      expect(find.text('Section 2'), findsOneWidget);
      expect(find.text('Questions 1 to 20'), findsOneWidget);
      expect(find.text('Questions 21 to 30'), findsOneWidget);
      expect(find.text('30 questions in all'), findsOneWidget);

      await _tap(tester, find.text('T / F').last);
      await _tap(tester, find.byTooltip('More points in section 2'));
      await tapFooter(tester, 'Create quiz');
      final quiz = (await tester.runAsync(db.allQuizzes))!.single;
      expect(specOf(quiz)!['sections'], [
        {'type': 'options', 'options': 4, 'count': 20},
        {'type': 'true_false', 'count': 10, 'points': 1.5},
      ]);
      expect(questionCount(templateOf(quiz)), 30);
    });

    testWidgets('back to one section, the pills show the one that is left', (tester) async {
      await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: 1800);
      await _tap(tester, find.text('Add section'));
      await tester.enterText(_count(1), '35');
      await settle(tester);
      await _remove(tester, 'Remove section 1');
      expect(find.text('Section 2'), findsNothing);
      expect(find.text('35'), findsOneWidget); // in the place of Custom
      expect(find.text('Custom'), findsNothing);
      expect(find.byTooltip('Remove section 1'), findsNothing); // never the last one
    });

    testWidgets('back to one section with no number, its field is there to fill in', (tester) async {
      await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: 1800);
      await _tap(tester, find.text('Add section'));
      await tester.enterText(_count(0), '');
      await settle(tester);
      await _remove(tester, 'Remove section 2');
      expect(find.byKey(const ValueKey('custom-count')), findsOneWidget);
    });

    testWidgets('2 per page moving to 1 for an added section is said on the form', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
      await openQuizSettings(tester);
      await tester.tap(find.text('cut in half'));
      await settle(tester);
      await closeQuizSettings(tester);
      await _tap(tester, find.text('Add section'));
      await tester.enterText(_count(1), '40');
      await settle(tester);
      expect(find.textContaining('Changed to 1 per page:'), findsOneWidget);
    });

    testWidgets('a section with no number says so and is not saved', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
      await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Mixed');
      await settle(tester);
      await _tap(tester, find.text('Add section'));
      await tester.enterText(_count(1), '');
      await settle(tester);
      expect(find.text('Each section needs at least one question.'), findsOneWidget);
      await tapFooter(tester, 'Create quiz');
      expect((await tester.runAsync(db.allQuizzes))!, isEmpty);
      await tester.enterText(_count(1), '5');
      await settle(tester);
      expect(find.text('Each section needs at least one question.'), findsNothing);
    });

    testWidgets('more than 100 questions, or more than the page holds, says so', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4')); // Letter holds 100 A to E
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
      await _tap(tester, find.text('Add section'));
      await tester.enterText(_count(1), '95');
      await settle(tester);
      expect(find.text('A quiz can have at most 100 questions.'), findsOneWidget);
      await tester.enterText(_count(0), '90');
      await tester.enterText(_count(1), '10');
      await settle(tester);
      expect(find.text('A quiz can have at most 100 questions.'), findsNothing);
      await _tap(tester, find.text('A to E').first);
      expect(find.text('These questions do not fit on one page.'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      final suffix = b == Brightness.dark ? '_dark' : '';
      testWidgets('the class list and the remove warning meet the guidelines and look right, ${b.name}', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() async {
          for (final c in ['Grade 7 Rosal', 'Grade 8 Kamagong', 'Grade 8 Malunggay', 'Grade 8 Narra', 'Grade 9 Rizal', 'Grade 10 Molave']) {
            await db.addClassList(c);
          }
        });
        await pumpScreen(tester, db, const NewQuizScreen(), height: 844, width: 390, brightness: b);
        await tapClass(tester, 'Grade 8 Malunggay');
        await tester.tap(find.byKey(const ValueKey('classes-field')));
        await settle(tester);
        await expectGuidelines(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/quiz_classes$suffix.png'));
        await tester.tap(find.text('Done').last);
        await settle(tester);
        await _tap(tester, find.text('Add section'));
        await _tap(tester, find.byTooltip('Remove section 2'));
        await expectGuidelines(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/quiz_remove_section$suffix.png'));
      });

      testWidgets('two sections meet the guidelines and look right, ${b.name}', (tester) async {
        await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: 1300, brightness: b);
        await _tap(tester, find.text('Add section'));
        await expectGuidelines(tester);
        await settlePreview(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_sections${b == Brightness.dark ? '_dark' : ''}.png'));
      });
    }
  });

  testWidgets('Edit quiz opens a quiz with several sections on its cards and keeps what is not changed', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Mixed', [{'type': 'true_false', 'count': 5}, {...abcd, 'count': 10, 'points': 2}]);
    await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: 1800);
    expect(find.text('Questions 6 to 15'), findsOneWidget);
    await tester.enterText(_count(0), '8');
    await settle(tester);
    await tapFooter(tester, 'Save changes');
    expect(specOf((await tester.runAsync<Quiz?>(() => db.getQuiz(id)))!)!['sections'], [
      {'type': 'true_false', 'count': 8},
      {...abcd, 'count': 10, 'points': 2},
    ]);
  });

  testWidgets('the steppers change a section by one, from 1 up', (tester) async {
    final now = await _cards(tester, [{...abcd, 'count': 2}, {...abcd, 'count': 5}]);
    await _tap(tester, find.byTooltip('Fewer questions in section 1'));
    expect(find.text('Question 1'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove).first).onPressed, isNull);
    await _tap(tester, find.byTooltip('More questions in section 2'));
    expect(find.text('Questions 2 to 7'), findsOneWidget);
    expect([for (final s in now()) s['count']], [1, 6]);
  });

  testWidgets('removing a section in the middle keeps the numbers typed in the others', (tester) async {
    final now = await _cards(tester, [{...abcd, 'count': 2}, {...abcd, 'count': 5}, {...abcd, 'count': 9}]);
    await tester.enterText(_count(2), '12');
    await settle(tester);
    await _remove(tester, 'Remove section 2');
    expect(tester.widget<TextField>(_count(1)).controller!.text, '12');
    expect([for (final s in now()) s['count']], [2, 12]);
  });

  testWidgets('the trash is red and warns first; Keep removes nothing', (tester) async {
    final now = await _cards(tester, [{...abcd, 'count': 2}, {...abcd, 'count': 5}]);
    final trash = find.byTooltip('Remove section 2');
    final button = tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.delete_outline).last, matching: find.byType(IconButton)));
    expect(button.style!.foregroundColor!.resolve({}), Palette.light.red);
    await _tap(tester, trash);
    expect(find.text('Its 5 questions are removed too.'), findsOneWidget);
    await _tap(tester, find.text('Keep'));
    expect(now(), hasLength(2));
  });

  testWidgets('every type New quiz makes is offered', (tester) async {
    final now = await _cards(tester, [{...abcd, 'count': 5, 'points': 2}, {...abcd, 'count': 5}]);
    for (final (label, want) in [
      ('T / F', {'type': 'true_false', 'count': 5, 'points': 2}),
      ('A to C', {'type': 'options', 'options': 3, 'count': 5, 'points': 2}),
      ('A to E', {'type': 'options', 'options': 5, 'count': 5, 'points': 2}),
    ]) {
      await _tap(tester, find.text(label).first);
      expect(now().first, want);
    }
  });

  testWidgets('a type the form does not offer is kept and read-only, but its points change', (tester) async {
    const old = {'type': 'ordinal_scale', 'options': 5, 'count': 5};
    final now = await _cards(tester, [old, {...abcd, 'count': 3}]);
    expect(find.text('Rating scale'), findsWidgets);
    expect(find.byTooltip('Remove section 1'), findsNothing);
    expect(find.byTooltip('More questions in section 1'), findsNothing);
    expect(_count(0), findsNothing);
    expect(find.text('Questions 6 to 8'), findsOneWidget);
    expect(_selectAll, findsOneWidget); // section 2's
    await _tap(tester, find.byTooltip('More points in section 1'));
    expect(now(), [{...old, 'points': 1.5}, {...abcd, 'count': 3}]);
  });

  testWidgets('Select all that apply: off at first; on, it keeps the rest and shows How to score', (tester) async {
    const section = {'type': 'options', 'options': 5, 'count': 5, 'points': 2};
    final now = await _cards(tester, [section, {'type': 'true_false', 'count': 3}]);
    expect(_selectAll, findsOneWidget); // T / F has one answer: no switch
    expect(find.text('How to score'), findsNothing);

    await _tap(tester, _selectAll);
    expect(now().first, {...section, 'type': 'multi_select'});
    expect(find.text('How to score'), findsOneWidget);
    expect(find.text('All or nothing'), findsOneWidget);
    expect(find.text('Every right letter, and no wrong one.'), findsOneWidget);
    expect(find.text('Shaded A only, answer is A and C: 0 of 1'), findsOneWidget);
    await _tap(tester, find.text('All or nothing'));
    expect(find.text('Section 1'), findsNWidgets(2)); // the card's and the sheet's
    expect(find.text('Reset to section'), findsNothing);
    await _tap(tester, find.text('Count each right answer'));
    await _tap(tester, find.text('Done'));
    expect(find.text('Shaded A only, answer is A and C: 0.5 of 1'), findsOneWidget);
    expect(now().first, {...section, 'type': 'multi_select', 'scoring': 'partial_right'});

    await _tap(tester, find.text('A to C').first); // other letters: still select-all
    expect(now().first, {...section, 'type': 'multi_select', 'options': 3, 'scoring': 'partial_right'});
    expect(find.byTooltip('Remove section 1'), findsOneWidget);

    await _tap(tester, _selectAll);
    expect(now().first, {...section, 'options': 3});
    expect(find.text('How to score'), findsNothing);

    await _tap(tester, _selectAll);
    await _tap(tester, find.text('T / F').first);
    expect(now().first, {'type': 'true_false', 'count': 5, 'points': 2});
  });

  testWidgets('a quiz of one section has the switch too, and is made and described as select-all', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: 1800);
    await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'All of them');
    await settle(tester);
    await _tap(tester, _selectAll);
    expect(find.text('How to score'), findsOneWidget);
    expect(find.byTooltip('Remove section 1'), findsNothing); // still the one-section form
    await _tap(tester, find.text('50'));
    await _tap(tester, find.text('A to E'));
    await tapFooter(tester, 'Create quiz');
    final quiz = (await tester.runAsync(db.allQuizzes))!.single;
    expect(specOf(quiz)!['sections'], [{'type': 'multi_select', 'options': 5, 'count': 50}]);
    expect([for (final q in templateOf(quiz).questions) if (q.answerType == 'multi_select') q.id], hasLength(50));
  });

  testWidgets('the switch says its name and state to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await _cards(tester, [{...abcd, 'count': 5}]);
    expect(tester.getSemantics(_selectAll), isSemantics(hasToggledState: true, isToggled: false, hasTapAction: true, label: 'Select all that apply in section 1\nStudents shade every right letter.'));
    handle.dispose();
  });

  test('a section is described with its letters', () {
    expect(sectionsLine([{'type': 'multi_select', 'options': 4, 'count': 10}, {...abcd, 'count': 20}]), '10 Select all, A to D + 20 A to D');
  });

  for (final b in Brightness.values) {
    testWidgets('golden: a select-all section, ${b.name}', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: 1500, brightness: b);
      await _tap(tester, find.text('Add section'));
      await _tap(tester, _selectAll.last);
      await settleImages(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_select_all${b == Brightness.dark ? '_dark' : ''}.png'));
    });
  }

  testWidgets('each section has its own Points each', (tester) async {
    final now = await _cards(tester, [{...abcd, 'count': 5}, {'type': 'true_false', 'count': 5}]);
    await _tap(tester, find.byTooltip('More points in section 2'));
    expect(now().last['points'], 1.5);
    await _tap(tester, find.byTooltip('Fewer points in section 2'));
    expect(now().last.containsKey('points'), isFalse);
    await _tap(tester, find.byTooltip('Fewer points in section 2'));
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove).last).onPressed, isNull, reason: '0.5 is the least');
  });
}
