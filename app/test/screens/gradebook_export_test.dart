import 'dart:async';
import 'dart:typed_data';

import 'package:bubblelibre/widgets/progress.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/backup_sheet.dart';
import 'package:bubblelibre/widgets/gradebook_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import '../data/gradebook_fixture.dart';
import 'harness.dart';

typedef Open = ({int toCheck, List<String> toCheckQuizzes, List<String> noKey, bool noColumns});

Open open({int toCheck = 0, List<String> quizzes = const [], List<String> noKey = const [], bool noColumns = false}) =>
    (toCheck: toCheck, toCheckQuizzes: quizzes, noKey: noKey, noColumns: noColumns);

const _rest = ' Those cells say To check or No key yet, not a number, and those students have no average yet. '
    'Check them first if you need final grades.';

String _today() {
  final n = DateTime.now();
  return '${n.year}-${'${n.month}'.padLeft(2, '0')}-${'${n.day}'.padLeft(2, '0')}';
}

/// What the fake share menu was handed.
class Shares {
  Shares([this.answer = ShareResultStatus.success]);
  ShareResultStatus? answer; // null: the share throws
  Completer<void>? hold;
  final files = <({Uint8List bytes, String name})>[];

  Future<ShareResultStatus> call(List<int> xlsx, String name) async {
    files.add((bytes: Uint8List.fromList(xlsx), name: name));
    await hold?.future;
    return answer ?? (throw StateError('no share menu'));
  }
}

void main() {
  setUpAll(loadBundledFont);

  group('gradebookNote', () {
    test('one score to check', () {
      expect(
          gradebookNote(open(toCheck: 1, quizzes: ['Math Quiz 3'])),
          '1 score is still to check on Math Quiz 3. Its cell says To check, not a number, and that student has no average yet. '
          'Check it first if you need final grades.');
    });

    test('several scores to check, on one quiz or on several', () {
      const rest = ' Those cells say To check, not a number, and those students have no average yet. '
          'Check them first if you need final grades.';
      expect(gradebookNote(open(toCheck: 2, quizzes: ['Math Quiz 3'])), '2 scores are still to check on Math Quiz 3.$rest');
      expect(gradebookNote(open(toCheck: 3, quizzes: ['Math Quiz 1', 'Math Quiz 3'])), '3 scores are still to check.$rest');
    });

    test('a missing key, one quiz or several', () {
      expect(
          gradebookNote(open(noKey: ['Quiz 4'])),
          'Quiz 4 has no answer key yet. Its cells say No key yet, not a number, and those students have no average yet. '
          'Add the key first if you need final grades.');
      expect(
          gradebookNote(open(noKey: ['Quiz 4', 'Quiz 5'])),
          '2 quizzes have no answer key yet. Their cells say No key yet, not a number, and those students have no average yet. '
          'Add the keys first if you need final grades.');
    });

    test('cells to check and a missing key', () {
      expect(gradebookNote(open(toCheck: 1, quizzes: ['Math Quiz 3'], noKey: ['Quiz 4'])),
          '1 score is still to check on Math Quiz 3. Quiz 4 has no answer key yet.$_rest');
    });

    test('nothing open, no note', () {
      expect(gradebookNote(open()), isNull);
      expect(gradebookNote(open(noColumns: true)), isNull);
    });
  });

  Future<int> board(WidgetTester tester, AppDb db) async => (await tester.runAsync(() => boardFixture(db)))!.cls;

  Future<void> pumpClass(WidgetTester tester, AppDb db, int cls, Shares shares) =>
      pumpScreen(tester, db, ClassListScreen(classListId: cls), height: 844, overrides: [shareGradebookProvider.overrideWithValue(shares.call)]);

  Future<void> pumpSettings(WidgetTester tester, AppDb db, Shares shares) =>
      pumpScreen(tester, db, const SettingsScreen(), height: 1300, overrides: [shareGradebookProvider.overrideWithValue(shares.call)]);

  /// Taps [button], waits for the confirm sheet, and lets it slide in.
  Future<void> openSheet(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await waitFor(tester, find.text('Share file'));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Closes the sheet: one left open would keep the export "running" into the next test.
  Future<void> cancel(WidgetTester tester) async {
    await tester.tap(find.text('Cancel'));
    await settle(tester);
  }

  /// Taps Share file and waits until the file is handed over (the zip runs in an isolate).
  Future<void> shareIt(WidgetTester tester, Shares shares) async {
    await tester.tap(find.text('Share file'));
    for (var i = 0; i < 300 && shares.files.isEmpty; i++) {
      await frames(tester);
    }
    expect(shares.files, hasLength(1));
    if (shares.hold == null) await settle(tester);
  }

  final classButton = find.byTooltip('Export gradebook');

  group('from a class', () {
    testWidgets('shares one file of that class', (tester) async {
      final db = testDb(tester);
      final cls = await board(tester, db);
      await tester.runAsync(() => db.addClassList('Grade 7 Narra'));
      final shares = Shares();
      await pumpClass(tester, db, cls, shares);
      await openSheet(tester, classButton);
      expect(find.text('GRADE 8 RIZAL · 3 QUIZZES'), findsOneWidget);
      expect(find.textContaining('1 score is still to check on Math Quiz 3.', findRichText: true), findsOneWidget);
      expect(find.text('It has full student names and IDs. Share it only with school staff.'), findsOneWidget);
      await shareIt(tester, shares);
      expect(shares.files.single.name, 'Grade 8 Rizal gradebook ${_today()}.xlsx');
      expect(readXlsx(shares.files.single.bytes).keys, ['Grade 8 Rizal']);
      expect(find.text('Gradebook shared'), findsOneWidget);
    });

    testWidgets('Cancel makes no file', (tester) async {
      final db = testDb(tester);
      final shares = Shares();
      await pumpClass(tester, db, await board(tester, db), shares);
      await openSheet(tester, classButton);
      await tester.enterText(labelled('School'), 'Not kept');
      await cancel(tester);
      expect(shares.files, isEmpty);
      expect(await tester.runAsync(() => db.getPref('backup_school')), isNull);
    });

    for (final (name, status, said) in [
      ('dismissed says nothing', ShareResultStatus.dismissed, null),
      ('unavailable says Sent to the share menu', ShareResultStatus.unavailable, 'Sent to the share menu'),
      ('success says shared', ShareResultStatus.success, 'Gradebook shared'),
      ('a failed share says so', null, 'Could not make the gradebook. Try again.'),
    ]) {
      testWidgets('$name, and the backup date never moves', (tester) async {
        final db = testDb(tester);
        final cls = await board(tester, db);
        final old = DateTime(2026, 1, 1).toIso8601String();
        await tester.runAsync(() => db.setPref('last_backup_at', old));
        final shares = Shares(status);
        await pumpClass(tester, db, cls, shares);
        await openSheet(tester, classButton);
        await shareIt(tester, shares);
        expect(find.byType(SnackBar), said == null ? findsNothing : findsOneWidget);
        if (said != null) expect(find.text(said), findsOneWidget);
        expect(find.byType(TopProgressBar), findsNothing);
        expect(await tester.runAsync(() => db.getPref('last_backup_at')), old);
      });
    }

    testWidgets('a second tap while one runs does nothing', (tester) async {
      final db = testDb(tester);
      final shares = Shares()..hold = Completer<void>();
      await pumpClass(tester, db, await board(tester, db), shares);
      // two taps before the sheet is up
      await tester.tap(classButton);
      await tester.tap(classButton);
      await waitFor(tester, find.text('Share file'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GradebookSheet), findsOneWidget);
      await shareIt(tester, shares);
      expect(find.text('Making the gradebook…'), findsOneWidget);
      shares.hold!.complete();
      await settle(tester);
      expect(shares.files, hasLength(1));
      expect(find.byType(GradebookSheet), findsNothing);
    });

    testWidgets('school and teacher are the saved ones, and what is typed is saved and written', (tester) async {
      final db = testDb(tester);
      final cls = await board(tester, db);
      await tester.runAsync(() => db.setPref('backup_school', 'Old School'));
      final shares = Shares();
      await pumpClass(tester, db, cls, shares);
      await openSheet(tester, classButton);
      expect(find.text('Old School'), findsOneWidget);
      await tester.enterText(labelled('School'), ' San Isidro NHS ');
      await tester.enterText(labelled('Teacher'), 'Ms. Reyes');
      await shareIt(tester, shares);
      expect(await tester.runAsync(() => db.getPref('backup_school')), 'San Isidro NHS');
      expect(await tester.runAsync(() => db.getPref('backup_teacher')), 'Ms. Reyes');
      final rows = readXlsx(shares.files.single.bytes).values.single;
      expect(rows[1].take(2), ['School', 'San Isidro NHS']);
      expect(rows[2].take(2), ['Teacher', 'Ms. Reyes']);
    });

    testWidgets('a class with no quiz scanned gets the soft note', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() async {
        final c = await db.addClassList('Grade 7 Narra');
        await student(db, c, '004217', 'Reyes, Ana');
        return c;
      }))!;
      await pumpClass(tester, db, cls, Shares());
      await openSheet(tester, classButton);
      expect(find.text('GRADE 7 NARRA · 0 QUIZZES'), findsOneWidget);
      expect(find.text('No quiz has sheets from this class yet. The file will list the students, with no scores.'), findsOneWidget);
      await cancel(tester);
    });

    testWidgets('an empty class has no button', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Empty')))!;
      await pumpClass(tester, db, cls, Shares());
      expect(find.text('No students yet'), findsOneWidget);
      expect(classButton, findsNothing);
    });

    testWidgets('the button and the sheet buttons are big enough to tap', (tester) async {
      final db = testDb(tester);
      await pumpClass(tester, db, await board(tester, db), Shares());
      expect(tester.getSize(find.ancestor(of: classButton, matching: find.byType(IconButton)).first).shortestSide, greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await openSheet(tester, classButton);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      for (final b in [find.widgetWithText(OutlinedButton, 'Cancel'), find.widgetWithText(FilledButton, 'Share file')]) {
        expect(tester.getSize(b).height, 56);
      }
      await cancel(tester);
    });
  });

  group('from Settings', () {
    final row = find.text('Export gradebook');

    testWidgets('every class in one file, a tab each', (tester) async {
      final db = testDb(tester);
      await board(tester, db);
      await tester.runAsync(() => db.addClassList('Grade 7 Narra'));
      final shares = Shares();
      await pumpSettings(tester, db, shares);
      expect(find.text('Scores for school forms. Can\'t be restored.'), findsOneWidget);
      expect(tester.getTopLeft(row).dy, greaterThan(tester.getTopLeft(find.text('Share a backup file')).dy));
      await openSheet(tester, row);
      expect(find.text('ALL CLASSES · 2'), findsOneWidget);
      expect(find.textContaining('one tab for each class'), findsOneWidget);
      await shareIt(tester, shares);
      expect(shares.files.single.name, 'All classes gradebook ${_today()}.xlsx');
      expect(readXlsx(shares.files.single.bytes).keys, ['Grade 7 Narra', 'Grade 8 Rizal']);
    });

    testWidgets('no quiz anywhere gets the soft note', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() async => student(db, await db.addClassList('Grade 7 Narra'), '004217', 'Reyes, Ana'));
      await pumpSettings(tester, db, Shares());
      await openSheet(tester, row);
      expect(find.text('No quiz has sheets yet. The file will list the students, with no scores.'), findsOneWidget);
      await cancel(tester);
    });

    testWidgets('classes deleted before the tap make no file', (tester) async {
      final db = testDb(tester);
      final cls = (await tester.runAsync(() => db.addClassList('Grade 7 Narra')))!;
      final shares = Shares();
      await pumpSettings(tester, db, shares);
      await tester.runAsync(() => db.deleteClassList(cls));
      await tester.tap(row);
      await settle(tester);
      expect(find.byType(GradebookSheet), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(shares.files, isEmpty);
    });

    testWidgets('classes with no students and no quiz are promised no list', (tester) async {
      final db = testDb(tester);
      await tester.runAsync(() => db.addClassList('Grade 7 Narra'));
      await pumpSettings(tester, db, Shares());
      await openSheet(tester, row);
      expect(find.text('No quiz has sheets yet.'), findsOneWidget);
      await cancel(tester);
    });

    testWidgets('with no classes the row is off', (tester) async {
      final db = testDb(tester);
      final handle = tester.ensureSemantics();
      await pumpSettings(tester, db, Shares());
      expect(find.text('No classes yet'), findsOneWidget);
      expect(find.text('Scores for school forms. Can\'t be restored.'), findsNothing);
      final said = tester.getSemantics(find.bySemanticsLabel('Export gradebook, no classes yet'));
      expect(said, isNot(isSemantics(hasTapAction: true)));
      await tester.tap(row);
      await settle(tester);
      expect(find.byType(GradebookSheet), findsNothing);
      handle.dispose();
    });
  });

  for (final scale in [1.5, 2.0]) {
    for (final (confirm, sheet) in [
      ('Share file', const GradebookSheet(eyebrow: 'Grade 8 Rizal · 3 quizzes', allClasses: false)),
      ('Save file', const BackupSheet()),
    ]) {
      testWidgets('at ${scale}x text, Cancel and $confirm are stacked and 56 high', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpScreen(tester, testDb(tester), Scaffold(body: SingleChildScrollView(child: sheet)), height: 1600);
        final share = find.widgetWithText(FilledButton, confirm), no = find.widgetWithText(OutlinedButton, 'Cancel');
        expect((tester.getSize(share), tester.getSize(no)), (const Size(320, 56), const Size(320, 56)));
        expect(tester.getBottomLeft(share).dy, lessThan(tester.getTopLeft(no).dy));
      });
    }
  }

  testWidgets('golden: the sheet for every class with no scores', (tester) async {
    await pumpScreen(
        tester,
        testDb(tester),
        Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: Builder(
                    builder: (context) => Material(
                        color: context.palette.paper,
                        child: const GradebookSheet(
                            eyebrow: 'All classes · 2',
                            allClasses: true,
                            softNote: 'No quiz has sheets yet. The file will list the students, with no scores.'))))),
        height: 640,
        width: 390);
    await expectLater(find.byType(GradebookSheet), matchesGoldenFile('goldens/gradebook_sheet_all_empty.png'));
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('golden: the gradebook sheet$suffix', (tester) async {
      final db = testDb(tester);
      await pumpScreen(
          tester,
          db,
          Scaffold(
              body: Align(
                  alignment: Alignment.bottomCenter,
                  child: Builder(
                      builder: (context) => Material(
                          color: context.palette.paper,
                          child: GradebookSheet(
                              eyebrow: 'Grade 8 Rizal · 3 quizzes',
                              allClasses: false,
                              note: gradebookNote(open(toCheck: 1, quizzes: ['Math Quiz 3'])),
                              school: 'San Isidro National High School',
                              teacher: 'Ms. Lourdes Reyes'))))),
          height: 640,
          width: 390,
          brightness: brightness);
      await expectLater(find.byType(GradebookSheet), matchesGoldenFile('goldens/gradebook_sheet$suffix.png'));
    });
  }
}
