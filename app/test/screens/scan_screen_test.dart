import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/engine/capture.dart';

import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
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

  testWidgets('scanning: camera, tally of the class and a running list', (tester) async {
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
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([
          () => outcome('004217', {for (var q = 1; q <= 20; q++) 'q$q': q <= 18 ? 'A' : 'B'}),
          () => outcome('004218', {for (var q = 1; q <= 20; q++) 'q$q': 'A'},
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')]),
        ]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);

    expect(find.text('12 of 20 scanned'), findsOneWidget);
    expect(find.text('18/20'), findsOneWidget);
    expect(find.text('1 to check'), findsOneWidget);
    expect(find.bySemanticsLabel('12 of 20'), findsOneWidget);
    await expectGuidelines(tester);
    await expectLater(find.byType(ScanScreen), matchesGoldenFile('goldens/scan_screen.png'));

    await tester.tap(find.text('Check'));
    await settle(tester);
    expect(find.byType(CheckScreen), findsOneWidget);
  });

  testWidgets('pick a class list first', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz), overrides: scanOverrides([]));
    expect(find.text('Pick a class'), findsOneWidget);
    await tester.tap(find.text('Grade 8 Rizal'));
    await settle(tester);
    expect(find.text('0 of 2 scanned'), findsOneWidget);
  });

  testWidgets('a sheet whose ID is not on the class list is saved as unmatched', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
        overrides: scanOverrides([() => outcome('777777', {'q1': 'A'})]));
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('Unknown student'), findsOneWidget);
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
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('ID 777777 is already scanned'), findsOneWidget);
    await tester.tap(find.text('Replace'));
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
    expect(find.text('2 of 2 scanned'), findsOneWidget);
    expect(camera.retakes, [false, false, false]); // the third capture waits for the next sheet
  });

  testWidgets('a refused auto-capture shows the reason and re-arms the camera for the same sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final camera = FakeCaptureSource(Uint8List(0), auto: [Uint8List.fromList([1])]);
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    expect(find.text('retake it, please'), findsOneWidget);
    expect(camera.retakes, [false, true]);
  });

  testWidgets('a refused shutter photo re-arms the camera for the same sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final camera = FakeCaptureSource(Uint8List(0));
    await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list), overrides: [
      engineProvider.overrideWithValue(StubEngine([() => throw ScanFailure('retake it, please')])),
      captureProvider.overrideWithValue(() async => camera),
    ]);
    await settle(tester);
    await tester.tap(find.byTooltip('Scan sheet'));
    await settle(tester);
    expect(find.text('retake it, please'), findsOneWidget);
    expect(camera.rearms, 1);
  });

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
