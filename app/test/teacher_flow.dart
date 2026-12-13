// A teacher's first day, through the real screens and the real phone engine, with fakes for the printer,
// camera, file picker and share menu, on an in-memory database. integration_test/teacher_flow_test.dart runs
// it on a phone; teacher_flow_test.dart runs the same steps in `flutter test`.
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart' show isZipFile;
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:bubblelibre/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'flow_helpers.dart';
import 'screens/harness.dart';

Future<void> teacherFlow(WidgetTester tester, Fixture fixture, {List<Override> overrides = const []}) async {
  final db = FirstQuizIsId1();
  // The fixture photos are of a Letter sheet; pin it, or a phone whose region prints A4 lays out a different sheet.
  await tester.runAsync(() => db.setPref('paper', 'letter'));
  final printed = <String>[], csvs = <String>[];
  final gradebooks = <Uint8List>[];
  final backups = <String>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [
      dbProvider.overrideWithValue(db),
      ...flowFakes(fixture, printed: printed, csvs: csvs),
      shareGradebookProvider.overrideWithValue((xlsx, name) async {
        gradebooks.add(Uint8List.fromList(xlsx));
        return ShareResultStatus.success;
      }),
      // the file is deleted once shared, so it is read here
      shareBackupProvider.overrideWithValue((path) async {
        backups.add(path);
        expect(await isZipFile(path), isTrue);
        return ShareResultStatus.success;
      }),
      ...overrides,
    ],
    child: const BubbleLibreApp(),
  ));
  await settle(tester);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  // 1. First run: an empty Home with the steps.
  expect(find.text('GETTING STARTED'), findsOneWidget);
  expect(find.text('Add your class'), findsOneWidget);
  expect(find.text('Make a quiz'), findsOneWidget);
  expect(find.text('Print, then scan'), findsOneWidget);

  // 2. A new class, with the fixture roster imported.
  await tapText(tester, 'Add class');
  await addPeriod3(tester);
  expect(find.text('Add class'), findsNothing); // step 1 is done

  // 3. New quiz with Type it in now: the key comes first, then it prints.
  await tapText(tester, 'New quiz');
  await fillNewQuiz(tester);
  expect(printed, isEmpty);
  await expectPhotographedSheet(tester, db, fixture);
  await typeKeyAndPrint(tester);
  expect(printed, ['Math Quiz 3']);
  expect(find.text('Key set'), findsOneWidget);
  expect(find.text('0/3'), findsOneWidget);

  // 4. Scan the three photos; two need the teacher. 5. Check them.
  await scanPeriod3(tester);
  await checkBothSheets(tester);

  // 6. Results: the numbers, the CSV (7), then a row opens its sheet, and Summary.
  await readResultsAndExportCsv(tester, csvs);
  await openBensSummary(tester);

  // Back: report, sheet, Results, camera, quiz.
  for (var i = 0; i < 3; i++) {
    await tester.pageBack();
    await settle(tester);
  }
  await tester.tap(find.byTooltip('Stop scanning'));
  await settle(tester);
  await tester.pageBack();
  await settle(tester);

  // 7. The gradebook, from the class.
  await tapText(tester, 'Classes');
  await tapText(tester, 'Period 3');
  await tester.tap(find.byTooltip('Export gradebook'));
  await waitFor(tester, find.text('Share file'));
  await settle(tester);
  expect(find.text('PERIOD 3 · 1 QUIZ'), findsOneWidget);
  await tester.ensureVisible(find.text('Share file'));
  await tester.pump();
  await tester.tap(find.text('Share file'));
  await waitFor(tester, find.text('Gradebook shared'), seconds: 30);
  await settle(tester);
  expect(readXlsx(gradebooks.single).keys, ['Period 3']);

  // 8. Back up, through Settings.
  await tester.pageBack();
  await settle(tester);
  await tapText(tester, 'Quizzes');
  await tester.tap(find.byTooltip('Settings'));
  await settle(tester);
  await tester.scrollUntilVisible(find.text('Share a backup file'), 200, scrollable: find.byType(Scrollable).first);
  await tapText(tester, 'Share a backup file');
  expect(find.text('Back up to Excel'), findsOneWidget);
  await tester.ensureVisible(find.text('Save file'));
  await tester.pump();
  await tester.tap(find.text('Save file'));
  await waitFor(tester, find.text('Last backup: today'), seconds: 30);
  await settle(tester);
  expect(backups.single, endsWith('.xlsx'));
}
