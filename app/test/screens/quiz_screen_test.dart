import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/screens/quiz_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/delete_quiz_sheet.dart';
import 'package:bubblelibre/widgets/quiz_options_sheet.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// The text button pinned at the bottom while there is nothing to scan yet.
Finder next() => find.byType(FilledButton);
String nextLabel(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: next(), matching: find.byType(Text))).data!;

/// The scan button beside the class being scanned.
Finder scan(String className) => find.byTooltip('Scan $className sheets');

const _flag = [{'question': 'q1', 'reason': 'unclear', 'cells': [[0, 0]], 'suggestion': null}];

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// A class row: its name is also on the Scanning card, which is further down.
Future<void> _tapRow(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await settle(tester);
}

/// At 1x, thin text is all antialiasing and the contrast guideline misreads its colour: measure as on a real phone.
/// Tap targets first: their check reads the semantics laid out at 1x.
Future<void> _guidelinesAtPhonePixels(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1080, 3000);
  await settle(tester);
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

Future<void> _options(WidgetTester tester) async {
  await tester.tap(find.byTooltip(quizOptionsLabel));
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  // A 20-question quiz with a key of all A; each student of [rights] answered that many right.
  // [absent] students of each class have no sheet; [flagged] unmatched sheets to check go in the first class.
  Future<int> statsQuiz(WidgetTester tester, AppDb db, Map<String, List<int>> classes, {int flagged = 0, int absent = 0}) async =>
      (await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Stats', 'sections': [{...abcd, 'count': 20}]});
        await db.setQuizDate(id, DateTime(2026, 1, 7)); // a fixed past day: never "Today" in a golden
        await db.markPrinted(id);
        await db.setKey(id, jsonEncode({'questions': {for (var q = 1; q <= 20; q++) 'q$q': {'answer': 'A'}}}));
        for (final MapEntry(key: name, value: rights) in classes.entries) {
          final list = await db.addClassList(name);
          await db.setQuizClasses(id, [...await db.classesOf(id), list]);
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
          for (var i = 0; i < absent; i++) {
            await db.addStudent(classListId: list, studentId: '00${list}9$i', name: 'Absent$list$i');
          }
        }
        for (var i = 0; i < flagged; i++) {
          await db.addSheet(quizId: id, classListId: 1, responsesJson: '{}', flagsJson: jsonEncode(_flag), resolvedJson: '{}');
        }
        await wereThere(db);
        return id;
      }))!;

  group('the page', () {
    testWidgets('title, date, questions and choices', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
      await tester.runAsync(() => db.setQuizDate(id, DateTime(2020, 1, 1)));
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(find.text('QUIZ'), findsNothing);
      expect(find.text('Math Quiz 3'), findsOneWidget);
      expect(find.text('Wed, Jan 1'), findsOneWidget);
      expect(find.text('20 items'), findsOneWidget);
      expect(find.text('A–D'), findsOneWidget);
    });

    testWidgets('today reads Today', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await tester.runAsync(() => db.setQuizDate(id, DateTime.now()));
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('5 items'), findsOneWidget);
    });

    testWidgets('several sections are named in the line under the title', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{'type': 'true_false', 'count': 10}, {...abcd, 'count': 20}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(find.text('30 items'), findsOneWidget);
      expect(find.text('10 True / False + 20 A to D'), findsOneWidget);
    });

    for (final (width, scale) in [(320.0, 1.0), (360.0, 1.0), (360.0, 2.0)]) {
      testWidgets('a long line of sections wraps inside the margin: $width wide, text x$scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Quiz', [
          {...abcd, 'count': 20},
          {'type': 'true_false', 'count': 10},
          {'type': 'options', 'options': 5, 'multi': true, 'count': 10},
        ]);
        await pumpScreen(tester, db, QuizScreen(quizId: id), width: width, height: 900);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.textContaining('20 A to D')).right, lessThanOrEqualTo(width - gutter));
      });
    }

    testWidgets('the strip counts every class: scanned, left and to check', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Malunggay': [20, 15], 'Kamagong': [18]}, flagged: 3, absent: 2);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('Sheets'), findsNothing);
      expect(find.text('Key set'), findsOneWidget);
      expect(find.text('3/7'), findsOneWidget);
      expect(find.bySemanticsLabel('3 of 7 sheets scanned, 4 still to scan'), findsOneWidget);
      expect(find.text('3'), findsNWidgets(2)); // the strip and the class that has them
      expect(find.bySemanticsLabel('3 sheets to check'), findsOneWidget); // a bare number keeps its full label
      handle.dispose();
    });

    testWidgets('one to check reads in the singular', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]}, absent: 1, flagged: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.bySemanticsLabel('1 sheet to check'), findsOneWidget);
      expect(find.bySemanticsLabel('2 of 2 sheets scanned, 1 still to scan'), findsNothing);
      expect(find.bySemanticsLabel('1 of 2 sheets scanned, 1 still to scan'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the answer key cell opens the key', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(find.text('No key yet'), findsOneWidget);
      await tester.tap(find.text('No key yet'));
      await settle(tester);
      expect(find.byType(KeyScreen), findsOneWidget);
    });

    testWidgets('a quiz with no sheets shows the sheet, no sheets once scanned', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(find.text('Print one copy, then photocopy the rest.', skipOffstage: false), findsOneWidget);
      expect(find.byType(SheetPreview, skipOffstage: false), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      final scanned = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: scanned));
      expect(find.byType(SheetPreview, skipOffstage: false), findsNothing);
    });
  });

  group('classes taking it', () {
    testWidgets('a scanned class shows scanned of size and to check, and opens Results', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Grade 8 Malunggay': [20, 15]}, flagged: 1, absent: 2);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('Classes'), findsOneWidget);
      expect(find.text('2/4'), findsNWidgets(2)); // the strip and the class
      expect(find.textContaining('%'), findsNothing); // the class row says status, not an average
      expect(find.byTooltip('1 sheet to check'), findsOneWidget);
      await tester.tap(find.text('Grade 8 Malunggay').first); // the card below names it too
      await settle(tester);
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, 1);
    });

    testWidgets('a class with no sheets says so', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Malunggay': [20]});
      await tester.runAsync(() async {
        final c = await db.addClassList('Kamagong');
        await db.setQuizClasses(id, [...await db.classesOf(id), c]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
      expect(find.widgetWithText(StatusChip, 'Not started'), findsOneWidget);
      // what its row opens is in class_picker_test.dart
    });
  });

  group('item analysis', () {
    testWidgets('is hidden until a sheet has a final score', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': []}, flagged: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('Item analysis'), findsNothing);
    });

    testWidgets('names a question most missed, and opens item analysis for the class', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [6, 6, 6]}); // q7 to q20 all missed; q7 comes first
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('Most missed: Q7, 0 of 3 right'), findsOneWidget);
      await _tap(tester, 'Item analysis');
      expect(tester.widget<ItemAnalysisScreen>(find.byType(ItemAnalysisScreen)).classListId, 1);
    });

    testWidgets('a question only one missed is still the most missed', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20, 20, 19]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('Most missed: Q20, 2 of 3 right'), findsOneWidget);
    });

    testWidgets('says when no question was missed', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('No question was missed'), findsOneWidget);
    });

    testWidgets('with the footer on a class with no scores, it uses the class that has them', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Done': [6]});
      await tester.runAsync(() async {
        final c = await db.addClassList('Next');
        await db.addStudent(classListId: c, studentId: '777', name: 'N');
        await db.setQuizClasses(id, [...await db.classesOf(id), c]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
      expect(scan('Next'), findsOneWidget);
      await _tap(tester, 'Item analysis');
      expect(tester.widget<ItemAnalysisScreen>(find.byType(ItemAnalysisScreen)).classListId, 1);
    });
  });

  group('the bottom bar', () {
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
      await expectGuidelines(tester);
      await tester.tap(find.byTooltip('Print answer sheets'));
      await settle(tester);
      expect(printed.single.$2, 'Math Quiz 3');
      expect(String.fromCharCodes(printed.single.$1.take(4)), '%PDF');
      expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
    });

    for (final screen in ['Quiz page', 'Edit quiz']) {
      testWidgets('$screen: the sheet previewed is the sheet printed (same id, date, class and note)', (tester) async {
        clearSheetPreviewCache();
        final db = testDb(tester);
        final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
        await tester.runAsync(() async {
          await db.updateQuiz(id, name: 'Math Quiz 3', templateJson: jsonEncode(templateFor({
            'name': 'Math Quiz 3', 'paper': 'a4', 'student_id_digits': 6, 'instructions': 'Bring a pencil.', 'sections': [{...abcd, 'count': 20}],
          }, id)));
          await db.setQuizDate(id, DateTime(2026, 1, 7));
          await db.setQuizClasses(id, [await db.addClassList('Kamagong')]);
        });
        final shown = <Uint8List>[], printed = <Uint8List>[];
        Future<void> pump(Widget w) async {
          clearSheetPreviewCache();
          await pumpScreen(tester, db, w, height: 2200, raster: (pdf) async {
            shown.add(pdf);
            return fakeSheetRaster(pdf);
          }, overrides: [
            printPdfProvider.overrideWithValue((pdf, name) async {
              printed.add(pdf);
              return true;
            }),
          ]);
          await tester.pump(const Duration(milliseconds: 350));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
          await tester.pump();
        }

        if (screen == 'Edit quiz') {
          await pump(EditQuizScreen(quizId: id));
          // the sheet preview is on the form, under the summary card
          await tester.pump(const Duration(milliseconds: 350));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
          await tester.pump();
          expect(shown, isNotEmpty);
        }
        await pump(QuizScreen(quizId: id));
        await tester.tap(find.byTooltip('Print answer sheets'));
        await settle(tester);
        expect(withoutId(shown.first), withoutId(printed.single));
        expect(withoutId(shown.last), withoutId(printed.single));
      });
    }

    /// Prints a quiz whose print dialog ends as [printer] does; returns whether it is locked after [answer].
    Future<bool> lockedAfter(WidgetTester tester, Future<bool> Function(Uint8List, String) printer, {bool before = false, String? answer, bool dismiss = false}) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      if (before) await tester.runAsync(() => db.markPrinted(id));
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [printPdfProvider.overrideWithValue(printer)]);
      await tester.tap(find.byTooltip('Print answer sheets'));
      await settle(tester);
      final asks = answer != null || dismiss;
      expect(find.text('Did any sheets print?'), asks ? findsOneWidget : findsNothing);
      if (asks) {
        // locked while the question is open: the app may be closed here
        expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
        dismiss ? await tester.binding.handlePopRoute() : await tester.tap(find.text(answer!));
        await settle(tester);
        expect(find.text('Did any sheets print?'), findsNothing);
      }
      return (await tester.runAsync(() => db.getQuiz(id)))!.printedAt != null;
    }

    Future<bool> cancelled(Uint8List pdf, String name) async => false;

    testWidgets('a first print that is cancelled asks if any sheets printed: No unlocks', (tester) async {
      expect(await lockedAfter(tester, cancelled, answer: 'No'), isFalse);
    });

    testWidgets('a cancelled first print stays locked on Yes: some sheets are out there', (tester) async {
      expect(await lockedAfter(tester, cancelled, answer: 'Yes'), isTrue);
    });

    testWidgets('a cancelled first print stays locked when the question is closed unanswered', (tester) async {
      expect(await lockedAfter(tester, cancelled, dismiss: true), isTrue);
    });

    testWidgets('a cancelled print of a quiz printed before asks nothing and stays locked', (tester) async {
      expect(await lockedAfter(tester, cancelled, before: true), isTrue);
    });

    testWidgets('No after a later print does not unlock: those sheets are out there', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      final stuck = Completer<bool>();
      var prints = 0;
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [
        printPdfProvider.overrideWithValue((pdf, name) => ++prints == 1 ? stuck.future : Future.value(true)),
      ]);
      await tester.tap(find.byTooltip('Print answer sheets')); // waits for a printer that is off
      await settle(tester);
      await tester.tap(find.byTooltip('Print answer sheets')); // this one comes out
      await settle(tester);
      expect(prints, 2);
      stuck.complete(false); // the first job is cancelled from the notification
      await settle(tester);
      if (find.text('No').evaluate().isNotEmpty) {
        await tester.tap(find.text('No'));
        await settle(tester);
      }
      expect((await tester.runAsync(() => db.getQuiz(id)))!.printedAt, isNotNull);
    });

    testWidgets('two quick taps on Print print once', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      var prints = 0;
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async => ++prints > 0),
      ]);
      await tester.tap(find.byTooltip('Print answer sheets'));
      await tester.tap(find.byTooltip('Print answer sheets')); // while the sheets of the first tap are being made
      await settle(tester);
      expect(prints, 1);
      await tester.tap(find.byTooltip('Print answer sheets')); // and it is free again afterwards
      await settle(tester);
      expect(prints, 2);
    });

    testWidgets('a print that throws still locks the quiz: the sheet may have reached a printer', (tester) async {
      expect(await lockedAfter(tester, (_, _) async => throw Exception('no printer')), isTrue);
    });

    testWidgets('the key comes before scanning', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id), overrides: scanOverrides([]));
      expect(nextLabel(tester), 'Answer key');
      expect(find.byTooltip('Scan'), findsNothing); // one thing to do next

      await tester.runAsync(() => db.setKey(id, '{"questions": {}}'));
      await settle(tester);
      expect(nextLabel(tester), 'Scan');
      expect(find.text('Key set'), findsOneWidget);
      await tester.tap(next());
      await settle(tester);
      expect(find.text('Pick a class'), findsOneWidget); // no class assigned yet: Scan asks which
    });

    testWidgets('sheets from copies of an unprinted quiz can be scanned', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}], key: {'questions': {}});
      await tester.runAsync(() async {
        final c = await db.addClassList('P');
        await db.addSheet(quizId: id, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id));
      expect(scan('P'), findsOneWidget);
    });

    testWidgets('Scan goes on with the unfinished class scanned last', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'One': [20], 'Two': [20]}, absent: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
      expect(scan('Two'), findsOneWidget);
      await tester.tap(scan('Two'));
      await settle(tester);
      expect(tester.widget<ScanScreen>(find.byType(ScanScreen)).classListId, 2);
      expect(find.text('Pick a class'), findsNothing);
    });

    testWidgets('with every class finished, Scan stays on the class scanned last', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'One': [20], 'Two': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(scan('Two'), findsOneWidget);
    });

    testWidgets('a class ready to start is next once the others are done', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Done': [20]});
      await tester.runAsync(() async {
        final c = await db.addClassList('Waiting');
        await db.addStudent(classListId: c, studentId: '777', name: 'N');
        await db.setQuizClasses(id, [...await db.classesOf(id), c]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(scan('Waiting'), findsOneWidget);
    });

    testWidgets('To check opens the results of the class with sheets to check', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Period 3': [20]}, flagged: 2);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(scan('Period 3'), findsOneWidget);
      await tester.tap(find.text('To check'));
      await settle(tester);
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, 1);
    });

    testWidgets('To check counts one class, even when Scan is on another', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'One': [20], 'Two': [20]}, flagged: 2);
      await tester.runAsync(() async {
        // Two's sheet comes last, and two of its students have none: Scan stays on Two.
        await db.addStudent(classListId: 2, studentId: '888', name: 'Absent');
        await db.addStudent(classListId: 2, studentId: '889', name: 'Absent too');
        await db.addSheet(quizId: id, classListId: 2, studentRowId: 2, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        await wereThere(db);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(scan('Two'), findsOneWidget);
      await tester.tap(find.text('To check'));
      await settle(tester);
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, 1);
    });

    testWidgets('no sheets to check: To check shows 0 and opens nothing', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Period 3': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(find.text('0'), findsOneWidget);
      await tester.tap(find.text('To check'));
      await settle(tester);
      expect(find.byType(ResultsScreen), findsNothing);
    });

    testWidgets('Change class picks the class Scan goes to', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'One': [20], 'Two': [20]}, absent: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: scanOverrides([]));
      await tester.tap(find.text('Scanning').last); // the footer's label: the first is the meta row's pill
      await settle(tester);
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('One')));
      await settle(tester);
      expect(scan('One'), findsOneWidget);
      await tester.tap(scan('One'));
      await settle(tester);
      expect(tester.widget<ScanScreen>(find.byType(ScanScreen)).classListId, 1);
    });

    testWidgets('a long class name ellipsizes beside the scan button and is read out whole', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      const long = 'Grade 8 Section Malunggay of the Afternoon Shift Year Two';
      final id = await statsQuiz(tester, db, {long: [20]}, flagged: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      expect(tester.takeException(), isNull);
      final label = tester.widget<Text>(find.text(long).last);
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(find.bySemanticsLabel('Class to scan: $long'), findsOneWidget);
      expect(scan(long), findsOneWidget);
      handle.dispose();
    });
  });

  group('the options sheet', () {
    testWidgets('lists what the canvas does, with real counts', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20, 18]}, absent: 3);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      expect(find.descendant(of: find.byType(QuizOptionsSheet), matching: find.text('Stats')), findsOneWidget);
      expect(find.descendant(of: find.byType(QuizOptionsSheet), matching: find.text('20')), findsOneWidget);
      expect(find.descendant(of: find.byType(QuizOptionsSheet), matching: find.text('2/5')), findsOneWidget);
      expect(find.byTooltip('2 of 5 sheets scanned'), findsOneWidget);
      expect(find.text('Edit quiz'), findsOneWidget);
      expect(find.text('Print sheets'), findsOneWidget);
      expect(find.bySemanticsLabel('Print sheets, 3 students have not handed one in'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      expect(find.bySemanticsLabel('Duplicate for another class, copies the questions and the key'), findsOneWidget);
      expect(find.text('Export results'), findsOneWidget);
      expect(find.text('Delete quiz'), findsOneWidget);
      expect(find.text('Removes 2 scanned sheets'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      await expectGuidelines(tester);

      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      handle.dispose();
      expect(find.byType(QuizOptionsSheet), findsNothing);
      expect(find.byType(QuizScreen), findsOneWidget);
    });

    testWidgets('one reads in the singular', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]}, absent: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      expect(find.bySemanticsLabel('Print sheets, 1 student has not handed one in'), findsOneWidget);
      expect(find.text('Removes 1 scanned sheet'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('no sheets: nothing about handing in or deleting sheets, and no Export', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      expect(find.byTooltip('5 questions'), findsOneWidget);
      expect(find.text('Print sheets'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('handed')), findsNothing);
      expect(find.textContaining('Removes'), findsNothing);
      expect(find.text('Export results'), findsNothing);
    });

    testWidgets('Edit opens Edit quiz', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      await _tap(tester, 'Edit quiz');
      expect(find.byType(QuizOptionsSheet), findsNothing);
      expect(find.byType(EditQuizScreen), findsOneWidget);
    });

    testWidgets('Print again prints', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      final printed = <String>[];
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
      ]);
      await _options(tester);
      await _tap(tester, 'Print sheets');
      expect(printed, ['Stats']);
      expect(find.byType(QuizOptionsSheet), findsNothing);
    });

    testWidgets('Duplicate opens New quiz filled in as "<name> (copy)"; nothing exists until it is saved', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await _options(tester);
      await _tap(tester, 'Duplicate');

      expect(find.byType(NewQuizScreen), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const ValueKey('quiz-name'))).controller!.text, 'Stats (copy)');
      expect((await tester.runAsync<List<Quiz>>(db.allQuizzes))!.map((q) => q.id), [id]);

      await tapFooter(tester, 'Create quiz'); // the key is copied, so Create quiz prints it (Save draft is gone)
      final copy = (await tester.runAsync<List<Quiz>>(db.allQuizzes))!.singleWhere((q) => q.id != id);
      expect(copy.name, 'Stats (copy)');
      expect(copy.keyJson, isNotNull); // the key comes with it
      expect(await tester.runAsync(() => db.sheetsFor(copy.id)), isEmpty);
      expect(await tester.runAsync(() => db.sheetsFor(id)), hasLength(1));
    });

    testWidgets('a duplicate whose questions change does not keep the old key', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await _options(tester);
      await _tap(tester, 'Duplicate');
      await _tap(tester, 'T / F');
      await tapFooter(tester, 'Create quiz');
      final copy = (await tester.runAsync<List<Quiz>>(db.allQuizzes))!.singleWhere((q) => q.id != id);
      expect(templateOf(copy).question('q1').answerType, 'true_false');
      expect(copy.keyJson, isNull); // a key for A to D would mark every True / False answer wrong
    });

    testWidgets('closing a duplicate makes nothing and returns to the original', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1800);
      await _options(tester);
      await _tap(tester, 'Duplicate');
      await tester.tap(find.byTooltip('Close and discard'));
      await settle(tester);
      expect(find.byType(NewQuizScreen), findsNothing);
      expect(tester.widget<QuizScreen>(find.byType(QuizScreen)).quizId, id);
      expect((await tester.runAsync<List<Quiz>>(db.allQuizzes))!.map((q) => q.id), [id]);
    });

    testWidgets('a quiz with no stored questions offers no Edit, Duplicate or Add, but can be deleted', (tester) async {
      final db = testDb(tester);
      final id = await tester.runAsync(() async {
        final id = await db.nextTemplateId();
        await db.addQuiz(
            id: id,
            name: 'Old',
            templateJson: jsonEncode(layoutSheet({'id': id, 'name': 'Old', 'sections': [{...abcd, 'count': 5}]})));
        return id;
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id!), height: 1000);
      expect(find.byTooltip('Add a class'), findsNothing);
      await _options(tester);
      expect(find.text('Edit quiz'), findsNothing);
      expect(find.text('Duplicate'), findsNothing);
      await _tap(tester, 'Delete quiz');
      expect(find.byType(DeleteQuizSheet), findsOneWidget);
    });
  });

  group('export', () {
    testWidgets('one class with sheets opens its Results', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      await _tap(tester, 'Export results');
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, 1);
    });

    testWidgets('several classes with sheets ask which', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'One': [20], 'Two': [20]});
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [...await db.classesOf(id), await db.addClassList('Empty')]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await _options(tester);
      await _tap(tester, 'Export results');
      expect(find.text('Export which class?'), findsOneWidget);
      expect(find.descendant(of: find.byType(SimpleDialog), matching: find.text('Empty')), findsNothing);
      await _guidelinesAtPhonePixels(tester);
      await tester.tap(find.descendant(of: find.byType(SimpleDialog), matching: find.text('Two')));
      await settle(tester);
      expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, 2);
    });
  });

  group('the delete sheet', () {
    Future<void> open(WidgetTester tester) async {
      await _options(tester);
      await _tap(tester, 'Delete quiz');
    }

    testWidgets('shows real counts and warns about classes not scanned', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Malunggay': [20, 18, 16]});
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [...await db.classesOf(id), await db.addClassList('Kamagong')]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      expect(find.text('Delete Stats?'), findsOneWidget);
      expect(find.text('This cannot be undone. The quiz, its answer key and every sheet scanned for it are deleted.'), findsOneWidget);
      Finder value(String label) => find.descendant(
          of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first, matching: find.byType(Text));
      expect(tester.widget<Text>(value('Scanned sheets').last).data, '3');
      expect(tester.widget<Text>(value('Student summaries to redo').last).data, '3');
      expect(tester.widget<Text>(value('Classes affected').last).data, 'Malunggay, Kamagong');
      expect(find.text('Kamagong has not been scanned yet. Deleting now also cancels the quiz for them.'), findsOneWidget);
      expect(find.text('Export the results first if you might need the scores later.'), findsOneWidget);
      expect(find.text('Export results first'), findsOneWidget);
      expect(find.text('Keep this quiz'), findsOneWidget);
      expect(find.text('Delete quiz and 3 sheets'), findsOneWidget);
      await _guidelinesAtPhonePixels(tester);
    });

    testWidgets('no class still unscanned: no note', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Malunggay': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      expect(find.textContaining('has not been scanned'), findsNothing);
      expect(find.text('Delete quiz and 1 sheet'), findsOneWidget);
    });

    testWidgets('two classes unscanned are both named', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Malunggay': [20]});
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [...await db.classesOf(id), await db.addClassList('Kamagong'), await db.addClassList('Narra')]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      expect(find.text('Kamagong and Narra have not been scanned yet. Deleting now also cancels the quiz for them.'), findsOneWidget);
    });

    testWidgets('no sheets: the button says Delete quiz, and no export', (tester) async {
      final db = testDb(tester);
      final id = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      expect(find.widgetWithText(OutlinedButton, 'Delete quiz'), findsOneWidget);
      expect(find.text('Export results first'), findsNothing);
      expect(find.textContaining('Export the results first'), findsNothing);
    });

    testWidgets('Keep this quiz deletes nothing', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      await _tap(tester, 'Keep this quiz');
      expect(find.byType(DeleteQuizSheet), findsNothing);
      expect(find.byType(QuizScreen), findsOneWidget);
      expect(await tester.runAsync(() => db.getQuiz(id)), isNotNull);
    });

    testWidgets('Export results first opens Results and keeps the quiz', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20]});
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
      await open(tester);
      await _tap(tester, 'Export results first');
      expect(find.byType(ResultsScreen), findsOneWidget);
      expect(find.byType(DeleteQuizSheet), findsNothing);
      expect(await tester.runAsync(() => db.getQuiz(id)), isNotNull);
    });

    testWidgets('Delete quiz and N sheets removes it and returns Home', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'A': [20, 18], 'B': []}); // two classes: the row opens the quiz, not Results
      final other = await seedQuiz(tester, db, 'Other', [{...abcd, 'count': 5}]);
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 11, 5)), height: 1000);
      await _tap(tester, 'Stats');
      await open(tester);
      await _tap(tester, 'Delete quiz and 2 sheets');
      expect(find.byType(QuizScreen), findsNothing);
      expect(find.byType(QuizzesScreen), findsOneWidget);
      expect(find.text('Stats'), findsNothing);
      expect(await tester.runAsync(() => db.getQuiz(id)), isNull);
      expect(await tester.runAsync(() => db.sheetsFor(id)), isEmpty);
      expect(await tester.runAsync(() => db.getQuiz(other)), isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('changing the pass mark in Edit updates Results', (tester) async {
    final db = testDb(tester);
    await statsQuiz(tester, db, {'Malunggay': [15, 14], 'Other': []}); // 72.5: passes at 70, below at 75
    await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 11, 5)), height: 1000);
    await _tap(tester, 'Stats');
    await _tapRow(tester, 'Malunggay');
    expect(find.text('2/2', findRichText: true), findsNWidgets(2));
    await tester.pageBack();
    await settle(tester);

    await _options(tester);
    await _tap(tester, 'Edit quiz');
    await openQuizSettings(tester); // the pass mark lives there
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Custom')));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('custom-pass')), '75');
    await settle(tester);
    await tapFooter(tester, 'Save changes');
    await _tap(tester, 'Save and re-score');

    await _tapRow(tester, 'Malunggay');
    expect(find.text('1/2', findRichText: true), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack();
    await settle(tester);
  });

  testWidgets('a new key re-scores the class on Results', (tester) async {
    final db = testDb(tester);
    final id = await statsQuiz(tester, db, {'A': [20]});
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 1000);
    await tester.runAsync(() => db.setKey(id, jsonEncode({'questions': {for (var q = 1; q <= 20; q++) 'q$q': {'answer': q <= 10 ? 'A' : 'B'}}})));
    await settle(tester);
    await _tapRow(tester, 'A');
    expect(find.text('50%'), findsOneWidget);
  });

  for (final (brightness, name) in [(Brightness.light, 'quiz_screen'), (Brightness.dark, 'quiz_screen_dark')]) {
    testWidgets('golden: two classes, sheets to check, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Grade 8 Malunggay': [20, 12, 16, 18]}, flagged: 1, absent: 2);
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [...await db.classesOf(id), await db.addClassList('Grade 8 Kamagong')]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: brightness);
      await expectGuidelines(tester);
      await expectLater(find.byType(QuizScreen), matchesGoldenFile('goldens/$name.png'));
    });

    testWidgets('golden: options sheet, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Grade 8 Malunggay': [20, 12, 16, 18]}, absent: 2);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: brightness);
      await _options(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_options.png'));
    });

    testWidgets('golden: delete sheet, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Grade 8 Malunggay': [20, 12, 16, 18]});
      await tester.runAsync(() async {
        await db.setQuizClasses(id, [...await db.classesOf(id), await db.addClassList('Grade 8 Kamagong')]);
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: brightness);
      await _options(tester);
      await _tap(tester, 'Delete quiz');
      await expectGuidelines(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_delete.png'));
    });
  }

  testWidgets('golden: nothing scanned yet shows the sheet, dark', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    await tester.runAsync(() => db.markPrinted(id));
    await pumpScreen(tester, db, QuizScreen(quizId: id), height: 800, brightness: Brightness.dark);
    await settlePreview(tester);
    await expectLater(find.byType(QuizScreen), matchesGoldenFile('goldens/quiz_screen_empty_dark.png'));
  });

  for (final (what, section, answer) in const <(String, Map<String, dynamic>, Object)>[
    ('rating-scale', {'type': 'ordinal_scale', 'min': 1, 'max': 5, 'count': 3}, '4'),
    ('grid', {'type': 'matrix', 'rows': ['Clear', 'Fair'], 'columns': ['Yes', 'No']}, ['Yes', 'No']),
  ]) {
    testWidgets('a $what quiz has nothing to look closer at, and its page still opens to Options and Delete', (tester) async {
      final db = testDb(tester);
      final id = await tester.runAsync(() async {
        final id = await createQuiz(db, {'name': 'Survey', 'sections': [section]});
        final t = templateOf((await db.getQuiz(id))!);
        // What Save key writes for questions that are recorded, not scored.
        await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (final q in t.questions) q.id: {'scoring': 'record_only'}}}));
        final list = await db.addClassList('A');
        await db.setQuizClasses(id, [list]);
        final row = await db.addStudent(classListId: list, studentId: '1', name: 'S');
        await db.addSheet(
            quizId: id,
            classListId: list,
            studentRowId: row,
            responsesJson: jsonEncode({for (final q in t.questions) q.id: answer}),
            flagsJson: '[]',
            resolvedJson: '{}');
        return id;
      });
      await pumpScreen(tester, db, QuizScreen(quizId: id!), height: 1000);
      expect(tester.takeException(), isNull);
      expect(find.text('Survey'), findsOneWidget);
      expect(find.text('Item analysis'), findsNothing);
      await _options(tester);
      await _tap(tester, 'Delete quiz');
      expect(find.byType(DeleteQuizSheet), findsOneWidget);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('large text, ${brightness.name}: no overflow and guidelines hold, sheets too', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final id = await statsQuiz(tester, db, {'Grade 8 Malunggay': [20, 12], 'Grade 8 Kamagong': [15]}, flagged: 1, absent: 1);
      await pumpScreen(tester, db, QuizScreen(quizId: id), height: 640, brightness: brightness);
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
      await _options(tester);
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
      await _tap(tester, 'Delete quiz');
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
