// The whole v1 flow through the real screens, with fakes for the printer, camera, engine, file
// picker and share menu. Runs as a widget test: flutter test integration_test/flow_test.dart
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/main.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/screens/harness.dart';

const key = {1: 'A', 2: 'B', 3: 'C', 4: 'D'}; // q1 A, q2 B, q3 C, q4 D, q5 A ...
String answer(int q) => key[(q - 1) % 4 + 1]!;

Map<String, Object?> sheet(String studentId, {int wrong = 0, Map<String, Object?> change = const {}}) => {
      'student_id': studentId,
      for (var q = 1; q <= 20; q++) 'q$q': q <= wrong ? (answer(q) == 'A' ? 'B' : 'A') : answer(q),
      ...change,
    };

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.tap(find.text(text).first);
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('new quiz, print, key, class list, scan, check, results, CSV', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDb.memory();
    final printed = <String>[];
    final shared = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
        pickCsvProvider.overrideWithValue(
            () async => 'id,name\r\n004217,Ana Reyes\r\n004218,Ben Cruz\r\n004219,Carla Santos\r\n'),
        captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List.fromList([1, 2, 3]))),
        engineProvider.overrideWithValue(StubEngine([
          // Ana: all right.
          () => ScanOutcome(responses: sheet('004217'), flags: []),
          // Ben: q1 wrong, q7 unclear (the engine suggests C, the right answer).
          () => ScanOutcome(
              responses: sheet('004218', wrong: 1, change: {'q7': null}),
              flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'C')]),
          // Carla wrote her ID wrong: 5 wrong answers, matched by hand.
          () => ScanOutcome(responses: sheet('004291', wrong: 5), flags: []),
        ])),
        shareCsvProvider.overrideWithValue((csv, name) async => shared.add(csv)),
      ],
      child: const BubbleLibreApp(),
    ));
    await settle(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });

    // 1. New quiz from a ready-made sheet, then print it.
    await tapText(tester, 'New quiz');
    await tester.enterText(find.byType(TextField), 'Math Quiz 3');
    await waitFor(tester, find.text('20 questions A–D'));
    await tapText(tester, '20 questions A–D');
    await tapText(tester, 'Print');
    expect(printed, ['Math Quiz 3']);
    expect(find.text('Edit a copy'), findsOneWidget);

    // 2. Type the key in.
    await tapText(tester, 'Answer key');
    await tapText(tester, 'Type it in');
    for (var q = 1; q <= 20; q++) {
      final bubble = find.descendant(of: find.byKey(ValueKey('key-q$q')), matching: find.text(answer(q)));
      await tester.scrollUntilVisible(bubble, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(bubble);
      await tester.pump();
    }
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    await tapText(tester, 'Save key');
    expect(find.text('Set'), findsOneWidget);

    // 3. A class list of 3 students, imported from CSV.
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Class lists');
    await tapText(tester, 'New class list');
    await tester.enterText(find.byType(TextField), 'Period 3');
    await tapText(tester, 'Save');
    await tapText(tester, 'Import CSV');
    expect(find.text('Imported 3 students'), findsOneWidget);
    await tapText(tester, 'OK');
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    // 4. Scan 3 sheets: one with a flag, one unmatched.
    await tapText(tester, 'Math Quiz 3');
    await tapText(tester, 'Scan');
    await tapText(tester, 'Period 3');
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Scan sheet'));
      await settle(tester);
    }
    expect(find.text('2 of 3 scanned'), findsOneWidget);
    expect(find.text('20/20'), findsOneWidget);
    expect(find.text('1 to check'), findsNWidgets(2));

    // 5. Check both: Ben's unclear q7 (he meant C), and who the unmatched sheet is.
    await tapText(tester, 'Check');
    expect(find.text('Check Q7'), findsOneWidget);
    expect(find.text('A looks erased. Which did Ben mean?'), findsOneWidget);
    await tester.tap(find.text('C'));
    await settle(tester);
    await tapText(tester, 'Next (1 left)');
    expect(find.text('Student ID 004291 is not on Period 3.'), findsOneWidget);
    await tapText(tester, 'Carla Santos');
    expect(find.text('Nothing left to check.'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(find.text('3 of 3 scanned'), findsOneWidget);

    // 6. Results and the CSV.
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Results');
    expect(find.text('Period 3, 3 students, average 90%'), findsOneWidget);
    expect(find.text('20/20'), findsOneWidget);
    expect(find.text('19/20'), findsOneWidget);
    expect(find.text('15/20'), findsOneWidget);
    expect(find.text('needs review'), findsNothing);
    await tapText(tester, 'Save as CSV');
    expect(find.text('Saved as CSV'), findsOneWidget);

    final rows = Csv().decode(shared.single);
    expect(rows, hasLength(4));
    expect([for (final r in rows.skip(1)) r.sublist(0, 6)], [
      ['Ana Reyes', '004217', '20', '20', '100', 'ok'],
      ['Ben Cruz', '004218', '19', '20', '95', 'ok'],
      ['Carla Santos', '004219', '15', '20', '75', 'ok'],
    ]);
    expect(rows[2][6 + 6], 'C'); // Ben's q7, as checked
  });
}
