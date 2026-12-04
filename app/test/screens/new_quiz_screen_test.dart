import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _tall = 1800.0;

Finder _name() => find.byKey(const ValueKey('quiz-name'));
Finder _custom() => find.byKey(const ValueKey('custom-count'));
Finder _primary(String label) => find.widgetWithText(FilledButton, label);

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// The count's Custom pill; the pass mark has a Custom chip too, below it.
Future<void> _tapCountCustom(WidgetTester tester) async {
  await tester.tap(find.text('Custom').first);
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  test('ready-made sheets are the engine\'s, byte for byte', () {
    for (final f in Directory('../engine/sheets').listSync().whereType<File>()) {
      // the half-page photo kit's spec is not a ready-made sheet while 2 per page waits for its paper gate
      if ((jsonDecode(f.readAsStringSync()) as Map)['per_page'] != null) continue;
      final copy = File('assets/sheets/${f.uri.pathSegments.last}');
      expect(copy.readAsStringSync(), f.readAsStringSync(), reason: copy.path);
    }
  });

  test('paper is Letter in the US, Canada, Mexico and the Philippines, A4 elsewhere', () {
    expect(defaultPaper(const Locale('en', 'PH')), 'letter');
    expect(defaultPaper(const Locale('en', 'US')), 'letter');
    expect(defaultPaper(const Locale('en', 'GB')), 'a4');
    expect(defaultPaper(const Locale('fil')), 'a4');
  });

  testWidgets('create a 35-question A to E quiz for Malunggay at 70%', (tester) async {
    final db = testDb(tester);
    final printed = <String>[];
    final malunggay = await tester.runAsync(() async {
      await db.setPref('paper', 'a4');
      await db.addClassList('Kamagong');
      final id = await db.addClassList('Malunggay');
      await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
      await db.addStudent(classListId: id, studentId: '004218', name: 'Ben Cruz');
      return id;
    });
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall, overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async {
        printed.add(name);
        return true;
      }),
    ]);
    await tester.enterText(_name(), 'Math Quiz 4');
    await _tap(tester, 'More options');
    await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), '  You have 30 minutes. ');
    await _tapCountCustom(tester);
    await tester.enterText(_custom(), '35');
    await settle(tester);
    await _tap(tester, 'A to E');
    await _tap(tester, 'Classes');
    await _tap(tester, 'Malunggay');
    await _tap(tester, 'Answer key');
    await _tap(tester, 'Set it later');
    expect(find.text('25 of 35 right to pass'), findsOneWidget);
    expect(find.text('2 students'), findsOneWidget);
    expect(find.text('35 questions · 1 class · 2 students · prints 1 sheet on A4'), findsOneWidget);
    await _tap(tester, 'Create and print');

    expect(find.byType(QuizScreen), findsOneWidget);
    expect(printed, ['Math Quiz 4']);
    final q = (await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!;
    final t = templateOf(q);
    expect(q.name, 'Math Quiz 4');
    expect(specOf(q)!['instructions'], 'You have 30 minutes.');
    expect(questionCount(t), 35);
    expect(t.question('q1').colLabels, hasLength(5));
    expect(t.question('student_id').colLabels, hasLength(6));
    expect(q.passPercent, 70);
    expect(q.printedAt, isNotNull);
    expect(await tester.runAsync(() => db.allQuizzes().then((l) => db.classesOf(l.single.id))), [malunggay]);
  });

  for (final (paper, label) in const [('a4', 'A4'), ('letter', 'Letter')]) {
    testWidgets('on $label, 100 questions A to C fit', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', paper));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Long');
      await _tap(tester, 'A to C');
      await _tap(tester, '100');
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
      expect(find.text('100 questions · no class yet · prints 1 sheet on $label'), findsOneWidget);
    });
  }

  for (final (paper, label, choices, limit) in const [
    ('a4', 'A4', 'A to D', 88),
    ('a4', 'A4', 'A to E', 66),
    ('letter', 'Letter', 'A to D', 80),
    ('letter', 'Letter', 'A to E', 80),
  ]) {
    testWidgets('$choices on $label stops at $limit questions and says so', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', paper));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Long');
      await _tap(tester, 'A to C');
      await _tap(tester, '100');
      await _tap(tester, choices);
      final message = find.text('$choices fits up to $limit questions on $label.');
      expect(message, findsNWidgets(2)); // by the count and in the footer
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Save draft')).onPressed, isNull);

      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '${limit + 1}');
      await settle(tester);
      expect(message, findsNWidgets(2));
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);

      await tester.enterText(_custom(), '$limit');
      await settle(tester);
      expect(message, findsNothing);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Save draft')).onPressed, isNotNull);
    });
  }

  group('question-count presets that cannot fit', () {
    Future<void> open(WidgetTester tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Long');
      await settle(tester);
    }

    Matcher pill({required bool enabled, required bool checked}) =>
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: enabled, hasCheckedState: true, isChecked: checked, hasTapAction: enabled);

    testWidgets('100 is disabled on A to D and enabled on A to C', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(tester.getSemantics(find.text('100')), pill(enabled: false, checked: false));
      expect(tester.widget<Text>(find.text('100')).style?.color, tester.element(find.text('100')).palette.faint);

      await _tap(tester, '100');
      expect(find.text('20 questions · no class yet · prints 1 sheet on A4'), findsOneWidget);

      await _tap(tester, 'A to C');
      expect(tester.getSemantics(find.text('100')), pill(enabled: true, checked: false));
      await _tap(tester, '100');
      expect(find.text('100 questions · no class yet · prints 1 sheet on A4'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('going from A to C to A to D with 100 selected keeps it, shows the limit and disables Create', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await _tap(tester, 'A to C');
      await _tap(tester, '100');
      await _tap(tester, 'A to D');

      expect(find.text('A to D fits up to 88 questions on A4.'), findsNWidgets(2));
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      expect(tester.getSemantics(find.text('100')), pill(enabled: false, checked: true));

      await _tap(tester, '50');
      expect(find.text('A to D fits up to 88 questions on A4.'), findsNothing);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
      handle.dispose();
    });

    testWidgets('a preset that fits stays tappable', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(tester.getSemantics(find.text('50')), pill(enabled: true, checked: false));
      await _tap(tester, '50');
      expect(find.text('50 questions · no class yet · prints 1 sheet on A4'), findsOneWidget);
      expect(tester.getSemantics(find.text('50')), pill(enabled: true, checked: true));
      handle.dispose();
    });
  });

  for (final (bad, message) in const [
    ('0', 'Type any number from 1 to 88.'),
    ('', 'Type any number from 1 to 88.'),
    ('101', 'A to D fits up to 88 questions on A4.'),
  ]) {
    testWidgets('custom count "$bad" disables Create and Save draft', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Quiz');
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), bad);
      await settle(tester);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Save draft')).onPressed, isNull);
      expect(find.text(message), findsNWidgets(2));

      await tester.enterText(_custom(), '88');
      await settle(tester);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
    });
  }

  testWidgets('even where more would fit, a quiz stops at 100 questions', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'a4'));
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'T / F');
    await _tapCountCustom(tester);
    expect(find.text('Type any number that fits. The answer sheet prints with exactly that many rows.'), findsOneWidget);
    await tester.enterText(_custom(), '101');
    await settle(tester);
    expect(find.text('True / False fits up to 100 questions on A4.'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
    await tester.enterText(_custom(), '100');
    await settle(tester);
    expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
  });

  testWidgets('an empty name disables Create', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
    await tester.enterText(_name(), '   ');
    await settle(tester);
    expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
  });

  testWidgets('Save draft makes an unprinted quiz and goes back', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
      child: const Text('Home'),
    )), height: _tall);
    await _tap(tester, 'Home');
    await tester.enterText(_name(), 'Draft');
    await settle(tester);
    await _tap(tester, 'Save draft');
    expect(find.text('Home'), findsOneWidget);
    final q = (await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!;
    expect(q.name, 'Draft');
    expect(q.printedAt, isNull);
    expect(q.passPercent, 70);
  });

  testWidgets('with no class ticked the quiz is still made', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'letter'));
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'No class');
    await settle(tester);
    expect(find.text('20 questions · no class yet · prints 1 sheet on Letter'), findsOneWidget);
    await _tap(tester, 'Answer key');
    await _tap(tester, 'Set it later');
    await _tap(tester, 'Create and print');
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(await tester.runAsync(() => db.allQuizzes().then((l) => db.classesOf(l.single.id))), isEmpty);
  });

  testWidgets('Type it in now opens the answer key to type in, over the quiz', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _tap(tester, 'Create and print');
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).start, KeyStart.typeIn);
    expect(find.text('Scan the answer sheet'), findsNothing); // straight to the letters
    expect(find.byKey(const ValueKey('key-q1')), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(QuizScreen), findsOneWidget);
  });

  testWidgets('Scan a key sheet opens the key scan', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _tap(tester, 'Answer key');
    await _tap(tester, 'Scan a key sheet');
    await _tap(tester, 'Create and print');
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen, skipOffstage: false)).start, KeyStart.scan);
    expect(find.text('Fill in one sheet with the right answers and scan it, or type the answers in.'), findsNothing);
  });

  testWidgets('a failed print says so and the quiz is still made', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall, overrides: [
      printPdfProvider.overrideWithValue((pdf, name) async => throw Exception('no printer')),
    ]);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _tap(tester, 'Answer key');
    await _tap(tester, 'Set it later');
    await _tap(tester, 'Create and print');
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.text('Could not print. Try again.'), findsOneWidget);
  });

  testWidgets('the pass mark is set by a chip, or typed as Custom from 1 to 100', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    expect(find.text('14 of 20 right to pass'), findsOneWidget);
    expect(find.byTooltip('Raise the pass mark'), findsNothing); // no stepper
    await _tap(tester, '50%');
    expect(find.text('10 of 20 right to pass'), findsOneWidget);
    await _tap(tester, 'Custom'); // the pass mark's: the last one
    final field = find.byKey(const ValueKey('custom-pass'));
    expect(find.textContaining('Any number from 1 to 100'), findsOneWidget);
    for (final (typed, right) in const [('75', 15), ('1', 1), ('100', 20)]) {
      await tester.enterText(field, typed);
      await settle(tester);
      expect(find.textContaining('$right of 20 right to pass'), findsOneWidget);
    }
    await tester.enterText(field, '0'); // not a pass mark: the last good one stays
    await settle(tester);
    expect(find.textContaining('20 of 20 right to pass'), findsOneWidget);
    await _tap(tester, '80%');
    expect(find.text('16 of 20 right to pass'), findsOneWidget);
  });

  for (final text in const ['0', '101', '150', '']) {
    testWidgets('a Custom pass mark of "$text" disables Create and Save draft and says why', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Quiz');
      await _tap(tester, 'Custom'); // the pass mark's
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), text);
      await settle(tester);
      expect(find.text('Type any number from 1 to 100.'), findsOneWidget);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Save draft')).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), '75');
      await settle(tester);
      expect(find.text('Type any number from 1 to 100.'), findsNothing);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
    });
  }

  testWidgets('three classes show first, See all shows the rest', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      for (final c in ['A', 'B', 'C', 'D']) {
        await db.addClassList('Grade $c');
      }
    });
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await _tap(tester, 'Classes');
    expect(find.text('Grade D'), findsNothing);
    await _tap(tester, 'Show all 4 classes');
    expect(find.text('Grade D'), findsOneWidget);
    await _tap(tester, 'Add another class');
    expect(find.byType(ClassListsScreen), findsOneWidget);
  });

  testWidgets('Mix question types comes back as Edit sections and makes one sheet', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Mixed');
    await settle(tester);
    await _tap(tester, 'Mix question types');
    expect(find.byType(SectionsEditorScreen), findsOneWidget);
    await _tap(tester, 'Add a section');
    await _tap(tester, 'Use these sections');

    expect(find.text('Number of questions'), findsNothing);
    expect(find.text('Choices per question'), findsNothing);
    expect(find.text('Edit sections'), findsOneWidget);
    expect(find.text('20 A to D + 10 A to D'), findsOneWidget);
    await _tap(tester, 'Answer key');
    await _tap(tester, 'Set it later');
    await _tap(tester, 'Create and print');
    expect(questionCount(templateOf((await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!)), 30);
  });

  testWidgets('the paper size chosen in Settings is the one new quizzes use', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'a4')); // the test phone's region would say Letter
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _tap(tester, 'Save draft');
    expect(specOf((await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!)!['paper'], 'a4');
  });

  testWidgets('the quiz takes a template id of its own', (tester) async {
    final db = testDb(tester);
    final old = await seedQuiz(tester, db, 'Old', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _tap(tester, 'Save draft');
    final made = (await tester.runAsync(db.allQuizzes))!.singleWhere((q) => q.id != old);
    expect(templateOf(made).id, made.id);
    // its marker pairs are its own: no live quiz shares a high or a low value with it
    expect(made.id ~/ 250, isNot(old ~/ 250));
    expect(made.id % 250, isNot(old % 250));
  });

  testWidgets('the date defaults to today and a picked date is saved', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 4, 15, 30)), height: _tall);
    await _tap(tester, 'More options');
    expect(find.text('Wed, Nov 4, 2026'), findsOneWidget);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'Wed, Nov 4, 2026');
    await tester.tap(find.text('10'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Tue, Nov 10, 2026'), findsOneWidget);
    await _tap(tester, 'Save draft');
    expect((await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!.quizDate, DateTime(2026, 11, 10));
  });

  testWidgets('closing makes nothing', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
      child: const Text('Home'),
    )), height: _tall);
    await _tap(tester, 'Home');
    await tester.enterText(_name(), 'Gone');
    await tester.tap(find.byTooltip('Close and discard'));
    await settle(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), isEmpty);
  });

  group('Student ID digits', () {
    Future<void> step(WidgetTester tester, String tooltip, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(find.byTooltip(tooltip));
        await settle(tester);
      }
    }

    IconButton button(WidgetTester tester, String tooltip) =>
        tester.widget<IconButton>(find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)).first);

    testWidgets('start at 6 and stop at 4 and 12', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      expect(find.text('Student ID digits'), findsNothing); // inside More options
      expect(find.text('No date · 6 ID digits'), findsNothing);
      await _tap(tester, 'More options');
      expect(find.text('Student ID digits'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      await step(tester, 'Fewer ID digits', 2);
      expect(find.text('4'), findsOneWidget);
      expect(button(tester, 'Fewer ID digits').onPressed, isNull);
      await step(tester, 'More ID digits', 8);
      expect(find.text('12'), findsOneWidget);
      expect(button(tester, 'More ID digits').onPressed, isNull);
    });

    testWidgets('a 12-digit quiz lays out with 12 ID columns and its limit message updates', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Long IDs');
      await _tap(tester, 'More options');
      await step(tester, 'More ID digits', 6);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '89');
      await settle(tester);
      // The limit comes from laying out with these digits. The ID block only grows sideways, so it is still A4's 88.
      expect(find.text('A to D fits up to 88 questions on A4.'), findsWidgets);
      await tester.enterText(_custom(), '88');
      await settle(tester);
      await tester.tap(find.text('Save draft'));
      await settle(tester);
      final quiz = (await tester.runAsync(db.allQuizzes))!.single;
      expect(studentIdDigits(quiz), 12);
      final id = templateOf(quiz).questions.firstWhere((q) => q.id == 'student_id');
      expect(id.colLabels, hasLength(12));
      expect(questionCount(templateOf(quiz)), 88);
    });
  });

  group('ID digits follow the class', () {
    /// Classes by name, each with the given student IDs. Returns their ids.
    Future<List<int>> classes(WidgetTester tester, AppDb db, Map<String, List<String>> lists) async => (await tester.runAsync(() async {
          await db.setPref('paper', 'a4');
          return [
            for (final MapEntry(key: name, value: ids) in lists.entries)
              await () async {
                final c = await db.addClassList(name);
                for (final (i, id) in ids.indexed) {
                  await db.addStudent(classListId: c, studentId: id, name: '$name $i');
                }
                return c;
              }(),
          ];
        }))!;

    Future<void> open(WidgetTester tester, AppDb db,
        {double height = _tall, Brightness brightness = Brightness.light, Future<Uint8List> Function(Uint8List) raster = fakeSheetRaster}) async {
      await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 18)), height: height, brightness: brightness, raster: raster);
      await tester.enterText(_name(), 'Math Quiz 4');
      await settle(tester);
    }

    Future<void> lower(WidgetTester tester, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(find.byTooltip('Fewer ID digits'));
        await settle(tester);
      }
    }

    bool enabled(WidgetTester tester) {
      final primary = tester.widget<FilledButton>(_primary('Create and print')).onPressed != null;
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Save draft')).onPressed != null, primary);
      return primary;
    }

    const rizal = 'IDs in Grade 8 Rizal have 12 digits. This sheet holds 6.';
    const raised = 'ID digits set to 12 to fit Grade 8 Rizal.';
    const twelve = '100000000001';

    testWidgets('ticking a class raises them with a note, unticking leaves them, going lower blocks until fixed', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['4217', twelve]}); // mixed lengths: the longest
      await open(tester, db);
      expect(find.text('No date · 6 ID digits'), findsNothing); // today is prefilled
      expect(find.textContaining('· 6 ID digits'), findsOneWidget);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      expect(find.text(raised), findsOneWidget);
      expect(find.textContaining('· 12 ID digits'), findsOneWidget);
      expect(enabled(tester), isTrue);

      await _tap(tester, 'Grade 8 Rizal'); // unticked
      expect(find.text(raised), findsNothing); // gone on the next change
      expect(find.textContaining('· 12 ID digits'), findsOneWidget);

      await _tap(tester, 'Grade 8 Rizal');
      expect(find.text(raised), findsNothing); // nothing was raised
      await _tap(tester, 'More options');
      await lower(tester, 6);
      expect(find.text(rizal), findsNWidgets(2)); // under Classes and in the footer
      expect(find.widgetWithText(FormError, rizal), findsNWidgets(2));
      expect(enabled(tester), isFalse);
      // the keyboard's Done saves nothing either
      await tester.enterText(_name(), 'Math Quiz 5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), isEmpty);

      await _tap(tester, 'Use 12 digits');
      expect(find.text(rizal), findsNothing);
      expect(find.text('12'), findsOneWidget);
      expect(enabled(tester), isTrue);
      await _tap(tester, 'Save draft');
      expect(studentIdDigits((await tester.runAsync(db.allQuizzes))!.single), 12);
    });

    testWidgets('unticking a class never raises them, even after lowering', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': [twelve]});
      await open(tester, db);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      await _tap(tester, 'More options');
      await lower(tester, 6);
      await _tap(tester, 'Grade 8 Rizal'); // unticked
      expect(find.text('6'), findsOneWidget);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    testWidgets('with one class over a sheet\'s most and another merely long, only the first is named', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Narra': ['10000001'], 'Grade 8 Rizal': ['10000000000001']});
      await open(tester, db);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Narra');
      await _tap(tester, 'Grade 8 Rizal');
      await _tap(tester, 'More options');
      await lower(tester, 6);
      expect(find.text('IDs in Grade 8 Rizal have 14 digits. An answer sheet holds at most 12. Shorten them in the class list.'), findsNWidgets(2));
      expect(find.textContaining('Use '), findsNothing);
    });

    testWidgets('a duplicate of a quiz raises them for its classes', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': [twelve]})).single;
      final from = (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 10}]});
        await db.setQuizClasses(id, [c]);
        return (await db.getQuiz(id))!;
      }))!;
      await pumpScreen(tester, db, NewQuizScreen(from: from), height: _tall);
      expect(find.text(raised), findsOneWidget);
    });

    testWidgets('with no class lists the Classes box\'s Add a class opens New class too', (tester) async {
      final db = testDb(tester);
      await open(tester, db);
      await _tap(tester, 'Classes');
      await tester.tap(find.text('Add a class').first); // the box's row, above the note
      await settle(tester);
      expect(find.byType(NewClassScreen), findsOneWidget);
    });

    testWidgets('the note goes when the digits change', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['10000001']});
      await open(tester, db);
      await _tap(tester, 'More options');
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      expect(find.text('ID digits set to 8 to fit Grade 8 Rizal.'), findsOneWidget);
      await tester.tap(find.byTooltip('More ID digits'));
      await settle(tester);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    testWidgets('every class that is too long is named', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Malunggay': ['004217'], 'Grade 8 Narra': ['10000001'], 'Grade 8 Rizal': [twelve]});
      await open(tester, db);
      await _tap(tester, 'Classes');
      for (final c in ['Grade 8 Malunggay', 'Grade 8 Narra', 'Grade 8 Rizal']) {
        await _tap(tester, c);
      }
      await _tap(tester, 'More options');
      await lower(tester, 6);
      expect(find.text('IDs in Grade 8 Narra and Grade 8 Rizal have up to 12 digits. This sheet holds 6.'), findsNWidgets(2));
      await lower(tester, 1);
      expect(find.text('IDs in Grade 8 Malunggay, Grade 8 Narra and Grade 8 Rizal have up to 12 digits. This sheet holds 5.'), findsNWidgets(2));
    });

    testWidgets('a removed student\'s long ID is ignored', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': ['004217']})).single;
      await tester.runAsync(() async => db.removeStudent(await db.addStudent(classListId: c, studentId: twelve, name: 'Left')));
      await open(tester, db);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      expect(find.textContaining('ID digits set to'), findsNothing);
      expect(find.textContaining('· 6 ID digits'), findsOneWidget);
    });

    testWidgets('IDs longer than a sheet holds: raised to 12, a line with no button, blocked until unticked', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['10000000000001']});
      await open(tester, db);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      expect(find.text('IDs in Grade 8 Rizal have 14 digits. An answer sheet holds at most 12. Shorten them in the class list.'), findsNWidgets(2));
      expect(find.textContaining('ID digits set to'), findsNothing);
      expect(find.textContaining('Use '), findsNothing);
      expect(find.textContaining('· 12 ID digits'), findsOneWidget);
      expect(enabled(tester), isFalse);
      await _tap(tester, 'Grade 8 Rizal');
      expect(enabled(tester), isTrue);
    });

    testWidgets('a class ticked from the start (New quiz from a class) raises them too', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': [twelve]})).single;
      await pumpScreen(tester, db, NewQuizScreen(initialClassId: c), height: _tall);
      expect(find.text(raised), findsOneWidget);
      expect(find.textContaining('· 12 ID digits'), findsOneWidget);
    });

    testWidgets('a retake quiz keeps the original\'s digits', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': ['004217']})).single;
      final from = (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 9, 'sections': [{...abcd, 'count': 10}]});
        await db.setQuizClasses(id, [c]);
        return (await db.getQuiz(id))!;
      }))!;
      await pumpScreen(tester, db, NewQuizScreen(from: from, retake: true), height: _tall);
      expect(find.textContaining('· 9 ID digits'), findsOneWidget);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    const noClass = "Sheets can't be matched to students until you add a class.";
    const noTick = "Sheets can't be matched to students until you tick a class.";

    testWidgets('with no class lists a note offers to add one, and Create and print stays on', (tester) async {
      final db = testDb(tester);
      await open(tester, db);
      expect(find.text(noClass), findsOneWidget);
      expect(find.text(noTick), findsNothing);
      expect(enabled(tester), isTrue);
      await expectGuidelines(tester);
      await _tap(tester, 'Add a class');
      expect(find.byType(NewClassScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(noClass), findsOneWidget);
    });

    testWidgets('with classes and none ticked the note asks for a tick', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['004217']});
      await open(tester, db);
      expect(find.text(noTick), findsOneWidget);
      expect(find.text('Add a class'), findsNothing);
      expect(enabled(tester), isTrue);
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Rizal');
      expect(find.text(noTick), findsNothing);
    });

    for (final dark in [false, true]) {
      final suffix = dark ? '_dark' : '';
      testWidgets('the raise note and the problem line look right$suffix', (tester) async {
        final db = testDb(tester);
        await classes(tester, db, {'Grade 8 Malunggay': ['004217'], 'Grade 8 Rizal': [twelve]});
        // flutter test has no PDF engine: each state shows a pdftoppm picture of the sheet the app builds for it
        var ids = 12;
        clearSheetPreviewCache();
        await open(tester, db,
            brightness: dark ? Brightness.dark : Brightness.light,
            raster: (_) async => File('test/screens/assets/sheet_page_ids_$ids.png').readAsBytes());
        await _tap(tester, 'Classes');
        await _tap(tester, 'Grade 8 Malunggay');
        await _tap(tester, 'Grade 8 Rizal');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 400)); // the preview's pause after a change
        await settlePreview(tester);
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_id_raised$suffix.png'));
        ids = 6;
        await _tap(tester, 'Classes');
        await _tap(tester, 'More options');
        await lower(tester, 6);
        await tester.pump(const Duration(milliseconds: 400)); // the preview's pause after a change
        await settlePreview(tester);
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_id_problem$suffix.png'));
      });

      testWidgets('the no-class note looks right$suffix', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('paper', 'a4'));
        await open(tester, db, height: 844, brightness: dark ? Brightness.dark : Brightness.light);
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_no_class$suffix.png'));
      });
    }
  });

  for (final (brightness, golden) in [(Brightness.light, 'new_quiz_screen'), (Brightness.dark, 'new_quiz_screen_dark')]) {
    testWidgets('New quiz meets the guidelines and looks right: $golden', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        await db.setPref('paper', 'a4');
        final id = await db.addClassList('Grade 8 Malunggay');
        await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
        await db.addClassList('Grade 8 Kamagong');
      });
      await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 11)), height: _tall, brightness: brightness);
      await tester.enterText(_name(), 'Math Quiz 4');
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Malunggay');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await _tap(tester, 'Classes'); // closed: the board's New quiz shows the chosen class
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/$golden.png'));
    });

    testWidgets('New quiz with every box open looks right: ${golden}_open', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        await db.setPref('paper', 'a4');
        final id = await db.addClassList('Grade 8 Malunggay');
        await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
        await db.addClassList('Grade 8 Kamagong');
      });
      await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 11)), height: 2000, brightness: brightness);
      await tester.enterText(_name(), 'Math Quiz 4');
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '35');
      await _tap(tester, 'Custom'); // the pass mark's
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), '75');
      await _tap(tester, 'Classes');
      await _tap(tester, 'Grade 8 Malunggay');
      await _tap(tester, 'Answer key');
      await _tap(tester, 'More options');
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/${golden}_open.png'));
    });
  }

  testWidgets('the quiz name stops at 120 characters, so the sheet never gets a name it cannot fit', (tester) async {
    await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'x' * 150);
    expect(tester.widget<TextField>(_name()).controller!.text.length, 120);
  });

  group('Sheets per A4 page', () {
    setUp(() => multiUpOverride = true);
    tearDown(() => multiUpOverride = null);

    Future<void> open(WidgetTester tester, {String paper = 'a4'}) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', paper));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Half quiz');
      await _tap(tester, 'More options');
    }

    Future<Map<String, dynamic>> saved(WidgetTester tester) async {
      final db = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(dbProvider);
      await _tap(tester, 'Save draft');
      return specOf((await tester.runAsync(() => db.allQuizzes()))!.single)!;
    }

    for (final (brightness, golden) in [(Brightness.light, 'new_quiz_per_page'), (Brightness.dark, 'new_quiz_per_page_dark')]) {
      testWidgets('More options with Sheets per A4 page meets the guidelines and looks right: $golden', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('paper', 'a4'));
        await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 9)), height: 2000, brightness: brightness);
        await tester.enterText(_name(), 'Math Quiz 4');
        await _tap(tester, 'More options');
        await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Choose the best answer. Show your solutions.');
        await _tap(tester, 'cut in half');
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/$golden.png'));
      });
    }

    testWidgets('per page shows 1 and 2, not 4', (tester) async {
      await open(tester);
      expect(find.text('Sheets per A4 page'), findsOneWidget);
      expect(find.text('full page'), findsOneWidget);
      expect(find.text('cut in half'), findsOneWidget);
      expect(find.text('cut in 4'), findsNothing);
    });

    testWidgets('the footer says 2 per A4 page when cut in half', (tester) async {
      await open(tester);
      expect(find.textContaining('prints 1 sheet on A4'), findsOneWidget);
      await _tap(tester, 'cut in half');
      expect(find.textContaining('prints 2 per A4 page'), findsOneWidget);
    });

    testWidgets('with multiUpSheets false, New quiz shows no per page control', (tester) async {
      multiUpOverride = null;
      expect(multiUpSheets, isFalse);
      await open(tester);
      expect(find.text('Sheets per A4 page'), findsNothing);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('default is 1, and a spec with per page 1 has no per_page key', (tester) async {
      await open(tester);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('picking 2 then back to 1 leaves no per_page key; 2 makes a format 2 sheet', (tester) async {
      await open(tester);
      await _tap(tester, 'cut in half');
      await _tap(tester, 'full page');
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('2 per page is saved and laid out as format 2', (tester) async {
      await open(tester);
      await _tap(tester, 'cut in half');
      final db = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(dbProvider);
      final spec = await saved(tester);
      expect(spec['per_page'], 2);
      expect(templateOf((await tester.runAsync(() => db.allQuizzes()))!.single).perPage, 2);
    });

    testWidgets('2 is disabled with the reason when 34 A to D questions are chosen', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '34');
      await settle(tester);
      expect(find.textContaining('1 per page fits up to 88, 2 up to 30'), findsOneWidget);
      expect(find.textContaining('This quiz has 34, so 2 per page is off.'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^2 per page, cut in half\. .*34')), findsOneWidget);
      await tester.tap(find.text('cut in half'));
      await settle(tester);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
      handle.dispose();
    });

    testWidgets('choosing 2, then raising questions past its limit moves to 1 and says so', (tester) async {
      await open(tester);
      await _tap(tester, 'cut in half');
      expect(find.textContaining('Changed to'), findsNothing);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '34');
      await settle(tester);
      expect(find.textContaining("Changed to 1 per page: 34 questions don't fit 2 per page."), findsOneWidget);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('choosing 2, then raising digits to 12 with A to E past 10 questions moves to 1 and says so', (tester) async {
      await open(tester);
      await _tap(tester, 'A to E');
      await _tap(tester, 'cut in half'); // open() leaves More options open, with the stepper in it
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.byTooltip('More ID digits'));
        await settle(tester);
      }
      expect(find.textContaining('Changed to 1 per page: 12 ID digits'), findsOneWidget);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('on Letter paper 2 is disabled with "Only on A4 paper"', (tester) async {
      await open(tester, paper: 'letter');
      expect(find.text('Sheets per A4 page'), findsOneWidget);
      expect(find.textContaining('Only on A4 paper'), findsOneWidget);
      await tester.tap(find.text('cut in half'));
      await settle(tester);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('the note counter stops at the half-page limit, and a longer note blocks Create until 1 per page', (tester) async {
      await open(tester);
      final note = find.byKey(const ValueKey('quiz-instructions'));
      await tester.enterText(note, 'x' * 100);
      await settle(tester);
      expect(find.text('100 / 160'), findsOneWidget);
      await _tap(tester, 'cut in half');
      expect(find.text('100 / 60'), findsOneWidget);
      expect(find.textContaining("note is too long for 2 per page"), findsOneWidget);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      await _tap(tester, 'full page');
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
    });

    testWidgets('typing is held to 60 characters on 2 per page', (tester) async {
      await open(tester);
      await _tap(tester, 'cut in half');
      final note = find.byKey(const ValueKey('quiz-instructions'));
      await tester.enterText(note, 'x' * 100);
      expect(tester.widget<TextField>(note).controller!.text.length, 60);
    });

    testWidgets('a short note the half page cannot print (wide glyphs) is refused with a plain message', (tester) async {
      await open(tester);
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.byTooltip('More ID digits')); // 12 digits leave the panel its narrowest
        await settle(tester);
      }
      await _tap(tester, 'cut in half');
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), '‰' * 40);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester);
      expect(find.textContaining("note doesn't fit on a half page"), findsOneWidget);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Show your work.');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester);
      expect(find.textContaining("doesn't fit"), findsNothing);
      expect(tester.widget<FilledButton>(_primary('Create and print')).onPressed, isNotNull);
    });
  });

  group('sheet preview', () {
    setUp(clearSheetPreviewCache);

    /// Waits for the real PDF to be made (asset I/O), then for the debounce.
    Future<void> rendered(WidgetTester tester) async {
      await tester.pump(); // builds the frame that starts the debounce
      await tester.pump(const Duration(milliseconds: 350));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
    }

    for (final on in [true, false]) {
      testWidgets('New quiz shows the sheet ${on ? 'under Sheets per A4 page' : 'under More options'} and it follows the form', (tester) async {
        multiUpOverride = on;
        addTearDown(() => multiUpOverride = null);
        final asked = <int>[];
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('paper', 'a4'));
        await pumpScreen(tester, db, const NewQuizScreen(), height: 2200, raster: (pdf) async {
          asked.add(pdf.length);
          return fakeSheetRaster(pdf);
        });
        if (on) await _tap(tester, 'More options');
        await rendered(tester);
        expect(find.byType(SheetPreview), findsOneWidget);
        expect(asked, hasLength(1));
        if (on) {
          final preview = tester.getTopLeft(find.byType(SheetPreview)).dy;
          expect(preview, greaterThan(tester.getBottomLeft(find.text('Sheets per A4 page')).dy));
          await _tap(tester, 'cut in half');
          await rendered(tester);
          expect(asked, hasLength(2));
        }
        await tester.enterText(_name(), 'Math Quiz 4');
        await rendered(tester);
        expect(asked, hasLength(on ? 3 : 2));
      });
    }

    testWidgets('the sheet previewed is the sheet printed: same id, date, class and note', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        await db.setPref('paper', 'a4');
        await db.addClassList('Kamagong');
      });
      final shown = <Uint8List>[], printed = <Uint8List>[];
      await pumpScreen(tester, db, const NewQuizScreen(), height: 2200, raster: (pdf) async {
        shown.add(pdf);
        return fakeSheetRaster(pdf);
      }, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(pdf);
          return true;
        }),
      ]);
      await tester.enterText(_name(), 'Math Quiz 4');
      await _tap(tester, 'Classes');
      await _tap(tester, 'Kamagong');
      await _tap(tester, 'More options');
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Bring a pencil.');
      await rendered(tester);
      await _tap(tester, 'Answer key');
      await _tap(tester, 'Set it later');
      await rendered(tester);
      final last = shown.last;
      await _tap(tester, 'Create and print');
      expect(withoutId(last), withoutId(printed.single));
    });

    testWidgets('when the sheet cannot be shown the quiz can still be saved and printed', (tester) async {
      final db = testDb(tester);
      final printed = <String>[];
      await pumpScreen(tester, db, const NewQuizScreen(), height: 2200, raster: (pdf) async => throw Exception('no renderer'), overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
      ]);
      await tester.enterText(_name(), 'Quiz');
      await rendered(tester);
      expect(find.text("Can't show the preview"), findsOneWidget);
      await _tap(tester, 'Answer key');
      await _tap(tester, 'Set it later');
      await _tap(tester, 'Create and print');
      expect(find.byType(QuizScreen), findsOneWidget);
      expect(printed, ['Quiz']);
    });
  });
}
