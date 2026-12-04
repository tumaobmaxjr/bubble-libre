import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

const names = [
  'Ana Reyes', 'Ben Cruz', 'Carla Santos', 'Dan Lim', 'Ella Tan', 'Felix Go', 'Gina Ramos', 'Hugo Diaz',
  'Ivy Bautista', 'Jon Aquino', 'Kara Lopez', 'Leo Garcia', 'Mia Torres', 'Nico Flores', 'Olga Navarro',
  'Paolo Rivera', 'Rina Castro', 'Sam Mendoza', 'Tess Villanueva', 'Uma Pascual',
];

void main() {
  setUpAll(loadBundledFont);

  testWidgets('scanning: counter, result card and signals', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db, students: [
      for (final (i, n) in names.indexed) ('0042${(17 + i).toString().padLeft(2, '0')}', n)
    ]);
    // 10 sheets already scanned (all right), so the session goes on from 10 of 20.
    await tester.runAsync(() async {
      final students = await db.studentsIn(list);
      for (final s in students.where((s) => !{'Ana Reyes', 'Ben Cruz'}.contains(s.name)).take(10)) {
        await db.addSheet(
            quizId: quiz,
            classListId: list,
            studentRowId: s.id,
            responsesJson: jsonEncode({'student_id': s.studentId, for (var q = 1; q <= 20; q++) 'q$q': 'A'}),
            flagsJson: '[]',
            resolvedJson: '{}');
      }
    });
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides(feedback: fb, [
          () => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 18 ? 'A' : 'B'}),
          () => outcome('004218', {for (var q = 1; q <= 20; q++) 'q$q': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);

    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('12 / 20'), findsOneWidget);
    expect(find.bySemanticsLabel('12 of 20 sheets scanned'), findsOneWidget);
    expect(find.textContaining('Cruz, Ben'), findsOneWidget);
    expect(find.text('Check Q7'), findsOneWidget);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget);
    expect(fb.signals, [ScanSignal.saved, ScanSignal.needsCheck]);
    await expectGuidelines(tester);
    await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_screen.png'));

    // To check opens the class's Results, as the canvas links it.
    await tester.tap(find.byTooltip('1 sheet to check'));
    await settle(tester);
    expect(tester.widget<ResultsScreen>(find.byType(ResultsScreen)).classListId, list);
  });

  testWidgets('the to check button counts sheets, not flags, and is gone at none', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {'q1': 'A'}),
          () => outcome('004218', {'q1': 'A'}, flags: [
                Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A'),
                Flag(questionId: 'q8', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A'),
              ]),
        ]));
    expect(find.byTooltip(RegExp('to check')), findsNothing);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.byTooltip(RegExp('to check')), findsNothing);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget); // two flags, one sheet
    expect(find.descendant(of: find.byTooltip('1 sheet to check'), matching: find.text('1 to check')), findsOneWidget);
  });

  testWidgets('the to check button is hidden while a card waits for an answer (review finding 2)', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {'q1': 'A'}, flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0)])]),
          () => outcome('999999', {'q1': 'A'}),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // the check card goes by itself
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Unknown ID 999999'), findsOneWidget);
    expect(find.byTooltip(RegExp('to check')).hitTestable(), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(find.byTooltip('2 sheets to check'), findsOneWidget); // the unmatched sheet needs a check too
  });

  testWidgets('Can\'t read signals once for a sheet the gate keeps retaking, and again for a new sheet or a tap on Retake', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fb = FakeFeedback();
    final camera = _ManualCamera();
    ScanOutcome refuse() => throw ScanFailure('Only 3 markers found; retake it, please');
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      scanFeedbackProvider.overrideWithValue(fb),
      engineProvider.overrideWithValue(StubEngine([for (var i = 0; i < 4; i++) refuse])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    Future<void> photo() async {
      camera.photos.removeAt(0).complete(Uint8List.fromList([1]));
      await settle(tester);
    }

    await settle(tester);
    await photo();
    expect(fb.signals, [ScanSignal.needsCheck]);
    await photo(); // the gate retakes the same sheet: still one card
    expect(camera.retakes.last, isTrue);
    expect(fb.signals, [ScanSignal.needsCheck]);
    camera.sameSheet = false; // a different sheet came into view
    await photo();
    expect(fb.signals, [ScanSignal.needsCheck, ScanSignal.needsCheck]);
    camera.sameSheet = true;
    await tester.tap(find.text('Retake'));
    await settle(tester);
    await photo();
    expect(fb.signals.length, 3);
    expect(find.text("Can't read this sheet"), findsOneWidget);
  });

  testWidgets('a removed student is left out of both numbers of the counter', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db, students: [('000001', 'Ana Reyes'), ('000002', 'Ben Cruz'), ('000003', 'Cy Lim')]);
    await tester.runAsync(() async {
      for (final s in (await db.studentsIn(list)).take(2)) {
        await db.addSheet(quizId: quiz, classListId: list, studentRowId: s.id, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      }
      await db.removeStudent((await db.studentsIn(list)).first.id);
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([]));
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('an unmatched sheet is not counted as scanned, and a class with no students does not divide by 0', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db, students: []);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('777777', {'q1': 'A'})]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('0 / 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the X stops scanning', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, Builder(builder: (context) => FilledButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ScanScreen(quizId: quiz, classListId: list))),
      child: const Text('Open'),
    )), overrides: scanOverrides([]));
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.tap(find.byTooltip('Stop scanning'));
    await settle(tester);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('a newer result replaces the card and keeps its own time', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {'q1': 'A'}),
          () => outcome('004218', {'q1': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Tap to fix now'), findsOneWidget); // the first card's timer did not hide it
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Tap to fix now'), findsNothing);
    expect(find.text('Cruz, Ben'), findsNothing);
  });

  testWidgets('a clean sheet gets a saved card with its ID and answers read, never a score, for about 1.5 s', (tester) async {
    final db = testDb(tester);
    final handle = tester.ensureSemantics();
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 18 ? 'A' : 'B'}),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('004217 · Saved'), findsOneWidget);
    expect(find.text('20/20'), findsOneWidget);
    expect(find.text('answers read'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing); // 18 right would be 90%: a score is never shown here
    expect(find.text('18/20'), findsNothing);
    await tester.pump(const Duration(milliseconds: 500)); // settle() already used a little of the 1.5 s
    expect(find.text('004217 · Saved'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('004217 · Saved'), findsNothing);
    handle.dispose();
  });

  testWidgets('tap to fix now checks just that sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004218', {'q1': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.tap(find.textContaining('Tap to fix now'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget); // the Scanned sheet, as the board links it
    expect(find.text('Rescan'), findsNothing); // a second camera over the live one could kill its preview
    await tester.tap(find.text('Leave blank (no point)'));
    await tester.tap(find.text('Save and re-score'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsNothing);
    expect(find.byType(ScanScreen), findsOneWidget);
  });

  testWidgets('a sheet the camera takes while the check screen is on top is read after it closes', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fb = FakeFeedback();
    final camera = _GatedCamera();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      scanFeedbackProvider.overrideWithValue(fb),
      engineProvider.overrideWithValue(StubEngine([
        () => outcome('004218', {'q1': 'A'},
            flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        () => outcome('004217', {'q1': 'A'}),
      ])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.tap(find.textContaining('Tap to fix now'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    camera.next.complete(Uint8List.fromList([9]));
    await settle(tester);
    expect(await savedResponses(tester, db, quiz), hasLength(1)); // not read behind the check screen
    expect(fb.signals, [ScanSignal.needsCheck]);
    await tester.tap(find.text('Leave blank (no point)'));
    await tester.tap(find.text('Save and re-score'));
    await settle(tester);
    expect(await savedResponses(tester, db, quiz), hasLength(2)); // ...and not lost either
  });

  for (final height in [640.0, 844.0]) {
    testWidgets('the guide is a portrait sheet on a phone $height high', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), height: height, overrides: scanOverrides([]));
      final guide = tester.getSize(find.byKey(const Key('sheet-guide')));
      expect(guide.height / guide.width, closeTo(297 / 210, 0.01));
      expect(guide.width, greaterThan(200)); // big enough to aim with
    });
  }

  testWidgets('large text', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004218', {'q1': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.textContaining('Tap to fix now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sound and vibration button cycles and remembers the mode', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final fb = FakeFeedback();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([], feedback: fb));
    await tester.tap(find.byTooltip('Sound and vibration, tap to change'));
    await settle(tester);
    expect(await fb.mode(), FeedbackMode.sound);
    expect(find.byTooltip('Sound only, tap to change'), findsOneWidget);
  });

  testWidgets('pick a class list first', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    expect(find.text('Pick a class'), findsOneWidget);
    expect(find.text('2 students, none scanned yet'), findsOneWidget);
    await tester.tap(find.text('Grade 8 Rizal'));
    await settle(tester);
    expect(find.text('0 / 2'), findsOneWidget);
  });

  for (final (brightness, name) in [(Brightness.light, 'scan_picker'), (Brightness.dark, 'scan_picker_dark')]) {
    testWidgets('the class picker fills the page with big class slabs, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await tester.runAsync(() async {
        await db.addClassList('Grade 8 Mabini');
        for (var i = 0; i < 5; i++) {
          await db.addSheet(quizId: quiz, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        }
      });
      await pumpScreen(tester, db, ScanScreen(quizId: quiz), height: 800, brightness: brightness, overrides: scanOverrides([]));
      expect(find.text('2 students, 5 sheets scanned'), findsOneWidget); // sheets, not students
      expect(find.text('0 students, none scanned yet'), findsOneWidget);
      expect(tester.getSize(find.byKey(ValueKey('class-$list'))).height, greaterThan(200));
      await expectGuidelines(tester);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('many classes on the picker scroll, each still large enough to read', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    final last = (await tester.runAsync(() async {
      var id = 0;
      for (var i = 0; i < 12; i++) {
        id = await db.addClassList('Section $i');
      }
      return id;
    }))!;
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    expect(tester.takeException(), isNull);
    final slab = find.byKey(ValueKey('class-$last'));
    await tester.scrollUntilVisible(slab, 200);
    expect(tester.getSize(slab).height, greaterThanOrEqualTo(96));
  });

  testWidgets('a sheet whose ID is not on the class list is saved as unmatched', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('777777', {'q1': 'A'})]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Unknown ID 777777'), findsOneWidget);
    expect(find.text('Add to class'), findsOneWidget);
    final sheets = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect(sheets.single.studentRowId, isNull);
  });

  testWidgets('an unmatched ID scanned again asks to replace or keep, like a matched student', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('777777', {'q1': 'A'}),
          () => outcome('777777', {'q1': 'B'}),
          () => outcome('888888', {'q1': 'C'}),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Close')); // the Unknown ID card waits; closing leaves the sheet unmatched
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Already scanned: ID 777777'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await settle(tester);
    await tester.tap(find.byTooltip('Close')); // the replacement is unmatched too: its Unknown ID card waits
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet')); // a different unmatched ID is a different sheet
    await settle(tester);
    final sheets = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect([for (final s in sheets) jsonDecode(s.responsesJson)['q1']]..sort(), ['B', 'C']);
  });

  testWidgets('sheets the camera captures by itself are scanned without a tap', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final camera = FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([1]), Uint8List.fromList([2])]);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([
        () => outcome('004217', {'q1': 'A'}),
        () => outcome('004218', {'q1': 'A'}),
      ])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(camera.retakes, [false, false, false]); // the third capture waits for the next sheet
  });

  testWidgets('sheets the camera captures by itself keep their photos', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([
        () => outcome('004217', {'q1': 'A'}, photo: [1]),
        () => outcome('004218', {'q1': 'A'}, photo: [2]),
      ])),
      captureProvider.overrideWithValue(
          () async => FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([1]), Uint8List.fromList([2])])),
    ]);
    await settle(tester);
    final rows = (await tester.runAsync(() => db.sheetsFor(quiz)))!;
    expect((await tester.runAsync(() => db.sheetPhoto(rows[0].id)))!, [1]);
    expect((await tester.runAsync(() => db.sheetPhoto(rows[1].id)))!, [2]);
  });

  for (final (button, responses, photos) in [
    ('Replace', ['B'], [[2]]),
    ('Keep first', ['A'], [[1]]),
  ]) {
    testWidgets('$button on a second sheet of a student leaves one sheet with its own photo', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
          overrides: scanOverrides([
            () => outcome('004217', {'q1': 'A'}, photo: [1]),
            () => outcome('004217', {'q1': 'B'}, photo: [2]),
          ]));
      await tester.tap(find.byTooltip('Scan sheet'));
      await settle(tester);
      await tester.tap(find.byTooltip('Scan sheet'));
      await settle(tester);
      await tester.tap(find.text(button));
      await settle(tester);
      expect([for (final r in await savedResponses(tester, db, quiz)) r['q1']], responses);
      expect(await savedPhotos(tester, db), photos);
    });
  }

  testWidgets('a refused auto-capture shows the Can\'t read card and re-arms the camera for the same sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final camera = FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([1])]);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('Only 3 markers found; retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    expect(find.text("Can't read this sheet"), findsOneWidget);
    expect(find.textContaining('markers'), findsNothing);
    expect(camera.retakes, [false, true]);
  });

  testWidgets('a refused shutter photo re-arms the camera for the same sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final camera = FakeCaptureSource(Uint8List(0));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('Only 3 markers found; retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text("Can't read this sheet"), findsOneWidget);
    expect(find.textContaining('markers'), findsNothing);
    expect(camera.rearms, 1);
  });

  _hintPills();

  testWidgets('the camera pane shows what the teacher should do', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final hints = StreamController<String?>.broadcast();
    addTearDown(hints.close);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: hints.stream)),
    ]);
    expect(find.text('Hold the phone over the sheet'), findsOneWidget);
    hints.add('Show all four corner squares');
    await settle(tester);
    expect(find.text('Show all four corner squares'), findsOneWidget);
  });
}

/// Board ScanHint: the two pills after a photo. Camera colours, the same in both themes.
void _hintPills() {
  for (final brightness in Brightness.values) {
    testWidgets('after a photo the pill says lift, then a light Ready that is read out (${brightness.name})', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      final hints = StreamController<String?>.broadcast();
      addTearDown(hints.close);
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), brightness: brightness, overrides: [
        engineProvider.overrideWithValue(StubEngine([])),
        captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: hints.stream)),
      ]);
      Color fill(String text) =>
          (tester.widget<Container>(find.ancestor(of: find.text(text), matching: find.byType(Container)).first).decoration! as BoxDecoration).color!;
      BoardIcon glyph(String text) =>
          tester.widget<BoardIcon>(find.descendant(of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first, matching: find.byType(BoardIcon)));
      Future<void> say(String hint) async {
        hints.add(hint);
        await settle(tester);
      }

      await say(CaptureGate.taken);
      // wrapped, the pill hugs its longest line instead of filling the board's 320
      expect(tester.getSize(find.text(CaptureGate.taken)).width, lessThan(320 - 2 * 14 - 18 - 8));
      expect(fill(CaptureGate.taken), Colors.black54);
      expect(glyph(CaptureGate.taken).size, 18);
      expect(tester.getSemantics(find.text(CaptureGate.taken)).flagsCollection.isLiveRegion, isFalse);

      await say(CaptureGate.ready);
      expect(fill(CaptureGate.ready), Palette.light.paper);
      final style = tester.widget<Text>(find.text(CaptureGate.ready)).style!;
      expect((style.color, style.fontSize, style.fontWeight), (Palette.light.ink, 16.0, FontWeight.w800));
      expect(glyph(CaptureGate.ready).size, 20);
      expect(tester.getSemantics(find.text(CaptureGate.ready)).flagsCollection.isLiveRegion, isTrue);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_hint_ready_${brightness.name}.png'));

      await say(CaptureGate.taken);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_hint_lift_${brightness.name}.png'));

      await say('Hold still');
      expect(fill('Hold still'), Colors.black54);
      expect(find.ancestor(of: find.text('Hold still'), matching: find.byType(Row)), findsNothing);
      handle.dispose();
    });
  }
}

/// An auto-capturing camera whose next photo arrives when the test says so.
class _GatedCamera extends FakeCaptureSource {
  _GatedCamera() : super(Uint8List.fromList([1, 2, 3]));
  final next = Completer<Uint8List>();
  var _first = true;
  @override
  Future<Uint8List> capture({bool retake = false}) {
    if (!_first) return Completer<Uint8List>().future; // later captures wait for the next sheet
    _first = false;
    return next.future;
  }
}

/// An auto-capturing camera whose photos arrive when the test completes them, with [sameSheet] set by the test.
class _ManualCamera extends FakeCaptureSource {
  _ManualCamera() : super(Uint8List(0));
  final photos = <Completer<Uint8List>>[];
  @override
  Future<Uint8List> capture({bool retake = false}) {
    retakes.add(retake);
    return (photos..add(Completer<Uint8List>())).last.future;
  }
}
