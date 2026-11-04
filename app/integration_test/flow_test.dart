// The whole v1 flow through the real screens and the real phone engine, with fakes for the printer,
// camera (photos from engine/tools/export_flow_fixtures.py), file picker and share menu.
// Runs as a widget test: flutter test integration_test/flow_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/main.dart';
import 'package:bubblelibre/widgets/quiz_options_sheet.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/screens/harness.dart';

const key = {1: 'A', 2: 'B', 3: 'C', 4: 'D'}; // q1 A, q2 B, q3 C, q4 D, q5 A ...
String answer(int q) => key[(q - 1) % 4 + 1]!;

const _fixtures = 'integration_test/fixtures';

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pump(); // the scroll takes effect at the next layout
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
        // The camera captures three sheets by itself, read by the real engine: Ana all right; Ben q1
        // wrong and q7 unclear (A erased next to C, the right answer); Carla wrote her ID wrong (004291)
        // and has 5 wrong answers.
        captureProvider.overrideWithValue(() async => FakeCaptureSource(File('$_fixtures/flow-ana.jpg').readAsBytesSync(),
            auto: [for (final s in ['ana', 'ben', 'carla']) File('$_fixtures/flow-$s.jpg').readAsBytesSync()])),
        shareCsvProvider.overrideWithValue((csv, name) async => shared.add(csv)),
      ],
      child: const BubbleLibreApp(),
    ));
    await settle(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });

    // 1. New quiz, printed as it is created.
    await tester.tap(find.byTooltip('New quiz'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Math Quiz 3');
    await settle(tester);
    await tapText(tester, 'Set it later');
    await tapText(tester, 'Create and print');
    // The photos are of the sheet Python lays out for this quiz; fail loudly if the app's differs.
    final quiz = jsonDecode((await tester.runAsync(() => db.getQuiz(1)))!.templateJson) as Map<String, dynamic>;
    final photographed = (jsonDecode(File('$_fixtures/flow.json').readAsStringSync()) as Map)['template'];
    expect({...quiz}..remove('spec'), photographed);
    expect(printed, ['Math Quiz 3']);
    expect(find.byTooltip(quizOptionsLabel), findsOneWidget);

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
    await tapText(tester, 'Classes');
    await tester.tap(find.byTooltip('New class'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Period 3');
    await tapText(tester, 'Save');
    await tapText(tester, 'Import CSV');
    expect(find.text('Imported 3 students'), findsOneWidget);
    await tapText(tester, 'OK');
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Quizzes');

    // 4. Scan 3 sheets: one with a flag, one unmatched.
    await tapText(tester, 'Math Quiz 3');
    await tapText(tester, 'Scan');
    await tapText(tester, 'Period 3');
    await waitFor(tester, find.text('Unknown student'), seconds: 60); // Carla's, the last sheet
    await settle(tester);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('2 to check'), findsOneWidget);
    expect(find.text('Student ID not on the list'), findsOneWidget); // Carla's card

    // 5. To check opens Results; its strip opens Check for both: Ben's unclear q7 (he meant C), and who the unmatched sheet is.
    await tapText(tester, '2 to check');
    expect(find.text('Period 3 · 2 of 3 sheets scanned'), findsOneWidget);
    await tester.tap(find.byTooltip('Check'));
    await settle(tester);
    expect(find.text('Check Q7'), findsOneWidget);
    expect(find.text('A looks erased. Which did Ben mean?'), findsOneWidget);
    await tester.tap(find.text('C'));
    await settle(tester);
    await tapText(tester, 'Next (1 left)');
    expect(find.text('Student ID 004291 is not on Period 3.'), findsOneWidget);
    await tapText(tester, 'Carla Santos');
    expect(find.text('Nothing left to check.'), findsOneWidget);
    await tapText(tester, 'Done');

    // 6. Results and the CSV.
    expect(find.text('Period 3 · 3 of 3 sheets scanned'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('20/20', skipOffstage: false), findsOneWidget);
    expect(find.text('19/20', skipOffstage: false), findsOneWidget);
    expect(find.text('15/20', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('needs a check', skipOffstage: false), findsNothing);
    await tapText(tester, 'Export');
    expect(find.text('Saved as CSV'), findsOneWidget);

    final rows = Csv().decode(shared.single);
    expect(rows, hasLength(4));
    expect([for (final r in rows.skip(1)) r.sublist(0, 6)], [
      ['Ana Reyes', '004217', '20', '20', '100', 'ok'],
      ['Ben Cruz', '004218', '19', '20', '95', 'ok'],
      ['Carla Santos', '004219', '15', '20', '75', 'ok'],
    ]);
    expect(rows[2][6 + 6], 'C'); // Ben's q7, as checked

    // 7. Each sheet kept the photo the real engine made; the report's row opens the student's sheet, which opens it.
    final photos = (await tester.runAsync(() => db.select(db.sheetPhotos).get()))!;
    expect(photos, hasLength(3));
    for (final p in photos) {
      expect(String.fromCharCodes(p.webp.sublist(8, 12)), 'WEBP');
    }
    await tapText(tester, 'Ana Reyes');
    expect(find.text('REPORT CARD'), findsOneWidget);
    await tapText(tester, 'Math Quiz 3');
    await tester.tap(find.byTooltip('View the photo of this sheet'));
    await settle(tester);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
