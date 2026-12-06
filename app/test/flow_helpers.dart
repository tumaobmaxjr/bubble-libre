// What flow_test.dart and teacher_flow.dart share: the fakes, the fixtures (photos from
// engine/tools/export_flow_fixtures.py) and the steps both walk. Runs on this machine and on a phone.
import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'screens/harness.dart';
import 'screens/import_helpers.dart';

const key = {1: 'A', 2: 'B', 3: 'C', 4: 'D'}; // q1 A, q2 B, q3 C, q4 D, q5 A ...
String answer(int q) => key[(q - 1) % 4 + 1]!;

/// The bytes of a file in test/fixtures/flow/.
typedef Fixture = Uint8List Function(String name);

const fixtureNames = ['flow-ana.jpg', 'flow-ben.jpg', 'flow-carla.jpg', 'flow.json'];

/// The photos are of the sheet Python lays out for quiz 1: the markers on them say 1. New quizzes get random
/// ids, so this phone's first quiz is given that one. In memory: nothing on the phone is read or written.
class FirstQuizIsId1 extends AppDb {
  FirstQuizIsId1() : super.memory();

  @override
  Future<int> nextTemplateId() async => 1;
}

/// The fake file picker, printer, camera and CSV share. The camera captures three sheets by itself, read by the
/// real engine: Ana all right; Ben q1 wrong and q7 unclear (A erased next to C, the right answer); Carla wrote
/// her ID wrong (004291) and has 5 wrong answers.
List<Override> flowFakes(Fixture fixture, {required List<String> printed, required List<String> csvs}) => [
      printPdfProvider.overrideWithValue((pdf, name) async {
        printed.add(name);
        return true;
      }),
      pickedCsv('student_id,name\r\n004217,Ana Reyes\r\n004218,Ben Cruz\r\n004219,Carla Santos\r\n'),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(fixture('flow-ana.jpg'),
          auto: [for (final s in ['ana', 'ben', 'carla']) fixture('flow-$s.jpg')])),
      shareCsvProvider.overrideWithValue((csv, name) async {
        csvs.add(csv);
        return ShareResultStatus.success;
      }),
    ];

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pump(); // the scroll takes effect at the next layout
  await tester.tap(find.text(text).first);
  await settle(tester);
}

/// On New class: names it Period 3, imports the 3 students and goes back.
Future<void> addPeriod3(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('class-name')), 'Period 3');
  await settle(tester);
  await tapText(tester, 'Import Excel');
  await chooseAndAdd(tester);
  expect(find.text('Imported 3 students'), findsOneWidget);
  await tapText(tester, 'OK');
  await tester.pageBack();
  await settle(tester);
}

/// On New quiz: 20 A to D and 70% are the defaults, Period 3 ticked, on to the key.
Future<void> fillNewQuiz(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('quiz-name')), 'Math Quiz 3');
  // On a phone the keyboard is really up, and FormPage hides its footer under it: close it as a teacher would.
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
  expect(find.text('14 of 20 to pass'), findsOneWidget);
  await tapText(tester, 'Classes');
  await tapText(tester, 'Period 3');
  final footers = [for (final e in find.textContaining(' · ', skipOffstage: false).evaluate()) e.widget is Text ? (e.widget as Text).data : e.widget.toString()];
  expect(find.text('20 questions · Period 3 · 1 per Letter page'), findsOneWidget, reason: 'the footer lines found: $footers');
  await tapText(tester, 'Next: answer key');
}

/// The photos are of the sheet Python lays out for this quiz; fails loudly if the app's differs.
Future<void> expectPhotographedSheet(WidgetTester tester, AppDb db, Fixture fixture) async {
  final quiz = jsonDecode((await tester.runAsync(() => db.getQuiz(1)))!.templateJson) as Map<String, dynamic>;
  final photographed = (jsonDecode(utf8.decode(fixture('flow.json'))) as Map)['template'];
  expect({...quiz}..remove('spec'), photographed);
}

/// On the key screen: all 20 answers, then Save and print.
Future<void> typeKeyAndPrint(WidgetTester tester) async {
  for (var q = 1; q <= 20; q++) {
    final bubble = find.descendant(of: find.byKey(ValueKey('key-q$q')), matching: find.text(answer(q)));
    await tester.scrollUntilVisible(bubble, 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(bubble);
    await tester.pump();
  }
  await settle(tester);
  expect(find.text('? tap to fix'), findsNothing);
  await tapText(tester, 'Save and print');
}

/// On the quiz screen: scans the 3 sheets and closes the card Carla's waits on.
Future<void> scanPeriod3(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Scan Period 3 sheets'));
  await settle(tester);
  await waitFor(tester, find.text('Unknown ID 004291'), seconds: 60); // Carla's, the last sheet
  await settle(tester);
  expect(find.text('2 / 3'), findsOneWidget);
  expect(find.byTooltip('2 sheets to check').hitTestable(), findsNothing); // Carla's card waits for an answer first
  await tester.tap(find.byTooltip('Close'));
  await settle(tester);
  expect(find.byTooltip('2 sheets to check'), findsOneWidget);
}

/// From the camera: To check opens Results; its strip opens Check for both: Ben's unclear q7 (he meant C), and
/// who the unmatched sheet is. Ends on Results.
Future<void> checkBothSheets(WidgetTester tester) async {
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
}

/// On Results: the class's numbers, the scores once shown, and the CSV handed to the share menu.
Future<void> readResultsAndExportCsv(WidgetTester tester, List<String> csvs) async {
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
  expect(Csv().decode(csvs.single), hasLength(4));
}

/// On Results: Ben's row opens his sheet, and Summary there his report: his own 19 of 20 and the quiz's pass
/// mark, never the class's 90%.
Future<void> openBensSummary(WidgetTester tester) async {
  await tapText(tester, 'Cruz, Ben');
  expect(find.byTooltip('View the photo of this sheet'), findsOneWidget);
  await tapText(tester, 'Summary');
  expect(find.text('STUDENT SUMMARY'), findsOneWidget);
  expect(find.text('ID 004218 · Period 3'), findsOneWidget);
  expect(find.text('95%'), findsOneWidget); // his average
  expect(find.text('1 of 1'), findsOneWidget);
  expect(find.text('70%'), findsOneWidget);
  expect(find.text('19/20', findRichText: true), findsOneWidget);
  expect(find.text('95% · Passed'), findsOneWidget);
  expect(find.text('90%'), findsNothing);
}
