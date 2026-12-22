import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/engine/phone/capture_gate.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/widgets/camera_pane.dart';
import 'package:bubblelibre/widgets/scan_cards.dart' show refusalCopy;
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:drift/drift.dart' show Value;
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.byTooltip(RegExp('to check')), findsNothing);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget); // two flags, one sheet
    expect(find.descendant(of: find.byTooltip('1 sheet to check'), matching: find.text('1')), findsOneWidget);
  });

  testWidgets('Results shows once a sheet is saved, opens this class, and has no second scanner', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {'q1': 'A'}),
          () => outcome('004217', {'q1': 'A'}),
        ]));
    expect(find.byTooltip('Results'), findsNothing);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await expectGuidelines(tester);
    await tester.tap(find.byTooltip('Results'));
    await settle(tester);
    final results = tester.widget<ResultsScreen>(find.byType(ResultsScreen));
    expect((results.quizId, results.classListId), (quiz, list));
    expect(find.widgetWithText(FilledButton, 'Scan'), findsNothing);
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(ScanScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.textContaining('Already scanned'), findsOneWidget); // a card waits: answer it first
    expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Results'), matching: find.byType(IconButton))).onPressed, isNull);
  });

  testWidgets('from the scanner, Results to Answer key has no scan button: two never open the camera', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => db.customStatement('UPDATE quizzes SET key_json = NULL'));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => outcome('004217', {'q1': 'A'})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Results'));
    await settle(tester);
    await tester.tap(find.byTooltip('Answer key and print'));
    await settle(tester);
    expect(find.text('Scan key sheet'), findsNothing);
    expect(find.textContaining('close the scanner first'), findsOneWidget);
    await tester.tap(find.text('Type it in'));
    await settle(tester);
    expect(find.text('Scan key sheet'), findsNothing);
    expect(find.text('Save key'), findsOneWidget);
  });

  testWidgets('a sheet removed from Results no longer counts in the scanner', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(), width: 390, overrides: scanOverrides([() => outcome('004217', {'q1': 'A'}, quiz: quiz)]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('1 sheet saved so far'), findsOneWidget);
    await tester.tap(find.byTooltip('Results'));
    await settle(tester);
    await tester.runAsync(() async => db.deleteSheet((await db.sheetsFor(quiz)).single.id));
    await tester.pageBack();
    await settle(tester);
    expect(find.text('0 sheets saved so far'), findsOneWidget);
    expect(find.byTooltip('Results'), findsNothing);
  });

  testWidgets('scan anywhere: Results opens the quiz and class of the newest sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(), width: 390, overrides: scanOverrides([() => outcome('004217', {'q1': 'A'}, quiz: quiz)]));
    expect(find.byTooltip('Results'), findsNothing);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Results'));
    await settle(tester);
    final results = tester.widget<ResultsScreen>(find.byType(ResultsScreen));
    expect((results.quizId, results.classListId), (quiz, list));
  });

  testWidgets('the to check button is hidden while a card waits for an answer (review finding 2)', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {'q1': 'A'}, flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0)])]),
          () => outcome('999999', {'q1': 'A'}),
        ]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.byTooltip('1 sheet to check'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // the check card goes by itself
    await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('0 / 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a photo from the phone is read like a shot: the picked bytes go to the engine and the sheet is saved', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final engine = _RecordingEngine(() => outcome('004217', {'q1': 'A'}));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      scanFeedbackProvider.overrideWithValue(FakeFeedback()),
      engineProvider.overrideWithValue(engine),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0))),
      pickPhotoProvider.overrideWithValue(() async => Uint8List.fromList([9, 8, 7])),
    ]);
    final handle = tester.ensureSemantics();
    expect(tester.getSemantics(find.byTooltip('Scan a photo from your phone')),
        isSemantics(tooltip: 'Scan a photo from your phone', isButton: true, isEnabled: true));
    handle.dispose();
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await settle(tester);
    expect(engine.images.single, [9, 8, 7]);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect((await savedResponses(tester, db, quiz)).single['student_id'], '004217');
  });

  testWidgets('cancelling the photo picker reads nothing', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final engine = _RecordingEngine(() => outcome('004217', {'q1': 'A'}));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      scanFeedbackProvider.overrideWithValue(FakeFeedback()),
      engineProvider.overrideWithValue(engine),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0))),
      pickPhotoProvider.overrideWithValue(() async => null),
    ]);
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await settle(tester);
    expect(engine.images, isEmpty);
  });

  testWidgets('a photo the picker cannot give says so, and the buttons work again', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      ...scanOverrides([]),
      pickPhotoProvider.overrideWithValue(() async => throw Exception('already_active')),
    ]);
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await settle(tester);
    expect(find.text("Couldn't open that photo. Pick it again, or take a photo instead."), findsOneWidget);
    final pick = find.ancestor(of: find.byTooltip('Scan a photo from your phone'), matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(pick).onPressed, isNotNull);
  });

  testWidgets('while the photo picker is open the screen is busy: no second pick, no shot', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final picked = Completer<Uint8List?>();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      ...scanOverrides([() => outcome('004217', {'q1': 'A'})]),
      pickPhotoProvider.overrideWithValue(() => picked.future),
    ]);
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await tester.pump();
    final pick = find.ancestor(of: find.byTooltip('Scan a photo from your phone'), matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(pick).onPressed, isNull);
    picked.complete(null);
    await settle(tester);
    expect(tester.widget<IconButton>(pick).onPressed, isNotNull);
  });

  testWidgets('a photo that is not a sheet gets the same refusal card as a shot', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      ...scanOverrides([() => throw ScanFailure('no markers found', ScanReason.noSheet)]),
      pickPhotoProvider.overrideWithValue(() async => Uint8List.fromList([1])),
    ]);
    await tester.tap(find.byTooltip('Scan a photo from your phone'));
    await settle(tester);
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(await savedResponses(tester, db, quiz), isEmpty);
    expect(find.text(refusalCopy(ScanReason.noSheet).$1), findsOneWidget);
  });

  for (final (how, fit) in [('a shot', BoxFit.cover), ('a picked photo', BoxFit.contain)]) {
    testWidgets('while $how is read the photo stays on screen with Reading…, then the camera is back', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      final engine = _HeldEngine();
      final photo = (await tester.runAsync(() => File('test/screens/assets/sheet_page.png').readAsBytes()))!;
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
        scanFeedbackProvider.overrideWithValue(FakeFeedback()),
        engineProvider.overrideWithValue(engine),
        captureProvider.overrideWithValue(() async => FakeCaptureSource(photo)),
        pickPhotoProvider.overrideWithValue(() async => photo),
      ]);
      final cached = ResizeImage(MemoryImage(photo), width: 1080);
      await tester.tap(find.byTooltip(fit == BoxFit.cover ? 'Take the photo now' : 'Scan a photo from your phone'));
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      final frozen = find.byKey(const Key('frozen-photo'));
      expect(frozen, findsOneWidget);
      expect(tester.widget<Image>(frozen).fit, fit);
      expect(find.text('Reading…'), findsOneWidget);
      expect(find.byKey(const Key('sheet-guide')), findsNothing); // the paper on screen is what counts
      await settleImages(tester);
      final key = (await tester.runAsync(() => cached.obtainKey(ImageConfiguration.empty)))!;
      expect(imageCache.statusForKey(key).tracked, isTrue);
      engine.done.complete(outcome('004217', {'q1': 'A'}));
      await settle(tester);
      expect(frozen, findsNothing);
      expect(find.text('Reading…'), findsNothing);
      expect(imageCache.statusForKey(key).tracked, isFalse); // no photo outlives its read (ADR-0006)
    });
  }

  testWidgets('golden: a sheet being read', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final engine = _HeldEngine();
    final photo = (await tester.runAsync(() => File('test/screens/assets/sheet_page.png').readAsBytes()))!;
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      scanFeedbackProvider.overrideWithValue(FakeFeedback()),
      engineProvider.overrideWithValue(engine),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(photo)),
    ]);
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await settleImages(tester);
    await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_reading.png'));
    engine.done.complete(outcome('004217', {'q1': 'A'}));
    await settle(tester);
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Tap to fix'), findsOneWidget); // the first card's timer did not hide it
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Tap to fix'), findsNothing);
    expect(find.text('Cruz, Ben'), findsNothing);
  });

  testWidgets('a clean sheet gets a saved card with its ID and score for about 1.5 s', (tester) async {
    final db = testDb(tester);
    final handle = tester.ensureSemantics();
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 18 ? 'A' : 'B'}),
        ]));
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 5; i++) { // not settle(): it would wait out the 1.3 s flight, most of the card's time
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('004217 · Saved'), findsOneWidget);
    expect(find.text('18/20'), findsOneWidget);
    expect(find.text('score'), findsOneWidget);
    expect(find.text('answers read'), findsNothing);
    expect(find.textContaining('blank'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('004217 · Saved'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('004217 · Saved'), findsNothing);
    handle.dispose();
  });

  testWidgets('the saved card says how many answers are blank', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 17 ? 'A' : q == 18 ? 'B' : null})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 5; i++) { // not settle(): it would wait out the card's time
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('17/20'), findsOneWidget);
    expect(find.text('2 blank'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('blank answers that cost nothing are not counted: an ungraded question, and one everyone gets', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => db.setKey(quiz, jsonEncode({
          'questions': {
            for (var q = 1; q <= 20; q++) 'q$q': q == 20 ? {'scoring': 'record_only'} : q == 19 ? {'scoring': 'everyone'} : {'answer': 'A'}
          }
        })));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 17 ? 'A' : null})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('18/19'), findsOneWidget);
    expect(find.text('1 blank'), findsOneWidget); // q18
    await settle(tester);
  });

  testWidgets('a long score fits a 320-wide phone at 2x text, and is read as words', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => db.setKey(quiz, jsonEncode({'questions': {for (var q = 1; q <= 20; q++) 'q$q': {'answer': 'A', 'points': 6.5}}})));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 320,
        overrides: scanOverrides([() => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 17 ? 'A' : 'B'})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('110.5/130'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('110.5 out of 130')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('Reyes, Ana')).width, greaterThan(70)); // room for the name
    await settle(tester);
    handle.dispose();
  });

  testWidgets('a quiz with no points shows the answers read, not a score of 0/0', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await tester.runAsync(() => db.setKey(quiz, '{"questions": {}}'));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: scanOverrides([() => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q == 1 ? 'A' : null})]));
    await tester.tap(find.byTooltip('Take the photo now'));
    for (var i = 0; i < 5; i++) { // not settle(): it would wait out the card's time
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('1/20'), findsOneWidget);
    expect(find.text('answers read'), findsOneWidget);
    expect(find.text('score'), findsNothing);
    await settle(tester);
  });

  testWidgets('tap to fix now checks just that sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004218', {'q1': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.textContaining('Tap to fix'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.textContaining('Tap to fix'));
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

  /// A quiz printed on [paper], [perPage] to a page, and its class.
  Future<(int, int)> printed(WidgetTester tester, AppDb db, String paper, int perPage) async => (await tester.runAsync(() async {
        final quiz = await createQuiz(db, {'name': 'Quiz', 'paper': paper, 'per_page': perPage, 'student_id_digits': 4, 'sections': [{...abcd, 'count': 5}]});
        final list = await db.addClassList('Grade 8 Rizal');
        await db.setQuizClasses(quiz, [list]);
        return (quiz, list);
      }))!;

  Size guideSize(WidgetTester tester) => tester.getSize(find.byKey(const Key('sheet-guide')));

  // On a 390 x 640 screen the bar takes 152: the box is 390 - 32 by 488 - 72 - 73, as the tallest hint pill (one line
  // since the wording got shorter, 2026-12-09) is 41 high and 24 over the foot, and the guide stays 8 over it.
  for (final (name, paper, perPage, width, height) in [
    ('A4', 'a4', 1, 343 * 210 / 297, 343.0),
    ('2 per page, landscape and width-bound', 'a4', 2, 358.0, 358 * 148.5 / 210),
    ('Letter', 'letter', 1, 343 * 215.9 / 279.4, 343.0),
  ]) {
    testWidgets('the guide is the shape of the cut sheet: $name', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await printed(tester, db, paper, perPage);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 390, overrides: scanOverrides([]));
      expect(guideSize(tester).width, closeTo(width, 0.5));
      expect(guideSize(tester).height, closeTo(height, 0.5));
      expect(tester.getCenter(find.byKey(const Key('sheet-guide'))), const Offset(195, 72 + 171.5));
    });
  }

  // the layout can't make a 4-per-page quiz yet, so the pane gets the cut sheet's shape directly
  testWidgets('the guide is the shape of the cut sheet: 4 per page', (tester) async {
    await pumpScreen(tester, testDb(tester), Scaffold(body: CameraPane(source: Future.value(FakeCaptureSource(Uint8List(0))), onShutter: () {}, onRetry: () {}, guide: Template.fromJson(const {'format': 2, 'id': 1, 'name': 'q', 'page': {'width_mm': 105, 'height_mm': 148.5}, 'print': {'paper': 'a4', 'per_page': 4}, 'questions': []}))), width: 390);
    expect(guideSize(tester).width, closeTo(343 * 105 / 148.5, 0.5));
    expect(guideSize(tester).height, closeTo(343, 0.5));
  });

  // the board's 272 x 384 left the hint 64 and let the Lift pill cover the guide's foot
  testWidgets("on the board's 520-high camera an A4 guide is 265 x 375", (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await printed(tester, db, 'a4', 1);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 390, height: 672, overrides: scanOverrides([]));
    expect(guideSize(tester).width, closeTo(375 * 210 / 297, 0.5));
    expect(guideSize(tester).height, closeTo(375, 0.1));
  });

  testWidgets('the guide stays under the status bar', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await printed(tester, db, 'a4', 1);
    tester.view.padding = const FakeViewPadding(top: 40);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 390, overrides: scanOverrides([]));
    expect(tester.getTopLeft(find.byKey(const Key('sheet-guide'))).dy, 40 + 72);
  });

  // a small phone, and big text: the Ready and two-line Lift pills sit under the guide, never on it
  for (final scale in [1.0, 1.5]) {
    testWidgets('on a 360 x 640 phone at text x$scale no hint covers the guide', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      final hints = StreamController<String?>.broadcast();
      addTearDown(hints.close);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
        engineProvider.overrideWithValue(StubEngine([])),
        captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: hints.stream)),
      ]);
      // the hidden pills that size the hint's room are not read out
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('Ready|Lift')), findsNothing);
      handle.dispose();
      final guide = tester.getRect(find.byKey(const Key('sheet-guide')));
      for (final hint in [CaptureGate.taken, CaptureGate.ready, 'Show all 4 corners']) {
        hints.add(hint);
        await settle(tester);
        final pill = tester.getRect(find.ancestor(of: find.text(hint), matching: find.byType(Container)).first);
        expect(pill.top - guide.bottom, greaterThanOrEqualTo(8), reason: hint);
        expect(tester.getRect(find.byKey(const Key('sheet-guide'))), guide, reason: 'the guide does not move as the hint changes');
      }
    });
  }

  testWidgets('scan anywhere: neutral brackets over the whole box, still neutral after a quiz is read', (tester) async {
    final db = testDb(tester);
    await printed(tester, db, 'a4', 2);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(), width: 390, overrides: scanOverrides([() => outcome('004217', {'q1': 'A'}, quiz: quiz)]));
    expect(tester.widget<CameraPane>(find.byType(CameraPane)).guide, isNull);
    expect(guideSize(tester), const Size(358, 343));
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(await savedResponses(tester, db, quiz), hasLength(1));
    expect(tester.widget<CameraPane>(find.byType(CameraPane)).guide, isNull);
  });

  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark ? '_dark' : '';
    testWidgets('golden: the half sheet guide (${brightness.name})', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await printed(tester, db, 'a4', 2);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), width: 390, height: 672, brightness: brightness, overrides: scanOverrides([]));
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_guide_half$dark.png'));
    });

    testWidgets('golden: the neutral guide (${brightness.name})', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const ScanScreen(), width: 390, height: 672, brightness: brightness, overrides: scanOverrides([]));
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_guide_anywhere$dark.png'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.textContaining('Tap to fix'), findsOneWidget);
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
    expect(find.text('2 students · none scanned yet'), findsOneWidget);
    await tester.tap(find.text('Grade 8 Rizal'));
    await settle(tester);
    expect(find.text('0 / 2'), findsOneWidget);
  });

  testWidgets('the picker puts the last-scanned class first, then A to Z, then classes with no students', (tester) async {
    final db = testDb(tester);
    final (quiz, rizal) = await seedClassQuiz(tester, db);
    final other = await seedQuiz(tester, db, 'Science Quiz', [{...abcd, 'count': 5}]);
    await tester.runAsync(() async {
      await db.addClassList('Grade 8 Aguho'); // nobody on it: last, though first by name
      final narra = await db.addClassList('Grade 8 Narra');
      await db.addStudent(classListId: narra, studentId: '1', name: 'Dan Lim');
      final acacia = await db.addClassList('grade 8 acacia'); // A to Z whatever the case
      await db.addStudent(classListId: acacia, studentId: '2', name: 'Ella Tan');
      await db.addSheet(quizId: other, classListId: narra, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      // with no sheet on this quiz yet, the newest scan on any quiz is what counts as last scanned
      await db.addSheet(quizId: other, classListId: rizal, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    final names = ['Grade 8 Rizal', 'grade 8 acacia', 'Grade 8 Narra', 'Grade 8 Aguho'];
    final tops = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
    expect(tops, [...tops]..sort());
  });

  testWidgets('the picker lists Grade 7 before Grade 10', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await tester.runAsync(() async {
      for (final name in ['Grade 10 Luna', 'Grade 7 Mabini']) {
        await db.addStudent(classListId: await db.addClassList(name), studentId: '1', name: 'Dan Lim');
      }
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    expect(tester.getTopLeft(find.text('Grade 7 Mabini')).dy, lessThan(tester.getTopLeft(find.text('Grade 10 Luna')).dy));
  });

  testWidgets('the picker puts this quiz\'s last class first, and counts its retake quiz\'s tries like the quiz does', (tester) async {
    final db = testDb(tester);
    final (quiz, rizal) = await seedClassQuiz(tester, db);
    final retake = await seedQuiz(tester, db, 'Retake', [{...abcd, 'count': 5}]);
    final other = await seedQuiz(tester, db, 'Science Quiz', [{...abcd, 'count': 5}]);
    await tester.runAsync(() async {
      await (db.update(db.quizzes)..where((q) => q.id.equals(retake))).write(QuizzesCompanion(retakeOf: Value(quiz)));
      final acacia = await db.addClassList('Grade 8 Acacia');
      await db.addStudent(classListId: acacia, studentId: '2', name: 'Ella Tan');
      final ana = (await db.studentsIn(rizal)).first.id;
      await db.addSheet(quizId: retake, classListId: rizal, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      // newer, but on another quiz: this quiz's own last class still comes first
      await db.addSheet(quizId: other, classListId: acacia, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    });
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    expect(tester.getTopLeft(find.text('Grade 8 Rizal')).dy, lessThan(tester.getTopLeft(find.text('Grade 8 Acacia')).dy));
    expect(find.text('2 students · 1 scanned'), findsOneWidget);
  });

  testWidgets('a class with no students is muted, and tapping it opens the class', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    final mabini = (await tester.runAsync(() => db.addClassList('Grade 8 Mabini')))!;
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    final name = tester.widget<Text>(find.text('Grade 8 Mabini'));
    expect(name.style!.color, Palette.light.muted);
    expect(find.text('No students yet'), findsOneWidget);
    expect(tester.getSemantics(find.text('Grade 8 Mabini')), isSemantics(label: 'Grade 8 Mabini\nNo students yet', hasTapAction: true, onTapHint: 'Open the class'));
    await tester.tap(find.text('Grade 8 Mabini'));
    await settle(tester);
    expect(tester.widget<ClassListScreen>(find.byType(ClassListScreen)).classListId, mabini);
    // back on the picker, no class was chosen
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Pick a class'), findsOneWidget);
  });

  for (final (brightness, name) in [(Brightness.light, 'scan_picker'), (Brightness.dark, 'scan_picker_dark')]) {
    testWidgets('the class picker is a list of compact rows, ${brightness.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await tester.runAsync(() async {
        await db.addClassList('Grade 8 Mabini');
        final narra = await db.addClassList('Grade 8 Narra');
        await db.addStudent(classListId: narra, studentId: '1', name: 'Dan Lim');
        final ana = (await db.studentsIn(list)).first.id;
        // two tries of one student are 1 scanned, and a sheet with no student is none
        for (final student in [ana, ana, null]) {
          await db.addSheet(quizId: quiz, classListId: list, studentRowId: student, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        }
      });
      await pumpScreen(tester, db, ScanScreen(quizId: quiz), height: 800, brightness: brightness, overrides: scanOverrides([]));
      expect(find.text('2 students · 1 scanned'), findsOneWidget);
      expect(find.text('1 student · none scanned yet'), findsOneWidget);
      expect(find.text('No students yet'), findsOneWidget);
      expect(tester.getSize(find.byKey(ValueKey('class-$list'))).height, 72);
      await expectGuidelines(tester);
      await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('many classes on the picker scroll, with large text too', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    final last = (await tester.runAsync(() async {
      var id = 0;
      for (var i = 0; i < 12; i++) {
        id = await db.addClassList('A very long section name that wraps $i');
        await db.addStudent(classListId: id, studentId: '$i', name: 'Dan Lim');
      }
      return id;
    }))!;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    final row = find.byKey(ValueKey('class-$last'));
    await tester.scrollUntilVisible(row, 200);
    expect(tester.getSize(row).height, greaterThanOrEqualTo(72));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sheet whose ID is not on the class list is saved as unmatched', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('777777', {'q1': 'A'})]));
    await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    await tester.tap(find.byTooltip('Close')); // the Unknown ID card waits; closing leaves the sheet unmatched
    await settle(tester);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('Already scanned: ID 777777'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await settle(tester);
    await tester.tap(find.byTooltip('Close')); // the replacement is unmatched too: its Unknown ID card waits
    await settle(tester);
    await tester.tap(find.byTooltip('Take the photo now')); // a different unmatched ID is a different sheet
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
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      await tester.tap(find.byTooltip('Take the photo now'));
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
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text("Can't read this sheet"), findsOneWidget);
    expect(find.textContaining('markers'), findsNothing);
    expect(camera.rearms, 1);
  });

  _hintPills();
  _stuckPill();

  testWidgets('the camera pane shows what the teacher should do', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final hints = StreamController<String?>.broadcast();
    addTearDown(hints.close);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: hints.stream)),
    ]);
    expect(find.text('Point at the sheet'), findsOneWidget);
    hints.add('Show all 4 corners');
    await settle(tester);
    expect(find.text('Show all 4 corners'), findsOneWidget);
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

/// Board ScanShutter, frame 2: stuck in dim light, the pill names the shutter.
void _stuckPill() {
  testWidgets('stuck: a dark pill with a down arrow, read out, and the shutter says what it does', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([])),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List(0), hints: Stream.value(CaptureGate.stuck))),
    ]);
    await settle(tester);
    expect(find.text(CaptureGate.stuck), findsOneWidget);
    final row = find.ancestor(of: find.text(CaptureGate.stuck), matching: find.byType(Row)).first;
    expect(find.descendant(of: row, matching: find.byType(BoardIcon)), findsOneWidget);
    expect(tester.widget<BoardIcon>(find.descendant(of: row, matching: find.byType(BoardIcon))).size, 18);
    expect(tester.getSemantics(find.text(CaptureGate.stuck)).flagsCollection.isLiveRegion, isTrue);
    expect(tester.getSemantics(find.byTooltip('Take the photo now')).tooltip, 'Take the photo now');
    await expectGuidelines(tester);
    handle.dispose();
  });
}

/// Keeps the bytes of every photo it was given.
class _RecordingEngine implements Engine {
  _RecordingEngine(this.result);
  final ScanOutcome Function() result;
  final images = <List<int>>[];

  @override
  Future<ScanOutcome> scan(Uint8List image, Map<int, Template> templates) async {
    images.add(image.toList());
    return result();
  }
}

/// Reads one photo when the test says so.
class _HeldEngine implements Engine {
  final done = Completer<ScanOutcome>();

  @override
  Future<ScanOutcome> scan(Uint8List image, Map<int, Template> templates) => done.future;
}
