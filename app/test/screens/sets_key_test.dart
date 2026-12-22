// The answer key of a quiz with sets: one tab each, an asterisk where a key is needed, all saved together (spec 2026-12-18).
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/key_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/widgets/set_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

Map<String, dynamic> _key(String letters) => {
      'questions': {for (final (i, l) in letters.split('').indexed) 'q${i + 1}': {'answer': l}}
    };

void main() {
  setUpAll(loadBundledFont);

  Future<(AppDb, int, List<QuizSet>)> quizWith(WidgetTester tester, int sets, {String? a, String? b, int count = 2}) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 4', [{...abcd, 'count': count}], key: a == null ? null : _key(a));
    final rows = (await tester.runAsync(() async {
      await db.setSetCount(id, sets);
      if (b != null) await db.setSetKey(id, 'B', jsonEncode(_key(b)));
      return db.setsOf(id);
    }))!;
    return (db, id, rows);
  }

  Future<Map<String, String?>> answers(WidgetTester tester, AppDb db, int id) async {
    final keys = (await tester.runAsync(() async => keysOf(db, (await db.getQuiz(id))!)))!;
    return {
      for (final l in keys.letters)
        l: keys.of(l) == null ? null : [for (final q in (keys.of(l)!['questions'] as Map).values) (q as Map)['answer'] ?? '-'].join()
    };
  }

  Finder pill(String q, String letter) => find.descendant(of: find.byKey(ValueKey('key-$q')), matching: find.text(letter));
  Set<String> starred(WidgetTester tester) => tester.widget<SetTabs>(find.byType(SetTabs)).needsKey;
  Future<void> tab(WidgetTester tester, String l) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Set $l')));
    await settle(tester);
  }

  testWidgets('a quiz with one set has no tabs and never mentions sets', (tester) async {
    final (db, id, _) = await quizWith(tester, 1, a: 'AB');
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 800);
    expect(find.byType(SetTabs), findsNothing);
    expect(find.textContaining('Set A'), findsNothing);
  });

  testWidgets('each tab has its own letters; the asterisk goes once a set has some; Save key saves every tab', (tester) async {
    final (db, id, _) = await quizWith(tester, 3, a: 'AB');
    await pumpScreen(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn), height: 800);
    expect(starred(tester), {'B', 'C'});
    expect(find.textContaining('needs a key'), findsOneWidget);
    await tab(tester, 'B');
    await tester.tap(pill('q1', 'C'));
    await settle(tester);
    await tester.tap(pill('q2', 'D'));
    await settle(tester);
    expect(starred(tester), {'C'});
    await tab(tester, 'A');
    await tester.tap(pill('q2', 'B')); // drop B
    await settle(tester);
    await tester.tap(pill('q2', 'A'));
    await settle(tester);
    await tab(tester, 'C'); // only looked at
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await answers(tester, db, id), {'A': 'AA', 'B': 'CD', 'C': null});
  });

  testWidgets('a question with no answer is asked about with its set', (tester) async {
    final (db, id, _) = await quizWith(tester, 2, a: 'AB');
    await pumpScreen(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn, set: 'B'), height: 800);
    await tester.tap(pill('q1', 'C'));
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(find.text('Set B Q2 has no answer. Everyone gets the point for it.'), findsOneWidget);
  });

  testWidgets('a set with one letter tapped still needs its key, and Save names it', (tester) async {
    final (db, id, _) = await quizWith(tester, 2, a: 'ABCDABCDAB', count: 10);
    await pumpScreen(tester, db, KeyScreen(quizId: id, start: KeyStart.typeIn, set: 'B'), height: 800);
    await tester.tap(pill('q1', 'C'));
    await settle(tester);
    expect(starred(tester), {'B'});
    await tab(tester, 'A');
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(find.text('Set B has 9 questions with no answer. Everyone gets the point for them.'), findsOneWidget);
    await tester.tap(find.text('Go back'));
    await settle(tester);
    expect((await answers(tester, db, id))['B'], isNull);
  });

  testWidgets("while the key camera waits for Set B, a student's Set A sheet does not replace Set A's key", (tester) async {
    final (db, id, sets) = await quizWith(tester, 2);
    ScanOutcome sheet(int t, String l, {bool key = true}) => ScanOutcome(templateId: t, responses: {'q1': l, 'q2': l}, flags: const [], keySheet: key);
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 800, overrides: scanOverrides([
      () => sheet(id, 'A'), () => sheet(id, 'D', key: false), () => sheet(sets.single.id, 'B', key: false),
    ]));
    await openKeyCamera(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      if (i == 1) expect(find.text('Set A has its key already. Now scan Set B.'), findsOneWidget);
    }
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(await answers(tester, db, id), {'A': 'AA', 'B': 'BB'});
  });

  testWidgets('number answers are never shown on another set, also when Save goes to a tab with a mark to fix', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Quiz', [{'type': 'numerical', 'digits': 3}, {...abcd, 'count': 1}], key: {
      'questions': {'q1': {'answer': '123'}, 'q2': {'answer': 'A'}}
    });
    final b = (await tester.runAsync(() async {
      await db.setSetCount(id, 2);
      return (await db.setsOf(id)).single.id;
    }))!;
    await pumpScreen(tester, db, KeyScreen(quizId: id, set: 'B',
        scanned: ScanOutcome(templateId: b, responses: {'q1': '456', 'q2': 'C'}, flags: [Flag(questionId: 'q2', reason: 'erased', cells: [(0, 2)], suggestion: 'C')])), height: 800);
    expect(find.text('456'), findsOneWidget);
    await tab(tester, 'A');
    expect(find.text('123'), findsOneWidget);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'B');
    expect(find.text('456'), findsOneWidget);
    expect(find.text('123'), findsNothing);
  });

  testWidgets("a changed key re-scores only its own set's sheets, and says so", (tester) async {
    final (db, id, _) = await quizWith(tester, 2, a: 'AB', b: 'CD');
    await tester.runAsync(() async {
      final c = await db.addClassList('7-A');
      for (final set in [null, 'B', 'B']) {
        await db.addSheet(quizId: id, classListId: c, setLetter: set, responsesJson: '{"q1":"C","q2":"D"}', flagsJson: '[]', resolvedJson: '{}');
      }
    });
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 800);
    expect(find.textContaining('re-scores the 1 Set A sheet '), findsOneWidget);
    await tab(tester, 'B');
    expect(find.textContaining('re-scores the 2 Set B sheets '), findsOneWidget);
    await tester.tap(pill('q1', 'C'));
    await settle(tester);
    await tester.tap(pill('q1', 'A'));
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(changeTitle('Set B: Q1 C → A'), findsOneWidget);
    expect(find.textContaining('This re-scores 2 sheets'), findsOneWidget);
    await tester.tap(find.text('Save and re-score'));
    await settle(tester);
    expect(await answers(tester, db, id), {'A': 'AB', 'B': 'AD'});
  });

  testWidgets('the key camera goes from set to set, in any order, and closes when each has been read', (tester) async {
    final (db, id, sets) = await quizWith(tester, 3);
    ScanOutcome sheet(int template, String l, {List<Flag> flags = const []}) =>
        ScanOutcome(templateId: template, responses: {'q1': l, 'q2': l}, flags: flags, keySheet: true);
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 800, overrides: scanOverrides([
      () => sheet(sets[1].id, 'C'),
      () => sheet(id, 'A', flags: [Flag(questionId: 'q1', reason: 'erased', cells: [(0, 0)], suggestion: 'A')]),
      () => sheet(sets[0].id, 'B'),
    ]));
    expect(find.byType(SetTabs), findsOneWidget); // with no key at all too
    await openKeyCamera(tester);
    Future<void> shoot() async {
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
    }

    await shoot();
    expect(find.text('Set C read'), findsOneWidget);
    expect(find.text('Now scan Set A'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/key_scan_next_set.png'));
    await shoot();
    expect(find.text('Set A read'), findsOneWidget);
    expect(find.text('Now scan Set B'), findsOneWidget);
    await shoot();
    expect(find.text('Now scan Set B'), findsNothing); // closed, on the set read last
    expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'B');
    expect(starred(tester), isEmpty);
    await tester.tap(find.text('Save key')); // Set A has an unclear mark: shown, not saved
    await settle(tester);
    expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'A');
    expect(find.text('? tap to fix'), findsOneWidget);
    expect(await answers(tester, db, id), {'A': null, 'B': null, 'C': null});
  });

  testWidgets('going back from the key camera keeps the sets already read', (tester) async {
    final (db, id, sets) = await quizWith(tester, 2);
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 800, overrides: [
      engineProvider.overrideWithValue(StubEngine([() => ScanOutcome(templateId: sets.single.id, responses: {'q1': 'C', 'q2': 'D'}, flags: const [])])),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0))),
    ]);
    await openKeyCamera(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.text('Save key'));
    await settle(tester);
    expect(await answers(tester, db, id), {'A': null, 'B': 'CD'});
  });

  testWidgets("a key sheet of Set B in the regular scanner opens Set B's tab", (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final b = (await tester.runAsync(() async {
      await db.setSetCount(quiz, 2);
      return (await db.setsOf(quiz)).single.id;
    }))!;
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), height: 800,
        overrides: scanOverrides([() => ScanOutcome(templateId: b, responses: {'q1': 'C'}, flags: const [], keySheet: true)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text("Math Quiz 3, Set B. It was not saved as a student's sheet."), findsOneWidget);
    await tester.tap(find.text('Use it as the answer key'));
    await settle(tester);
    expect(tester.widget<SetTabs>(find.byType(SetTabs)).selected, 'B');
    expect(find.textContaining('C1'), findsWidgets);
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('golden: the answer key of three sets$suffix', (tester) async {
      final (db, id, _) = await quizWith(tester, 3, a: 'ABCDABCDAB', b: 'BBCDABCDAB', count: 10);
      await pumpScreen(tester, db, KeyScreen(quizId: id), height: 780, width: 390, brightness: brightness);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(find.byType(KeyScreen), matchesGoldenFile('goldens/key_sets$suffix.png'));
    });
  }

  testWidgets('a screen reader hears which set needs a key; large text stays inside four tabs', (tester) async {
    final handle = tester.ensureSemantics();
    final (db, id, _) = await quizWith(tester, 4, a: 'AB');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, KeyScreen(quizId: id), height: 1200);
    expect(find.bySemanticsLabel('Set A'), findsOneWidget);
    expect(find.bySemanticsLabel('Set D, needs a key'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
