import 'package:flutter/material.dart' show Key, Material, SizedBox;
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/screens/moved_sheets_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  /// A second quiz (taken by Grade 8 Kamagong, whose Ben Cruz is 000001) next to the seeded one.
  Future<(int, int)> seedOther(WidgetTester tester, AppDb db) async {
    final quiz = await seedQuiz(tester, db, 'Science long test', [{...abcd, 'count': 20}], key: {
      'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': i == 1 ? 'B' : 'A'}}
    });
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Grade 8 Kamagong');
      await db.addStudent(classListId: l, studentId: '000001', name: 'Cruz, Ben');
      await db.setQuizClasses(quiz, [l]);
      return l;
    }))!;
    return (quiz, list);
  }

  final answers = {for (var q = 1; q <= 20; q++) 'q$q': 'A'};

  testWidgets('a sheet from another quiz: black band card, its own signal, counter unchanged, listed as moved', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (other, _) = await seedOther(tester, db);
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides(feedback: fb, [() => outcome('000001', answers, quiz: other)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('This sheet is from another quiz'), findsOneWidget);
    expect(find.text('Saved to Science long test'), findsOneWidget);
    expect(find.text('Not Math Quiz 3. Nothing was added to it.'), findsOneWidget);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    expect(find.text('19/20'), findsOneWidget); // by the key of the quiz it is of
    expect(find.text('score'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('0 / 2'), findsOneWidget); // the counter of the quiz being scanned is not changed
    expect(fb.signals, [ScanSignal.moved]);
    expect(find.text('1 moved'), findsOneWidget);
    // on a 360 x 640 phone the button sits over the guide's top, never on it
    final moved = tester.getRect(find.ancestor(of: find.text('1 moved'), matching: find.byType(Material)).first);
    expect(tester.getRect(find.byKey(const Key('sheet-guide'))).top - moved.bottom, greaterThanOrEqualTo(8));
    await expectGuidelines(tester);

    await tester.tap(find.text('1 moved'));
    await settle(tester);
    expect(find.byType(MovedSheetsScreen), findsOneWidget);
    expect(find.text('1 sheet moved'), findsOneWidget);
    expect(find.text('Another quiz'), findsOneWidget);
    await tester.tap(find.text('Remove scan'));
    await settle(tester);
    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.text('0 sheets moved'), findsOneWidget);
    expect((await tester.runAsync(() => db.sheetsFor(other)))!, isEmpty);
  });

  testWidgets('a retake from another quiz says which try it is', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (other, kamagong) = await seedOther(tester, db);
    await tester.runAsync(() async {
      final ben = (await db.studentsIn(kamagong)).single;
      await db.addSheet(quizId: other, classListId: kamagong, studentRowId: ben.id, responsesJson: '{"student_id": "000001"}', flagsJson: '[]', resolvedJson: '{}');
      await db.setRetakeRule(other, 'latest');
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => outcome('000001', answers, quiz: other)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.text('Save as retake'));
    await settle(tester);
    expect(find.text('This sheet is from another quiz'), findsOneWidget);
    expect(find.text('Saved as try 2'), findsOneWidget);
  });

  testWidgets('an ask card pauses scanning until answered; the answer saves the sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (_, kamagong) = await seedOther(tester, db);
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides(feedback: fb, [
          () => outcome('000001', answers),
          () => outcome('004217', answers),
        ]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text("Cruz, Ben's class isn't on this quiz"), findsOneWidget);
    expect(fb.signals, [ScanSignal.needsCheck]);
    await tester.tap(find.byTooltip('Take the photo now')); // the camera does not capture while a card waits
    await settle(tester);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    expect(fb.signals, hasLength(1));
    await expectGuidelines(tester);

    await tester.tap(find.text('Add Kamagong to quiz'));
    await settle(tester);
    expect(find.text('This student is in another class'), findsOneWidget);
    expect(await savedResponses(tester, db, quiz), hasLength(1));
    expect((await tester.runAsync(() => db.classesOf(quiz)))!, containsAll([list, kamagong]));
    expect(fb.signals, [ScanSignal.needsCheck, ScanSignal.moved]);
  });

  testWidgets('closing an ask card saves nothing and scanning goes on', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await seedOther(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('000001', answers), () => outcome('004217', answers)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Set this sheet aside, nothing is saved'));
    await settle(tester);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsOneWidget);
  });

  testWidgets('the any-quiz scanner needs no quiz or class and names where each sheet went', (tester) async {
    final db = testDb(tester);
    await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([() => outcome('004217', answers)]));
    expect(find.text('Any quiz, any class'), findsOneWidget);
    expect(find.text('0 sheets saved so far'), findsOneWidget);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('1 sheet saved so far'), findsOneWidget);
    expect(find.text('20/20'), findsOneWidget);
    expect(find.text('1 moved'), findsNothing); // from Home nothing was selected, so nothing is moved
    expect(find.byTooltip(RegExp('to check')), findsNothing);
    expect(find.byTooltip(RegExp('Sound')), findsOneWidget); // the board's sound button, so Home can mute too (exam D12)
  });

  testWidgets('the any-quiz scanner counts only this visit\'s sheets to check, and the pill opens their Results (exam D5)', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(),
        overrides: scanOverrides([() => outcome('004217', answers, flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0)])])]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 4)); // the check card goes by itself
    await settle(tester);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget);
    await tester.tap(find.byTooltip('1 sheet to check'));
    await settle(tester);
    final results = tester.widget<ResultsScreen>(find.byType(ResultsScreen));
    expect((results.quizId, results.classListId), (quiz, list));
  });

  testWidgets('with no classes on the phone the scanner says to add a class first and saves nothing', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => db.deleteClassList(list));
    await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([() => outcome('004217', answers)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Add a class first'), findsOneWidget);
    expect(await savedResponses(tester, db, quiz), isEmpty);
  });

  testWidgets('a quiz that is not on the phone has its own card, with no engine words', (tester) async {
    final db = testDb(tester);
    await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(),
        overrides: scanOverrides([() => throw QuizNotOnPhone('no known template found (marker template id seen: 5)')]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text("This quiz isn't on this phone"), findsOneWidget);
    expect(find.text('It was deleted, or made on another phone. Nothing was saved.'), findsOneWidget);
    expect(find.textContaining('template'), findsNothing);
    expect(find.textContaining('marker'), findsNothing);
  });

  testWidgets('Results tags a sheet that was moved here', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() async {
      final ana = (await db.studentsIn(list)).first;
      await db.addSheet(quizId: quiz, classListId: list, studentRowId: ana.id, responsesJson: '{"student_id":"004217"}', flagsJson: '[]', resolvedJson: '{}', movedFrom: 'quiz');
    });
    await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list));
    expect(find.text('Moved here'), findsOneWidget);
  });

  for (final height in [640.0, 844.0]) {
    testWidgets('ask cards with 16 classes scroll, and the last class can be picked ($height high)', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await tester.runAsync(() async {
        await db.setQuizClasses(quiz, []);
        for (var i = 0; i < 16; i++) {
          await db.addClassList('Grade 8 Malunggay ${String.fromCharCode(65 + i)}');
        }
        await db.deleteClassList(list);
      });
      await pumpScreen(tester, db, const ScanScreen(), height: height, overrides: scanOverrides([() => outcome('999999', answers)]));
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      expect(find.text('Which class took this quiz?'), findsOneWidget);
      expect(tester.takeException(), isNull); // no overflow
      final last = find.text('Malunggay P');
      await tester.ensureVisible(last);
      await settle(tester);
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(height));
      await tester.tap(last);
      await settle(tester);
      expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.single.classListId, isNotNull);
    });
  }

  group('from Home every card names the quiz and class', () {
    /// Scans one sheet from Home on a phone with Math Quiz 3 / Grade 8 Rizal and Science long test / Kamagong.
    Future<void> scanFromHome(WidgetTester tester, AppDb db, ScanOutcome Function() sheet) async {
      await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([sheet, sheet]));
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
    }

    void expectNames(String text) {
      expect(find.textContaining(text), findsWidgets, reason: text);
      expect(find.textContaining(RegExp('marker|template|engine')), findsNothing);
    }

    testWidgets('Add class names the quiz it would link the class to', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await seedOther(tester, db); // Kamagong is on Science only
      await scanFromHome(tester, db, () => outcome('000001', answers));
      expectNames('Math Quiz 3');
      expect(find.text('Add Kamagong to quiz'), findsOneWidget);
    });

    testWidgets('No student ID names the quiz and the class it was saved in', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await scanFromHome(tester, db, () => outcome('', answers, flags: [Flag(questionId: 'student_id', reason: 'blank', cells: const [])]));
      expect(find.text('No student ID'), findsOneWidget);
      expectNames('Math Quiz 3');
      expectNames('Grade 8 Rizal');
    });

    testWidgets('Unknown ID names the quiz and the class', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await scanFromHome(tester, db, () => outcome('999999', answers));
      expect(find.text("This ID isn't on any class list. It may be miscopied."), findsOneWidget);
      expect(find.textContaining('another class'), findsNothing);
      expectNames('Math Quiz 3');
      expectNames('Grade 8 Rizal');
    });

    testWidgets('Already scanned names the quiz and the class', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await scanFromHome(tester, db, () => outcome('004217', answers));
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget);
      expectNames('Math Quiz 3');
      expectNames('Grade 8 Rizal');
    });

    testWidgets('Which class names the quiz', (tester) async {
      final db = testDb(tester);
      final (quiz, _) = await seedClassQuiz(tester, db);
      final (_, kamagong) = await seedOther(tester, db);
      await tester.runAsync(() async => db.setQuizClasses(quiz, [...await db.classesOf(quiz), kamagong]));
      await scanFromHome(tester, db, () => outcome('999999', answers));
      expect(find.text('Which class is this sheet for?'), findsOneWidget); // the ID is on no list
      expectNames('Math Quiz 3');
    });

    testWidgets('Check card names the quiz and the class', (tester) async {
      final db = testDb(tester);
      await seedClassQuiz(tester, db);
      await scanFromHome(
          tester, db, () => outcome('004217', answers, flags: [Flag(questionId: 'q7', reason: 'erased', cells: const [(0, 0)])]));
      expect(find.text('Check Q7'), findsOneWidget);
      expectNames('Math Quiz 3');
      expectNames('Grade 8 Rizal');
    });

    testWidgets('Class to add names the quiz', (tester) async {
      final db = testDb(tester);
      final (quiz, _) = await seedClassQuiz(tester, db);
      await tester.runAsync(() => db.setQuizClasses(quiz, []));
      await scanFromHome(tester, db, () => outcome('999999', answers));
      expect(find.text('Which class took this quiz?'), findsOneWidget);
      expectNames('Math Quiz 3');
    });
  });

  testWidgets('Already scanned from another quiz names where the sheet is going, and the same quiz and class does not', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (other, kamagong) = await seedOther(tester, db);
    await tester.runAsync(() async {
      final ben = (await db.studentsIn(kamagong)).single;
      await db.addSheet(
          quizId: other, classListId: kamagong, studentRowId: ben.id, responsesJson: '{"student_id":"000001"}', flagsJson: '[]', resolvedJson: '{}');
      final ana = (await db.studentsIn(list)).firstWhere((s) => s.studentId == '004217');
      await db.addSheet(
          quizId: quiz, classListId: list, studentRowId: ana.id, responsesJson: '{"student_id":"004217"}', flagsJson: '[]', resolvedJson: '{}');
    });
    final script = [() => outcome('000001', answers, quiz: other), () => outcome('004217', answers)];
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides(script));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Already scanned: Cruz, Ben'), findsOneWidget);
    expect(find.text('Science long test · Grade 8 Kamagong'), findsOneWidget); // Replace would delete there
    await tester.tap(find.text('Keep first'));
    await settle(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Already scanned: Reyes, Ana'), findsOneWidget);
    expect(find.textContaining(' · Grade 8 Rizal'), findsNothing); // the quiz and class being scanned
  });

  testWidgets('Unknown ID inside a quiz names the class it was saved in; the no-key card from Home names quiz, class and student', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => outcome('999999', answers)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Saved in Grade 8 Rizal'), findsOneWidget);

    await tester.pumpWidget(const SizedBox()); // a fresh scanner
    final noKey = await seedQuiz(tester, db, 'Unkeyed quiz', [{...abcd, 'count': 20}]);
    await tester.runAsync(() => db.setQuizClasses(noKey, [list]));
    await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([() => outcome('004217', answers, quiz: noKey)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Saved to Unkeyed quiz, no key yet'), findsOneWidget);
    expect(find.text('Unkeyed quiz · Grade 8 Rizal'), findsOneWidget);
    expect(find.text('Reyes, Ana'), findsOneWidget);
  });

  testWidgets('the which-class question uses the name when every class lists the same one, else the ID (exam D6)', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (_, kamagong) = await seedOther(tester, db);
    await tester.runAsync(() async {
      await db.addStudent(classListId: kamagong, studentId: '004217', name: 'Ana Reyes'); // the same child on two lists
      await db.setQuizClasses(quiz, [list, kamagong]);
    });
    await pumpScreen(tester, db, const ScanScreen(), overrides: scanOverrides([() => outcome('004217', answers)])); // no class selected: rule 4
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Which class is Ana Reyes in?'), findsOneWidget);
    expect(find.text('Kamagong'), findsOneWidget); // no "Grade 8" on the buttons
  });

  testWidgets('rule 2\'s question offers All of this stack is [class], and answering it saves with no band', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final (_, kamagong) = await seedOther(tester, db);
    await tester.runAsync(() async {
      await db.addStudent(classListId: kamagong, studentId: '004217', name: 'Diaz, Zed'); // Ana\'s number, another child
      await db.setQuizClasses(quiz, [list, kamagong]);
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => outcome('004217', answers)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Which class is ID 004217 in?'), findsOneWidget);
    await tester.tap(find.text('All of this stack is Rizal'));
    await settle(tester);
    expect(find.textContaining('another class'), findsNothing);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.textContaining('moved'), findsNothing);
  });
}
