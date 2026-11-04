import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:bubblelibre/main.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// The whole app on a phone tall enough to show all of Settings, on the Settings tab.
Future<void> pumpApp(WidgetTester tester, List<Override> overrides) async {
  tester.view.physicalSize = const Size(360, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: const BubbleLibreApp()));
  await settle(tester);
  await tester.tap(find.text('Settings'));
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

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('settings_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// The app running on a real database file, as on a phone, with [pick] as the file picked.
  Future<void> pumpOnFile(WidgetTester tester, File live, String pick) async {
    await pumpApp(tester, [
      dbProvider.overrideWith((ref) {
        final db = AppDb.open(live);
        ref.onDispose(db.close);
        return db;
      }),
      dbFileProvider.overrideWithValue(() async => live),
      pickBackupProvider.overrideWithValue(() async => pick),
    ]);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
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
    await pumpScreen(tester, db, const SettingsScreen(), height: 1100);
    for (final text in [
      'APPEARANCE',
      'New installs start on Light.',
      'WHEN A SHEET IS SCANNED',
      'A short tone confirms a saved sheet',
      'Useful in a noisy classroom',
      'PRINTING AND GRADING',
      'Used for answer sheets and report cards',
      'Set for each quiz when you create it',
      'Per quiz',
      'YOUR DATA',
      'Everything stays on this phone. Nothing is uploaded, and the app works with no signal.',
      'Moving to a new phone? Send the backup file to it, then restore it here.',
      'Exports include full student names and IDs. Share them only with school staff.',
      'BubbleLibre 1.0',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await expectGuidelines(tester);
    await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_screen.png'));
    await pumpScreen(tester, db, const SettingsScreen(), height: 1100, brightness: Brightness.dark);
    await expectGuidelines(tester);
    await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_screen_dark.png'));
  });

  testWidgets('Beep and Vibrate switch separately and can both be off', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SettingsScreen(), height: 1100);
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

  testWidgets('Paper size starts from the region and the choice is stored', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const SettingsScreen(), height: 1100);
    expect(find.text('Letter'), findsOneWidget); // the test phone is en_US
    await tester.tap(find.text('Paper size'));
    await settle(tester);
    await tester.tap(find.text('A4'));
    await settle(tester);
    expect(find.text('A4'), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('paper')), 'a4');
  });

  testWidgets('back up shares one .sqlite file named bubblelibre-backup-<date>.sqlite', (tester) async {
    final db = testDb(tester);
    await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 5}]);
    final shared = <String>[];
    await pumpApp(tester, [
      dbProvider.overrideWithValue(db),
      tempDirProvider.overrideWithValue(() async => tmp),
      shareBackupProvider.overrideWithValue((path) async => shared.add(path)),
    ]);
    await tester.tap(find.text('Back up everything to a file'));
    for (var i = 0; i < 250 && shared.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(shared.single.split('/').last, 'bubblelibre-backup-$today.sqlite');
    expect(File(shared.single).parent.listSync(), hasLength(1));

    // The file is a whole database, not an empty shell.
    await tester.runAsync(() async {
      final copy = AppDb.open(File(shared.single));
      expect((await copy.allQuizzes()).single.name, 'Math Quiz 3');
      await copy.close();
    });
  });

  testWidgets('restoring a backup brings back its quizzes after asking first', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'From the old phone');
    await pumpOnFile(tester, live, backup.path);

    await tester.tap(find.text('Restore from a backup file'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await tester.tap(find.text('Quizzes'));
    await settle(tester);
    expect(find.text('On this phone'), findsOneWidget); // nothing replaced until the teacher agrees

    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.text('Restore from a backup file'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('From the old phone'));
    await settle(tester); // the restore tidies up after the new database opens
    expect(find.text('On this phone'), findsNothing);
    expect(File('${live.path}.old').existsSync(), isFalse);
    expect(File('${live.path}.restoring').existsSync(), isFalse);
  });

  testWidgets('an older backup is upgraded by the normal migrations', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'Before photos');
    // Everything v2 did not have yet, as a real file of that age.
    await tamper(tester, backup, [
      'DROP TABLE quiz_classes',
      'ALTER TABLE quizzes DROP COLUMN pass_percent',
      'DROP TABLE sheet_photos',
      'PRAGMA user_version = 2',
    ]);
    await pumpOnFile(tester, live, backup.path);

    await tester.tap(find.text('Restore from a backup file'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Before photos'));
  });

  testWidgets('a backup that cannot be opened leaves the phone as it was', (tester) async {
    final live = await quizFile(tester, '${tmp.path}/live.sqlite', 'On this phone');
    final backup = await quizFile(tester, '${tmp.path}/backup.sqlite', 'Broken');
    // It says v1, so the upgrade adds columns it already has and fails halfway through opening.
    await tamper(tester, backup, ['PRAGMA user_version = 1']);
    await pumpOnFile(tester, live, backup.path);

    await tester.tap(find.text('Restore from a backup file'));
    await waitFor(tester, find.text('Replace everything on this phone?'));
    await tester.tap(find.text('Replace'));
    await waitFor(tester, find.text('Could not restore that file. Nothing was changed.'));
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
      await tester.tap(find.text('Restore from a backup file'));
      await waitFor(tester, find.text('That file is not a BubbleLibre backup. Nothing was changed.'));
      expect(find.text('Replace everything on this phone?'), findsNothing);
      expect(live.readAsBytesSync(), before);
      await tester.tap(find.text('Quizzes'));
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
