import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _title = 'Leave without saving?';

/// [screen] over a page to go back to.
Future<void> _open(WidgetTester tester, AppDb db, Widget screen) async {
  await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
    child: const Text('Start here'),
  )), height: 1800);
  await tester.tap(find.text('Start here'));
  await settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute(); // the phone's back button
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await settle(tester);
}

/// Back asks; Keep editing stays; Leave goes.
Future<void> _asksThenLeaves(WidgetTester tester, Type screen, String lost) async {
  await _back(tester);
  expect(find.text(_title), findsOneWidget);
  expect(find.text(lost), findsOneWidget);
  await _tap(tester, find.text('Keep editing'));
  expect(find.byType(screen), findsOneWidget);
  await _back(tester);
  await _tap(tester, find.text('Leave'));
  expect(find.byType(screen), findsNothing);
  expect(find.text('Start here'), findsOneWidget);
}

Finder _letter(String q, String l) => find.descendant(of: find.byKey(ValueKey('key-$q')), matching: find.text(l));

void main() {
  setUpAll(loadBundledFont);
  const key = {'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'B'}}};
  final name = find.byKey(const ValueKey('quiz-name'));

  testWidgets('New quiz: back asks once something is filled in, and not before', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, const NewQuizScreen());
    await _back(tester);
    expect(find.byType(NewQuizScreen), findsNothing);
    await _tap(tester, find.text('Start here'));
    await tester.enterText(name, 'Math Quiz 4');
    await settle(tester);
    await _asksThenLeaves(tester, NewQuizScreen, 'Your changes will be lost.');
  });

  testWidgets('New quiz: choices changed and changed back is no change; another key method is', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, const NewQuizScreen());
    await _tap(tester, find.text('T / F'));
    await _tap(tester, find.text('A to D'));
    await _back(tester);
    expect(find.byType(NewQuizScreen), findsNothing);
    await _tap(tester, find.text('Start here'));
    await openQuizSettings(tester);
    await _tap(tester, find.text('Scan a key sheet'));
    await closeQuizSettings(tester);
    await _back(tester);
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('New quiz: the X and a change of Sets ask too', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, const NewQuizScreen());
    await pickPaper(tester, 'sets', '2');
    await _tap(tester, find.byTooltip('Close and discard'));
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('Edit quiz: back and Cancel ask only for a change, and one undone is none', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: key);
    await _open(tester, db, EditQuizScreen(quizId: id));
    await tester.enterText(name, 'Math');
    await tester.enterText(name, 'Math Quiz 3');
    await settle(tester);
    await _back(tester);
    expect(find.byType(EditQuizScreen), findsNothing);
    await _tap(tester, find.text('Start here'));
    await tester.enterText(name, 'Math');
    await settle(tester);
    await _tap(tester, find.text('Cancel'));
    expect(find.text(_title), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    await _asksThenLeaves(tester, EditQuizScreen, 'Your changes will be lost.');
  });

  testWidgets('Answer key: a new key asks once a letter is picked, on any set', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 2}]);
    await tester.runAsync(() => db.setSetCount(id, 2));
    await _open(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn));
    await _back(tester);
    expect(find.byType(KeyScreen), findsNothing);
    await _tap(tester, find.text('Start here'));
    await _tap(tester, _letter('q1', 'A'));
    await _tap(tester, find.text('Set B *'));
    await _asksThenLeaves(tester, KeyScreen, 'Your answers will be lost.');
  });

  testWidgets('Answer key: a saved key asks only when it changed, and Save key never asks', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 2}], key: key);
    await _open(tester, db, KeyScreen(quizId: id));
    await _back(tester);
    expect(find.byType(KeyScreen), findsNothing);
    await _tap(tester, find.text('Start here'));
    await _tap(tester, _letter('q1', 'C')); // A or C
    await _asksThenLeaves(tester, KeyScreen, 'Your answers will be lost.');
    await _tap(tester, find.text('Start here'));
    await _tap(tester, _letter('q1', 'C'));
    await _tap(tester, find.text('Save key'));
    expect(find.text(_title), findsNothing);
    expect(find.byType(KeyScreen), findsNothing);
  });
}
