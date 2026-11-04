import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// The one large action pinned at the bottom of the page.
Finder next() => find.byType(FilledButton);
String nextLabel(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: next(), matching: find.byType(Text))).data!;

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
    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.text('Not printed yet'), findsOneWidget);
    expect(tester.widget<FilledButton>(next()).onPressed, isNotNull);
    await expectGuidelines(tester);

    await tester.tap(find.text('Print'));
    await settle(tester);
    expect(printed.single.$2, 'Math Quiz 3');
    expect(String.fromCharCodes(printed.single.$1.take(4)), '%PDF');
    expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.text('Printed'), findsOneWidget);
    expect(find.text('Print one copy, then photocopy the rest.'), findsNothing);

    await tester.tap(find.byTooltip('Edit a copy'));
    await settle(tester);
    expect(find.byType(SectionsEditorScreen), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget); // name field prefilled
  });

  testWidgets('Edit a copy keeps the quiz date', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await tester.runAsync(() async {
      await db.setQuizDate(id, DateTime(2026, 11, 4));
      await db.markPrinted(id);
    });
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    await tester.tap(find.byTooltip('Edit a copy'));
    await settle(tester);
    expect(tester.widget<SectionsEditorScreen>(find.byType(SectionsEditorScreen)).quizDate, DateTime(2026, 11, 4));
  });

  for (final (what, printer) in [
    ('returns false', (Uint8List pdf, String name) async => false),
    ('throws', (Uint8List pdf, String name) async => throw Exception('no printer')),
  ]) {
    testWidgets('a print that $what still locks the quiz: the sheet may have reached a printer', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [printPdfProvider.overrideWithValue(printer)]);
      await tester.tap(find.text('Print'));
      await settle(tester);
      expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
      expect(find.byTooltip('Edit a copy'), findsOneWidget);
    });
  }

  group('Edit a copy', () {
    late AppDb db;
    late int original, classA, classB;
    const key = {'questions': {'q1': {'answer': 'A'}}};

    Future<void> openEditor(WidgetTester tester) async {
      db = testDb(tester);
      original = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}], key: key);
      await tester.runAsync(() async {
        classA = await db.addClassList('A');
        classB = await db.addClassList('B');
        await db.setPassPercent(original, 60);
        await db.setQuizClasses(original, [classA, classB]);
        await db.setQuizDate(original, DateTime(2026, 11, 4));
        await db.markPrinted(original);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: original), height: 900);
      await tester.tap(find.byTooltip('Edit a copy'));
      await settle(tester);
    }

    Future<void> save(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Save quiz'));
      await tester.tap(find.text('Save quiz'));
      await settle(tester);
    }

    testWidgets('keeps pass mark, classes, date and key, and opens the copy', (tester) async {
      await openEditor(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Quiz name'), 'Quiz 2');
      await save(tester);
      final copyId = tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId;
      expect(copyId, original + 1);
      final copy = (await tester.runAsync(() => db.getQuiz(copyId)))!;
      expect(copy.name, 'Quiz 2');
      expect(copy.passPercent, 60);
      expect(copy.quizDate, DateTime(2026, 11, 4));
      expect(copy.printedAt, isNull);
      expect(jsonDecode(copy.keyJson!)['template_id'], copyId);
      expect(await tester.runAsync(() => db.classesOf(copyId)), [classA, classB]);
      expect((await tester.runAsync(() => db.getQuiz(original)))!.name, 'Quiz');
    });

    testWidgets('a new layout drops the key, and keeps pass mark and classes', (tester) async {
      await openEditor(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Questions'), '15');
      await save(tester);
      final copyId = tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId;
      final copy = (await tester.runAsync(() => db.getQuiz(copyId)))!;
      expect(questionCount(templateOf(copy)), 15);
      expect(templateOf(copy).id, copyId);
      expect(copy.keyJson, isNull);
      expect(copy.passPercent, 60);
      expect(await tester.runAsync(() => db.classesOf(copyId)), [classA, classB]);
    });

    testWidgets('going back without saving adds nothing', (tester) async {
      await openEditor(tester);
      await tester.pageBack();
      await settle(tester);
      expect(await tester.runAsync(db.allQuizzes), hasLength(1));
    });
  });

  testWidgets('a saved key does not lock an unprinted quiz', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}], key: {'questions': {}});
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.byTooltip('Edit a copy'), findsNothing);
  });

  testWidgets('Edit on an unprinted quiz saves over the same quiz', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 900);
    await tester.tap(find.byTooltip('Edit'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Quiz name'), 'Quiz 2');
    await tester.ensureVisible(find.text('Save quiz'));
    await tester.tap(find.text('Save quiz'));
    await settle(tester);
    final all = (await tester.runAsync(db.allQuizzes))!;
    expect(all.single.name, 'Quiz 2');
    expect(questionCount(templateOf(all.single)), 5);
  });

  // A 20-question quiz with a key of all A; each student of [rights] answered that many right.
  Future<int> statsQuiz(WidgetTester tester, AppDb db, Map<String, List<int>> classes, {int flagged = 0}) async =>
      (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Stats', 'sections': [{...abcd, 'count': 20}]});
        await db.setQuizDate(id, DateTime(2026, 11, 4));
        await db.setKey(id, jsonEncode({'questions': {for (var q = 1; q <= 20; q++) 'q$q': {'answer': 'A'}}}));
        for (final MapEntry(key: name, value: rights) in classes.entries) {
          final list = await db.addClassList(name);
          for (final (i, right) in rights.indexed) {
            final row = await db.addStudent(classListId: list, studentId: '00${list}0$i', name: 'S$list$i');
            await db.addSheet(
                quizId: id,
                classListId: list,
                studentRowId: row,
                responsesJson: jsonEncode({for (var q = 1; q <= 20; q++) 'q$q': q <= right ? 'A' : 'B'}),
                flagsJson: '[]',
                resolvedJson: '{}');
          }
        }
        for (var i = 0; i < flagged; i++) {
          await db.addSheet(
              quizId: id,
              classListId: 1,
              responsesJson: '{}',
              flagsJson: jsonEncode([{'question': 'q1', 'reason': 'unclear', 'cells': [[0, 0]], 'suggestion': null}]),
              resolvedJson: '{}');
        }
        return id;
      }))!;

  testWidgets('class statistics: MPS, chart, passed, highest and lowest', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20, 19, 15]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('Class average (MPS)'), findsOneWidget);
    expect(find.text('3 passed'), findsOneWidget);
    expect(find.text('20 highest'), findsOneWidget);
    expect(find.text('15 lowest'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Score chart')), findsOneWidget);
    expect(find.text('Period 3, 3 sheets'), findsOneWidget);
    expect(find.text('Wed, Nov 4'), findsOneWidget);
    expect(find.text('Item analysis'), findsOneWidget);
    expect(nextLabel(tester), isNot('Check'));
    await expectGuidelines(tester);
  });

  testWidgets('the Students row counts sheets: unmatched sheets are not students', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Malunggay': [20, 20]}, flagged: 3);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.text('Malunggay, 5 sheets'), findsOneWidget);
    expect(find.textContaining('students'), findsNothing);
  });

  testWidgets('a quiz with no sheets has an empty state and no chart', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    expect(find.text('Not printed yet'), findsOneWidget);
    expect(find.text('No date'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Score chart')), findsNothing);
    expect(find.byType(SheetPreview), findsOneWidget); // the sheet fills the page until there are scores
    expect(find.text('Set the answer key first'), findsOneWidget);
    await tester.tap(find.text('Scan')); // the row is there, but waits for the key
    await settle(tester);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('the large action is the next step, and the other steps stay reachable as rows', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000,
        overrides: [printPdfProvider.overrideWithValue((pdf, name) async => true)]);

    expect(nextLabel(tester), 'Print');
    expect(find.text('Answer key'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget); // only the button
    expect(find.byIcon(Icons.fact_check_outlined), findsNothing);

    await tester.runAsync(() => db.markPrinted(id));
    await settle(tester);
    expect(nextLabel(tester), 'Answer key');
    expect(find.text('Answer key not set'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget); // now a row, so it can be printed again
    expect(find.text('Printed'), findsOneWidget);
    await tester.tap(find.text('Print'));
    await settle(tester);

    await tester.runAsync(() => db.setKey(id, '{"questions": {}}'));
    await settle(tester);
    expect(nextLabel(tester), 'Scan');
    expect(find.text('Ready to scan'), findsOneWidget);
    expect(find.text('Set'), findsOneWidget);
    await tester.tap(find.text('Answer key'));
    await settle(tester);
    expect(find.byType(KeyScreen), findsOneWidget);
  });

  testWidgets('sheets to check make Check the large action, in yellow', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20]}, flagged: 2);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(nextLabel(tester), 'Check');
    expect(find.text('Scan'), findsOneWidget); // a row: scanning can go on with sheets still to check
    expect(tester.widget<FilledButton>(next()).style!.backgroundColor!.resolve({}), Palette.light.needsYou);
    await tester.tap(next());
    await settle(tester);
    expect(find.byType(CheckScreen), findsOneWidget);
  });

  testWidgets('finished sheets: the large action is Scan, in the usual colour', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.byType(SheetPreview), findsNothing);
    expect(find.text('1 sheet scanned, none to check'), findsOneWidget);
    expect(nextLabel(tester), 'Scan Period 3');
  });

  testWidgets('Scan starts in the class selected on the page', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 1': [20], 'Period 3': [15]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Period 1'));
    await settle(tester);
    expect(nextLabel(tester), 'Scan Period 1');
    await tester.tap(next());
    await settle(tester);
    expect(tester.widget<ScanScreen>(find.byType(ScanScreen)).classListId, 1);
    expect(find.text('Pick a class'), findsNothing);
    expect(find.text('1 scanned'), findsOneWidget);
  });

  testWidgets('with sheets to check, the Scan row also stays in the selected class', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20]}, flagged: 1);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
    await tester.tap(find.text('Scan'));
    await settle(tester);
    expect(tester.widget<ScanScreen>(find.byType(ScanScreen)).classListId, 1);
  });

  testWidgets('with no class selected yet, Scan asks which class', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}], key: {'questions': {}});
    await tester.runAsync(() async {
      await db.markPrinted(id);
      await db.addClassList('Period 1');
    });
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
    expect(nextLabel(tester), 'Scan');
    expect(find.text('Scan another class'), findsNothing);
    await tester.tap(next());
    await settle(tester);
    expect(find.text('Pick a class'), findsOneWidget);
  });

  testWidgets('a class with no sheets yet can still be scanned: Scan another class opens the picker', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 1': [20]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
    expect(find.text('Scan another class'), findsNothing); // Period 1 is the only class
    await tester.runAsync(() => db.addClassList('Period 3'));
    await settle(tester);
    await tester.tap(find.text('Scan another class'));
    await settle(tester);
    expect(find.text('Pick a class'), findsOneWidget);
    await tester.tap(find.text('Period 3'));
    await settle(tester);
    expect(find.text('0 scanned'), findsOneWidget);
  });

  testWidgets('the to-check count of the selected class shows once, saying what and where', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20]}, flagged: 2);
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    // 2 sheets, each a flag and an unmatched student.
    expect(find.text('4 items to check on 2 sheets'), findsOneWidget);
    expect(find.textContaining('to check'), findsOneWidget);
    expect(find.textContaining('waiting'), findsNothing);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('one item on one sheet reads in the singular', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20]});
    await tester.runAsync(() async {
      final s = (await db.sheetsFor(id)).single;
      await db.addSheet(
          quizId: id,
          classListId: s.classListId,
          studentRowId: s.studentRowId,
          responsesJson: '{}',
          flagsJson: jsonEncode([{'question': 'q1', 'reason': 'unclear', 'cells': [[0, 0]], 'suggestion': null}]),
          resolvedJson: '{}');
    });
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.text('1 item to check on 1 sheet'), findsOneWidget);
  });

  testWidgets('tapping the date saves a new one, also on a printed quiz', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {});
    await tester.runAsync(() => db.markPrinted(id));
    await pumpScreen(tester, db, QuizScreen(quizId: id));
    await tester.tap(find.text('Wed, Nov 4'));
    await settle(tester);
    await tester.tap(find.text('12'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect((await tester.runAsync(() => db.getQuiz(id)))!.quizDate, DateTime(2026, 11, 12));
    expect(find.text('Thu, Nov 12'), findsOneWidget);
  });

  testWidgets('two classes get chips; the latest class is selected and switching changes the stats', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 1': [20, 20], 'Period 3': [15]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(find.text('75%'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Period 1'));
    await settle(tester);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('the class summary uses this quiz\'s own pass mark', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 3': [20, 13]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(find.text('70% pass'), findsOneWidget);
    expect(find.text('1 passed'), findsOneWidget);
    await tester.runAsync(() => db.setPassPercent(id, 65));
    await settle(tester);
    expect(find.text('65% pass'), findsOneWidget);
    expect(find.text('2 passed'), findsOneWidget);
  });

  testWidgets('pending checks in a class that is not selected show on its Students row', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'Period 1': [20]});
    await tester.runAsync(() async {
      await db.addSheet(
          quizId: id,
          classListId: 1,
          responsesJson: '{}',
          flagsJson: jsonEncode([{'question': 'q1', 'reason': 'unclear', 'cells': [[0, 0]], 'suggestion': null}]),
          resolvedJson: '{}');
      // The latest sheet is clean and in Period 3, so Period 3 is selected and Period 1 is not.
      final list = await db.addClassList('Period 3');
      final row = await db.addStudent(classListId: list, studentId: '0099', name: 'Zed');
      await db.addSheet(
          quizId: id,
          classListId: list,
          studentRowId: row,
          responsesJson: jsonEncode({for (var q = 1; q <= 20; q++) 'q$q': 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}');
    });
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    expect(nextLabel(tester), isNot('Check')); // the selected class has nothing to check
    expect(find.text('2 to check'), findsOneWidget); // one flag + one unmatched student, on the Period 1 row
  });

  for (final (brightness, name) in [(Brightness.light, 'quiz_screen'), (Brightness.dark, 'quiz_screen_dark')]) {
    testWidgets('golden: two classes, sheets to check, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Period 1': [20, 12, 16, 18], 'Period 3': [15]}, flagged: 1);
      await tester.runAsync(() => db.setQuizDate(id, DateTime(2026, 11, 4)));
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: brightness);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Period 1'));
      await settle(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(QuizScreen), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('golden: nothing scanned yet shows the sheet, dark', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    await tester.runAsync(() => db.markPrinted(id));
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: Brightness.dark);
    await expectLater(find.byType(QuizScreen), matchesGoldenFile('goldens/quiz_screen_empty_dark.png'));
  });

  for (final brightness in Brightness.values) {
    testWidgets('large text, ${brightness.name}: no overflow and guidelines hold', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Period 1': [20, 12], 'Period 3': [15]}, flagged: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, brightness: brightness);
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
    });
  }

  group('editing a quiz with a key', () {
    late AppDb db;
    late int id;
    Map<String, dynamic> spec(String name, int count) => {'name': name, 'sections': [{...abcd, 'count': count}]};

    setUp(() async {
      db = AppDb.memory();
      addTearDown(db.close);
      id = await createQuiz(db, spec('Quiz', 5));
      await db.setKey(id, '{"questions": {"q1": {"answer": "A"}}}');
    });

    test('a new name keeps the typed key', () async {
      await updateQuizSpec(db, id, spec('New name', 5));
      final q = (await db.getQuiz(id))!;
      expect(q.name, 'New name');
      expect(q.keyJson, isNotNull);
    });

    test('filling in what the spec left to defaults is not a new layout', () async {
      await updateQuizSpec(db, id, {...spec('Quiz', 5), 'paper': 'a4', 'student_id_digits': 6});
      expect((await db.getQuiz(id))!.keyJson, isNotNull);
    });

    test('a new layout drops the key', () async {
      await updateQuizSpec(db, id, spec('Quiz', 15));
      final q = (await db.getQuiz(id))!;
      expect(questionCount(templateOf(q)), 15);
      expect(q.keyJson, isNull);
    });

    test('a duplicate of a keyed quiz can be edited', () async {
      final copy = await db.duplicateQuiz(id, name: 'Copy');
      await updateQuizSpec(db, copy, spec('Copy', 15));
      expect(questionCount(templateOf((await db.getQuiz(copy))!)), 15);
    });
  });

  test('a printed or scanned quiz cannot be edited, only copied', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final printed = await createQuiz(db, {'name': 'Quiz', 'sections': [{...abcd, 'count': 5}]});
    await db.markPrinted(printed);
    await expectLater(updateQuizSpec(db, printed, {'name': 'Quiz', 'sections': [{...abcd, 'count': 15}]}), throwsStateError);

    final scanned = await createQuiz(db, {'name': 'Quiz', 'sections': [{...abcd, 'count': 5}]});
    await db.addSheet(
        quizId: scanned, classListId: await db.addClassList('P'), responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    await expectLater(updateQuizSpec(db, scanned, {'name': 'Quiz', 'sections': [{...abcd, 'count': 15}]}), throwsStateError);
  });
}
