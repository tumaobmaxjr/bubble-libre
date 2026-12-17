import 'dart:async';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/auto_backup.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/data/backup_folder.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/exclusive.dart';
import 'package:bubblelibre/data/quiz_data.dart';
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

/// A Restore row by what a screen reader hears: its date and its place.
Finder backupRow(String said) => find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == said);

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

  Future<dynamic> open(WidgetTester tester, {Map<String, String> prefs = const {}, AppDb? onDb}) async {
    final db = onDb ?? testDb(tester);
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

  const set = {'phone_folder_uri': 'content://x', 'phone_folder_name': 'Documents'};
  const cloudSet = {'cloud_folder_uri': 'content://c', 'cloud_folder_name': 'BubbleLibre'};
  const names = ['BubbleLibre backup 2026-12-09.xlsx', 'BubbleLibre backup 2026-12-10.xlsx'];
  FakeBackupFolder driveFolder() => folder.others['content://c'] = FakeBackupFolder()..described = (where: 'Google Drive › BubbleLibre', cloud: true);
  const phoneOnly = "That folder is on this phone. Pick one in Google Drive or another cloud.";
  const cloudOnly = 'That folder is in the cloud. Pick one on this phone.';

  testWidgets('not set: both rows say so, with the note about the files', (tester) async {
    await open(tester);
    expect(find.text('Save your data'.toUpperCase()), findsOneWidget);
    expect(find.text('On this phone'), findsOneWidget);
    expect(find.text('In the cloud'), findsOneWidget);
    expect(find.text('Not set. Tap to pick a folder.'), findsOneWidget);
    expect(find.text('Not set. Tap to pick a folder in Google Drive.'), findsOneWidget);
    expect(find.text("The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app."), findsOneWidget);
    expect(find.textContaining('Saved'), findsNothing);
  });

  testWidgets('rows: On this phone, In the cloud, Restore, then More ways with Share a backup file and Export gradebook', (tester) async {
    await open(tester);
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    final order = ['On this phone', 'In the cloud', 'Restore', 'MORE WAYS', 'Share a backup file', 'Export gradebook'];
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i]), greaterThan(y(order[i - 1])), reason: order[i]);
    }
    expect(find.text('REPORTS'), findsNothing);
  });

  testWidgets('after a folder backup the row says where, and Saved today', (tester) async {
    await open(tester, prefs: {...set, 'phone_last_saved_at': DateTime(2026, 12, 10, 13, 15).toIso8601String()});
    expect(find.text('Phone storage › Documents › BubbleLibre'), findsOneWidget);
    expect(find.textContaining('Saved '), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('both rows with where and status${dark ? ' (dark)' : ''}', (tester) async {
      driveFolder();
      final db = testDb(tester);
      await tester.runAsync(() async {
        for (final e in {
          ...set,
          ...cloudSet,
          'phone_last_saved_at': DateTime(2026, 12, 3, 13, 15).toIso8601String(),
          'cloud_last_saved_at': DateTime(2026, 12, 3, 13, 15).toIso8601String(),
          'cloud_folder_error': '1',
        }.entries) {
          await db.setPref(e.key, e.value);
        }
      });
      await pumpScreen(tester, db, const SettingsScreen(), height: 1000, width: 390, brightness: dark ? Brightness.dark : Brightness.light, overrides: [backupFolderProvider.overrideWithValue(folder)]);
      await expectLater(find.byType(SettingsScreen), matchesGoldenFile('goldens/settings_folder${dark ? '_dark' : ''}.png'));
    });
  }

  testWidgets('a Drive folder shows on the cloud row, with its own status', (tester) async {
    driveFolder();
    await open(tester, prefs: {...cloudSet, 'cloud_folder_lost': '1'});
    expect(find.text('Google Drive › BubbleLibre'), findsNothing); // lost: the saved name is shown instead
    expect(find.text("Couldn't save. Folder not found. Tap to pick again."), findsOneWidget);
    expect(find.text('Not set. Tap to pick a folder.'), findsOneWidget); // the phone row is untouched
  });

  testWidgets('a cloud folder that is fine says where', (tester) async {
    driveFolder();
    await open(tester, prefs: cloudSet);
    expect(find.text('Google Drive › BubbleLibre'), findsOneWidget);
  });

  testWidgets('when describe fails the row shows the saved folder name', (tester) async {
    folder.describeThrows = PlatformException(code: 'io');
    await open(tester, prefs: set);
    expect(find.text('Documents'), findsOneWidget);
  });

  testWidgets('with the description stored, Settings asks the folder nothing', (tester) async {
    await open(tester, prefs: {...set, 'phone_folder_where': 'Phone storage › Documents', 'phone_folder_cloud': ''});
    expect(find.text('Phone storage › Documents'), findsOneWidget);
    expect(folder.describeCalls, 0);
  });

  testWidgets('a place picked by an older build is described once, then shown from the prefs', (tester) async {
    final db = await open(tester, prefs: set);
    await settle(tester);
    expect(folder.describeCalls, 1);
    expect(find.text('Phone storage › Documents › BubbleLibre'), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('phone_folder_where')), 'Phone storage › Documents › BubbleLibre');
    await tester.runAsync(() => db.setPref('paper', 'letter')); // another reload
    await settle(tester);
    expect(folder.describeCalls, 1);
  });

  testWidgets('a failed describe keeps the folder name and is asked once', (tester) async {
    folder.describeThrows = PlatformException(code: 'io');
    final db = await open(tester, prefs: set);
    await tester.runAsync(() => db.setPref('paper', 'letter'));
    await settle(tester);
    expect(find.text('Documents'), findsOneWidget);
    expect(folder.describeCalls, 1);
  });

  testWidgets('picking a folder stores where it is and whether it is cloud', (tester) async {
    folder.pickResult = (uri: 'content://x', name: 'Documents');
    final db = await open(tester);
    await tester.tap(find.text('On this phone'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await untilIdle(tester);
    expect(await tester.runAsync(() => db.getPref('phone_folder_where')), 'Phone storage › Documents › BubbleLibre');
    expect(await tester.runAsync(() => db.getPref('phone_folder_cloud')), isNot('1'));
  });

  testWidgets('a run going now shows Saving… on a set row, and it goes away after', (tester) async {
    await open(tester, prefs: set);
    autoSaving.value = true;
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    autoSaving.value = false;
    await tester.pump();
    expect(find.text('Saving…'), findsNothing);
  });

  testWidgets('picking on the phone row saves the folder, shows its name and backs up', (tester) async {
    folder.pickResult = (uri: 'content://x', name: 'Documents');
    final db = await open(tester, prefs: {'phone_folder_lost': '1'});
    await tester.tap(find.text('On this phone'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2))); // the backup it starts does real file work
    await untilIdle(tester);
    expect(find.textContaining('Documents'), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), 'content://x');
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), isNull);
    expect(find.textContaining('Folder not found'), findsNothing);
  });

  testWidgets('picking on the cloud row with a Drive folder', (tester) async {
    folder.pickResult = (uri: 'content://c', name: 'BubbleLibre');
    final drive = driveFolder();
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('In the cloud'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await untilIdle(tester);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), 'content://c');
    expect(drive.files['Backups'], hasLength(1));
    expect(folder.files['Backups'], hasLength(1)); // the phone place was saved too
    expect((await tester.runAsync(() => db.backupState()))!.lastWhere, {'phone', 'cloud'});
  });

  testWidgets('a phone folder on the cloud row is refused, and nothing changes', (tester) async {
    folder.pickResult = (uri: 'content://p2', name: 'Documents');
    driveFolder();
    final db = await open(tester, prefs: cloudSet);
    await tester.tap(find.text('In the cloud'));
    await settle(tester);
    await tester.tap(find.text('Pick another folder'));
    await settle(tester);
    expect(find.text(phoneOnly), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), 'content://c');
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), isNull);
    expect(folder.released, ['content://p2']); // not used by any row: its permission goes
  });

  testWidgets("a refused pick of the other row's folder does not release it, and that row still works", (tester) async {
    folder.pickResult = (uri: 'content://c', name: 'BubbleLibre'); // the cloud row's own folder, picked for the phone row
    final drive = driveFolder();
    final db = await open(tester, prefs: cloudSet);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    expect(find.text(cloudOnly), findsOneWidget);
    expect(drive.released, isEmpty);
    expect(folder.released, isEmpty);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), 'content://c');
    expect(find.text('Google Drive › BubbleLibre'), findsOneWidget);
  });

  testWidgets('a cloud folder on the phone row is refused, and nothing changes', (tester) async {
    folder.pickResult = (uri: 'content://c2', name: 'BubbleLibre');
    folder.others['content://c2'] = FakeBackupFolder()..described = (where: 'Google Drive › BubbleLibre', cloud: true);
    final db = await open(tester);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    expect(find.text(cloudOnly), findsOneWidget);
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), isNull);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), isNull);
  });

  testWidgets('a folder that cannot be used says so and changes nothing', (tester) async {
    final db = await open(tester, prefs: set);
    for (final e in <Object>[const FolderLost(), PlatformException(code: 'io')]) {
      folder.pickThrows = e;
      await tester.tap(find.text('On this phone'));
      await settle(tester);
      await tester.tap(find.text('Pick another folder'));
      await settle(tester);
      expect(find.text('Could not use that folder. Pick another.'), findsOneWidget);
      expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), 'content://x');
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    }
  });

  testWidgets('changing folder releases the old one and backs up now, with no new sheets', (tester) async {
    folder.pickResult = (uri: 'content://y', name: 'Other');
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Pick another folder'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await untilIdle(tester);
    expect(folder.released, ['content://x']);
    expect(folder.files['Backups'], hasLength(1));
    expect((await tester.runAsync(() => db.backupState()))!.lastWhere, {'phone'});
  });

  testWidgets('Open folder asks for the place\'s folder, and says so when nothing can show it', (tester) async {
    await open(tester, prefs: set);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Open folder'));
    await settle(tester);
    expect(folder.opened, ['content://x']);
    expect(find.textContaining("Couldn't open"), findsNothing);
    folder.openResult = 'none';
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Open folder'));
    await settle(tester);
    expect(find.text("Couldn't open the folder. Look for BubbleLibre in your Files or Drive app."), findsOneWidget);
  });

  testWidgets('Open folder on a lost folder marks it lost', (tester) async {
    folder.lost = true;
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Open folder'));
    await settle(tester);
    expect(await tester.runAsync(() => db.getPref('phone_folder_lost')), '1');
  });

  testWidgets('Save now: first item when there are unsaved sheets; saves all places and says Saved', (tester) async {
    final db = testDb(tester);
    await tester.runAsync(() async {
      final cls = await db.addClassList('Grade 8');
      final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
      final quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]});
      await db.setQuizClasses(quiz, [cls]);
      await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}', photo: Uint8List(8));
    });
    await open(tester, onDb: db, prefs: set);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    expect(find.text('Save now'), findsOneWidget);
    await tester.tap(find.text('Save now'));
    await untilIdle(tester);
    expect(folder.writes.where((w) => w.startsWith('BubbleLibre backup')), hasLength(1));
    expect(find.text('Saved'), findsOneWidget);
    expect((await tester.runAsync(() => db.backupState()))!.lastWhere, {'phone'});
  });

  testWidgets('Save now on a lost folder says to pick it again', (tester) async {
    folder.lost = true;
    await open(tester, prefs: {...set, 'phone_folder_error': '1'});
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Save now'));
    await untilIdle(tester);
    expect(find.text('The folder on this phone was not found. Pick it again.'), findsOneWidget);
  });

  testWidgets('Save now: absent when nothing is unsaved; busy lock says so', (tester) async {
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    expect(find.text('Save now'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await tester.runAsync(() => db.setPref('phone_folder_error', '1'));
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Save now'));
    await settle(tester);
    expect(find.text('Saving already. It will finish by itself.'), findsOneWidget);
    expect(folder.writes, isEmpty);
    held.complete();
    await settle(tester);
  });

  testWidgets('Turn off clears that place only and releases its folder', (tester) async {
    final drive = driveFolder();
    final db = await open(tester, prefs: {...set, ...cloudSet, 'cloud_folder_where': 'Google Drive › BubbleLibre', 'cloud_folder_cloud': '1', 'cloud_last_saved_at': DateTime(2026, 12, 10).toIso8601String()});
    await tester.tap(find.text('In the cloud'));
    await settle(tester);
    await tester.tap(find.text('Turn off'));
    await settle(tester);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_uri')), isNull);
    expect(await tester.runAsync(() => db.getPref('cloud_last_saved_at')), isNull);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_where')), isNull);
    expect(await tester.runAsync(() => db.getPref('cloud_folder_cloud')), isNull);
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), 'content://x');
    expect(drive.released, ['content://c']);
    expect(find.text('Not set. Tap to pick a folder in Google Drive.'), findsOneWidget);
  });

  testWidgets('lost: says to pick it again', (tester) async {
    await open(tester, prefs: {...set, 'phone_folder_lost': '1'});
    expect(find.text("Couldn't save. Folder not found. Tap to pick again."), findsOneWidget);
  });

  testWidgets("picking a folder that already has the teacher's own Gradebook.xlsx keeps it, then writes ours", (tester) async {
    folder.pickResult = (uri: 'content://x', name: 'Documents');
    folder.files[''] = {'Gradebook.xlsx': [1, 2, 3]};
    final db = testDb(tester);
    await tester.runAsync(() async {
      final cls = await db.addClassList('Grade 8');
      await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
      final quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]});
      await db.setQuizClasses(quiz, [cls]);
    });
    // left over from a folder used before: none of it belongs to the new one
    await open(tester, onDb: db, prefs: {'phone_writing': 'Gradebook.xlsx', 'phone_gradebook_written': '3:1'});
    await tester.tap(find.text('On this phone'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await untilIdle(tester);
    final kept = folder.files['']!.keys.where((n) => n.startsWith('Gradebook (your edits, ')).single;
    expect(folder.files['']![kept], [1, 2, 3]);
    expect(folder.files['']!['Gradebook.xlsx']!.length, greaterThan(3));
    expect(await tester.runAsync(() => db.getPref('phone_writing')), isNull);
    expect(find.textContaining('was edited outside the app'), findsOneWidget);
  });

  testWidgets('opening a place clears its "your edits" note', (tester) async {
    final db = await open(tester, prefs: {
      ...set,
      'phone_gradebook_edits_kept': 'Gradebook (your edits, Dec 10).xlsx',
      'phone_gradebook_edits_on': DateTime.now().toIso8601String(),
    });
    expect(find.textContaining('was edited outside the app'), findsOneWidget);
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    expect(await tester.runAsync(() => db.getPref('phone_gradebook_edits_kept')), isNull);
    expect(await tester.runAsync(() => db.getPref('phone_gradebook_edits_on')), isNull);
    await tester.tap(find.text('Pick another folder')); // the picker returns nothing
    await settle(tester);
    expect(find.textContaining('was edited outside the app'), findsNothing);
  });

  testWidgets('a save after picking that finds the lock busy is marked for a retry', (tester) async {
    folder.pickResult = (uri: 'content://x', name: 'Documents');
    final db = await open(tester);
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await tester.tap(find.text('On this phone'));
    await untilIdle(tester);
    expect(folder.files, isEmpty);
    expect(await tester.runAsync(() => db.getPref('phone_folder_error')), '1');
    held.complete();
    await settle(tester);
  });

  testWidgets('Turn off waits for a run holding the lock', (tester) async {
    final db = await open(tester, prefs: set);
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await tester.tap(find.text('On this phone'));
    await settle(tester);
    await tester.tap(find.text('Turn off'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), 'content://x', reason: 'not while the run goes');
    held.complete();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(await tester.runAsync(() => db.getPref('phone_folder_uri')), isNull);
    expect(folder.released, ['content://x']);
  });

  testWidgets('each row reads as one label', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, prefs: set);
    expect(find.bySemanticsLabel(RegExp('On this phone, Phone storage › Documents › BubbleLibre')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('In the cloud, Not set')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Restore offers both places newest first, tagged, then Choose another file', (tester) async {
    folder.files['Backups'] = {for (final n in [names[0], 'BubbleLibre backup 2026-12-10.xlsx.partial', 'notes.xlsx']) n: [1, 2, 3]};
    folder.times[names[0]] = DateTime(2026, 12, 9, 21, 40);
    driveFolder()
      ..files['Backups'] = {names[1]: [1, 2, 3]}
      ..times[names[1]] = DateTime(2026, 12, 10, 13, 16);
    await open(tester, prefs: {...set, ...cloudSet});
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(backupRow('Dec 10, 2026, 1:16 PM, in the cloud'), findsOneWidget);
    expect(backupRow('Dec 9, 2026, 9:40 PM, on this phone'), findsOneWidget);
    expect(tester.getTopLeft(backupRow('Dec 10, 2026, 1:16 PM, in the cloud')).dy, lessThan(tester.getTopLeft(backupRow('Dec 9, 2026, 9:40 PM, on this phone')).dy));
    expect(find.text(names[1]), findsOneWidget); // the file's own name, as Files and Drive show it
    expect(find.text('Dec 10, 2026, 1:16 PM · In the cloud'), findsOneWidget);
    expect(find.text('Dec 9, 2026, 9:40 PM · On this phone'), findsOneWidget);
    expect(find.text('Choose another file'), findsOneWidget);
    expect(find.textContaining('partial'), findsNothing);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restore_sheet.png'));
    await tester.tap(backupRow('Dec 10, 2026, 1:16 PM, in the cloud'));
    await untilIdle(tester);
    final drive = folder.others['content://c']!;
    expect(drive.copyOuts.single.name, names[1]);
    expect(drive.copyOuts.single.dest, startsWith(tmp.path));
    expect(folder.copyOuts, isEmpty);
    expect(find.text('That file is not a BubbleLibre backup. Nothing was changed.'), findsOneWidget);
  });

  testWidgets('the same day in both places: phone first', (tester) async {
    folder.files['Backups'] = {names[1]: [1]};
    driveFolder().files['Backups'] = {names[1]: [1]};
    await open(tester, prefs: {...set, ...cloudSet});
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(tester.getTopLeft(backupRow('Dec 10, 2026, on this phone')).dy, lessThan(tester.getTopLeft(backupRow('Dec 10, 2026, in the cloud')).dy));
    await tester.tap(find.text('Choose another file'));
    await untilIdle(tester);
  });

  testWidgets('the same day in both places, with times: the later save first', (tester) async {
    folder
      ..files['Backups'] = {names[1]: [1]}
      ..times[names[1]] = DateTime(2026, 12, 10, 9, 5);
    driveFolder()
      ..files['Backups'] = {names[1]: [1]}
      ..times[names[1]] = DateTime(2026, 12, 10, 13, 16);
    await open(tester, prefs: {...set, ...cloudSet});
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(tester.getTopLeft(backupRow('Dec 10, 2026, 1:16 PM, in the cloud')).dy, lessThan(tester.getTopLeft(backupRow('Dec 10, 2026, 9:05 AM, on this phone')).dy));
    await tester.tap(find.text('Choose another file'));
    await untilIdle(tester);
  });

  testWidgets('a file copied on a later day shows its date alone: the copy time is not the backup time', (tester) async {
    folder
      ..files['Backups'] = {names[0]: [1]}
      ..times[names[0]] = DateTime(2026, 12, 12, 8);
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(find.text('Dec 9, 2026 · On this phone'), findsOneWidget);
    await tester.tap(find.text('Choose another file'));
    await untilIdle(tester);
  });

  testWidgets('a lost place is left out of the restore list', (tester) async {
    folder.files['Backups'] = {names[0]: [1]};
    driveFolder().files['Backups'] = {names[1]: [1]};
    await open(tester, prefs: {...set, ...cloudSet, 'cloud_folder_lost': '1'});
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(backupRow('Dec 9, 2026, on this phone'), findsOneWidget);
    expect(find.textContaining('Dec 10'), findsNothing);
    await tester.tap(find.text('Choose another file')); // ends the restore, which holds the lock
    await untilIdle(tester);
  });

  testWidgets('a folder that is gone while copying is marked lost', (tester) async {
    folder.files['Backups'] = {names[1]: [1]};
    final db = await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    folder.lost = true;
    await tester.tap(backupRow('Dec 10, 2026, on this phone'));
    await untilIdle(tester);
    expect(find.textContaining('Folder not found'), findsWidgets);
    expect(await tester.runAsync(() => db.getPref('phone_folder_lost')), '1');
  });

  testWidgets('another copy error says to try again', (tester) async {
    folder.files['Backups'] = {names[1]: [1]};
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    folder.ioError = true;
    await tester.tap(backupRow('Dec 10, 2026, on this phone'));
    await untilIdle(tester);
    expect(find.text('Could not open that backup. Try again.'), findsOneWidget);
  });

  testWidgets('no backups in the folders goes straight to the file picker', (tester) async {
    await open(tester, prefs: set);
    await tester.tap(find.text('Restore'));
    await settle(tester);
    expect(find.text('Choose another file'), findsNothing); // picker returned null: nothing happens
  });
}
