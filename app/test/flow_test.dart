// The whole v2 flow through the real screens and the real phone engine, with fakes for the printer,
// camera (photos from engine/tools/export_flow_fixtures.py), file picker and share menu.
// A widget test, so it runs with the rest of `flutter test` on this machine (no phone needed).
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/main.dart';
import 'package:bubblelibre/widgets/quiz_options_sheet.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'flow_helpers.dart';
import 'screens/harness.dart';

Uint8List _fixture(String name) => File('test/fixtures/flow/$name').readAsBytesSync();

void main() {
  setUpAll(loadBundledFont);

  testWidgets('class, new quiz, print, key, scan, check, results, CSV, report, delete the class', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = FirstQuizIsId1();
    final printed = <String>[];
    final shared = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        sheetRasterProvider.overrideWithValue(fakeSheetRaster),
        ...flowFakes(_fixture, printed: printed, csvs: shared),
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
    await addPeriod3(tester);
    await tapText(tester, 'Quizzes');

    // 2. New quiz, printed as it is created.
    await tester.tap(find.byTooltip('New quiz'));
    await settle(tester);
    await fillNewQuiz(tester);
    expect(printed, isEmpty); // the key comes first (#14)
    await expectPhotographedSheet(tester, db, _fixture);

    // 3. "Type it in now" is the default, so the key opens straight away, and prints when saved.
    await typeKeyAndPrint(tester);
    expect(printed, ['Math Quiz 3']);
    expect(find.byTooltip(quizOptionsLabel), findsOneWidget);
    expect(find.text('Key set'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget); // the strip; the class row says Not started

    // 4. Scan 3 sheets: one with a flag, one unmatched. 5. Check both.
    await scanPeriod3(tester);
    await checkBothSheets(tester);

    // 6. Results and the CSV.
    await readResultsAndExportCsv(tester, shared);

    final rows = Csv().decode(shared.single);
    expect([for (final r in rows.skip(1)) r.sublist(0, 6)], [
      ['Cruz, Ben', '004218', '19', '20', '95', 'ok'],
      ['Reyes, Ana', '004217', '20', '20', '100', 'ok'],
      ['Santos, Carla', '004219', '15', '20', '75', 'ok'],
    ]);
    expect(rows[1][9 + 6], 'C'); // Ben's q7, as checked

    // 7. Each sheet kept the photo the real engine made.
    final photos = (await tester.runAsync(() => db.select(db.sheetPhotos).get()))!;
    expect(photos, hasLength(3));
    for (final p in photos) {
      expect(String.fromCharCodes(p.webp.sublist(8, 12)), 'WEBP');
    }

    // 8. Ben's row opens his sheet and Summary his report; its row opens his sheet, which opens the photo.
    await openBensSummary(tester);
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
