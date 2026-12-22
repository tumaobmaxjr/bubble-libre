import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _tall = 1800.0;

/// The Student ID digits stepper's number, in Quiz settings.

Finder _name() => find.byKey(const ValueKey('quiz-name'));
Finder _custom() => find.byKey(const ValueKey('custom-count'));

/// Taps [text]; with Quiz settings open, closes it first when [text] is on the form under it.
Future<void> _tap(WidgetTester tester, String text) async {
  final sheet = find.text('Quiz settings').evaluate().isNotEmpty;
  if (sheet && find.descendant(of: find.byType(BottomSheet), matching: find.text(text)).evaluate().isEmpty) await _closeSettings(tester);
  await tester.tap(find.text(text).last);
  await settle(tester);
}

Future<void> _closeSettings(WidgetTester tester) async {
  if (find.text('Quiz settings').evaluate().isEmpty) return;
  await tester.tap(find.text('Done').last);
  await settle(tester);
}

/// Makes the quiz without a key screen (Save draft is gone: Set it later, then Create quiz; a print that fails
/// in tests still keeps the quiz).
Future<void> _saveQuiz(WidgetTester tester) async {
  await openQuizSettings(tester);
  await _tap(tester, 'Set it later');
  await _closeSettings(tester);
  await tester.pump();
  await _tap(tester, 'Create quiz');
}

/// The count's Custom pill, on the form; the pass mark has a Custom chip too, in Quiz settings.
Future<void> _tapCountCustom(WidgetTester tester) async {
  await _closeSettings(tester);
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
    await openQuizSettings(tester);
    await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), '  You have 30 minutes. ');
    await _tapCountCustom(tester);
    await tester.enterText(_custom(), '35');
    await settle(tester);
    await _tap(tester, 'A to E');
    await openQuizSettings(tester);
    await tapClass(tester, 'Malunggay');
    await openQuizSettings(tester);
    await _tap(tester, 'Set it later');
    expect(find.text('25 of 35 to pass'), findsOneWidget);
    await tapFooter(tester, 'Create quiz');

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
      expect(saveBlocked(tester), isFalse);
    });
  }

  for (final (paper, label, choices, limit) in const [
    ('a4', 'A4', 'A to E', 78),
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
      expect(message, findsOneWidget); // under the count; the footer keeps its summary
      expect(saveBlocked(tester), isTrue);

      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '${limit + 1}');
      await settle(tester);
      expect(message, findsOneWidget);
      expect(saveBlocked(tester), isTrue);

      await tester.enterText(_custom(), '$limit');
      await settle(tester);
      expect(message, findsNothing);
      expect(saveBlocked(tester), isFalse);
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

    // a greyed one can still be tapped, to say why
    Matcher pill({required bool enabled, required bool checked}) =>
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: enabled, hasCheckedState: true, isChecked: checked, hasTapAction: true);

    testWidgets('100 is disabled on A to E and enabled on A to C and A to D', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(tester.getSemantics(find.text('100')), pill(enabled: true, checked: false)); // A to D fits 100 beside the ID
      await _tap(tester, 'A to E');
      expect(tester.getSemantics(find.text('100')), pill(enabled: false, checked: false));
      expect(tester.widget<Text>(find.text('100')).style?.color, tester.element(find.text('100')).palette.faint);

      await _tap(tester, '100');
      expect(tester.getSemantics(find.text('20')), pill(enabled: true, checked: true)); // the tap on a greyed 100 changed nothing

      await _tap(tester, 'A to C');
      expect(tester.getSemantics(find.text('100')), pill(enabled: true, checked: false));
      await _tap(tester, '100');
      handle.dispose();
    });

    testWidgets('going from A to C to A to E with 100 selected keeps it, shows the limit and blocks Create', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await _tap(tester, 'A to C');
      await _tap(tester, '100');
      await _tap(tester, 'A to E');

      expect(find.text('A to E fits up to 78 questions on A4.'), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      expect(tester.getSemantics(find.text('100')), pill(enabled: false, checked: true));

      await _tap(tester, '50');
      expect(find.text('A to E fits up to 78 questions on A4.'), findsNothing);
      expect(saveBlocked(tester), isFalse);
      handle.dispose();
    });

    testWidgets('a preset that fits stays tappable', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(tester.getSemantics(find.text('50')), pill(enabled: true, checked: false));
      await _tap(tester, '50');
      expect(tester.getSemantics(find.text('50')), pill(enabled: true, checked: true));
      handle.dispose();
    });
  });

  for (final (bad, message) in const [
    ('0', 'Type any number from 1 to 100.'),
    ('', 'Type any number from 1 to 100.'),
    ('101', 'A to D fits up to 100 questions on A4.'),
  ]) {
    testWidgets('custom count "$bad" blocks Create and Save draft', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Quiz');
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), bad);
      await settle(tester);
      expect(saveBlocked(tester), isTrue);
      expect(find.text(message), findsOneWidget);

      await tester.enterText(_custom(), '88');
      await settle(tester);
      expect(saveBlocked(tester), isFalse);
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
    expect(find.text('True / False fits up to 100 questions on A4.'), findsOneWidget);
    expect(saveBlocked(tester), isTrue);
    await tester.enterText(_custom(), '100');
    await settle(tester);
    expect(saveBlocked(tester), isFalse);
  });

  testWidgets('an empty name blocks Create', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    expect(saveBlocked(tester), isTrue);
    await tester.enterText(_name(), '   ');
    await settle(tester);
    expect(saveBlocked(tester), isTrue);
  });

  testWidgets('with no class ticked the quiz is still made', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'letter'));
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'No class');
    await settle(tester);
    await openQuizSettings(tester);
    await _tap(tester, 'Set it later');
    await tapFooter(tester, 'Create quiz');
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(await tester.runAsync(() => db.allQuizzes().then((l) => db.classesOf(l.single.id))), isEmpty);
  });

  testWidgets('Type it in now opens the answer key to type in, over the quiz', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await tapFooter(tester, 'Create quiz');
    expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).start, KeyStart.typeIn);
    expect(find.text('Scan key sheet'), findsNothing); // straight to the letters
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
    await openQuizSettings(tester);
    await _tap(tester, 'Scan a key sheet');
    await tapFooter(tester, 'Create quiz');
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
    await openQuizSettings(tester);
    await _tap(tester, 'Set it later');
    await tapFooter(tester, 'Create quiz');
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(find.text('Could not print. Try again.'), findsOneWidget);
  });

  testWidgets('the pass mark is set by a chip, or typed as Custom from 1 to 100', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await openQuizSettings(tester); // the pass mark lives in Quiz settings
    expect(find.text('14 of 20 to pass'), findsOneWidget);
    expect(find.byTooltip('Raise the pass mark'), findsNothing); // no stepper
    await _tap(tester, '50%');
    expect(find.text('10 of 20 to pass'), findsOneWidget);
    await _tap(tester, 'Custom'); // the pass mark's: the last one
    final field = find.byKey(const ValueKey('custom-pass'));
    expect(find.textContaining('Any number from 1 to 100'), findsOneWidget);
    for (final (typed, right) in const [('75', 15), ('1', 1), ('100', 20)]) {
      await tester.enterText(field, typed);
      await settle(tester);
      expect(find.textContaining('$right of 20 to pass'), findsOneWidget);
    }
    await tester.enterText(field, '0'); // not a pass mark: the last good one stays, but no count is shown for it
    await settle(tester);
    expect(find.textContaining('to pass'), findsNothing);
    await _tap(tester, '80%');
    expect(find.text('16 of 20 to pass'), findsOneWidget);
  });

  for (final text in const ['0', '101', '150', '']) {
    testWidgets('a Custom pass mark of "$text" blocks Create and Save draft and says why', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Quiz');
      await openQuizSettings(tester);
      await _tap(tester, 'Custom'); // the pass mark's
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), text);
      await settle(tester);
      expect(find.text('Type a number from 1 to 100.'), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), '75');
      await settle(tester);
      expect(find.text('Type a number from 1 to 100.'), findsNothing);
      expect(saveBlocked(tester), isFalse);
    });
  }

  testWidgets('many classes are in one list that scrolls, Grade 7 before Grade 10; the field says who is picked', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      for (var g = 30; g > 0; g--) {
        await db.addClassList('Grade $g');
      }
    });
    await pumpScreen(tester, db, const NewQuizScreen(), height: 640);
    expect(find.text('Choose classes'), findsOneWidget);
    expect(find.text('Grade 7'), findsNothing); // only on the list
    await tester.tap(find.byKey(const ValueKey('classes-field')));
    await settle(tester);
    expect(tester.getTopLeft(find.text('Grade 7')).dy, lessThan(tester.getTopLeft(find.text('Grade 10')).dy));
    await tester.tap(find.text('Grade 7'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Grade 30'), 200, scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.text('Grade 30'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade 30'));
    await settle(tester);
    await tester.tap(find.text('Done').last);
    await settle(tester);
    expect(find.text('Grade 7 and Grade 30'), findsOneWidget);
    await tapClass(tester, 'Grade 1');
    expect(find.text('3 classes'), findsOneWidget);
  });

  testWidgets('a class made from the list is picked on the way back', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      for (final c in ['A', 'B', 'C', 'D', 'E', 'F', 'G']) {
        await db.addClassList('Grade $c');
      }
    });
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.tap(find.byKey(const ValueKey('classes-field')));
    await settle(tester);
    await tester.ensureVisible(find.text('New class'));
    await tester.pump();
    await tester.tap(find.text('New class'));
    await settle(tester);
    expect(find.byType(NewClassScreen), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('class-name')), 'Grade Z');
    await settle(tester);
    await tester.tap(find.text('Create class'));
    await settle(tester);
    expect(find.byType(NewQuizScreen), findsOneWidget);
    final made = (await tester.runAsync(db.allClassLists))!.singleWhere((c) => c.name == 'Grade Z').id;
    expect(classPicked(tester, made), isTrue);
    expect(classPicked(tester, 1), isFalse);
  });

  testWidgets('the paper size chosen in Settings is the one new quizzes use', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() => db.setPref('paper', 'a4')); // the test phone's region would say Letter
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _saveQuiz(tester);
    expect(specOf((await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!)!['paper'], 'a4');
  });

  testWidgets('the quiz takes a template id of its own', (tester) async {
    final db = testDb(tester);
    final old = await seedQuiz(tester, db, 'Old', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'Quiz');
    await settle(tester);
    await _saveQuiz(tester);
    final made = (await tester.runAsync(db.allQuizzes))!.singleWhere((q) => q.id != old);
    expect(templateOf(made).id, made.id);
    // its marker pairs are its own: no live quiz shares a high or a low value with it
    expect(made.id ~/ 250, isNot(old ~/ 250));
    expect(made.id % 250, isNot(old % 250));
  });

  testWidgets('the date defaults to today and a picked date is saved', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 4, 15, 30)), height: _tall);
    await openQuizSettings(tester);
    expect(find.text('Wed, Nov 4, 2026'), findsOneWidget);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, 'Wed, Nov 4, 2026');
    await tester.tap(find.text('10'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Tue, Nov 10, 2026'), findsOneWidget);
    await _saveQuiz(tester);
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
    await _tap(tester, 'Leave');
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
      await openQuizSettings(tester);
      expect(find.text('Student ID digits'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      await step(tester, 'Fewer ID digits', 2);
      expect(digitsShown(4), findsOneWidget);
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
      await openQuizSettings(tester);
      await step(tester, 'More ID digits', 6);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '101');
      await settle(tester);
      // The limit comes from laying out with these digits: 12 digits still reach 100 beside the ID block on A4.
      expect(find.text('A to D fits up to 100 questions on A4.'), findsWidgets);
      await tester.enterText(_custom(), '88');
      await settle(tester);
      await _saveQuiz(tester);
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
      await openQuizSettings(tester);
      await tester.enterText(_name(), 'Math Quiz 4');
      await settle(tester);
      await openQuizSettings(tester); // classes, their notes and the digits live there
    }

    Future<void> lower(WidgetTester tester, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(find.byTooltip('Fewer ID digits'));
        await settle(tester);
      }
    }

    bool enabled(WidgetTester tester) => !saveBlocked(tester);

    const rizal = 'IDs in Grade 8 Rizal have 12 digits. This sheet holds 6.';
    const raised = 'ID digits set to 12 to fit Grade 8 Rizal.';
    const twelve = '100000000001';

    testWidgets('ticking a class raises them with a note, unticking leaves them, going lower blocks until fixed', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['4217', twelve]}); // mixed lengths: the longest
      await open(tester, db);
      expect(find.text('No date · 6 ID digits'), findsNothing); // today is prefilled
      await openQuizSettings(tester);
      expect(digitsShown(6), findsOneWidget);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.text(raised), findsOneWidget);
      await openQuizSettings(tester);
      expect(digitsShown(12), findsOneWidget);
      expect(enabled(tester), isTrue);

      await tapClass(tester, 'Grade 8 Rizal'); // unticked
      expect(find.text(raised), findsNothing); // gone on the next change
      await openQuizSettings(tester);
      expect(digitsShown(12), findsOneWidget);

      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.text(raised), findsNothing); // nothing was raised
      await openQuizSettings(tester);
      await lower(tester, 6);
      expect(find.text(rizal), findsOneWidget); // under Classes only: the footer keeps its summary
      expect(find.widgetWithText(FieldProblem, rizal), findsOneWidget);
      await closeQuizSettings(tester);
      expect(find.widgetWithText(FieldProblem, rizal), findsOneWidget); // and on the form, with the fix
      expect(find.text('Use 12 digits'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.textContaining('Fix '), findsNothing);
      expect(enabled(tester), isFalse);
      // the keyboard's Done saves nothing either
      await tester.enterText(_name(), 'Math Quiz 5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(await tester.runAsync<List<Quiz>>(db.allQuizzes), isEmpty);

      await _tap(tester, 'Use 12 digits');
      expect(find.text(rizal), findsNothing);
      await openQuizSettings(tester);
      await openQuizSettings(tester);
      expect(digitsShown(12), findsOneWidget);
      expect(enabled(tester), isTrue);
      await _saveQuiz(tester);
      expect(studentIdDigits((await tester.runAsync(db.allQuizzes))!.single), 12);
    });

    testWidgets('unticking a class never raises them, even after lowering', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': [twelve]});
      await open(tester, db);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
      await openQuizSettings(tester);
      await lower(tester, 6);
      await tapClass(tester, 'Grade 8 Rizal'); // unticked
      await openQuizSettings(tester);
      expect(digitsShown(6), findsOneWidget);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    testWidgets('with one class over a sheet\'s most and another merely long, only the first is named', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Narra': ['10000001'], 'Grade 8 Rizal': ['10000000000001']});
      await open(tester, db);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Narra');
      await tapClass(tester, 'Grade 8 Rizal');
      await openQuizSettings(tester);
      await lower(tester, 6);
      expect(find.text('IDs in Grade 8 Rizal have 14 digits. An answer sheet holds at most 12. Shorten them in the class list.'), findsOneWidget);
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
      await openQuizSettings(tester);
      expect(find.text(raised), findsOneWidget);
    });

    testWidgets('with no class lists the Classes box\'s Add a class opens New class too', (tester) async {
      final db = testDb(tester);
      await open(tester, db);
      await _tap(tester, 'Add a class'); // in the note on the form
      await settle(tester);
      expect(find.byType(NewClassScreen), findsOneWidget);
    });

    testWidgets('students added to a picked class while the form is open raise them too', (tester) async {
      final db = testDb(tester);
      await open(tester, db);
      await _tap(tester, 'Add a class');
      await tester.enterText(find.byKey(const ValueKey('class-name')), 'Grade 8 Rizal');
      await settle(tester);
      await tester.tap(find.text('Type names')); // the class is saved first, its students after
      await settle(tester);
      final c = (await tester.runAsync(db.allClassLists))!.single.id;
      await tester.runAsync(() => db.addStudent(classListId: c, studentId: twelve, name: 'Ana Reyes'));
      await settle(tester);
      for (var i = 0; i < 4 && find.byType(NewQuizScreen).evaluate().isEmpty; i++) {
        await tester.binding.handlePopRoute();
        await settle(tester);
      }
      expect(classPicked(tester, c), isTrue);
      expect(find.text(raised), findsOneWidget);
      expect(enabled(tester), isTrue);
    });

    testWidgets('a class made elsewhere while the form is open is not picked', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['004217']});
      await open(tester, db);
      final c = (await tester.runAsync(() => db.addClassList('Grade 8 Narra')))!;
      await settle(tester);
      expect(classPicked(tester, c), isFalse);
    });

    testWidgets('the note goes when the digits change', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['10000001']});
      await open(tester, db);
      await openQuizSettings(tester);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.text('ID digits set to 8 to fit Grade 8 Rizal.'), findsOneWidget);
      await openQuizSettings(tester);
      await tester.tap(find.byTooltip('More ID digits'));
      await settle(tester);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    testWidgets('every class that is too long is named', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Malunggay': ['004217'], 'Grade 8 Narra': ['10000001'], 'Grade 8 Rizal': [twelve]});
      await open(tester, db);
      await openQuizSettings(tester);
      for (final c in ['Grade 8 Malunggay', 'Grade 8 Narra', 'Grade 8 Rizal']) {
        await tapClass(tester, c);
      }
      await openQuizSettings(tester);
      await lower(tester, 6);
      expect(find.text('IDs in Grade 8 Narra and Grade 8 Rizal have up to 12 digits. This sheet holds 6.'), findsOneWidget);
      await lower(tester, 1);
      expect(find.text('IDs in Grade 8 Malunggay, Grade 8 Narra and Grade 8 Rizal have up to 12 digits. This sheet holds 5.'), findsOneWidget);
    });

    testWidgets('a removed student\'s long ID is ignored', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': ['004217']})).single;
      await tester.runAsync(() async => db.removeStudent(await db.addStudent(classListId: c, studentId: twelve, name: 'Left')));
      await open(tester, db);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.textContaining('ID digits set to'), findsNothing);
      await openQuizSettings(tester);
      expect(digitsShown(6), findsOneWidget);
    });

    testWidgets('IDs longer than a sheet holds: raised to 12, a line with no button, blocked until unticked', (tester) async {
      final db = testDb(tester);
      await classes(tester, db, {'Grade 8 Rizal': ['10000000000001']});
      await open(tester, db);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(find.text('IDs in Grade 8 Rizal have 14 digits. An answer sheet holds at most 12. Shorten them in the class list.'), findsOneWidget);
      expect(find.textContaining('ID digits set to'), findsNothing);
      expect(find.textContaining('Use '), findsNothing);
      await openQuizSettings(tester);
      expect(digitsShown(12), findsOneWidget);
      expect(enabled(tester), isFalse);
      await tapClass(tester, 'Grade 8 Rizal');
      expect(enabled(tester), isTrue);
    });

    testWidgets('a class ticked from the start (New quiz from a class) raises them too', (tester) async {
      final db = testDb(tester);
      final c = (await classes(tester, db, {'Grade 8 Rizal': [twelve]})).single;
      await pumpScreen(tester, db, NewQuizScreen(initialClassId: c), height: _tall);
      await openQuizSettings(tester);
      expect(find.text(raised), findsOneWidget);
      await openQuizSettings(tester);
      expect(digitsShown(12), findsOneWidget);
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
      await openQuizSettings(tester);
      await openQuizSettings(tester);
      expect(digitsShown(9), findsOneWidget);
      expect(find.textContaining('ID digits set to'), findsNothing);
    });

    const noClass = "Sheets can't be matched to students until you add a class.";
    const noTick = "Sheets can't be matched to students until you pick a class.";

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
      expect(find.text('Choose classes'), findsOneWidget);
      expect(enabled(tester), isTrue);
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Rizal');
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
        await openQuizSettings(tester);
        await tapClass(tester, 'Grade 8 Malunggay');
        await tapClass(tester, 'Grade 8 Rizal');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 400)); // the preview's pause after a change
        await settlePreview(tester);
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_id_raised$suffix.png'));
        ids = 6;
        await openQuizSettings(tester);
        await openQuizSettings(tester);
        await lower(tester, 6);
        await closeQuizSettings(tester);
        await tester.pump(const Duration(milliseconds: 400)); // the preview's pause after a change
        await settlePreview(tester);
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_id_problem$suffix.png'));
      });

      testWidgets('the no-class note looks right$suffix', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('paper', 'a4'));
        await open(tester, db, height: 844, brightness: dark ? Brightness.dark : Brightness.light);
        await closeQuizSettings(tester);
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
      await openQuizSettings(tester);
      await tester.enterText(_name(), 'Math Quiz 4');
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Malunggay');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await closeQuizSettings(tester);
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
      await openQuizSettings(tester);
      await tester.enterText(_name(), 'Math Quiz 4');
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '35');
      await openQuizSettings(tester);
      await _tap(tester, 'Custom'); // the pass mark's
      await tester.enterText(find.byKey(const ValueKey('custom-pass')), '75');
      await openQuizSettings(tester);
      await tapClass(tester, 'Grade 8 Malunggay');
      await openQuizSettings(tester);
      await openQuizSettings(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/${golden}_open.png'));
    });
  }

  testWidgets('the quiz name stops at 120 characters, so the sheet never gets a name it cannot fit', (tester) async {
    await pumpScreen(tester, testDb(tester), const NewQuizScreen(), height: _tall);
    await tester.enterText(_name(), 'x' * 150);
    expect(tester.widget<TextField>(_name()).controller!.text.length, 120);
  });

  group('Paper', () {
    Future<void> open(WidgetTester tester, {String paper = 'a4'}) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', paper));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'Half quiz');
      await openQuizSettings(tester);
    }

    Future<Map<String, dynamic>> saved(WidgetTester tester) async {
      final db = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(dbProvider);
      await _saveQuiz(tester);
      return specOf((await tester.runAsync(() => db.allQuizzes()))!.single)!;
    }

    for (final (brightness, golden) in [(Brightness.light, 'new_quiz_per_page'), (Brightness.dark, 'new_quiz_per_page_dark')]) {
      testWidgets('2 per page meets the guidelines and looks right: $golden', (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('paper', 'a4'));
        await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 9)), height: 2000, brightness: brightness);
        await tester.enterText(_name(), 'Math Quiz 4');
        await openQuizSettings(tester);
        await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Choose the best answer. Show your solutions.');
        await pickPaper(tester, 'per-page', '2');
        await expectGuidelines(tester);
        await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/$golden.png'));
      });
    }

    testWidgets('per page shows 1 and 2, not 4, and says 2 saves paper and trees', (tester) async {
      await open(tester);
      await closeQuizSettings(tester);
      final row = find.byKey(const ValueKey('per-page'));
      expect([for (final t in tester.widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))) t.data], ['1', '2']);
      expect(find.text('2 is cut in half. Saves paper and trees.'), findsOneWidget);
    });

    testWidgets('one tap changes the size; 2 per page goes back to 1 on Letter, and it says so', (tester) async {
      await open(tester);
      await pickPaper(tester, 'per-page', '2');
      await pickPaper(tester, 'paper-size', 'Letter');
      expect(find.text('Changed to 1 per page: 2 per page is only on A4.'), findsOneWidget);
      final spec = await saved(tester);
      expect((spec['paper'], spec.containsKey('per_page')), ('letter', false));
    });

    testWidgets('the size picked is where the next new quiz starts; Settings keeps its own', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      await tester.enterText(_name(), 'First');
      await pickPaper(tester, 'paper-size', 'Letter');
      await _saveQuiz(tester);
      await tester.pumpWidget(const SizedBox()); // drops the pushed pages, for a fresh New quiz
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      expect(tester.widget<PillChoice<String>>(find.byKey(const ValueKey('paper-size'))).current, 'letter');
      expect(await tester.runAsync(() => db.getPref('paper')), 'a4');
    });

    testWidgets('sets and sheets per page are read out in words', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await closeQuizSettings(tester);
      for (final said in ['1 set', '2 sets', '1 per page, full page', '2 per page, cut in half, saves paper and trees']) {
        expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
      }
      handle.dispose();
    });

    testWidgets('settings remembered before paper was: New quiz starts on the paper in Settings', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async {
        await db.setPref('paper', 'letter');
        await db.setPref('last_quiz_settings',
            jsonEncode({'classIds': [], 'passPercent': 80, 'keyMethod': 'later', 'digits': 6, 'perPage': 1, 'points': null}));
      });
      await pumpScreen(tester, db, const NewQuizScreen(), height: _tall);
      expect(find.text('Pass 80% · Key: set it later'), findsOneWidget);
      expect(tester.widget<PillChoice<String>>(find.byKey(const ValueKey('paper-size'))).current, 'letter');
    });

    testWidgets('a duplicate keeps the paper of its quiz', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Stats', [{...abcd, 'count': 5}]); // on A4
      await tester.runAsync(() => db.setPref('paper', 'letter'));
      final from = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, NewQuizScreen(from: from), height: _tall);
      expect(tester.widget<PillChoice<String>>(find.byKey(const ValueKey('paper-size'))).current, 'a4');
    });

    testWidgets('at 2x text the rows stack without overflow and still meet the guidelines', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      await closeQuizSettings(tester);
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
    });

    testWidgets('default is 1, and a spec with per page 1 has no per_page key', (tester) async {
      await open(tester);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('picking 2 then back to 1 leaves no per_page key; 2 makes a format 2 sheet', (tester) async {
      await open(tester);
      await pickPaper(tester, 'per-page', '2');
      await pickPaper(tester, 'per-page', '1');
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('2 per page is saved and laid out as format 2', (tester) async {
      await open(tester);
      await pickPaper(tester, 'per-page', '2');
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
      const why = '2 per page fits up to 30 questions.';
      expect(find.text(why), findsOneWidget);
      expect(tester.getSemantics(find.descendant(of: find.byKey(const ValueKey('per-page')), matching: find.text('2'))).hint, why);
      await pickPaper(tester, 'per-page', '2');
      expect((await saved(tester)).containsKey('per_page'), isFalse);
      handle.dispose();
    });

    testWidgets('choosing 2, then raising questions past its limit moves to 1 and says so', (tester) async {
      await open(tester);
      await pickPaper(tester, 'per-page', '2');
      expect(find.textContaining('Changed to'), findsNothing);
      await _tapCountCustom(tester);
      await tester.enterText(_custom(), '34');
      await settle(tester);
      expect(find.textContaining("Changed to 1 per page: 34 questions don't fit 2 per page."), findsOneWidget);
      await tester.enterText(_custom(), '20'); // 2 can be picked again, so the line goes
      await settle(tester);
      expect(find.textContaining('Changed to'), findsNothing);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('choosing 2, then raising digits to 12 with A to E past 10 questions moves to 1 and says so', (tester) async {
      await open(tester);
      await _tap(tester, 'A to E');
      await pickPaper(tester, 'per-page', '2');
      await openQuizSettings(tester);
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.byTooltip('More ID digits'));
        await settle(tester);
      }
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.textContaining('Changed to 1 per page: 12 ID digits')), findsOneWidget);
      await closeQuizSettings(tester);
      expect(find.textContaining('Changed to 1 per page: 12 ID digits'), findsOneWidget);
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('on Letter paper 2 is disabled and says why', (tester) async {
      await open(tester, paper: 'letter');
      await closeQuizSettings(tester);
      expect(find.text('2 per page is only on A4.'), findsOneWidget);
      await pickPaper(tester, 'per-page', '2');
      expect((await saved(tester)).containsKey('per_page'), isFalse);
    });

    testWidgets('the note counter stops at the half-page limit, and a longer note blocks Create until 1 per page', (tester) async {
      await open(tester);
      final note = find.byKey(const ValueKey('quiz-instructions'));
      await tester.enterText(note, 'x' * 100);
      await settle(tester);
      expect(find.text('100 / 160'), findsOneWidget);
      await pickPaper(tester, 'per-page', '2');
      await openQuizSettings(tester); // the note lives there
      expect(find.text('100 / 60'), findsOneWidget);
      expect(find.text('Shorten it to 60 characters to fit 2 per page.'), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      await pickPaper(tester, 'per-page', '1');
      expect(saveBlocked(tester), isFalse);
    });

    testWidgets('typing is held to 60 characters on 2 per page', (tester) async {
      await open(tester);
      await pickPaper(tester, 'per-page', '2');
      await openQuizSettings(tester);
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
      await pickPaper(tester, 'per-page', '2');
      await openQuizSettings(tester);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), '‰' * 40);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester);
      expect(find.textContaining("note doesn't fit on a half page"), findsOneWidget);
      expect(saveBlocked(tester), isTrue);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Show your work.');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester);
      expect(find.textContaining("doesn't fit"), findsNothing);
      expect(saveBlocked(tester), isFalse);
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

    testWidgets('New quiz shows the sheet and it follows the form', (tester) async {
      final asked = <int>[];
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: 2200, raster: (pdf) async {
        asked.add(pdf.length);
        return fakeSheetRaster(pdf);
      });
      await openQuizSettings(tester);
      await rendered(tester);
      expect(find.byType(SheetPreview), findsOneWidget);
      expect(asked, hasLength(1));
      await pickPaper(tester, 'per-page', '2');
      await rendered(tester);
      expect(asked, hasLength(2));
      await tester.enterText(_name(), 'Math Quiz 4');
      await rendered(tester);
      expect(asked, hasLength(3));
    });

    testWidgets('a note with no room is left out of the preview, which still follows the paper', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('paper', 'a4'));
      await pumpScreen(tester, db, const NewQuizScreen(), height: 2200, raster: (pdf) async => fakeSheetRaster(pdf));
      await openQuizSettings(tester);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'x' * 100);
      await _tap(tester, '100'); // two lines only beside this many questions
      await rendered(tester);
      expect(saveBlocked(tester), isTrue);
      await pickPaper(tester, 'paper-size', 'Letter');
      await rendered(tester);
      expect(find.text('Letter · Tap to zoom in'), findsOneWidget);
    });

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
      await openQuizSettings(tester);
      await tapClass(tester, 'Kamagong');
      await openQuizSettings(tester);
      await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'Bring a pencil.');
      await rendered(tester);
      await openQuizSettings(tester);
      await _tap(tester, 'Set it later');
      await rendered(tester);
      final last = shown.last;
      await tapFooter(tester, 'Create quiz');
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
      await openQuizSettings(tester);
      await rendered(tester);
      expect(find.text("Can't show the preview"), findsOneWidget);
      await openQuizSettings(tester);
      await _tap(tester, 'Set it later');
      await tapFooter(tester, 'Create quiz');
      expect(find.byType(QuizScreen), findsOneWidget);
      expect(printed, ['Quiz']);
    });
  });

  // Quick New quiz (spec 2026-12-15): a summary card from the last quiz, one Create quiz button.
  group('quick New quiz', () {
    Future<List<String>> pumpNew(WidgetTester tester, AppDb db, {int? from}) async {
      final printed = <String>[];
      await pumpScreen(tester, db, NewQuizScreen(initialClassId: from), height: _tall, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
      ]);
      return printed;
    }

    testWidgets('a fresh install, opened from a class: the card says it, and name then Create quiz opens the key', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Malunggay')))!;
      await pumpNew(tester, db, from: cls);
      expect(classPicked(tester, cls), isTrue);
      expect(find.text('Pass 70% · Key: type it in'), findsOneWidget);
      expect(find.text('Save draft'), findsNothing);
      await tester.enterText(_name(), 'Math Quiz 4');
      await tester.pump();
      await _tap(tester, 'Create quiz');
      expect(find.byType(KeyScreen), findsOneWidget);
      expect(tester.widget<KeyScreen>(find.byType(KeyScreen)).thenPrint, isTrue);
      expect(await tester.runAsync(() => db.getPref('last_quiz_settings')), isNotNull);
    });

    testWidgets('no class picked: the form says so, and the quiz is still made, as before', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.addClassList('Malunggay'));
      await pumpNew(tester, db);
      expect(find.text("Sheets can't be matched to students until you pick a class."), findsOneWidget);
      await tester.enterText(_name(), 'Math Quiz 4');
      await tester.pump();
      await _tap(tester, 'Create quiz');
      expect(await tester.runAsync(db.allQuizzes), hasLength(1));
    });

    testWidgets('the next quiz starts from the last one: its class and pass mark', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Malunggay')))!;
      await tester.runAsync(() => db.setPref('last_quiz_settings',
          jsonEncode({'classIds': [cls], 'passPercent': 80, 'keyMethod': 'later', 'digits': 6, 'perPage': 1, 'points': null})));
      final printed = await pumpNew(tester, db);
      expect(classPicked(tester, cls), isTrue);
      expect(find.text('Pass 80% · Key: set it later'), findsOneWidget);
      await tester.enterText(_name(), 'Science');
      await tester.pump();
      await _tap(tester, 'Create quiz');
      expect(printed, ['Science']);
      final q = (await tester.runAsync<Quiz?>(() => db.allQuizzes().then<Quiz?>((l) => l.single)))!;
      expect(q.passPercent, 80);
      expect(await tester.runAsync(() => db.classesOf(q.id)), [cls]);
    });

    testWidgets('opened from class B, B replaces the remembered class A', (tester) async {
      final db = testDb(tester);
      final (a, b) = (await tester.runAsync(() async => (await db.addClassList('Alpha'), await db.addClassList('Beta'))))!;
      await tester.runAsync(() => db.setPref('last_quiz_settings',
          jsonEncode({'classIds': [a], 'passPercent': 70, 'keyMethod': 'typeIn', 'digits': 6, 'perPage': 1, 'points': null})));
      await pumpNew(tester, db, from: b);
      expect((classPicked(tester, a), classPicked(tester, b)), (false, true));
    });

    testWidgets('Change › opens Quiz settings; a new pass mark shows on the card', (tester) async {
      final db = testDb(tester);
      await pumpNew(tester, db);
      await _tap(tester, 'Change ›');
      expect(find.text('Quiz settings'), findsOneWidget);
      await _tap(tester, '60%');
      await _tap(tester, 'Done');
      expect(find.text('Pass 60% · Key: type it in'), findsOneWidget);
    });

    testWidgets('no name: Create quiz says so and makes nothing', (tester) async {
      final db = testDb(tester);
      await pumpNew(tester, db);
      await _tap(tester, 'Create quiz');
      expect(find.text('Give the quiz a name.'), findsWidgets);
      expect(await tester.runAsync(db.allQuizzes), isEmpty);
    });

    testWidgets('remembered digits too few for a remembered class are raised, as a tick would', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() async {
        final c = await db.addClassList('Rizal');
        await db.addStudent(classListId: c, studentId: '12345678', name: 'Ana Reyes');
        await db.setPref('last_quiz_settings',
            jsonEncode({'classIds': [c], 'passPercent': 70, 'keyMethod': 'typeIn', 'digits': 6, 'perPage': 1, 'points': null}));
        return c;
      }))!;
      expect(cls, isPositive);
      await pumpNew(tester, db);
      await openQuizSettings(tester);
      await openQuizSettings(tester);
      expect(digitsShown(8), findsOneWidget);
    });

    testWidgets('a key method picked in Quiz settings shows picked there at once', (tester) async {
      final db = testDb(tester);
      await pumpNew(tester, db);
      await openQuizSettings(tester);
      await _tap(tester, 'Scan a key sheet');
      final group = tester.widget<RadioGroup<Object?>>(find.byWidgetPredicate((w) => w is RadioGroup));
      expect('${group.groupValue}', endsWith('scan'));
    });

    testWidgets('a damaged remembered key method starts from the plain defaults, never stops New quiz', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.setPref('last_quiz_settings',
          jsonEncode({'classIds': [], 'passPercent': 80, 'keyMethod': 'bogus', 'digits': 6, 'perPage': 1, 'points': null})));
      await pumpNew(tester, db);
      expect(tester.takeException(), isNull);
      expect(find.text('Pass 70% · Key: type it in'), findsOneWidget);
    });

    testWidgets('Done then Change › at once opens the sheet again without a clash', (tester) async {
      final db = testDb(tester);
      await pumpNew(tester, db);
      await openQuizSettings(tester);
      await tester.tap(find.text('Done').last);
      await tester.pump(const Duration(milliseconds: 50)); // the sheet is still sliding away
      await tester.tap(find.text('Change ›'), warnIfMissed: false);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Quiz settings'), findsOneWidget);
    });

    testWidgets('a duplicate does not change what the next new quiz starts from', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Malunggay')))!;
      final id = await seedQuiz(tester, db, 'Stats', [{...abcd, 'count': 5}], key: {'questions': {'q1': {'answer': 'A'}}});
      await tester.runAsync(() => db.setQuizClasses(id, [cls]));
      final from = (await tester.runAsync(() => db.getQuiz(id)))!;
      await pumpScreen(tester, db, NewQuizScreen(from: from), height: _tall, overrides: [printPdfProvider.overrideWithValue((pdf, name) async => true)]);
      await tapFooter(tester, 'Create quiz');
      expect(await tester.runAsync(() => db.getPref('last_quiz_settings')), isNull);
    });

    testWidgets('a double tap on Create quiz makes one quiz', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Malunggay')))!;
      await pumpNew(tester, db, from: cls);
      await tester.enterText(_name(), 'Once');
      await tester.pump();
      await tester.tap(find.text('Create quiz'));
      await tester.tap(find.text('Create quiz'), warnIfMissed: false);
      await settle(tester);
      expect(await tester.runAsync(db.allQuizzes), hasLength(1));
    });
  });
}
