import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/class_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// A 20-question quiz with a key, and [classes] (name -> the IDs of its students); the names in [on] take it,
/// and each class in [scanned] has one sheet on it.
Future<(int, Map<String, int>)> _seed(WidgetTester tester, AppDb db,
    {Map<String, List<String>> classes = const {'Narra': ['000001'], 'Rizal': ['000000000012']},
    List<String> on = const [],
    List<String> scanned = const [],
    bool printed = false,
    bool key = true}) async {
  final quiz = await seedQuiz(tester, db, 'Math Quiz 4', [{...abcd, 'count': 20}], key: !key ? null : {
    'questions': {for (var q = 1; q <= 20; q++) 'q$q': {'answer': 'A'}}
  });
  final ids = (await tester.runAsync(() async {
    final ids = <String, int>{};
    for (final MapEntry(key: name, value: students) in classes.entries) {
      final list = ids[name] = await db.addClassList(name);
      for (final (i, id) in students.indexed) {
        await db.addStudent(classListId: list, studentId: id, name: '$name Student$i');
      }
    }
    await db.setQuizClasses(quiz, [for (final n in on) ids[n]!]);
    for (final n in scanned) {
      await db.addSheet(quizId: quiz, classListId: ids[n]!, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    }
    if (printed) await db.markPrinted(quiz);
    return ids;
  }))!;
  return (quiz, ids);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> _open(WidgetTester tester) => _tap(tester, find.widgetWithText(TextButton, 'Add'));

Finder _row(String name) => find.byKey(ValueKey('pick-$name'));
Future<void> _tick(WidgetTester tester, String name) => _tap(tester, find.descendant(of: find.byType(ClassPickerSheet), matching: find.text(name)));
bool _ticked(WidgetTester tester, String name) =>
    tester.widget<Checkbox>(find.descendant(of: _row(name), matching: find.byType(Checkbox))).value!;
bool _saveOn(WidgetTester tester) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed != null;

Future<List<int>> _classesOf(WidgetTester tester, AppDb db, int quiz) async => (await tester.runAsync(() => db.classesOf(quiz)))!;
Future<int> _digits(WidgetTester tester, AppDb db, int quiz) async =>
    (await tester.runAsync(() async => specOf((await db.getQuiz(quiz))!)!['student_id_digits'] as int))!;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('Add opens the class sheet, not Edit quiz; Save writes the ticks', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, classes: {'Narra': ['000001', '000002'], 'Rizal': []});
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    expect(find.byType(EditQuizScreen), findsNothing);
    final sheet = find.byType(ClassPickerSheet);
    expect(sheet, findsOneWidget);
    for (final text in ['Classes', 'Tick the classes taking this quiz.', '2 students', '0 students', 'New class', 'Cancel']) {
      expect(find.descendant(of: sheet, matching: find.text(text)), findsOneWidget, reason: text);
    }
    expect(_saveOn(tester), isFalse); // nothing changed
    await _tick(tester, 'Narra');
    expect(_saveOn(tester), isTrue);
    await _tick(tester, 'Narra');
    expect(_saveOn(tester), isFalse); // back to what the quiz has
    await _tick(tester, 'Narra');
    await _tap(tester, find.text('Save'));
    expect(sheet, findsNothing);
    expect(await _classesOf(tester, db, quiz), [ids['Narra']]);
  });

  testWidgets('a class with sheets stays ticked and says why', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db, on: ['Narra'], scanned: ['Narra']);
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    expect(find.text('Has sheets, so it stays'), findsOneWidget);
    expect(_ticked(tester, 'Narra'), isTrue);
    expect(tester.widget<Checkbox>(find.descendant(of: _row('Narra'), matching: find.byType(Checkbox))).onChanged, isNull);
    await _tick(tester, 'Narra');
    expect(_ticked(tester, 'Narra'), isTrue);
    expect(_saveOn(tester), isFalse);
  });

  testWidgets('with sheets out, a class with long IDs shows the locked line and Save is off', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db, on: ['Narra'], scanned: ['Narra']);
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    await _tick(tester, 'Rizal');
    expect(find.text("IDs in Rizal have 12 digits. The printed sheets hold 6, so this class can't use this quiz. Make a new quiz for it."), findsOneWidget);
    expect(find.textContaining('Use 12'), findsNothing);
    expect(_saveOn(tester), isFalse);
    await _tick(tester, 'Rizal');
    expect(find.textContaining('IDs in Rizal'), findsNothing);
  });

  testWidgets('with no sheet out, ticking raises the digits, says so, and Save writes both and keeps the key', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, on: ['Narra']);
    final key = (await tester.runAsync(() async => (await db.getQuiz(quiz))!.keyJson))!;
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    await _tick(tester, 'Rizal');
    const note = 'ID digits go up to 12 to fit Rizal.';
    expect(find.text(note), findsOneWidget);
    expect(await _digits(tester, db, quiz), 6); // nothing written yet
    await _tap(tester, find.text('Save'));
    expect(await _digits(tester, db, quiz), 12);
    expect(await _classesOf(tester, db, quiz), unorderedEquals([ids['Narra'], ids['Rizal']]));
    final after = (await tester.runAsync(() async => (await db.getQuiz(quiz))!.keyJson))!;
    expect(jsonDecode(after), jsonDecode(key));
  });

  testWidgets('IDs longer than a sheet holds block', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db, classes: {'Rizal': ['00000000000014']});
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    await _tick(tester, 'Rizal');
    expect(find.text('IDs in Rizal have 14 digits. An answer sheet holds at most 12. Shorten them in the class list.'), findsOneWidget);
    expect(_saveOn(tester), isFalse);
  });

  testWidgets('a printed quiz keeps its sheet when classes are saved', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, printed: true);
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    await _tick(tester, 'Narra');
    await _tap(tester, find.text('Save'));
    expect(await _classesOf(tester, db, quiz), [ids['Narra']]);
    expect(await _digits(tester, db, quiz), 6);
  });

  testWidgets('New class comes back ticked, with the ID rule run on it', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await _seed(tester, db, classes: {});
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await _open(tester);
    await _tap(tester, find.text('New class'));
    expect(find.byType(NewClassScreen), findsOneWidget);
    // as an import does: the class, then its students, all while New class is on top
    await tester.runAsync(() async {
      final list = await db.addClassList('Sampaguita');
      await db.addStudent(classListId: list, studentId: '00000012', name: 'Ana Reyes');
    });
    await settle(tester);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);
    expect(_ticked(tester, 'Sampaguita'), isTrue);
    expect(find.text('ID digits go up to 8 to fit Sampaguita.'), findsOneWidget);
    expect(_saveOn(tester), isTrue);
  });

  testWidgets('a class row with no sheets opens Scan for that class, and scanning stays on it', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, classes: {'Malunggay': ['000001'], 'Narra': ['000002']}, on: ['Malunggay', 'Narra'], scanned: ['Malunggay']);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900, overrides: scanOverrides([]));
    expect(find.text('No sheets yet. Tap to scan.'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);
    expect(find.bySemanticsLabel('Narra, not started. Scan this class'), findsOneWidget);
    await tester.tap(find.text('No sheets yet. Tap to scan.'));
    await settle(tester);
    final scan = tester.widget<ScanScreen>(find.byType(ScanScreen));
    expect((scan.quizId, scan.classListId), (quiz, ids['Narra']));
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);
    expect(find.bySemanticsLabel('Class to scan: Narra. Change class'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('with no key, a class row asks first: Set answer key, Scan anyway, or neither', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, classes: {'Narra': ['000002']}, on: ['Narra'], key: false);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900, overrides: scanOverrides([]));
    expect(find.text('No sheets yet. Tap to scan.'), findsNothing);
    expect(find.bySemanticsLabel('Narra, not started. Set the answer key first'), findsOneWidget);
    final row = find.text('No sheets yet. Set the answer key first.');

    await _tap(tester, row);
    expect(find.text('No answer key yet'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5)); // beside the question: nothing opens
    await settle(tester);
    expect(find.text('No answer key yet'), findsNothing);
    expect(find.byType(QuizScreen), findsOneWidget);

    await _tap(tester, row);
    await _tap(tester, find.text('Set answer key'));
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).quizId, quiz);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);

    await _tap(tester, row);
    await _tap(tester, find.text('Scan anyway'));
    final scan = tester.widget<ScanScreen>(find.byType(ScanScreen));
    expect((scan.quizId, scan.classListId), (quiz, ids['Narra']));
    handle.dispose();
  });

  testWidgets('a class row with no students opens the class', (tester) async {
    final db = testDb(tester);
    final (quiz, ids) = await _seed(tester, db, classes: {'Kamagong': []}, on: ['Kamagong']);
    await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 900);
    await tester.tap(find.text('No students yet. Tap to add them.'));
    await settle(tester);
    expect(tester.widget<ClassListScreen>(find.byType(ClassListScreen)).classListId, ids['Kamagong']);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('the Answer key tile says Key set or, in red, No key yet', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    final none = tester.widget<Text>(find.text('No key yet'));
    expect(none.style!.color, tester.element(find.text('No key yet')).palette.red);
    await tester.runAsync(() => db.setKey(id, jsonEncode({'template_id': id, 'questions': {'q1': {'answer': 'A'}}})));
    await settle(tester);
    expect(find.text('Key set'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    final suffix = brightness == Brightness.dark ? '_dark' : '';
    for (final locked in [false, true]) {
      final golden = 'class_picker_${locked ? 'locked' : 'sheet'}$suffix';
      testWidgets('golden: $golden', (tester) async {
        final db = testDb(tester);
        final (quiz, _) = await _seed(tester, db,
            classes: {
              'Grade 8 Malunggay': ['000001', '000002'],
              'Grade 8 Narra': ['000003', '000004', '000005'],
              'Grade 8 Rizal': ['000000000012'],
              'Grade 8 Kamagong': [],
            },
            on: ['Grade 8 Malunggay'],
            scanned: ['Grade 8 Malunggay']);
        await pumpScreen(tester, db, QuizScreen(quizId: quiz), height: 800, brightness: brightness);
        await _open(tester);
        await _tick(tester, 'Grade 8 Narra');
        if (locked) await _tick(tester, 'Grade 8 Rizal');
        await expectGuidelines(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$golden.png'));
      });
    }
  }
}
