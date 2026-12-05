// The whole v2 flow through the real screens and the real phone engine, with fakes for the printer,
// camera (photos from engine/tools/export_flow_fixtures.py), file picker and share menu.
// A widget test, so it runs with the rest of `flutter test` on this machine (no phone needed).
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
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'screens/harness.dart';
import 'screens/import_helpers.dart';

const key = {1: 'A', 2: 'B', 3: 'C', 4: 'D'}; // q1 A, q2 B, q3 C, q4 D, q5 A ...
String answer(int q) => key[(q - 1) % 4 + 1]!;

const _fixtures = 'test/fixtures/flow';

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pump(); // the scroll takes effect at the next layout
  await tester.tap(find.text(text).first);
  await settle(tester);
}

/// The photos are of the sheet Python lays out for quiz 1: the markers on them say 1. New quizzes get random
/// ids, so this phone's first quiz is given that one.
class _FirstQuizIsId1 extends AppDb {
  _FirstQuizIsId1() : super.memory();

  @override
  Future<int> nextTemplateId() async => 1;
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('class, new quiz, print, key, scan, check, results, CSV, report, delete the class', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = _FirstQuizIsId1();
    final printed = <String>[];
    final shared = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        sheetRasterProvider.overrideWithValue(fakeSheetRaster),
        printPdfProvider.overrideWithValue((pdf, name) async {
          printed.add(name);
          return true;
        }),
        pickedCsv('student_id,name\r\n004217,Ana Reyes\r\n004218,Ben Cruz\r\n004219,Carla Santos\r\n'),
        // The camera captures three sheets by itself, read by the real engine: Ana all right; Ben q1
        // wrong and q7 unclear (A erased next to C, the right answer); Carla wrote her ID wrong (004291)
        // and has 5 wrong answers.
        captureProvider.overrideWithValue(() async => FakeCaptureSource(File('$_fixtures/flow-ana.jpg').readAsBytesSync(),
            auto: [for (final s in ['ana', 'ben', 'carla']) File('$_fixtures/flow-$s.jpg').readAsBytesSync()])),
        shareCsvProvider.overrideWithValue((csv, name) async {
          shared.add(csv);
          return ShareResultStatus.success;
        }),
      ],
      child: const BubbleLibreApp(),
    ));
    await settle(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });

    // 1. A class list of 3 students, imported from CSV.
    await tapText(tester, 'Classes');
    await tester.tap(find.byTooltip('New class'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('class-name')), 'Period 3');
    await settle(tester);
    await tapText(tester, 'Import Excel');
    await chooseAndAdd(tester);
    expect(find.text('Imported 3 students'), findsOneWidget);
    await tapText(tester, 'OK');
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Quizzes');

    // 2. New quiz: 20 A to D and 70% are the defaults, one class ticked, printed as it is created.
    await tester.tap(find.byTooltip('New quiz'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Math Quiz 3');
    await settle(tester);
    expect(find.text('14 of 20 to pass'), findsOneWidget);
    await tapText(tester, 'Classes');
    await tapText(tester, 'Period 3');
    expect(find.text('20 questions · Period 3 · 1 per Letter page'), findsOneWidget);
    await tapText(tester, 'Next: answer key');
    expect(printed, isEmpty); // the key comes first (#14)
    // The photos are of the sheet Python lays out for this quiz; fail loudly if the app's differs.
    final quiz = jsonDecode((await tester.runAsync(() => db.getQuiz(1)))!.templateJson) as Map<String, dynamic>;
    final photographed = (jsonDecode(File('$_fixtures/flow.json').readAsStringSync()) as Map)['template'];
    expect({...quiz}..remove('spec'), photographed);

    // 3. "Type it in now" is the default, so the key opens straight away, and prints when saved.
    for (var q = 1; q <= 20; q++) {
      final bubble = find.descendant(of: find.byKey(ValueKey('key-q$q')), matching: find.text(answer(q)));
      await tester.scrollUntilVisible(bubble, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(bubble);
      await tester.pump();
    }
    await settle(tester);
    expect(find.text('? tap to fix'), findsNothing);
    await tapText(tester, 'Save and print');
    expect(printed, ['Math Quiz 3']);
    expect(find.byTooltip(quizOptionsLabel), findsOneWidget);
    expect(find.text('Key set'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget); // the strip; the class row says Not started

    // 4. Scan 3 sheets: one with a flag, one unmatched.
    await tester.tap(find.byTooltip('Scan Period 3 sheets'));
    await settle(tester);
    await waitFor(tester, find.text('Unknown ID 004291'), seconds: 60); // Carla's, the last sheet
    await settle(tester);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.byTooltip('2 sheets to check').hitTestable(), findsNothing); // Carla's card waits for an answer first
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(find.byTooltip('2 sheets to check'), findsOneWidget);

    // 5. To check opens Results; its strip opens Check for both: Ben's unclear q7 (he meant C), and who the unmatched sheet is.
    await tester.tap(find.byTooltip('2 sheets to check'));
    await settle(tester);
    expect(find.text('2/3'), findsOneWidget); // sheets scanned, in the Results header
    await tester.tap(find.byTooltip('2 sheets to check'));
    await settle(tester);
    expect(find.text('Check Q7'), findsOneWidget);
    expect(find.text('A looks erased. Which did Ben mean?'), findsOneWidget);
    await tester.tap(find.text('C'));
    await settle(tester);
    await tapText(tester, 'Next (1 left)');
    expect(find.text('Student ID 004291 is not on Period 3.'), findsOneWidget);
    await tapText(tester, 'Santos, Carla');
    expect(find.text('Nothing left to check.'), findsOneWidget);
    await tapText(tester, 'Done');

    // 6. Results and the CSV.
    expect(find.text('Period 3'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('3/3', findRichText: true), findsNWidgets(2)); // sheets scanned, and passed at 70%
    await tapText(tester, 'Show scores'); // scores are hidden in lists by default
    expect(find.text('20/20', skipOffstage: false), findsOneWidget);
    expect(find.text('19/20', skipOffstage: false), findsOneWidget);
    expect(find.text('15/20', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('needs a check', skipOffstage: false), findsNothing);
    await tester.tap(find.byTooltip('Export results'));
    await settle(tester);
    expect(find.text('CSV shared'), findsOneWidget);

    final rows = Csv().decode(shared.single);
    expect(rows, hasLength(4));
    expect([for (final r in rows.skip(1)) r.sublist(0, 6)], [
      ['Cruz, Ben', '004218', '19', '20', '95', 'ok'],
      ['Reyes, Ana', '004217', '20', '20', '100', 'ok'],
      ['Santos, Carla', '004219', '15', '20', '75', 'ok'],
    ]);
    expect(rows[1][8 + 6], 'C'); // Ben's q7, as checked

    // 7. Each sheet kept the photo the real engine made.
    final photos = (await tester.runAsync(() => db.select(db.sheetPhotos).get()))!;
    expect(photos, hasLength(3));
    for (final p in photos) {
      expect(String.fromCharCodes(p.webp.sublist(8, 12)), 'WEBP');
    }

    // 8. Ben's row opens his sheet, and Summary there his report: his own 19 of 20 and the quiz's pass mark, never the class's 90%.
    // Its row opens his sheet, which opens the photo.
    await tapText(tester, 'Cruz, Ben');
    await tapText(tester, 'Summary');
    expect(find.text('STUDENT SUMMARY'), findsOneWidget);
    expect(find.text('ID 004218 · Period 3'), findsOneWidget);
    expect(find.text('95%'), findsOneWidget); // his average
    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    expect(find.text('19/20', findRichText: true), findsOneWidget);
    expect(find.text('95% · Passed'), findsOneWidget);
    expect(find.text('90%'), findsNothing);
    await tapText(tester, 'Math Quiz 3');
    await tester.tap(find.byTooltip('View the photo of this sheet'));
    await settle(tester);
    expect(find.byType(InteractiveViewer), findsOneWidget);

    // 9. Back out, past the camera, to the tabs: photo, sheet, report, sheet, Results, camera, quiz.
    for (var i = 0; i < 5; i++) {
      await tester.pageBack();
      await settle(tester);
    }
    await tester.tap(find.byTooltip('Stop scanning'));
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    // 10. Delete the class: its sheets go with it, the quiz stays with no classes.
    await tapText(tester, 'Classes');
    await tester.drag(find.text('Period 3'), const Offset(-300, 0));
    await settle(tester);
    await tapText(tester, 'Delete');
    expect(find.text('Its 3 sheets are removed from Math Quiz 3. The quiz stays.'), findsOneWidget);
    await tapText(tester, 'Delete class and 3 sheets');
    expect(find.text('0 classes'), findsOneWidget);
    await tapText(tester, 'Quizzes');
    await tapText(tester, 'Math Quiz 3');
    expect(find.text('Key set'), findsOneWidget); // the key stays too
    expect(find.text('0/0'), findsOneWidget);
    expect(find.text('Period 3'), findsNothing);
    expect(find.text('Scan'), findsOneWidget); // no class left to name
    expect((await tester.runAsync(() => db.select(db.quizClasses).get()))!, isEmpty);
    expect((await tester.runAsync(() => db.select(db.sheetPhotos).get()))!, isEmpty);
  });
}
