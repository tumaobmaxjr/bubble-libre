import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/item_analysis_screen.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/widgets/camera_pane.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

Finder inRow(String qid, Finder f) => find.descendant(of: find.byKey(ValueKey('key-$qid')), matching: f);

bool saveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save key')).onPressed != null;

void main() {
  setUpAll(loadBundledFont);

  /// One sheet per string in [answers], each string being q1, q2... in turn; '-' is left blank.
  Future<int> scanned(WidgetTester tester, AppDb db, int quiz, List<String> answers, {String list = 'Grade 8 Rizal'}) async =>
      (await tester.runAsync(() async {
        final l = await db.addClassList(list);
        var n = 0;
        for (final a in answers) {
          final s = await db.addStudent(classListId: l, studentId: '$list${++n}', name: 'S$n');
          await db.addSheet(
              quizId: quiz,
              classListId: l,
              studentRowId: s,
              responsesJson: jsonEncode({
                'student_id': '$list$n',
                for (var i = 0; i < a.length; i++) 'q${i + 1}': a[i] == '-' ? null : a[i],
              }),
              flagsJson: '[]',
              resolvedJson: '{}');
        }
        return l;
      }))!;

  Map<String, Object?> keyOf(String letters) => {
        'questions': {for (var i = 0; i < letters.length; i++) 'q${i + 1}': {'answer': letters[i]}}
      };

  BoxDecoration? deco(WidgetTester tester, String qid) =>
      tester.widget<Container>(find.byKey(ValueKey('key-$qid'))).decoration as BoxDecoration?;

  testWidgets('rows are ruled with hairlines and have no tone step', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    for (final q in ['q1', 'q2', 'q3']) {
      expect(deco(tester, q)?.color, isNull);
      expect((deco(tester, q)?.border as Border).top.color, Palette.light.hairline);
    }
  });

  testWidgets('tapping C on Q7 sets it and Save key stores it', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: keyOf('A' * 20));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    final a = inRow('q7', find.text('A')), c = inRow('q7', find.text('C'));
    await tester.dragUntilVisible(c, find.byType(ListView), const Offset(0, -150));
    await tester.ensureVisible(c);
    await settle(tester);
    await tester.tap(a); // drop A, then pick C
    await settle(tester);
    await tester.tap(c);
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions']['q7'], {'answer': 'C'});
    expect(key['questions']['q6'], {'answer': 'A'});
  });

  testWidgets('the header shows the quiz, the eyebrow and how many answers are set', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz, start: KeyStart.typeIn), height: 800);
    expect(find.text('ANSWER KEY'), findsOneWidget);
    expect(find.text('Math Quiz 3'), findsOneWidget);
    expect(find.text('0 / 20'), findsOneWidget);
    expect(find.text('Tap the correct letter'), findsOneWidget);
    expect(find.text('All 20 questions'), findsOneWidget);
    await tester.tap(inRow('q1', find.text('B')));
    await settle(tester);
    expect(find.text('1 / 20'), findsOneWidget);
  });

  testWidgets('100 / 100 stays on one line on a 360 dp phone', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'options', 'options': 3, 'count': 100}], key: {
      'questions': {for (var q = 1; q <= 100; q++) 'q$q': {'answer': 'A'}}
    });
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(tester.renderObject<RenderBox>(find.text('100 / 100')).size.height, lessThan(40));
  });

  testWidgets('a short quiz has no scroll hint', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 10}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz, start: KeyStart.typeIn), height: 800);
    expect(find.textContaining('Scroll for'), findsNothing);
  });

  testWidgets('the letter spread counts the key, as it changes', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 20}], key: keyOf('ADBCABCDACADBCABADCA'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.text('A7 · B4 · C5 · D4'), findsOneWidget);
    await tester.tap(inRow('q1', find.text('A')));
    await settle(tester);
    await tester.tap(inRow('q1', find.text('B')));
    await settle(tester);
    expect(find.text('A6 · B5 · C5 · D4'), findsOneWidget);
  });

  testWidgets('the letter spread follows the choices of a True/False quiz', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'true_false', 'count': 3}], key: keyOf('TFT'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.text('T2 · F1'), findsOneWidget);
  });

  testWidgets('the letter spread leaves out numbers and rankings, and counts each multi-select letter', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [
      {'type': 'multi_select', 'options': 3, 'count': 1},
      {'type': 'numerical', 'digits': 2},
      {'type': 'ranking', 'items': ['Math', 'Reading']},
    ], key: {
      'questions': {
        'q1': {'answer': ['A', 'C']},
        'q2': {'answer': '12'},
        'q3': {'answer': ['Math', 'Reading']},
      }
    });
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.text('A1 · B0 · C1'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('each row offers the question\'s real choices, also on a narrow phone', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [
      {'type': 'true_false', 'count': 1},
      {'type': 'options', 'options': 3, 'count': 1},
      {...abcd, 'count': 1},
      {'type': 'options', 'options': 5, 'count': 1},
    ], key: keyOf('TAAA'));
    await scanned(tester, db, quiz, ['FBBB', 'FBBB', 'TBBB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 900);
    List<String> letters(String qid) =>
        [for (final t in tester.widgetList<Text>(inRow(qid, find.byKey(const ValueKey('pill'))))) t.data!];
    expect(letters('q1'), ['T', 'F']);
    expect(letters('q2'), ['A', 'B', 'C']);
    expect(letters('q3'), ['A', 'B', 'C', 'D']);
    expect(letters('q4'), ['A', 'B', 'C', 'D', 'E']);
    await expectGuidelines(tester);
    tester.view.physicalSize = const Size(320, 900);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(letters('q4'), ['A', 'B', 'C', 'D', 'E']);
  });

  group('five letters stand in a row, like four', () {
    const sections = [
      {...abcd, 'count': 1},
      {'type': 'options', 'options': 5, 'count': 4},
      {'type': 'multi_select', 'options': 5, 'count': 1},
    ];
    const key = {
      'questions': {
        'q1': {'answer': 'A'}, 'q2': {'answer': 'B'}, 'q3': {'answer': 'E', 'points': 2}, 'q4': {'answer': 'C', 'points': 0.5}, 'q5': {'answer': 'D'},
        'q6': {'answer': ['A', 'E']},
      }
    };
    List<Offset> pills(WidgetTester tester, String qid) {
      final f = inRow(qid, find.byKey(const ValueKey('pill')));
      return [for (var i = 0; i < f.evaluate().length; i++) tester.getCenter(f.at(i))];
    }

    void inOneRow(WidgetTester tester, String qid) {
      final c = pills(tester, qid);
      expect(c, hasLength(5));
      for (var i = 1; i < 5; i++) {
        expect(c[i].dy, c[0].dy, reason: '$qid, letter ${i + 1}');
        expect(c[i].dx - c[i - 1].dx, greaterThanOrEqualTo(48), reason: '$qid, letter ${i + 1}');
      }
    }

    Finder chip(String qid) => find.byKey(ValueKey('points-$qid'));
    double chipY(WidgetTester tester, String qid) => tester.getCenter(chip(qid)).dy;

    testWidgets('with the points beside them', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', sections, key: key);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 900); // 360 wide
      for (final q in ['q2', 'q3', 'q4', 'q5', 'q6']) {
        inOneRow(tester, q);
      }
      expect(pills(tester, 'q1').map((c) => c.dx), [82, 132, 182, 232]); // four letters stay where they were
      for (final q in ['q2', 'q3', 'q4', 'q5', 'q6']) {
        expect(chipY(tester, q), pills(tester, q).first.dy, reason: q);
      }
      expect(tester.getSize(find.byKey(const ValueKey('key-q2'))).height, tester.getSize(find.byKey(const ValueKey('key-q1'))).height);
      await expectGuidelines(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_five_letters.png'));
    });

    testWidgets('and + stays under the finger while the points change', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', sections, key: key);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 900);
      await tester.tap(chip('q2'));
      await settle(tester);
      final plus = tester.getCenter(find.byTooltip('More points for question 2'));
      for (final points in ['1.5 pt', '2 pt', '2.5 pt']) {
        await tester.tapAt(plus);
        await settle(tester);
        expect(inRow('q2', find.text(points)), findsOneWidget);
        expect(tester.getCenter(find.byTooltip('More points for question 2')), plus, reason: points);
      }
    });

    testWidgets('and four letters too when the text is a little larger', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.15;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', sections, key: key);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 900);
      final c = pills(tester, 'q1');
      expect({for (final o in c) o.dy, chipY(tester, 'q1')}, hasLength(1));
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
    });

    testWidgets('and every question alike, also Q20 and Q40, whose numbers are wider', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [
        {'type': 'options', 'options': 5, 'count': 50, 'points': 2},
      ], key: {
        'questions': {'q1': {'answer': 'A'}}
      });
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 6000);
      expect(inRow('q40', find.text('2 pt')), findsOneWidget);
      for (var i = 1; i <= 50; i++) {
        expect(pills(tester, 'q$i').first.dx, pills(tester, 'q1').first.dx, reason: 'q$i');
        expect(chipY(tester, 'q$i'), pills(tester, 'q$i').first.dy, reason: 'q$i');
      }
    });

    testWidgets('and the points go under them when there is no room', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', sections, key: key);
      await scanned(tester, db, quiz, ['AAEBC', 'AACBC', 'BBECC']);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 1400);
      final hard = [for (final q in ['q2', 'q3', 'q4', 'q5', 'q6']) if (inRow(q, find.textContaining('\nright')).evaluate().isNotEmpty) q];
      expect(hard, isNotEmpty);
      for (final q in hard) {
        inOneRow(tester, q);
        expect(chipY(tester, q), greaterThan(pills(tester, q).first.dy + 40));
        expect(tester.getRect(chip(q)).right, 340, reason: q); // still at the side
      }
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(320, 1400);
      await settle(tester);
      for (final q in ['q1', 'q2', 'q6']) {
        expect(tester.getRect(chip(q)).right, 300, reason: q);
        expect(pills(tester, q).first.dx, lessThan(90), reason: q);
      }
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);

      tester.view.physicalSize = const Size(360, 2400);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await expectGuidelines(tester);
    });
  });

  testWidgets('a selected letter is said to be checked', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 1}], key: keyOf('B'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(tester.getSemantics(inRow('q1', find.text('B'))), matchesSemantics(
      label: 'B', hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true,
      isFocusable: true, hasTapAction: true, hasFocusAction: true,
    ));
    handle.dispose();
  });

  testWidgets('the two hardest questions are marked with how many got them right', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 4}], key: keyOf('AAAA'));
    // q1 all right, q2 1 of 4, q3 2 of 4, q4 3 of 4
    await scanned(tester, db, quiz, ['AAAA', 'ABAA', 'ABBA', 'A-BB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(inRow('q2', find.text('1 of 4\nright')), findsOneWidget);
    expect(inRow('q3', find.text('2 of 4\nright')), findsOneWidget);
    expect(find.textContaining('\nright'), findsNWidgets(2));
    final hard = deco(tester, 'q2')!;
    expect(hard.color, Palette.light.note);
    expect((hard.border as Border).left.color, Palette.light.needsYou);
    expect(deco(tester, 'q1')?.color, isNull);
    expect(deco(tester, 'q4')?.color, isNull);
    await expectGuidelines(tester);
  });

  testWidgets('ties for hardest go to the earliest question; a question everyone got right is never hard', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AAA'));
    await scanned(tester, db, quiz, ['ABA']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(inRow('q2', find.text('0 of 1\nright')), findsOneWidget);
    expect(find.textContaining('\nright'), findsOneWidget);
    expect(find.textContaining('Yellow rows'), findsOneWidget);
  });

  testWidgets('with no sheets there is no note, no hard row and no Item analysis', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AAA'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.textContaining('Changing a letter'), findsNothing);
    expect(find.textContaining('\nright'), findsNothing);
    expect(find.text('Item analysis'), findsNothing);
    expect(find.text('Re-scores'), findsNothing); // nothing scanned, nothing to re-score
  });

  testWidgets('the note and Re-scores count the sheets; one sheet reads in the singular', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AA'));
    await scanned(tester, db, quiz, ['AB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.text('Changing a letter re-scores the 1 sheet already scanned. Yellow rows were missed most by this class.'),
        findsOneWidget);
  });

  testWidgets('sheets from two classes: the note says these classes', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AA'));
    await scanned(tester, db, quiz, ['AB']);
    await scanned(tester, db, quiz, ['AB'], list: 'Grade 8 Luna');
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.text('Changing a letter re-scores the 2 sheets already scanned. Yellow rows were missed most by these classes.'),
        findsOneWidget);
    expect(find.text('1 of 2\nright'), findsNothing);
    expect(find.text('0 of 2\nright'), findsOneWidget);
  });

  testWidgets('sheets but no key yet: the note has no yellow rows to speak of', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}]);
    await scanned(tester, db, quiz, ['AB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz, start: KeyStart.typeIn), height: 800);
    expect(find.text('Changing a letter re-scores the 1 sheet already scanned.'), findsOneWidget);
    expect(find.text('Item analysis'), findsNothing);
  });

  group('saving a changed key', () {
    Future<void> change(WidgetTester tester) async {
      final c = inRow('q2', find.text('C'));
      await tester.scrollUntilVisible(c, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(inRow('q2', find.text('A'))); // drop A, then pick C
      await settle(tester);
      await tester.tap(c);
      await settle(tester);
      await tester.tap(find.text('Save key'));
      await settle(tester);
    }

    testWidgets('with scanned sheets, Save these changes? comes first; Keep editing saves nothing', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AAA'));
      await scanned(tester, db, quiz, ['AB-', 'AAA']);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
      await change(tester);
      expect(find.text('Save these changes?'), findsOneWidget);
      expect(find.textContaining('Q2 A', findRichText: true), findsOneWidget);
      expect(find.text('This re-scores 2 sheets and changes their summaries.'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await settle(tester);
      expect(find.byType(KeyScreen), findsOneWidget);
      expect(jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!)['questions']['q2']['answer'], 'A');
      await tester.tap(find.text('Save key'));
      await settle(tester);
      await tester.tap(find.text('Save and re-score'));
      await settle(tester);
      expect(jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!)['questions']['q2']['answer'], 'C');
    });

    testWidgets('with no scanned sheets it saves at once, and says nothing of re-scoring', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AAA'));
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
      expect(find.textContaining('re-score'), findsNothing);
      await change(tester);
      expect(find.text('Save these changes?'), findsNothing);
      expect(jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!)['questions']['q2']['answer'], 'C');
    });

    testWidgets('saving a key nobody changed does not ask', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AAA'));
      await scanned(tester, db, quiz, ['AAA']);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
      await tester.tap(find.text('Save key'));
      await settle(tester);
      expect(find.text('Save these changes?'), findsNothing);
    });
  });

  group('Print answer key', () {
    testWidgets('is hidden until a key is saved', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}]);
      await pumpScreen(tester, db, KeyScreen(quizId: quiz, start: KeyStart.typeIn), height: 800);
      expect(find.byTooltip('Print answer key'), findsNothing);
    });

    testWidgets('unsaved letters are not printed as the key: it asks to save first', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('ABC'));
      final printed = <String>[];
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
      ]);
      await tester.tap(inRow('q1', find.text('D')));
      await settle(tester);
      await tester.tap(find.byTooltip('Print answer key'));
      await settle(tester);
      expect(find.text('Save the key first, then print it.'), findsOneWidget);
      expect(printed, isEmpty);
    });

    testWidgets('a key with a letter still to fix is not printed either', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('AB')); // Q3 has no answer
      final printed = <String>[];
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
      ]);
      await tester.tap(find.byTooltip('Print answer key'));
      await settle(tester);
      expect(find.text('Save the key first, then print it.'), findsOneWidget);
      expect(printed, isEmpty);
    });

    testWidgets('opens the print dialog with a PDF of the key', (tester) async {
      final db = testDb(tester);
      final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 3}], key: keyOf('ABC'));
      final printed = <(Uint8List, String)>[];
      await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add((pdf, name));
          return true;
        }),
      ]);
      await tester.tap(find.byTooltip('Print answer key'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await settle(tester);
      expect(printed, hasLength(1));
      expect(String.fromCharCodes(printed.single.$1.sublist(0, 5)), '%PDF-');
      expect(printed.single.$2, 'Quiz answer key');
    });
  });

  testWidgets('Item analysis opens the item analysis of the class', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AA'));
    await scanned(tester, db, quiz, ['AB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Item analysis'));
    await settle(tester);
    expect(tester.widget<ItemAnalysisScreen>(find.byType(ItemAnalysisScreen)).classListId, 1);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
  });

  testWidgets('Scan key sheet in the footer replaces what was typed with what was read', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AA'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800,
        overrides: scanOverrides([() => outcome(quiz: quiz, '000000', {'q1': 'C', 'q2': 'D'})]));
    await openKeyCamera(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('A0 · B0 · C1 · D1'), findsOneWidget);
  });

  testWidgets("the key camera's guide is the shape of the quiz's sheet", (tester) async {
    final db = testDb(tester);
    final quiz = (await tester.runAsync(() => createQuiz(db, {'name': 'Quiz', 'paper': 'letter', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 2}]})))!;
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: scanOverrides([]));
    await openKeyCamera(tester);
    final guide = tester.widget<CameraPane>(find.byType(CameraPane)).guide!;
    expect(guide.widthMm / guide.heightMm, closeTo(215.9 / 279.4, 1e-9));
  });

  testWidgets('questions with no answer are counted under the title', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz, start: KeyStart.typeIn), height: 800);
    expect(find.text('2 with no answer'), findsOneWidget);
    expect(find.text('Quiz'), findsOneWidget);
  });

  testWidgets('a key photo from the phone fills the key like a shot', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
      ...scanOverrides([() => outcome(quiz: quiz, '000000', {'q1': 'B', 'q2': 'C'})]),
      pickPhotoProvider.overrideWithValue(() async => Uint8List.fromList([1])),
    ]);
    await openKeyCamera(tester);
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('scanned key: unclear marks are "? tap to fix" and block Save key until fixed', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 1200, overrides: scanOverrides([
      () => outcome(quiz: quiz, '000000', {'q1': 'A', 'q2': 'B', 'q3': null, 'q4': 'C', 'q5': 'D'},
          flags: [Flag(questionId: 'q4', reason: 'erased', cells: [(0, 2), (0, 1)], suggestion: 'C')]),
    ]));
    await openKeyCamera(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);

    expect(inRow('q3', find.text('No answer · everyone gets the point')), findsOneWidget); // blank: no mark to check
    expect(inRow('q4', find.text('? tap to fix')), findsOneWidget);
    expect(find.text('? tap to fix'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    await expectGuidelines(tester);

    await tester.tap(inRow('q3', find.text('A')));
    await settle(tester);
    expect(saveEnabled(tester), isFalse);
    expect(inRow('q3', find.text('No answer · everyone gets the point')), findsNothing);
    await tester.tap(inRow('q4', find.text('Keep C')));
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    expect(saveEnabled(tester), isTrue);

    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['template_id'], quiz);
    expect(key['questions'], {
      'q1': {'answer': 'A'},
      'q2': {'answer': 'B'},
      'q3': {'answer': 'A'},
      'q4': {'answer': 'C'},
      'q5': {'answer': 'D'},
    });
  });

  testWidgets('the key screen meets the guidelines in dark mode', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    // tall enough that no row is half under the bottom bar: the contrast check samples a clipped letter badly
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 1200, brightness: Brightness.dark);
    await expectGuidelines(tester);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await expectGuidelines(tester);
  });

  testWidgets('type it in: blank questions show No answer and Save key works', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'true_false', 'count': 2}, {'type': 'multi_select', 'options': 3, 'count': 1}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    expect(find.text('No answer · everyone gets the point'), findsNWidgets(3));
    expect(saveEnabled(tester), isTrue);
    await tester.tap(inRow('q1', find.text('T')));
    await tester.tap(inRow('q2', find.text('F')));
    await tester.tap(inRow('q3', find.text('A')));
    await tester.tap(inRow('q3', find.text('C')));
    await settle(tester);
    expect(saveEnabled(tester), isTrue);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {
      'q1': {'answer': 'T'},
      'q2': {'answer': 'F'},
      'q3': {'answer': ['A', 'C']},
    });
  });

  testWidgets('a typed number counts without pressing Enter', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'numerical', 'digits': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField), '205');
    await settle(tester);
    expect(saveEnabled(tester), isTrue);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {'q1': {'answer': '205'}});
  });

  testWidgets('a typed number takes digits only, at most the question\'s digit count', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'numerical', 'digits': 3}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField), '1.5e42');
    await settle(tester);
    expect(find.text('154'), findsOneWidget);
  });

  testWidgets('a ranking is chosen with bubbles, an item per row, and must use every item once', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [
      {'type': 'ranking', 'items': ['Math', 'Reading', 'Science']}
    ]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    expect(find.byType(TextFormField), findsNothing);
    Future<void> rank(String item, int pos) async {
      await tester.tap(find.byKey(ValueKey('rank-q1-$item-$pos')));
      await settle(tester);
    }

    await rank('Science', 1);
    await rank('Math', 2);
    expect(saveEnabled(tester), isFalse);
    await rank('Reading', 2); // takes position 2 from Math
    expect(saveEnabled(tester), isFalse);
    await rank('Math', 3);
    expect(saveEnabled(tester), isTrue);
    await expectGuidelines(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final key = jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map;
    expect(key['questions'], {'q1': {'answer': ['Science', 'Reading', 'Math']}});
  });

  testWidgets('the key sheet is captured by itself once it is steady', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800,
        overrides: scanOverrides([() => outcome(quiz: quiz, '000000', {'q1': 'A', 'q2': 'B', 'q3': 'C', 'q4': 'C', 'q5': 'D'})],
            auto: [Uint8List.fromList([1])]));
    await openKeyCamera(tester);
    expect(find.text('? tap to fix'), findsNothing);
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('a refused shutter photo of the key re-arms the camera', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 5}]);
    final camera = FakeCaptureSource(Uint8List(0));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800, overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await openKeyCamera(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.textContaining("Can't read this sheet"), findsOneWidget);
    expect(find.text('retake it, please'), findsNothing); // no engine words
    expect(camera.rearms, 1);
  });

  // Points and the ways to score (spec 2026-12-14, revised 2026-12-15 after the phone check).
  Future<Map> savedKey(WidgetTester tester, AppDb db, int quiz) async =>
      (jsonDecode((await tester.runAsync(() => db.getQuiz(quiz)))!.keyJson!) as Map)['questions'] as Map;

  const selectAll = {'type': 'multi_select', 'options': 4};

  testWidgets('saving keeps the points and rule of an item that did not change', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...selectAll, 'count': 2}], key: {
      'questions': {'q1': {'answer': ['A', 'B'], 'points': 2, 'scoring': 'partial'}, 'q2': {'answer': ['A']}}
    });
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(inRow('q2', find.text('C')));
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    final k = await savedKey(tester, db, quiz);
    expect(k['q1'], {'answer': ['A', 'B'], 'points': 2, 'scoring': 'partial'});
    expect(k['q2'], {'answer': ['A', 'C']});
  });

  testWidgets('two letters on a choose-one item are both right, and both show picked', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 1}], key: keyOf('C'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(inRow('q1', find.text('B')));
    await settle(tester);
    bool picked(String l) => tester.widget<Text>(inRow('q1', find.text(l))).style?.color == Palette.light.paper;
    expect([picked('B'), picked('C'), picked('A')], [true, true, false]);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q1'], {'answer': ['B', 'C'], 'scoring': 'any_of'});
  });

  testWidgets('a tap on a picked letter drops it: no answer, everyone gets the point, asked before saving', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AB'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(inRow('q1', find.text('A')));
    await settle(tester);
    expect(inRow('q1', find.text('No answer · everyone gets the point')), findsOneWidget);
    expect(find.text('1 with no answer'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(find.text('Q1 has no answer. Everyone gets the point for it.'), findsOneWidget);
    await tester.tap(find.text('Go back'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q1'], {'answer': 'A'}, reason: 'Go back saves nothing');
    await tester.tap(find.text('Save key'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q1'], {'scoring': 'everyone'});
  });

  testWidgets('a true or false letter drops on a second tap too', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{'type': 'true_false', 'count': 1}], key: keyOf('T'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(inRow('q1', find.text('T')));
    await settle(tester);
    expect(inRow('q1', find.text('No answer · everyone gets the point')), findsOneWidget);
  });

  testWidgets('points on the row: + saves the item points, back to the section saves none', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2, 'points': 2}], key: keyOf('AB'));
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(inRow('q1', find.text('2 pt')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('points-q1')));
    await settle(tester);
    await tester.tap(find.byTooltip('More points for question 1'));
    await settle(tester);
    expect(inRow('q1', find.text('2.5 pt')), findsOneWidget);
    await tester.tapAt(const Offset(5, 5)); // close the menu
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q1'], {'answer': 'A', 'points': 2.5});
    await tester.tap(find.byKey(const ValueKey('points-q1')));
    await settle(tester);
    await tester.tap(find.byTooltip('Fewer points for question 1'));
    await settle(tester);
    await tester.tapAt(const Offset(5, 5)); // close the menu
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q1'], {'answer': 'A'});
  });

  testWidgets('How to score is only on select-all items, shown on the row and set from it', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 1}, {...selectAll, 'count': 1}], key: {
      'questions': {'q1': {'answer': 'A'}, 'q2': {'answer': ['A', 'B']}}
    });
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(find.byTooltip('How to score question 1'), findsNothing);
    expect(inRow('q2', find.text('All or nothing')), findsOneWidget, reason: 'the section rule, shown on the row');
    await tester.tap(find.byTooltip('How to score question 2'));
    await settle(tester);
    await tester.ensureVisible(find.text('Each letter right or wrong'));
    await tester.tap(find.text('Each letter right or wrong'));
    await settle(tester);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(inRow('q2', find.text('Each letter right or wrong')), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_item_tags.png'));
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect((await savedKey(tester, db, quiz))['q2'], {'answer': ['A', 'B'], 'scoring': 'partial_letters', 'options': 4});
  });

  testWidgets('an Everyone item shows No answer and saves as it was', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: {
      'questions': {'q1': {'scoring': 'everyone'}, 'q2': {'answer': 'B'}}
    });
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    expect(inRow('q1', find.text('No answer · everyone gets the point')), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
  });

  testWidgets('a points change alone re-scores through the save sheet', (tester) async {
    final db = testDb(tester);
    final quiz = await seedQuiz(tester, db, 'Quiz', [{...abcd, 'count': 2}], key: keyOf('AB'));
    await scanned(tester, db, quiz, ['AB']);
    await pumpScreen(tester, db, KeyScreen(quizId: quiz), height: 800);
    await tester.tap(find.byKey(const ValueKey('points-q1')));
    await settle(tester);
    await tester.tap(find.byTooltip('More points for question 1'));
    await settle(tester);
    await tester.tapAt(const Offset(5, 5)); // close the menu
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(find.text('Q1 scoring changed'), findsOneWidget);
  });
}
