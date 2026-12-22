import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/widgets/delete_quiz_sheet.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _tall = 1800.0;
const _key = {'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': 'B'}}};

Finder _name() => find.byKey(const ValueKey('quiz-name'));
Finder _custom() => find.byKey(const ValueKey('custom-count'));

Future<void> _tap(WidgetTester tester, String text) => tapQuizText(tester, text);

/// The count's Custom pill; the pass mark has a Custom chip too, below it.
Future<void> _tapCountCustom(WidgetTester tester) async {
  await tester.tap(find.text('Custom').first);
  await settle(tester);
}

Future<void> _customPass(WidgetTester tester, String percent) async {
  await openQuizSettings(tester); // the pass mark's Custom, not the count's on the form
  await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Custom')));
  await settle(tester);
  await tester.enterText(find.byKey(const ValueKey('custom-pass')), percent);
  await settle(tester);
}

Future<void> _pump(WidgetTester tester, AppDb db, int id) async {
  await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditQuizScreen(quizId: id))),
    child: const Text('Quiz page'),
  )), height: _tall);
  await _tap(tester, 'Quiz page');
}

Future<Quiz> _get(WidgetTester tester, AppDb db, int id) async => (await tester.runAsync(() => db.getQuiz(id)))!;

Future<int> _sheet(WidgetTester tester, AppDb db, int quiz, int cls) async => (await tester.runAsync(() async {
      return db.addSheet(quizId: quiz, classListId: cls, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    }))!;

class _FailingDb extends AppDb {
  _FailingDb() : super.memory();
  var fail = false;

  @override
  Future<void> setPassPercent(int quizId, int percent) => fail ? Future.error(StateError('disk full')) : super.setPassPercent(quizId, percent);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the form opens with the quiz as it is', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: _key);
    await tester.runAsync(() async {
      await db.setPassPercent(id, 60);
      await db.setQuizDate(id, DateTime(2026, 11, 4));
    });
    await _pump(tester, db, id);
    expect(find.text('Edit quiz'), findsOneWidget);
    expect(tester.widget<TextField>(_name()).controller!.text, 'Math Quiz 3');
    expect(find.textContaining('Pass 60%'), findsOneWidget); // on the card
    expect(find.text('Wed, Nov 4, 2026'), findsNothing); // Quiz settings is closed
    await openQuizSettings(tester);
    expect(find.text('12 of 20 to pass'), findsOneWidget);
    expect(find.text('Wed, Nov 4, 2026'), findsOneWidget);
    expect(find.text('2 of 20 set'), findsOneWidget);
    expect(find.text('T / F'), findsOneWidget);
    expect(find.text('Changing this means printing new sheets.'), findsNothing);
  });

  group('changing the questions of a keyed, unprinted quiz', () {
    Future<int> open(WidgetTester tester, AppDb db) async {
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}], key: _key);
      await _pump(tester, db, id);
      await _tap(tester, '50');
      await _tap(tester, 'Save changes');
      return id;
    }

    testWidgets('asks first, and Keep the questions saves nothing', (tester) async {
      final db = testDb(tester);
      final id = await open(tester, db);
      expect(find.text('Save these changes?'), findsOneWidget);
      expect(find.text('This clears the answer key, because the questions no longer match it.'), findsOneWidget);
      await _tap(tester, 'Keep editing');
      expect(find.byType(EditQuizScreen), findsOneWidget); // the teacher stays on the form
      final q = await _get(tester, db, id);
      expect(questionCount(templateOf(q)), 20);
      expect(q.keyJson, isNotNull);
    });

    testWidgets('Change and clear key saves the new count without the key', (tester) async {
      final db = testDb(tester);
      final id = await open(tester, db);
      await _tap(tester, 'Save changes'); // the sheet's own button, over the form's
      expect(find.byType(EditQuizScreen), findsNothing);
      final q = await _get(tester, db, id);
      expect(questionCount(templateOf(q)), 50);
      expect(q.keyJson, isNull);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));
    });

    testWidgets('going to another count and back asks nothing and keeps the key', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}], key: _key);
      await _pump(tester, db, id);
      await _tap(tester, '50');
      await _tap(tester, 'T / F');
      await _tap(tester, '20');
      await _tap(tester, 'A to D');
      await _tap(tester, 'Save changes');
      expect(find.text('Save these changes?'), findsNothing);
      expect((await _get(tester, db, id)).keyJson, isNotNull);
    });
  });

  testWidgets('changing only the instructions saves them, and clearing them removes them', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await tester.runAsync(() => db.markPrinted(id)); // locked: the note is not layout, so it still saves in place
    await _pump(tester, db, id);
    await openQuizSettings(tester);
    await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Show your work.');
    await settle(tester);
    await _tap(tester, 'Save changes');
    expect(specOf(await _get(tester, db, id))!['instructions'], 'Show your work.');
    expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));

    await _pump(tester, db, id);
    await openQuizSettings(tester);
    await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), '');
    await settle(tester);
    await _tap(tester, 'Save changes');
    expect(specOf(await _get(tester, db, id))!.containsKey('instructions'), isFalse);
  });

  testWidgets('an unprinted quiz without a key changes its questions without asking', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await _tap(tester, 'T / F');
    await _tapCountCustom(tester);
    await tester.enterText(_custom(), '35');
    await settle(tester);
    await _tap(tester, 'Save changes');
    expect(find.text('Save these changes?'), findsNothing);
    final t = templateOf(await _get(tester, db, id));
    expect(questionCount(t), 35);
    expect(t.question('q1').answerType, 'true_false');
  });

  testWidgets('a bad custom count cannot be saved', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await _tapCountCustom(tester);
    await tester.enterText(_custom(), '101');
    await settle(tester);
    expect(saveBlocked(tester), isTrue);
    expect(find.text('A to D fits up to 100 questions on A4.'), findsOneWidget);
  });

  group('a printed quiz', () {
    late AppDb db;
    late int id, classA, classB, sheet;

    Future<void> seed(WidgetTester tester) async {
      db = testDb(tester);
      id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}], key: _key);
      await tester.runAsync(() async {
        classA = await db.addClassList('A');
        classB = await db.addClassList('B');
        await db.setPassPercent(id, 60);
        await db.setQuizClasses(id, [classA]);
        await db.setQuizDate(id, DateTime(2026, 11, 4));
        await db.markPrinted(id);
      });
      sheet = await _sheet(tester, db, id, classA);
      await _pump(tester, db, id);
    }

    testWidgets('says its sheets are printed', (tester) async {
      await seed(tester);
      expect(find.text('Changing this means printing new sheets.'), findsOneWidget); // once, in the section's card
    });

    testWidgets('a new count warns to reprint; Keep the questions saves nothing', (tester) async {
      await seed(tester);
      await _tap(tester, '50');
      await _tap(tester, 'Save changes');
      expect(find.text('Save these changes?'), findsOneWidget);
      expect(find.text('Printed sheets won\'t match. This saves as a new copy.'), findsOneWidget);
      await _tap(tester, 'Keep editing');
      expect(find.byType(EditQuizScreen), findsOneWidget);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));
    });

    testWidgets('Make a new copy leaves the original and its sheets untouched and opens the copy', (tester) async {
      await seed(tester);
      final before = await _get(tester, db, id);
      await tester.enterText(_name(), 'Quiz B');
      await _tap(tester, '50');
      await _customPass(tester, '75');
      await tapClass(tester, 'B');
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Save as a new copy');

      final after = await _get(tester, db, id);
      expect(after.name, before.name);
      expect(after.templateJson, before.templateJson);
      expect(after.keyJson, before.keyJson);
      expect(after.passPercent, before.passPercent);
      expect(after.printedAt, before.printedAt);
      expect(await tester.runAsync(() => db.classesOf(id)), [classA]);
      expect((await tester.runAsync(() => db.sheetsFor(id)))!.map((s) => s.id), [sheet]);

      final copyId = tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId;
      expect(copyId, isNot(id));
      expect(copyId ~/ 250, isNot(id ~/ 250)); // each of a marker's block and place against its own kind only
      expect(copyId % 250, isNot(id % 250));
      final copy = await _get(tester, db, copyId);
      expect(copy.name, 'Quiz B (copy)');
      expect(questionCount(templateOf(copy)), 50);
      expect(templateOf(copy).id, copyId);
      expect(copy.keyJson, isNull);
      expect(copy.printedAt, isNull);
      expect(copy.passPercent, 75);
      expect(copy.quizDate, DateTime(2026, 11, 4));
      expect(await tester.runAsync(() => db.classesOf(copyId)), [classA, classB]);
      expect(await tester.runAsync(() => db.sheetsFor(copyId)), isEmpty);
    });

    testWidgets('Make a new copy still saves the retake rule on the original', (tester) async {
      await seed(tester);
      await _tap(tester, '50');
      await openQuizSettings(tester);
      await _tap(tester, 'Latest');
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Save as a new copy');
      expect((await _get(tester, db, id)).retakeRule, 'latest');
    });

    testWidgets('name, pass mark, classes and date save to the same quiz, after the re-score sheet', (tester) async {
      await seed(tester);
      final before = await _get(tester, db, id);
      await tester.enterText(_name(), 'Renamed');
      await _customPass(tester, '75');
      await tapClass(tester, 'B');
      await openQuizSettings(tester);
      await _tap(tester, 'Wed, Nov 4, 2026');
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await settle(tester);
      await _tap(tester, 'Save changes');
      expect(changeTitle('Pass mark 60% → 75%'), findsOneWidget); // a pass mark change re-scores, so the sheet says so
      await _tap(tester, 'Save and re-score');

      expect(find.text('Save as a new copy'), findsNothing);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));
      final q = await _get(tester, db, id);
      expect(q.name, 'Renamed');
      expect(templateOf(q).name, 'Renamed');
      expect(q.passPercent, 75);
      expect(q.quizDate, DateTime(2026, 11, 10));
      expect(q.keyJson, before.keyJson);
      expect(q.printedAt, before.printedAt);
      expect(await tester.runAsync(() => db.classesOf(id)), [classA, classB]);
    });

    testWidgets('warns about re-scoring and the footer says how many', (tester) async {
      await seed(tester);
      expect(find.text('1 sheet is already scanned. Changing the pass mark or the key re-scores it.'), findsOneWidget);
      expect(find.text('Saving re-scores 1 sheet and refreshes its student summary'), findsOneWidget);
    });

    testWidgets('a class with sheets cannot be unticked', (tester) async {
      await seed(tester);
      await tapClass(tester, 'A');
      await tester.tap(find.byKey(const ValueKey('classes-field')));
      await settle(tester);
      expect(find.text('1 sheet scanned'), findsOneWidget); // why it stays
      expect(tester.widget<Checkbox>(find.descendant(of: find.byKey(ValueKey('class-$classA')), matching: find.byType(Checkbox))).value, isTrue);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await _tap(tester, 'Save changes');
      expect(await tester.runAsync(() => db.classesOf(id)), [classA]);
    });
  });

  testWidgets('with no class on the phone, one can be added from here', (tester) async {
    final db = testDb(tester);
    await _pump(tester, db, await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]));
    await tester.tap(find.text('Add a class'));
    await settle(tester);
    expect(find.byType(NewClassScreen), findsOneWidget);
  });

  testWidgets('a class without sheets can be unticked and says Not scanned', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    final cls = await tester.runAsync(() async {
      final c = await db.addClassList('A');
      await db.setQuizClasses(id, [c]);
      return c;
    });
    await _pump(tester, db, id);
    await tapClass(tester, 'A');
    expect(classPicked(tester, cls!), isFalse);
    await _tap(tester, 'Save changes');
    expect(changeTitle('Classes: A → none'), findsOneWidget); // a class change is listed in the sheet
    await _tap(tester, 'Save changes');
    expect(await tester.runAsync(() => db.classesOf(id)), isEmpty);
  });

  for (final (what, sections) in const <(String, List<Map<String, dynamic>>)>[
    ('two sections', [{'type': 'true_false', 'count': 60}, {'type': 'true_false', 'count': 60}]),
    ('one section', [{'type': 'true_false', 'count': 120}]),
  ]) {
    testWidgets('an old quiz past 100 questions, $what, can still change its pass mark', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Old', sections);
      await _pump(tester, db, id);
      expect(find.textContaining('on A4. Pick fewer'), findsNothing); // it is not being changed
      await _tap(tester, '80%');
      await _tap(tester, 'Save changes');
      expect((await _get(tester, db, id)).passPercent, 80);
    });
  }

  testWidgets('Edit key opens the answer key', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await _tap(tester, 'Edit key');
    expect(find.byType(KeyScreen), findsOneWidget);
  });

  testWidgets('a key saved while editing is not lost by Save changes', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await tester.enterText(_name(), 'Renamed');
    await tester.runAsync(() => db.setKey(id, jsonEncode({'template_id': id, ..._key})));
    await settle(tester);
    expect(find.text('2 of 20 set'), findsOneWidget);
    await _tap(tester, 'Save changes');
    final q = await _get(tester, db, id);
    expect(q.name, 'Renamed');
    expect(q.keyJson, isNotNull);
  });

  testWidgets('Cancel saves nothing', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await tester.enterText(_name(), 'Gone');
    await _tap(tester, '80%');
    await _tap(tester, 'Cancel');
    final q = await _get(tester, db, id);
    expect(q.name, 'Quiz');
    expect(q.passPercent, 70);
  });

  testWidgets('a double tap on Save changes leaves once', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await tester.enterText(_name(), 'Renamed');
    await settle(tester);
    await tester.tap(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Quiz page'), findsOneWidget); // not popped past the page it came from
    expect((await _get(tester, db, id)).name, 'Renamed');
  });

  testWidgets('a write that fails says so and stays on the form, and Save works again', (tester) async {
    final db = _FailingDb();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    await tester.enterText(_name(), 'Renamed');
    await settle(tester);
    db.fail = true;
    await _tap(tester, 'Save changes');
    expect(find.text('Could not save. Try again.'), findsOneWidget);
    expect(find.byType(EditQuizScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    db.fail = false;
    await tester.pump(const Duration(seconds: 5)); // the message sits over the footer until it goes
    await settle(tester);
    await _tap(tester, 'Save changes');
    expect(find.text('Quiz page'), findsOneWidget);
    expect((await _get(tester, db, id)).name, 'Renamed');
  });

  group('the Save these changes? sheet', () {
    testWidgets('adding a class to a scanned quiz is listed', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
      late int a, b;
      await tester.runAsync(() async {
        a = await db.addClassList('Grade 8 Malunggay');
        b = await db.addClassList('Grade 8 Narra');
        await db.setQuizClasses(id, [a]);
      });
      await _sheet(tester, db, id, a);
      await _pump(tester, db, id);
      await tapClass(tester, 'Grade 8 Narra');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Classes: Grade 8 Malunggay → Grade 8 Malunggay, Grade 8 Narra'), findsOneWidget);
      expect(find.text('Scanning for a new class can start right away.'), findsOneWidget);
      await _tap(tester, 'Save and re-score');
      expect(await tester.runAsync(() => db.classesOf(id)), [a, b]);
    });

    testWidgets('a copy lists the pass mark too, and says the original keeps its own', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
      final cls = (await tester.runAsync(() => db.addClassList('A')))!;
      await tester.runAsync(() => db.markPrinted(id));
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      await _tap(tester, 'A to E');
      await _tap(tester, '80%');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Choices A to D → A to E'), findsOneWidget);
      expect(changeTitle('Pass mark 70% → 80%'), findsOneWidget);
      expect(find.text('Applies to the new copy; the original keeps 70%.'), findsOneWidget);
    });
  });

  for (final (what, text) in const [('0', '0'), ('101', '101'), ('150', '150'), ('empty', '')]) {
    testWidgets('a Custom pass mark of $what cannot be saved, and nothing else is saved in its place', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
      await _pump(tester, db, id);
      await _customPass(tester, text);
      expect(find.text('Type a number from 1 to 100.'), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      await _tap(tester, '60%'); // a chip clears it
      expect(find.text('Type a number from 1 to 100.'), findsNothing);
      await _tap(tester, 'Save changes');
      expect((await _get(tester, db, id)).passPercent, 60);
    });
  }

  group('Danger zone', () {
    testWidgets('Delete this quiz opens the delete sheet; Keep this quiz stays on the form', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
      await _pump(tester, db, id);
      await _tap(tester, 'Delete this quiz');
      expect(find.byType(DeleteQuizSheet), findsOneWidget);
      await _tap(tester, 'Keep this quiz');
      expect(find.byType(EditQuizScreen), findsOneWidget);
    });

    testWidgets('deleting from the form removes the quiz and returns Home', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}]);
      await tester.runAsync(() async {
        final c = await db.addClassList('A');
        await db.addSheet(quizId: id, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      });
      await _pump(tester, db, id);
      await _tap(tester, 'Delete this quiz');
      await _tap(tester, 'Delete quiz and 1 sheet');
      expect(find.byType(EditQuizScreen), findsNothing);
      expect(find.text('Quiz page'), findsOneWidget); // the first route
      expect(await tester.runAsync(() => db.getQuiz(id)), isNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('Student ID digits', () {
    IconButton button(WidgetTester tester, String tooltip) =>
        tester.widget<IconButton>(find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)).first);

    testWidgets('an unprinted quiz can change them, and keeps its key without asking', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 2}], key: _key);
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      await tester.tap(find.byTooltip('More ID digits'));
      await settle(tester);
      await _tap(tester, 'Save changes');
      expect(find.text('Save these changes?'), findsNothing);
      final q = await _get(tester, db, id);
      expect(studentIdDigits(q), 7);
      expect(templateOf(q).questions.firstWhere((q) => q.id == 'student_id').colLabels, hasLength(7));
      expect(jsonDecode(q.keyJson!)['questions'], _key['questions']);
    });

    testWidgets('a printed quiz\'s digits cannot change', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await tester.runAsync(() => db.markPrinted(id));
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      expect(button(tester, 'More ID digits').onPressed, isNull);
      expect(button(tester, 'Fewer ID digits').onPressed, isNull);
      expect(find.text('Locked: sheets are out there'), findsNWidgets(3)); // the digits, the paper size and the sheets per page
    });

    testWidgets('a scanned quiz\'s digits cannot change', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      final cls = await tester.runAsync(() => db.addClassList('A'));
      await _sheet(tester, db, id, cls!);
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      expect(button(tester, 'More ID digits').onPressed, isNull);
    });

    Future<int> longClass(WidgetTester tester, AppDb db, {String name = 'Grade 8 Rizal'}) async => (await tester.runAsync(() async {
          final c = await db.addClassList(name);
          await db.addStudent(classListId: c, studentId: '100000000001', name: 'Ana');
          return c;
        }))!;

    bool saveOn(WidgetTester tester) => !saveBlocked(tester);

    Future<void> tickRizal(WidgetTester tester) async {
      await tapClass(tester, 'Grade 8 Rizal');
    }

    testWidgets('with no sheet out, ticking a class with longer IDs raises them', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await longClass(tester, db);
      await _pump(tester, db, id);
      expect(find.textContaining('matched to students'), findsNothing); // New quiz's note only
      await tickRizal(tester);
      expect(find.text('ID digits set to 12 to fit Grade 8 Rizal.'), findsOneWidget);
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Save changes'); // the sheet that lists the new class
      expect(studentIdDigits(await _get(tester, db, id)), 12);
    });

    testWidgets('with sheets out they cannot be raised: the line says so and Save is blocked until unticked', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await longClass(tester, db);
      await tester.runAsync(() => db.markPrinted(id));
      await _pump(tester, db, id);
      expect(saveOn(tester), isTrue);
      await tickRizal(tester);
      const line = "IDs in Grade 8 Rizal have 12 digits. The printed sheets hold 6, so this class can't use this quiz. Make a new quiz for it.";
      expect(find.widgetWithText(FieldProblem, line), findsOneWidget); // the footer keeps its summary
      expect(find.textContaining('Use 12 digits'), findsNothing);
      expect(find.textContaining('ID digits set to'), findsNothing);
      await openQuizSettings(tester);
      expect(digitsShown(6), findsOneWidget);
      expect(saveOn(tester), isFalse);
      await _tap(tester, 'Save changes'); // on, but it only reveals
      expect(find.text('Fix 1 thing.'), findsOneWidget);
      expect(await tester.runAsync(() => db.classesOf(id)), isEmpty);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.text(line), findsNothing);
      expect(saveOn(tester), isTrue);
    });

    for (final scanned in [false, true]) {
      testWidgets('with sheets out, a class already on the quiz shows the line and Save stays on (${scanned ? 'scanned' : 'printed'})', (tester) async {
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
        final c = await longClass(tester, db);
        await tester.runAsync(() async {
          await db.setQuizClasses(id, [c]);
          await db.markPrinted(id);
        });
        if (scanned) await _sheet(tester, db, id, c);
        await _pump(tester, db, id);
        const line = "IDs in Grade 8 Rizal have 12 digits. The printed sheets hold 6, so this class can't use this quiz. Make a new quiz for it.";
        expect(find.widgetWithText(FieldProblem, line), findsOneWidget); // under Classes, not in the footer
        expect(saveOn(tester), isTrue);

        // a class picked now still blocks, and the line is about it
        await longClass(tester, db, name: 'Grade 8 Narra');
        await settle(tester);
        await tapClass(tester, 'Grade 8 Narra');
        expect(find.widgetWithText(FieldProblem, line.replaceFirst('Rizal', 'Narra')), findsOneWidget);
        expect(saveOn(tester), isFalse);
        await tapClass(tester, 'Grade 8 Narra');
        expect(saveOn(tester), isTrue);
      });
    }

    testWidgets('a layout change that saves a new copy blocks for a class already on the quiz, until the copy holds its IDs', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      final c = await longClass(tester, db);
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [c]);
        await db.markPrinted(id);
      });
      await _pump(tester, db, id);
      expect(saveOn(tester), isTrue); // the printed layout is kept: a warning only
      await tester.tap(find.text('50').first); // the count's pill; the pass mark has one too
      await settle(tester);
      expect(find.widgetWithText(FieldProblem, 'IDs in Grade 8 Rizal have 12 digits. This sheet holds 6.'), findsOneWidget);
      expect(saveOn(tester), isFalse);
      await _tap(tester, 'Use 12 digits');
      expect(saveOn(tester), isTrue);
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Save as a new copy');
      final all = (await tester.runAsync(db.allQuizzes))!;
      expect(studentIdDigits(all.singleWhere((q) => q.id != id)), 12);
      expect(studentIdDigits(all.singleWhere((q) => q.id == id)), 6);
    });

    testWidgets('a quiz already assigned to a class with longer IDs shows the fix, and raises nothing by itself', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      final c = await longClass(tester, db);
      await tester.runAsync(() => db.setQuizClasses(id, [c]));
      await _pump(tester, db, id);
      expect(find.widgetWithText(FieldProblem, 'IDs in Grade 8 Rizal have 12 digits. This sheet holds 6.'), findsOneWidget);
      expect(saveOn(tester), isFalse);
      await _tap(tester, 'Use 12 digits');
      expect(saveOn(tester), isTrue);
    });
  });

  for (final (brightness, golden) in [(Brightness.light, 'edit_quiz_screen'), (Brightness.dark, 'edit_quiz_screen_dark')]) {
    testWidgets('Edit quiz meets the guidelines and looks right: $golden', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: _key);
      final cls = await tester.runAsync(() async {
        final a = await db.addClassList('Grade 8 Malunggay');
        final b = await db.addClassList('Grade 8 Kamagong');
        await db.setQuizClasses(id, [a, b]);
        await db.setQuizDate(id, DateTime(2026, 11, 4));
        await db.markPrinted(id);
        return a;
      });
      await _sheet(tester, db, id, cls!);
      await pumpScreen(tester, db, EditQuizScreen(quizId: id), height: _tall, brightness: brightness);
      await settlePreview(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(EditQuizScreen), matchesGoldenFile('goldens/$golden.png'));
    });
  }

  group('Paper', () {

    testWidgets('an unprinted quiz changes from 1 to 2 per page and its sheet is re-laid out', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await _pump(tester, db, id);
      await pickPaper(tester, 'per-page', '2');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Sheets per page 1 → 2'), findsOneWidget);
      await _tap(tester, 'Save changes');
      final q = await _get(tester, db, id);
      expect(specOf(q)!['per_page'], 2);
      expect(templateOf(q).perPage, 2);
    });

    testWidgets('an unprinted quiz changes to Letter: said on the save sheet, and its sheet is re-laid out', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await _pump(tester, db, id);
      await pickPaper(tester, 'paper-size', 'Letter');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Paper A4 → Letter'), findsOneWidget);
      await _tap(tester, 'Save changes');
      final q = await _get(tester, db, id);
      expect(specOf(q)!['paper'], 'letter');
      expect(templateOf(q).widthMm, closeTo(215.9, .1));
      expect((await tester.runAsync(db.allQuizzes))!, hasLength(1));
    });

    testWidgets('printed with the page open, after Letter was picked: the save sheet says it is a copy', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await _pump(tester, db, id);
      await pickPaper(tester, 'paper-size', 'Letter');
      await tester.runAsync(() => db.markPrinted(id)); // as a key sheet printed from Edit key does
      await settle(tester);
      await _tap(tester, 'Save changes');
      expect(changeTitle('Paper A4 → Letter'), findsOneWidget);
      expect(find.text('The sheet is laid out again.'), findsNothing);
      expect(find.textContaining('This saves as a new copy.'), findsOneWidget);
    });

    testWidgets('the paper size is locked once printed', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await tester.runAsync(() => db.markPrinted(id));
      await _pump(tester, db, id);
      await pickPaper(tester, 'paper-size', 'Letter');
      await _tap(tester, 'Save changes');
      expect(specOf(await _get(tester, db, id))!['paper'], 'a4');
    });

    testWidgets('per page is locked once printed or scanned', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      final cls = (await tester.runAsync(() => db.addClassList('Kamagong')))!;
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      expect(find.text('Locked: sheets are out there'), findsWidgets);
      final two = find.descendant(of: find.byKey(const ValueKey('per-page')), matching: find.text('2'));
      expect(tester.getSemantics(two).hint, 'Locked: sheets are out there');
      handle.dispose();
      await pickPaper(tester, 'per-page', '2');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Sheets per page 1 → 2'), findsNothing); // locked: 2 was never picked, so no copy to confirm
      expect((await tester.runAsync(() => db.allQuizzes()))!, hasLength(1));
      expect(specOf(await _get(tester, db, id))!.containsKey('per_page'), isFalse);
    });

    testWidgets('a locked 2 per page quiz that stops fitting says so and the save sheet lists per page', (tester) async {
      final db = testDb(tester);
      final id = (await tester.runAsync(() => createQuiz(db, {
            'name': 'Math Quiz 3', 'paper': 'a4', 'student_id_digits': 6, 'per_page': 2,
            'sections': [{...abcd, 'count': 20}],
          })))!;
      final cls = (await tester.runAsync(() => db.addClassList('Kamagong')))!;
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '34');
      await settle(tester);
      expect(find.textContaining("Changed to 1 per page: 34 questions don't fit 2 per page."), findsOneWidget);
      await _tap(tester, 'Save changes');
      expect(changeTitle('Sheets per page 2 → 1'), findsOneWidget);
    });

    testWidgets('changing an existing quiz from 1 to 2 per page with a long note is refused until the note is short', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await tester.runAsync(() => db.renameQuiz(id, 'Math Quiz 3', instructions: 'y' * 100));
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      await pickPaper(tester, 'per-page', '2');
      await openQuizSettings(tester); // the note lives there
      expect(find.text('Shorten it to 60 characters to fit 2 per page.'), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Show your work.');
      await settle(tester);
      expect(saveBlocked(tester), isFalse);
    });
  });

  testWidgets('Edit quiz shows the sheet that will print under More options', (tester) async {
    clearSheetPreviewCache();
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    await _pump(tester, db, id);
    expect(find.byType(SheetPreview), findsOneWidget); // on the form, under the card
    expect(tester.getTopLeft(find.byType(SheetPreview)).dy, greaterThan(tester.getBottomLeft(find.text('Change ›')).dy));
  });

  // Points and the ways to score (spec 2026-12-14): a re-score, never a reprint or a copy.
  group('points and how to score', () {
    testWidgets('Points each on a scanned quiz re-scores it in place', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: _key);
      final cls = (await tester.runAsync(() => db.addClassList('7-A')))!;
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      await tester.tap(find.byTooltip('More points'));
      await settle(tester);
      await _tap(tester, 'Save changes');
      expect(changeTitle('Points each 1 → 1.5'), findsOneWidget);
      expect(find.textContaining('copy'), findsNothing);
      await _tap(tester, 'Save and re-score');
      final quiz = await _get(tester, db, id);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));
      expect((specOf(quiz)!['sections'] as List).single['points'], 1.5);
      expect(maxScoreOf(keyOf(quiz)!), 3);
      expect(quiz.keyJson, isNotNull);
    });

    testWidgets('How to score alone on a scanned select-all quiz re-scores it in place and keeps the key', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{'type': 'multi_select', 'options': 4, 'count': 2}], key: {
        'questions': {'q1': {'answer': ['A']}, 'q2': {'answer': ['B', 'C']}}
      });
      final cls = (await tester.runAsync(() => db.addClassList('7-A')))!;
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      await _tap(tester, 'All or nothing');
      await _tap(tester, 'Count each right answer');
      await _tap(tester, 'Done');
      await _tap(tester, 'Save changes');
      expect(find.textContaining('copy'), findsNothing);
      await _tap(tester, 'Save and re-score');
      final quiz = await _get(tester, db, id);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), hasLength(1));
      expect((specOf(quiz)!['sections'] as List).single['scoring'], 'partial_right');
      expect(quiz.keyJson, isNotNull);
    });

    testWidgets('Select all that apply on a scanned quiz saves a copy; the original stays as printed', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: _key);
      final cls = (await tester.runAsync(() => db.addClassList('7-A')))!;
      await _sheet(tester, db, id, cls);
      await _pump(tester, db, id);
      await _tap(tester, 'Select all that apply');
      await _tap(tester, 'Save changes');
      expect(changeTitle('Choices A to D → Select all, A to D'), findsOneWidget);
      expect(find.textContaining('This saves as a new copy.'), findsWidgets);
      await tester.tap(find.byType(FilledButton).last);
      await settle(tester);
      final all = (await tester.runAsync<List<Quiz>>(db.allQuizzes))!;
      expect(all, hasLength(2));
      Map section(Quiz q) => (specOf(q)!['sections'] as List).single as Map;
      expect(section(all.singleWhere((q) => q.id == id))['type'], 'options');
      expect(section(all.singleWhere((q) => q.id != id))['type'], 'multi_select');
    });

    testWidgets('a choose-one quiz has no How to score', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await _pump(tester, db, id);
      await openQuizSettings(tester);
      expect(find.text('Points each'), findsOneWidget);
      expect(find.text('How to score'), findsNothing);
    });
  });
}
