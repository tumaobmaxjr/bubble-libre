import 'dart:convert';

import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/screens/student_sheet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

const _remove = 'Remove this sheet';
const _body = 'Its answers and photo are deleted. Scan it again to bring it back.';

/// A database whose sheets cannot be deleted.
class _CantDelete extends AppDb {
  _CantDelete() : super.memory();

  @override
  Future<void> deleteSheet(int id) => throw StateError('disk full');
}

/// A database whose reads of retake quizzes fail once [failing] is set: the confirm cannot count the other tries.
class _CantCount extends AppDb {
  _CantCount() : super.memory();
  var failing = false;

  @override
  Future<List<Quiz>> retakesOf(int quizId) => failing ? throw StateError('disk error') : super.retakesOf(quizId);
}

void main() {
  setUpAll(loadBundledFont);

  /// A sheet of Ana's on the seeded quiz, with a photo; [student] false leaves it unmatched. Returns its id.
  Future<int> sheet(WidgetTester tester, AppDb db, int quiz, int list, {bool student = true, DateTime? at}) async => (await tester.runAsync(() async {
        final ana = (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ana Reyes');
        final id = await db.addSheet(
            quizId: quiz,
            classListId: list,
            studentRowId: student ? ana.id : null,
            responsesJson: jsonEncode({'student_id': '004217', for (var q = 1; q <= 20; q++) 'q$q': 'A'}),
            flagsJson: '[]',
            resolvedJson: '{}',
            photo: Uint8List.fromList([1, 2, 3]));
        if (at != null) await db.customStatement('UPDATE sheets SET created_at = ? WHERE id = ?', [at.millisecondsSinceEpoch ~/ 1000, id]);
        return id;
      }))!;

  /// A page with an Open button, so the sheet screen has a screen below it to show the snackbar on.
  Future<void> open(WidgetTester tester, AppDb db, int quiz, int id) async {
    await pumpScreen(tester, db,
        Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: quiz, sheetId: id))), child: const Text('Open')))));
    await tester.tap(find.text('Open'));
    await settle(tester);
  }

  Future<void> reveal(WidgetTester tester) => tester.scrollUntilVisible(find.text(_remove), 200, scrollable: find.byType(Scrollable).first);

  testWidgets('a matched sheet, an unmatched sheet and a sheet with no key each show Remove this sheet at the end', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final noKey = await seedQuiz(tester, db, 'No key quiz', [{...abcd, 'count': 5}]);
    final matched = await sheet(tester, db, quiz, list);
    final unmatched = await sheet(tester, db, quiz, list, student: false);
    final keyless = await tester.runAsync(() => db.addSheet(quizId: noKey, classListId: list, responsesJson: '{"student_id":"1"}', flagsJson: '[]', resolvedJson: '{}'));
    for (final (q, id) in [(quiz, matched), (quiz, unmatched), (noKey, keyless!)]) {
      await pumpScreen(tester, db, StudentSheetScreen(quizId: q, sheetId: id));
      await reveal(tester);
      expect(find.text(_remove), findsOneWidget);
      final size = tester.getSize(find.ancestor(of: find.text(_remove), matching: find.bySubtype<ButtonStyleButton>()).first);
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('the confirm says exactly what is lost; Cancel keeps the sheet', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final id = await sheet(tester, db, quiz, list);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id));
    await reveal(tester);
    await tester.tap(find.text(_remove));
    await settle(tester);
    expect(find.text('Remove this sheet?'), findsOneWidget);
    expect(find.text(_body), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!.map((s) => s.id), [id]);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
  });

  for (final (others, tail) in [(1, ' The other try stays.'), (2, ' The other 2 tries stay.')]) {
    testWidgets('with $others other ${others == 1 ? 'try' : 'tries'} the confirm says so', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      for (var i = 0; i < others; i++) {
        await sheet(tester, db, quiz, list, at: DateTime(2026, 11, 1 + i));
      }
      final id = await sheet(tester, db, quiz, list, at: DateTime(2026, 11, 20));
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id));
      await reveal(tester);
      await tester.tap(find.text(_remove));
      await settle(tester);
      expect(find.text('$_body$tail'), findsOneWidget);
    });
  }

  testWidgets('Remove deletes the sheet and its photo, pops, and says so on the screen below', (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final id = await sheet(tester, db, quiz, list);
    await open(tester, db, quiz, id);
    await reveal(tester);
    await tester.tap(find.text(_remove));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pump();
    await settle(tester);
    expect(await tester.runAsync(() => db.sheetsFor(quiz)), isEmpty);
    expect(await tester.runAsync(() => db.sheetPhoto(id)), isNull);
    expect(find.byType(StudentSheetScreen), findsNothing);
    expect(find.text('Sheet removed.'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('a delete that fails says so, the screen stays and the sheet is still there', (tester) async {
    final db = _CantDelete();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final (quiz, list) = await seedClassQuiz(tester, db);
    final id = await sheet(tester, db, quiz, list);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id));
    await reveal(tester);
    await tester.tap(find.text(_remove));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    expect(find.text("Couldn't remove the sheet. Try again."), findsOneWidget);
    expect(find.byType(StudentSheetScreen), findsOneWidget);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(1));
  });

  testWidgets('a count of the other tries that fails says so before any confirm, and keeps the sheet', (tester) async {
    final db = _CantCount();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final (quiz, list) = await seedClassQuiz(tester, db);
    final id = await sheet(tester, db, quiz, list);
    await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id));
    await reveal(tester);
    db.failing = true;
    await tester.tap(find.text(_remove));
    await settle(tester);
    expect(find.text('Remove this sheet?'), findsNothing);
    expect(find.text("Couldn't remove the sheet. Try again."), findsOneWidget);
    db.failing = false;
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(1));
  });

  testWidgets("removing try 2 of 3 makes the old try 3 the student's try 2", (tester) async {
    final db = testDb(tester);
    final (quiz, list) = await seedClassQuiz(tester, db);
    final ids = [for (var i = 1; i <= 3; i++) await sheet(tester, db, quiz, list, at: DateTime(2026, 11, i))];
    await open(tester, db, quiz, ids[1]);
    await reveal(tester);
    await tester.tap(find.text(_remove));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    final ana = (await tester.runAsync(() async => (await db.studentsIn(list)).firstWhere((s) => s.name == 'Ana Reyes')))!;
    final tries = (await tester.runAsync(() => sheetsOfStudent(db, quiz, ana.id)))!;
    expect(tries.map((s) => s.id), [ids[0], ids[2]]); // two tries: the old try 3 is now try 2
  });

  testWidgets("the check screen's Remove shows the same failure line", (tester) async {
    final db = _CantDelete();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
    final (quiz, list) = await seedClassQuiz(tester, db);
    final id = await sheet(tester, db, quiz, list, student: false);
    await pumpScreen(tester, db, CheckScreen(quizId: quiz, classListId: list, onlySheetId: id));
    await tester.scrollUntilVisible(find.text(_remove), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text(_remove));
    await settle(tester);
    expect(find.text(_body), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    expect(find.text("Couldn't remove the sheet. Try again."), findsOneWidget);
    expect((await tester.runAsync(() => db.sheetsFor(quiz)))!, hasLength(1));
  });

  testWidgets('from the scanner: a sheet to check is opened and removed; the saved count and the visit forget it', (tester) async {
    final db = testDb(tester);
    final (quiz, _) = await seedClassQuiz(tester, db);
    await pumpScreen(tester, db, const ScanScreen(), overrides: [
      engineProvider.overrideWithValue(StubEngine([
        () => outcome('004217', {'q1': 'A'}, flags: [Flag(questionId: 'q7', reason: 'erased', cells: [(0, 0), (0, 2)], suggestion: 'A')], quiz: quiz),
      ])),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List.fromList([1, 2, 3]))),
    ]);
    await tester.tap(find.byTooltip('Take the photo now'));
    await settle(tester);
    expect(find.text('1 sheet saved so far'), findsOneWidget);
    await tester.tap(find.textContaining('Tap to fix now'));
    await settle(tester);
    await reveal(tester);
    await tester.tap(find.text(_remove));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    expect(find.byType(StudentSheetScreen), findsNothing);
    expect(find.text('0 sheets saved so far'), findsOneWidget);
    expect(find.text('Sheet removed.'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    final dark = b == Brightness.dark ? '_dark' : '';
    testWidgets('golden: the button at the end of the sheet, and the confirm with other tries (${b.name})', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await sheet(tester, db, quiz, list, at: DateTime(2026, 11, 1, 9, 30));
      await sheet(tester, db, quiz, list, at: DateTime(2026, 11, 2, 9, 30)); // two other tries, as the board draws it
      final id = await sheet(tester, db, quiz, list, at: DateTime(2026, 11, 4, 9, 47));
      await pumpScreen(tester, db, StudentSheetScreen(quizId: quiz, sheetId: id), brightness: b, height: 844);
      await reveal(tester);
      await expectLater(find.byType(StudentSheetScreen), matchesGoldenFile('goldens/sheet_remove_button$dark.png'));
      await tester.tap(find.text(_remove));
      await settle(tester);
      expect(find.text('$_body The other 2 tries stay.'), findsOneWidget);
      await expectGuidelines(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sheet_remove_confirm_tries$dark.png'));
    });
  }
}
