import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/main.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:bubblelibre/widgets/paper_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'harness.dart';
import 'scan_helpers.dart';

/// The whole app on a phone tall enough to show all of Settings, opened from the gear.
Future<void> pumpApp(WidgetTester tester, List<Override> overrides) async {
  tester.view.physicalSize = const Size(360, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: const BubbleLibreApp()));
  await settle(tester);
  await tester.tap(find.byTooltip('Settings'));
  await settle(tester);
}

/// A database file holding one quiz called [quiz].
Future<File> quizFile(WidgetTester tester, String path, String quiz) async {
  final file = File(path);
  await tester.runAsync(() async {
    final db = AppDb.open(file);
    await createQuiz(db, {'name': quiz, 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]});
    await db.close();
  });
  return file;
}

/// Changes a database file behind the app's back, with raw SQL.
Future<void> tamper(WidgetTester tester, File file, List<String> statements) async {
  await tester.runAsync(() async {
    final db = AppDb.open(file);
    for (final s in statements) {
      await db.customStatement(s);
    }
    await db.close();
  });
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the Privacy row says what the switch does, as on the board', (tester) async {
    await pumpScreen(tester, testDb(tester), const SettingsScreen(), height: 2000);
    expect(find.text('Off: scores show only after a scan and when you open a student'), findsOneWidget);
  });

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('settings_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// The app running on a real database file, as on a phone, with [pick] as the file picked.
  Future<void> pumpOnFile(WidgetTester tester, File live, String pick, {int? freeSpace, void Function()? onClear}) async {
    await pumpApp(tester, [
      dbProvider.overrideWith((ref) {
        final db = AppDb.open(live);
        ref.onDispose(db.close);
        return db;
      }),
      dbFileProvider.overrideWithValue(() async => live),
      tempDirProvider.overrideWithValue(() async => tmp),
      pickBackupProvider.overrideWithValue(() async => pick),
      clearPickedFilesProvider.overrideWithValue(() async => onClear?.call()),
      freeSpaceProvider.overrideWithValue((_) async => freeSpace),
    ]);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  /// Taps Restore and waits for the confirm dialog on a backup holding [quiz].
  Future<void> toConfirm(WidgetTester tester, List<Override> extra) async {
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
    final db = testDb(tester);
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      pickBackupProvider.overrideWithValue(() async => backup.path),
      clearPickedFilesProvider.overrideWithValue(() async {}),
      ...extra,
    ]);
    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
  }

  testWidgets('a new install opens in light mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final db = testDb(tester);
    await pumpApp(tester, [dbProvider.overrideWithValue(db)]);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.light);
    expect(Theme.of(tester.element(find.byType(SettingsScreen))).brightness, Brightness.light);
  });

  testWidgets('choosing Dark in Settings switches the app and survives a restart', (tester) async {
    final db = testDb(tester);
    await pumpApp(tester, [dbProvider.overrideWithValue(db)]);
    await tester.tap(find.text('Dark'));
    await settle(tester);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(SettingsScreen))).brightness, Brightness.dark);
    expect(await tester.runAsync(() => db.getPref('theme')), 'dark');

    // A restart: a new container, the same database, the theme known before the first frame.
    final restarted = ProviderContainer(overrides: [dbProvider.overrideWithValue(db)]);
    addTearDown(restarted.dispose);
    await tester.runAsync(() => restarted.read(themeModeProvider.notifier).loaded);
    expect(restarted.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('System follows the phone', (tester) async {
    final db = testDb(tester);
    await pumpApp(tester, [dbProvider.overrideWithValue(db)]);
    await tester.tap(find.text('System'));
    await settle(tester);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.system);
    expect(await tester.runAsync(() => db.getPref('theme')), 'system');
  });

  testWidgets('the rows use the canvas copy', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SettingsScreen(), height: 2000);
    final handle = tester.ensureSemantics();
    for (final text in [
      'APPEARANCE',
      'AFTER EACH SCAN',
      'PRINTING',
      'SAVE YOUR DATA',
      'Works offline. Copies go only to the folders you pick.',
      'Exports show names and IDs. Staff only.',
      'MORE WAYS',
      'HELP',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    // What the old rows said survives for a screen reader.
    for (final said in [
      'Beep, a short tone confirms a saved sheet',
      'Vibrate, useful in a noisy classroom',
      'Paper size, used for student summaries, printed answer keys and item analysis',
      'The app works with no signal. Your data is copied only to the folders you pick.',
      'Exports include full student names and IDs. Share them only with school staff.',
    ]) {
      expect(find.bySemanticsLabel(RegExp(said)), findsOneWidget, reason: said);
    }
    // Gone with the canvas: the install note, the Pass mark row, the new-phone line. Restore stays.
    for (final gone in ['New installs start on Light.', 'Pass mark', 'Per quiz', 'WHEN A SHEET IS SCANNED', 'PRINTING AND GRADING']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.textContaining('Moving to a new phone'), findsNothing);
    expect(find.text('Restore'), findsOneWidget);
    handle.dispose();
    await expectGuidelines(tester);
    await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_screen.png'));
    await pumpScreen(tester, db, const SettingsScreen(), height: 2000, brightness: Brightness.dark);
    await expectGuidelines(tester);
    await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_screen_dark.png'));
  });

  testWidgets('Beep and Vibrate switch separately and can both be off', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SettingsScreen(), height: 2000);
    Future<FeedbackMode?> stored() => tester.runAsync(() => ScanFeedback(db).mode());

    await tester.tap(find.text('Beep'));
    await settle(tester);
    expect(await stored(), FeedbackMode.vibrate);
    await tester.tap(find.text('Vibrate'));
    await settle(tester);
    expect(await stored(), FeedbackMode.off);
    await tester.tap(find.text('Beep'));
    await settle(tester);
    expect(await stored(), FeedbackMode.sound);
  });

  testWidgets('Paper size starts from the region, and one tap changes and stores it', (tester) async {
    final db = testDb(tester);
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, db, const SettingsScreen(), height: 2000);
    expect(find.bySemanticsLabel('Dark'), findsOneWidget); // Appearance says its choices too
    Matcher choice({required bool on}) => isSemantics(isButton: true, isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: on);
    expect(tester.getSemantics(find.bySemanticsLabel('Letter')), choice(on: true)); // the test phone is en_US
    expect(tester.getSemantics(find.bySemanticsLabel('A4')), choice(on: false));
    await tester.tap(find.text('A4'));
    await settle(tester);
    expect(tester.getSemantics(find.bySemanticsLabel('A4')), choice(on: true));
    expect(tester.getSemantics(find.bySemanticsLabel('Letter')), choice(on: false));
    expect(await tester.runAsync(() => db.getPref('paper')), 'a4');
    handle.dispose();
  });

  testWidgets('back up shares one .xlsx file named bubblelibre-backup-<date>.xlsx', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 5}]);
    final shared = <String>[];
    final copy = '${tmp.path}/received.xlsx';
    var alongside = 0;
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) async {
        alongside = File(path).parent.listSync().length;
        File(path).copySync(copy); // what the share menu does with it
        shared.add(path);
        return ShareResultStatus.success;
      }),
    ]);
    await tester.tap(find.text('Share a backup file'));
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    await tester.tap(find.text('Save file'));
    for (var i = 0; i < 250 && shared.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(shared.single.split('/').last, 'bubblelibre-backup-$today.xlsx');
    expect(alongside, 1);
    await settle(tester);

    // The file holds a whole database, not an empty shell.
    await tester.runAsync(() async {
      final inside = '${tmp.path}/received.sqlite';
      expect(await extractBackupDb(copy, inside), isTrue);
      final received = AppDb.open(File(inside));
      expect((await received.allQuizzes()).single.name, 'Math Quiz 3');
      await received.close();
    });
  });

  group('after the share menu closes', () {
    Future<File> sharedFile(WidgetTester tester) async {
      final db = testDb(tester);
      String? shared;
      await pumpApp(tester, [
        dbProvider.overrideWithValue(db),
        tempDirProvider.overrideWithValue(() async => tmp),
        shareBackupProvider.overrideWithValue((path) async {
          shared = path;
          return ShareResultStatus.success;
        }),
      ]);
      await tester.tap(find.text('Share a backup file'));
      await waitFor(tester, find.text('Save file'));
      await tester.pump(const Duration(seconds: 1)); // the sheet slides in
      await tester.tap(find.text('Save file'));
      await waitFor(tester, find.byType(CircularProgressIndicator));
      for (var i = 0; i < 100 && shared == null; i++) {
        await frames(tester);
      }
      await settle(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      return File(shared!);
    }

    testWidgets('Android: our copy is deleted, since share_plus made its own', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final file = await sharedFile(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(file.existsSync(), isFalse);
    });

    testWidgets('iOS: our copy stays until the next launch, since the share reads it directly', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final file = await sharedFile(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(file.existsSync(), isTrue);
    });
  });

  testWidgets('back up asks for school and teacher, remembers them, and Cancel makes no file', (tester) async {
    final db = testDb(tester);
    final shared = <String>[];
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) async {
        shared.add(path);
        return ShareResultStatus.success;
      }),
    ]);
    await tester.tap(find.text('Share a backup file'));
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    expect(find.textContaining('Keep this file as it is. To restore your data later, use the file exactly as the app made it.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(shared, isEmpty);

    await tester.tap(find.text('Share a backup file'));
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    await tester.enterText(labelled('School'), 'Rizal High');
    await tester.enterText(labelled('Teacher'), 'Ms. Cruz');
    await tester.tap(find.text('Save file'));
    for (var i = 0; i < 250 && shared.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await settle(tester);
    expect(await tester.runAsync(() => db.getPref('backup_school')), 'Rizal High');
    expect(await tester.runAsync(() => db.getPref('backup_teacher')), 'Ms. Cruz');

    await tester.tap(find.text('Share a backup file')); // next time they are filled in
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    expect(find.text('Rizal High'), findsOneWidget);
    expect(find.text('Ms. Cruz'), findsOneWidget);
    await tester.tap(find.text('Cancel')); // a sheet left open would keep the static running flag set for the next test
    await settle(tester);
  });

  testWidgets('a failed backup leaves no file behind', (tester) async {
    final db = testDb(tester);
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) async => throw StateError('no share menu')),
    ]);
    await tester.tap(find.text('Share a backup file'));
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    await tester.tap(find.text('Save file'));
    await waitFor(tester, find.text('Could not make the backup. Try again.'));
    expect(Directory('${tmp.path}/shared-backup').existsSync(), isFalse);
    await settle(tester);
  });

  group('the backup date moves only on a hand-off', () {
    const dismissed = "The backup wasn't shared, so it isn't counted. Try again when you're ready.";
    final old = DateTime(2026, 1, 1).toIso8601String();

    for (final (name, status) in [
      ('success', ShareResultStatus.success),
      ('unavailable', ShareResultStatus.unavailable),
      ('dismissed', ShareResultStatus.dismissed),
      ('a throw', null),
    ]) {
      testWidgets(name, (tester) async {
        final db = testDb(tester);
        await tester.runAsync(() => db.setPref('last_backup_at', old));
        var shared = false;
        await pumpApp(tester, [
          dbProvider.overrideWithValue(db),
          tempDirProvider.overrideWithValue(() async => tmp),
          shareBackupProvider.overrideWithValue((_) async {
            shared = true;
            return status ?? (throw StateError('no share menu'));
          }),
        ]);
        final before = DateTime.now();
        await tester.tap(find.text('Share a backup file'));
        await waitFor(tester, find.text('Save file'));
        await tester.pump(const Duration(seconds: 1)); // the sheet slides in
        await tester.tap(find.text('Save file'));
        for (var i = 0; i < 100 && !shared; i++) {
          await frames(tester);
        }
        await settle(tester);
        final now = (await tester.runAsync(() => db.getPref('last_backup_at')))!;
        if (status == ShareResultStatus.success || status == ShareResultStatus.unavailable) {
          // stamped a second before the backup began, so a sheet saved in that second still counts as new
          expect(DateTime.parse(now).isBefore(before.subtract(const Duration(seconds: 1))), isFalse);
          expect(find.text('Last backup: today'), findsOneWidget);
        } else {
          expect(now, old);
        }
        expect(find.text(dismissed), status == ShareResultStatus.dismissed ? findsOneWidget : findsNothing);
        expect(find.text('Could not make the backup. Try again.'), status == null ? findsOneWidget : findsNothing);
      });
    }
  });

  testWidgets('a date that cannot be saved after a good share is not a failed backup', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS; // where our copy must outlive the share
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final db = testDb(tester);
    await tester.runAsync(() => db.customStatement(
        "CREATE TRIGGER no_date BEFORE INSERT ON prefs WHEN NEW.key = 'last_backup_at' BEGIN SELECT RAISE(ABORT, 'full'); END"));
    String? shared;
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) async {
        shared = path;
        return ShareResultStatus.success;
      }),
    ]);
    await tester.tap(find.text('Share a backup file'));
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    await tester.tap(find.text('Save file'));
    for (var i = 0; i < 100 && shared == null; i++) {
      await frames(tester);
    }
    await settle(tester);
    debugDefaultTargetPlatformOverride = null;
    expect(find.text('Could not make the backup. Try again.'), findsNothing);
    expect(File(shared!).existsSync(), isTrue);
    expect(await tester.runAsync(() => db.getPref('last_backup_at')), isNull);
  });

  group('the Back up row says when the last backup was', () {
    testWidgets('never on a fresh install, not recorded yet once there is data', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const SettingsScreen(), height: 2000);
      expect(find.text('Last backup: never'), findsOneWidget);
      await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 5}]);
      await settle(tester);
      expect(find.text('Last backup: not recorded yet'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('with sheets since, as on the board${dark ? ' (dark)' : ''}', (tester) async {
        final db = testDb(tester);
        final (quiz, list) = await seedClassQuiz(tester, db);
        await tester.runAsync(() async {
          for (var i = 0; i < 2; i++) {
            await db.addSheet(quizId: quiz, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
          }
          await db.setPref('last_backup_at', DateTime.now().subtract(const Duration(days: 12)).toIso8601String());
        });
        await pumpScreen(tester, db, const SettingsScreen(), height: 2000, width: 390, brightness: dark ? Brightness.dark : Brightness.light);
        expect(find.text('Last backup: 12 days ago · 2 sheets since'), findsOneWidget);
        await expectGuidelines(tester);
        await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_backup${dark ? '_dark' : ''}.png'));
      });
    }
  });

  testWidgets('a second back up tap does nothing while one runs', (tester) async {
    final db = testDb(tester);
    final done = Completer<ShareResultStatus>();
    var shares = 0;
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) {
        shares++;
        return done.future;
      }),
    ]);
    final button = find.text('Share a backup file');
    await tester.tap(button);
    await waitFor(tester, find.text('Save file'));
    await tester.pump(const Duration(seconds: 1)); // the sheet slides in
    await tester.tap(find.text('Save file'));
    await waitFor(tester, find.byType(CircularProgressIndicator));
    for (var i = 0; i < 100 && shares == 0; i++) {
      await frames(tester);
    }
    await tester.tap(button, warnIfMissed: false);
    await frames(tester);
    done.complete(ShareResultStatus.success);
    await settle(tester);
    expect(shares, 1);
  });

  testWidgets('a second restore tap does nothing while one runs', (tester) async {
    final picked = Completer<String?>();
    var picks = 0;
    final db = testDb(tester);
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      pickBackupProvider.overrideWithValue(() {
        picks++;
        return picked.future;
      }),
      clearPickedFilesProvider.overrideWithValue(() async {}),
    ]);
    final button = find.text('Restore');
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    expect(picks, 1);
    picked.complete(null);
    await settle(tester);
    await tester.tap(button); // and it is free again afterwards
    await settle(tester);
    expect(picks, 2);
  });

  testWidgets('while restoring nothing else can be reached, and the end is announced', (tester) async {
    final restoring = Completer<void>();
    await toConfirm(tester, [restoreDbProvider.overrideWithValue((_) => restoring.future)]);
    await tester.tap(find.text('Replace'));
    await frames(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'), warnIfMissed: false);
    await frames(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Replace everything on this phone?'), findsNothing);
    await tester.binding.handlePopRoute(); // the phone's back button
    await frames(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    restoring.complete();
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Restored from the backup'), findsOneWidget);
  });

  testWidgets('the confirm dialog says what the backup holds', (tester) async {
    await toConfirm(tester, []);
    expect(find.textContaining('This backup holds 1 quiz and 0 sheets.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
  });

  testWidgets('a failed rollback says the data is kept, not that nothing changed', (tester) async {
    // A fake failure here: restore_test.dart makes the real one, with real files.
    await toConfirm(tester, [restoreDbProvider.overrideWithValue((_) async => throw const RestoreRollbackFailed())]);
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Could not restore that file. Your data is kept: close the app and open it again to bring it back.'));
    expect(find.textContaining('Nothing was changed'), findsNothing);
    await settle(tester);
  });

  testWidgets('a database too busy to read the file says so, not "not a backup"', (tester) async {
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
    final db = testDb(tester);
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      pickBackupProvider.overrideWithValue(() async => backup.path),
      clearPickedFilesProvider.overrideWithValue(() async {}),
    ]);
    final holder = AppDb.open(backup); // another connection holding the file locked
    await tester.runAsync(() => holder.customStatement('BEGIN EXCLUSIVE'));
    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Could not read that file. Nothing was changed. Try again.'));
    await tester.runAsync(holder.close);
    await settle(tester);
  });

  group('the picked file is cleared from the cache', () {
    Future<int> restoring(WidgetTester tester, String? pick) async {
      var clears = 0;
      final db = testDb(tester);
      await pumpApp(tester, [
        dbProvider.overrideWithValue(db),
        pickBackupProvider.overrideWithValue(() async => pick),
        clearPickedFilesProvider.overrideWithValue(() async => clears++),
        restoreDbProvider.overrideWithValue((_) async {}),
      ]);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await settle(tester);
      if (find.text('Replace').evaluate().isNotEmpty) {
        await tester.tap(find.text('Replace'));
        await settle(tester);
      }
      return clears;
    }

    testWidgets('when the teacher cancels', (tester) async {
      expect(await restoring(tester, null), 1);
    });

    testWidgets('when the file is refused', (tester) async {
      final bad = File('${tmp.path}/notes.sqlite')..writeAsStringSync('not a database' * 100);
      expect(await restoring(tester, bad.path), 1);
    });

    testWidgets('after a restore', (tester) async {
      final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
      expect(await restoring(tester, backup.path), 1);
    });

    testWidgets('a clear that fails is not a failed restore', (tester) async {
      final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
      final db = testDb(tester);
      await pumpApp(tester, [
        dbProvider.overrideWithValue(db),
        pickBackupProvider.overrideWithValue(() async => backup.path),
        clearPickedFilesProvider.overrideWithValue(() async => throw StateError('no plugin')),
        restoreDbProvider.overrideWithValue((_) async {}),
      ]);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Replace'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      await tester.tap(find.text('Replace'));
      await waitFor(tester, find.text('Restored from the backup'));
      await settle(tester);
    });
  });

  testWidgets('a restore counts as a backup made now, and forgets Not now', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
    final old = DateTime(2026, 1, 1).toIso8601String();
    await tamper(tester, backup, [
      "INSERT INTO prefs (key, value) VALUES ('last_backup_at', '$old'), ('backup_card_closed_at', '$old')",
    ]);
    await pumpOnFile(tester, live, backup.path);
    final before = DateTime.now();
    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Restored from the backup'));
    await settle(tester);
    final db = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(dbProvider);
    final s = (await tester.runAsync(db.backupState))!;
    expect(s.lastBackup!.isBefore(before), isFalse);
    expect(s.closedAt, isNull);
  });

  testWidgets('restoring a backup brings back its quizzes after asking first', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
    await pumpOnFile(tester, live, backup.path);

    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
    // D14, in Delete class's style: a red warning, the safe choice filled, the one that cannot be undone outlined in red
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cancel'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Replace'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await tester.pageBack(); // Settings is pushed from the gear
    await settle(tester);
    expect(find.text('On this phone'), findsOneWidget); // nothing replaced until the teacher agrees

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('From the old phone'));
    await settle(tester); // the restore tidies up after the new database opens
    expect(find.byType(SettingsScreen), findsNothing); // Home restarted on the restored database
    expect(find.text('On this phone'), findsNothing);
    expect(File('${live.path}.old').existsSync(), isFalse);
    expect(File('${live.path}.restoring').existsSync(), isFalse);
  });

  group('the Show scores switch comes from the restored backup', () {
    Future<bool> switchAfterRestore(WidgetTester tester, {required String? live, required String? backup}) async {
      String set(String? v) => v == null
          ? "DELETE FROM prefs WHERE key = 'show_scores_in_lists'"
          : "INSERT OR REPLACE INTO prefs (key, value) VALUES ('show_scores_in_lists', '$v')";
      final liveFile = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final backupFile = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
      await tamper(tester, liveFile, [set(live)]);
      await tamper(tester, backupFile, [set(backup)]);
      await pumpOnFile(tester, liveFile, backupFile.path);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Replace everything on this phone?'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      await tester.tap(find.text('Replace'));
      await waitFor(tester, find.text('From the old phone'));
      await settle(tester);
      await tester.tap(find.byTooltip('Settings'));
      await settle(tester);
      return tester.widget<PaperSwitch>(find.byKey(const Key('show-scores-switch'))).value;
    }

    testWidgets('a backup from before the switch existed leaves scores hidden, even if they were shown', (tester) async {
      expect(await switchAfterRestore(tester, live: 'true', backup: null), isFalse);
    });

    testWidgets('a backup made with scores shown brings them back', (tester) async {
      expect(await switchAfterRestore(tester, live: null, backup: 'true'), isTrue);
    });
  });

  group('an Excel backup', () {
    /// A workbook holding one quiz called [quiz].
    Future<String> workbook(WidgetTester tester, String quiz) async {
      final path = '${tmp.path}/backup.xlsx';
      final db = await quizFile(tester, '${tmp.path}/inside.sqlite', quiz);
      await tester.runAsync(() async {
        final open = AppDb.open(db);
        await writeBackupXlsx(open, path);
        await open.close();
      });
      return path;
    }

    testWidgets('restores after the same confirm, and its extracted copy goes', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'));

      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.textContaining('This backup holds 1 quiz and 0 sheets.'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isTrue);
      await tester.tap(find.text('Replace'));
      await waitFor(tester, find.text('From the old phone'));
      await settle(tester);
      expect(find.text('On this phone'), findsNothing);
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isFalse);
      expect(File('${live.path}.old').existsSync(), isFalse);
    });

    testWidgets('cancelling the confirm changes nothing and the extracted copy goes', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'));
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Replace everything on this phone?'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      await tester.tap(find.text('Cancel'));
      await frames(tester);
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isFalse);
      expect(live.readAsBytesSync(), before);
      await settle(tester);
    });

    testWidgets('a plain Excel file is refused', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      final plain = File('${tmp.path}/plain.xlsx')
        ..writeAsBytesSync(ZipEncoder().encode(Archive()..add(ArchiveFile.string('xl/workbook.xml', '<workbook/>'))));
      await pumpOnFile(tester, live, plain.path);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text("This Excel file isn't a BubbleLibre backup."));
      expect(find.text('Replace everything on this phone?'), findsNothing);
      expect(live.readAsBytesSync(), before);
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isFalse);
      await settle(tester);
    });

    testWidgets('a part bigger than the free space is refused before it is written', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'), freeSpace: 1000);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Not enough space on the phone to restore this file. Nothing was changed.'));
      expect(live.readAsBytesSync(), before);
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isFalse);
      await settle(tester);
    });

    testWidgets('a disk error while unpacking says there is not enough space', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      File('${tmp.path}/restoring-backup').writeAsStringSync('in the way'); // creating the folder fails
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'));
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Not enough space on the phone to restore this file. Nothing was changed.'));
      expect(live.readAsBytesSync(), before);
      await settle(tester);
    });

    testWidgets("the picker's copy is deleted as soon as the backup is unpacked, before the confirm", (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      var cleared = 0;
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'), onClear: () => cleared++);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('Replace everything on this phone?'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      expect(cleared, 1);
      await tester.tap(find.text('Cancel'));
      await frames(tester);
      await settle(tester);
    });

    testWidgets('a truncated file is refused and nothing changes', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      final whole = File(await workbook(tester, 'From the old phone')).readAsBytesSync();
      final cut = File('${tmp.path}/cut.xlsx')..writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));
      await pumpOnFile(tester, live, cut.path);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('This backup file is damaged or incomplete. Nothing was changed.'));
      expect(find.text('Replace everything on this phone?'), findsNothing);
      expect(live.readAsBytesSync(), before);
      expect(Directory('${tmp.path}/restoring-backup').existsSync(), isFalse);
      await settle(tester);
    });

    testWidgets('a workbook whose part is not a database is refused', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final fake = File('${tmp.path}/fake.xlsx')
        ..writeAsBytesSync(ZipEncoder().encode(Archive()..add(ArchiveFile.string(backupPart, 'not a database' * 100))));
      await pumpOnFile(tester, live, fake.path);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('That file is not a BubbleLibre backup. Nothing was changed.'));
      await settle(tester);
    });

    testWidgets('a second restore tap does nothing while one is extracting', (tester) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      await pumpOnFile(tester, live, await workbook(tester, 'From the old phone'));
      final button = find.text('Restore');
      await tester.tap(button);
      await tester.tap(button, warnIfMissed: false);
      await waitFor(tester, find.text('Replace everything on this phone?'));
      await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
      expect(find.text('Replace everything on this phone?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
    });
  });

  testWidgets('an older backup is upgraded by the normal migrations', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'Before photos');
    // Everything v2 did not have yet, as a real file of that age.
    await tamper(tester, backup, [
      for (final t in AppDb.triggers) 'DROP TRIGGER ${RegExp(r'EXISTS (\w+)').firstMatch(t)!.group(1)}', // v9's, which name the columns below
      'DROP TABLE quiz_sets',
      'ALTER TABLE sheets DROP COLUMN set_letter',
      'ALTER TABLE quizzes DROP COLUMN key_sheet_at',
      'ALTER TABLE quizzes DROP COLUMN changed_at',
      'ALTER TABLE class_lists DROP COLUMN changed_at',
      'DROP TABLE student_marks',
      'ALTER TABLE quizzes DROP COLUMN retake_of',
      'ALTER TABLE quizzes DROP COLUMN retake_rule',
      'DROP TABLE quiz_classes',
      'ALTER TABLE quizzes DROP COLUMN pass_percent',
      'ALTER TABLE class_lists DROP COLUMN color',
      'ALTER TABLE students DROP COLUMN added_at',
      'ALTER TABLE students DROP COLUMN left_at',
      'ALTER TABLE students DROP COLUMN back_at',
      'ALTER TABLE students DROP COLUMN removed_at',
      'ALTER TABLE sheets DROP COLUMN moved_from',
      'ALTER TABLE sheets DROP COLUMN typed',
      'ALTER TABLE sheets DROP COLUMN typed_score',
      'ALTER TABLE sheets DROP COLUMN typed_reason',
      'DROP TABLE sheet_photos',
      'PRAGMA user_version = 2',
    ]);
    await pumpOnFile(tester, live, backup.path);

    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Before photos'));
    await settle(tester); // the restore tidies up after the new database opens
  });

  testWidgets('a backup that cannot be opened leaves the phone as it was', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'Broken');
    // It says v1, so the upgrade adds columns it already has and fails halfway through opening.
    await tamper(tester, backup, ['PRAGMA user_version = 1']);
    await pumpOnFile(tester, live, backup.path);

    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.pump(const Duration(milliseconds: 500)); // the sheet slides in
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Could not restore that file. Nothing was changed.'));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget); // nothing changed, so the teacher stays where they were
    await tester.pageBack();
    await settle(tester);
    expect(find.text('On this phone'), findsOneWidget);
    expect(find.text('Broken'), findsNothing);
    expect(File('${live.path}.old').existsSync(), isFalse);
  });

  group('a file that is not a BubbleLibre backup is refused and nothing changes', () {
    Future<void> refused(WidgetTester tester, File bad) async {
      final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
      final before = live.readAsBytesSync();
      await pumpOnFile(tester, live, bad.path);
      await tester.ensureVisible(find.text('Restore'));
      await tester.tap(find.text('Restore'));
      await waitFor(tester, find.text('That file is not a BubbleLibre backup. Nothing was changed.'));
      expect(find.text('Replace everything on this phone?'), findsNothing);
      expect(live.readAsBytesSync(), before);
      await tester.pageBack(); // Settings is pushed from the gear
      await settle(tester);
      expect(find.text('On this phone'), findsOneWidget);
    }

    testWidgets('a text file', (tester) async {
      final bad = File('${tmp.path}/notes.sqlite')..writeAsStringSync('id,name\n004217,Ana Reyes\n' * 100);
      await refused(tester, bad);
    });

    testWidgets('an empty file', (tester) async {
      await refused(tester, File('${tmp.path}/empty.sqlite')..createSync());
    });

    testWidgets("another app's database", (tester) async {
      final bad = await quizFile(tester, '${tmp.path}/other.sqlite', 'x');
      await tamper(tester, bad, ['DROP TABLE sheet_photos', 'DROP TABLE sheets', 'DROP TABLE quizzes']);
      await refused(tester, bad);
    });

    testWidgets('a backup from a newer version of the app', (tester) async {
      final bad = await quizFile(tester, '${tmp.path}/newer.sqlite', 'From the future');
      await tamper(tester, bad, ['PRAGMA user_version = 999']);
      await refused(tester, bad);
    });

    testWidgets('a backup cut short', (tester) async {
      final whole = await quizFile(tester, '${tmp.path}/whole.sqlite', 'x');
      final bytes = whole.readAsBytesSync();
      final cut = File('${tmp.path}/cut.sqlite')..writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      await refused(tester, cut);
    });
  });
}
