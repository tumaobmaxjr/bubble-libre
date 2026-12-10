import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/data/backup_folder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_backup_folder.dart';
import 'harness.dart';

/// Frames until the progress dialog is gone.
Future<void> untilIdle(WidgetTester tester) async {
  for (var i = 0; i < 20 && (i == 0 || find.byType(CircularProgressIndicator).evaluate().isNotEmpty); i++) {
    await frames(tester);
  }
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  late Directory tmp;
  late FakeBackupFolder folder;
  late String? picked;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('backup_folder_settings');
    folder = FakeBackupFolder();
    picked = null;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<dynamic> open(WidgetTester tester, {Map<String, String> prefs = const {}}) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      for (final e in prefs.entries) {
        await db.setPref(e.key, e.value);
      }
    });
    await pumpScreen(tester, db, const SettingsScreen(), height: 2000, overrides: [
      backupFolderProvider.overrideWithValue(folder),
      tempDirProvider.overrideWithValue(() async => tmp),
      pickBackupProvider.overrideWithValue(() async => picked),
    ]);
    return db;
  }

  const set = {'backup_folder_uri': 'content://x', 'backup_folder_name': 'Documents'};
  const names = ['BubbleLibre backup 2026-12-09.xlsx', 'BubbleLibre backup 2026-12-10.xlsx'];

  testWidgets('not set: says so, with the note about the phone', (tester) async {
    await open(tester);
    expect(find.text('Save to a folder'), findsOneWidget);
    expect(find.text('Not set. Pick one and backups happen by themselves.'), findsOneWidget);
    expect(find.text("The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app."), findsOneWidget);
    expect(find.text('Last saved: today'), findsNothing);
  });

  testWidgets('rows: Save to a folder, Restore, then More ways with Share a backup file and Export gradebook', (tester) async {
    await open(tester);
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    final order = ['Save to a folder', 'Restore', 'MORE WAYS', 'Share a backup file', 'Export gradebook'];
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i]), greaterThan(y(order[i - 1])), reason: order[i]);
    }
    expect(find.text('REPORTS'), findsNothing);
  });

  testWidgets('after a folder backup the row says Last saved: today', (tester) async {
    await open(tester, prefs: {...set, 'last_backup_at': DateTime.now().toIso8601String(), 'last_backup_where': 'folder'});
    expect(find.text('Last saved: today'), findsOneWidget);
  });

  testWidgets('picking saves the folder and shows its name', (tester) async {
    folder.pickResult = (uri: 'content://x', name: 'Documents');
    final db = await open(tester, prefs: {'backup_folder_lost': '1'});
    await tester.tap(find.text('Save to a folder'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2))); // the backup it starts does real file work
    await untilIdle(tester);
    expect(find.text('Documents'), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('backup_folder_uri')), 'content://x');
    expect(find.text('Folder not found. Pick it again.'), findsNothing);
  });

  testWidgets('a folder that cannot be used says so and changes nothing', (tester) async {
    final db = await open(tester, prefs: set);
    for (final e in <Object>[const FolderLost(), PlatformException(code: 'io')]) {
      folder.pickThrows = e;
      await tester.tap(find.text('Save to a folder'));
      await settle(tester);
      expect(find.text('Could not use that folder. Pick another.'), findsOneWidget);
      expect(await tester.runAsync(() => db.getPref('backup_folder_uri')), 'content://x');
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    }
  });

  testWidgets('changing folder releases the old one and backs up now, with no new sheets', (tester) async {
    folder.pickResult = (uri: 'content://y', name: 'Other');
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('Save to a folder'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await untilIdle(tester);
    expect(folder.released, ['content://x']);
    expect(folder.files['Backups'], hasLength(1));
    expect((await tester.runAsync(() => db.backupState()))!.lastInFolder, isTrue);
  });

  testWidgets('lost: says to pick it again', (tester) async {
    await open(tester, prefs: {...set, 'backup_folder_lost': '1'});
    expect(find.text('Folder not found. Pick it again.'), findsOneWidget);
  });

  testWidgets('the row reads as one label', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, prefs: set);
    expect(find.bySemanticsLabel(RegExp('Save to a folder, Documents')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Restore offers the folder newest first, then Choose another file', (tester) async {
    folder.files['Backups'] = {for (final n in [...names, 'BubbleLibre backup 2026-12-10.xlsx.partial', 'notes.xlsx']) n: [1, 2, 3]};
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(find.text('Dec 10, 2026'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Dec 10, 2026')).dy, lessThan(tester.getTopLeft(find.text('Dec 9, 2026')).dy));
    expect(find.text('Choose another file'), findsOneWidget);
    expect(find.textContaining('partial'), findsNothing);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restore_sheet.png'));
    await tester.tap(find.text('Dec 10, 2026'));
    await untilIdle(tester);
    expect(folder.copyOuts.single.name, names[1]);
    expect(folder.copyOuts.single.dest, startsWith(tmp.path));
    expect(find.text('That file is not a BubbleLibre backup. Nothing was changed.'), findsOneWidget);
  });

  testWidgets('a folder that is gone while copying is marked lost', (tester) async {
    folder.files['Backups'] = {names[1]: [1]};
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    folder.lost = true;
    await tester.tap(find.text('Dec 10, 2026'));
    await untilIdle(tester);
    expect(find.text('Folder not found. Pick it again.'), findsWidgets);
    expect(await tester.runAsync(() => db.getPref('backup_folder_lost')), '1');
  });

  testWidgets('another copy error says to try again', (tester) async {
    folder.files['Backups'] = {names[1]: [1]};
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    folder.ioError = true;
    await tester.tap(find.text('Dec 10, 2026'));
    await untilIdle(tester);
    expect(find.text('Could not open that backup. Try again.'), findsOneWidget);
  });

  testWidgets('no backups in the folder goes straight to the file picker', (tester) async {
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(find.text('Choose another file'), findsNothing); // picker returned null: nothing happens
  });
}
