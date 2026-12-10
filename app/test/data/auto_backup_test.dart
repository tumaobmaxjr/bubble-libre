import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bubblelibre/data/auto_backup.dart';
import 'package:bubblelibre/data/backup_folder.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/exclusive.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

import '../fake_backup_folder.dart';

const _sections = [{'type': 'options', 'options': 4, 'count': 10}];
final _day = DateTime(2026, 12, 10);

void main() {
  late Directory tmp;
  late AppDb db;
  late FakeBackupFolder fake;
  late int quiz, cls, ana;

  Future<void> addSheet() => db.addSheet(
        quizId: quiz,
        classListId: cls,
        studentRowId: ana,
        responsesJson: jsonEncode({'student_id': '1', for (var q = 1; q <= 10; q++) 'q$q': 'A'}),
        flagsJson: '[]',
        resolvedJson: '{}',
        photo: Uint8List(64),
      );

  Future<bool> run() => runAutoBackup(db, fake, tmp, _day);
  Iterable<String> dated() => (fake.files['Backups'] ?? {}).keys.where((n) => n.startsWith('BubbleLibre backup '));

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('auto_backup');
    db = AppDb.open(File('${tmp.path}/db.sqlite'));
    fake = FakeBackupFolder();
    await db.setPref('phone_folder_uri', 'content://x');
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
    quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
    await db.setQuizClasses(quiz, [cls]);
  });
  tearDown(() async {
    await db.close();
    // Nothing of ours is left behind in temp.
    expect(Directory('${tmp.path}/auto-backup').existsSync(), isFalse);
    tmp.deleteSync(recursive: true);
  });

  test('no folder: nothing written', () async {
    await addSheet();
    await (db.delete(db.prefs)..where((p) => p.key.equals('phone_folder_uri'))).go();
    expect(await run(), isFalse);
    expect(fake.files, isEmpty);
  });

  test('no new sheets: nothing written', () async {
    expect(await run(), isFalse);
    expect(fake.files, isEmpty);
  });

  test('force backs up without new sheets; no folder still nothing', () async {
    expect(await runAutoBackup(db, fake, tmp, _day, force: true), isTrue);
    expect(dated(), hasLength(1));
    expect((await db.backupState()).lastWhere, {'phone'});
    await db.markBackedUp();
    expect((await db.backupState()).lastWhere, isEmpty);
    await db.deletePref('phone_folder_uri');
    expect(await runAutoBackup(db, fake, tmp, _day, force: true), isFalse);
  });

  test('leftover .old and .partial names are pruned, other .old names are not', () {
    expect(
      backupsToDelete(['BubbleLibre backup 2026-12-10.xlsx.old', 'BubbleLibre backup 2026-12-10.xlsx.partial', 'BubbleLibre backup 2026-12-10.xlsx', 'notes.xlsx.old']),
      ['BubbleLibre backup 2026-12-10.xlsx.old', 'BubbleLibre backup 2026-12-10.xlsx.partial'],
    );
  });

  test('writes backup and gradebook', () async {
    await addSheet();
    // A sheet from the second the backup began still counts as new (see markBackedUp), so this one is older.
    await db.customStatement('UPDATE sheets SET created_at = created_at - 60');
    expect(await run(), isTrue);
    expect(fake.files['Backups']!.keys, ['BubbleLibre backup 2026-12-10.xlsx']);
    expect(fake.files[''], contains('Gradebook.xlsx'));
    expect(utf8.decode(ZipDecoder().decodeBytes(fake.files['']!['Gradebook.xlsx']!).findFile('xl/worksheets/sheet1.xml')!.readBytes()!), contains('<sheetProtection sheet="1"'));
    expect((await db.backupState()).sheetsSince, 0);
  });

  test('same day replaces', () async {
    await addSheet();
    await run();
    await addSheet();
    expect(await run(), isTrue);
    expect(dated(), hasLength(1));
  });

  test('prunes to 10', () async {
    fake.files['Backups'] = {
      for (var i = 1; i <= 12; i++) 'BubbleLibre backup 2026-11-${i.toString().padLeft(2, '0')}.xlsx': [1],
      'notes.xlsx': [1],
    };
    await addSheet();
    await run();
    expect(dated(), hasLength(10));
    expect(fake.files['Backups'], contains('notes.xlsx'));
  });

  test('sheets but no class: backup only', () async {
    await addSheet();
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await db.customStatement('DELETE FROM class_lists');
    expect(await run(), isTrue);
    expect(fake.files[''], isNull);
    expect(dated(), hasLength(1));
  });

  test('folder lost', () async {
    await addSheet();
    fake.lost = true;
    expect(await run(), isFalse);
    expect(await db.getPref('phone_folder_lost'), '1');
    expect((await db.backupState()).sheetsSince, 1);
  });

  test('a sheet saved right after a run still counts as new', () async {
    await addSheet();
    await run();
    await addSheet();
    expect((await db.backupState()).sheetsSince, greaterThanOrEqualTo(1));
  });

  test('another failure: false, and the folder is not marked lost', () async {
    await addSheet();
    fake.ioError = true;
    expect(await run(), isFalse);
    expect(await db.getPref('phone_folder_lost'), isNot('1'));
    expect((await db.backupState()).sheetsSince, 1);
  });

  group('a teacher edit of the gradebook', () {
    const kept = 'Gradebook (your edits, Dec 10).xlsx';
    test('the first run after updating (nothing recorded) renames nothing', () async {
      await addSheet();
      fake.files[''] = {'Gradebook.xlsx': [1, 2, 3]};
      await run();
      expect(fake.files[''], isNot(contains(kept)));
      expect(await db.getPref('phone_gradebook_written'), isNotNull);
    });

    test('same bytes with a newer modified time (Drive syncing) are not an edit', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [...fake.files['']!['Gradebook.xlsx']!]);
      await addSheet();
      await run();
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
    });

    test('different bytes of the same size are an edit', () async {
      await addSheet();
      await run();
      final same = [...fake.files['']!['Gradebook.xlsx']!];
      same[same.length ~/ 2] ^= 1;
      fake.edit('', 'Gradebook.xlsx', same);
      await addSheet();
      await run();
      expect(fake.files['']![kept], same);
    });

    test('if the file cannot be read to check it, it is not overwritten', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9]);
      fake.copyOutFails = true;
      await addSheet();
      await run();
      expect(fake.files['']!['Gradebook.xlsx'], [9]);
      expect((await db.backupState()).phone.error, isTrue);
    });

    test('a successful run with no gradebook clears the note', () async {
      await db.setPref('phone_gradebook_edits_kept', 'x.xlsx');
      await db.customStatement('PRAGMA foreign_keys = OFF');
      await db.customStatement('DELETE FROM class_lists');
      await addSheet();
      await run();
      expect((await db.backupState()).phone.editsKept, isNull);
    });

    test('an unchanged gradebook is simply replaced', () async {
      await addSheet();
      await run();
      await addSheet();
      await run();
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
      expect(await db.getPref('phone_gradebook_edits_kept'), isNull);
    });

    test('an edited one is kept under a new name, a new one is written, and a clean run clears the note', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      await addSheet();
      await run();
      expect(fake.files['']![kept], [9, 9, 9]);
      expect(fake.files['']!['Gradebook.xlsx']!.length, greaterThan(3));
      expect((await db.backupState()).phone.editsKept, kept);
      await addSheet();
      await run();
      expect((await db.backupState()).phone.editsKept, isNull);
      expect(fake.files['']!.keys, containsAll(['Gradebook.xlsx', kept]));
    });

    test('a second edit the same day gets 2', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9]);
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [8]);
      await addSheet();
      await run();
      expect(fake.files['']!['Gradebook (your edits, Dec 10 2).xlsx'], [8]);
      expect(gradebookEditsName(_day, {kept}), 'Gradebook (your edits, Dec 10 2).xlsx');
      expect(gradebookEditsName(_day, {kept, 'Gradebook (your edits, Dec 10 2).xlsx'}), 'Gradebook (your edits, Dec 10 3).xlsx');
    });

    test('the gradebook is remembered while it is written, and forgotten after', () async {
      final seen = <String, String?>{};
      fake.onWrite = (sub, name) async => seen[name] = await db.getPref('phone_writing');
      await addSheet();
      await run();
      expect(seen, {backupFileName(_day): null, 'Gradebook.xlsx': 'Gradebook.xlsx'}); // a backup has no edit check
      expect(await db.getPref('phone_writing'), isNull);
    });

    test('a gradebook left half-written is not mistaken for an edit, and is written again', () async {
      await addSheet();
      await run();
      fake.onWrite = (sub, name) async {
        if (name != 'Gradebook.xlsx') return;
        fake.edit('', name, [1, 2]); // the copy stopped part way
        throw PlatformException(code: 'io');
      };
      await addSheet();
      await run();
      expect(await db.getPref('phone_writing'), 'Gradebook.xlsx');
      fake.onWrite = null;
      await addSheet();
      await run();
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
      expect(fake.files['']!['Gradebook.xlsx']!.length, greaterThan(2));
      expect((await db.backupState()).phone.editsKept, isNull);
      expect(await db.getPref('phone_writing'), isNull);
    });

    test('a half-written gradebook stays remembered when the next run fails before rewriting it', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [1, 2]);
      await db.setPref('phone_writing', 'Gradebook.xlsx');
      fake.listFails = true; // after the backup is written, before the gradebook is
      await addSheet();
      await run();
      expect(await db.getPref('phone_writing'), 'Gradebook.xlsx');
      fake.listFails = false;
      await addSheet();
      await run();
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
      expect(fake.files['']!['Gradebook.xlsx']!.length, greaterThan(2));
      expect(await db.getPref('phone_writing'), isNull);
    });

    test('a note naming another file does not stop the gradebook edit check', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      await db.setPref('phone_writing', backupFileName(_day));
      await addSheet();
      await run();
      expect(fake.files['']![kept], [9, 9, 9]);
    });

    test('if the edit cannot be renamed it is not overwritten, and the error is recorded', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      fake.renameFails = true;
      await addSheet();
      await run();
      expect(fake.files['']!['Gradebook.xlsx'], [9, 9, 9]);
      expect((await db.backupState()).phone.error, isTrue);
    });
  });

  test('an ordinary failure sets the error, and the next good run clears it', () async {
    await addSheet();
    fake.ioError = true;
    await run();
    expect((await db.backupState()).phone.error, isTrue);
    fake.ioError = false;
    await run();
    expect((await db.backupState()).phone.error, isFalse);
  });

  test('autoSaving is true while a run goes and false after', () async {
    await addSheet();
    final seen = <bool>[];
    autoSaving.addListener(() => seen.add(autoSaving.value));
    await run();
    expect(seen, [true, false]);
  });

  test('busy: skipped', () async {
    await addSheet();
    final gate = Completer<void>();
    final held = runExclusive(() => gate.future);
    expect(await run(), isFalse);
    gate.complete();
    await held;
    expect(fake.files, isEmpty);
  });

  group('two places', () {
    late FakeBackupFolder cloud;
    setUp(() async {
      cloud = FakeBackupFolder()..described = (where: 'Google Drive › BubbleLibre', cloud: true);
      fake.others['content://cloud'] = cloud;
      await db.setPref('cloud_folder_uri', 'content://cloud');
    });

    test('saves to both, and records where', () async {
      await addSheet();
      expect(await run(), isTrue);
      expect(dated(), hasLength(1));
      expect(cloud.files['Backups'], hasLength(1));
      expect(cloud.files[''], contains('Gradebook.xlsx'));
      final s = await db.backupState();
      expect(s.lastWhere, {'phone', 'cloud'});
      expect([s.phone.savedAt, s.cloud.savedAt], everyElement(isNotNull));
    });

    test('one place lost: the other still saves, and only the lost one is marked', () async {
      await addSheet();
      await db.customStatement('UPDATE sheets SET created_at = created_at - 60'); // see markBackedUp
      fake.lost = true;
      expect(await run(), isTrue);
      expect(cloud.files['Backups'], hasLength(1));
      final s = await db.backupState();
      expect((s.phone.lost, s.cloud.lost), (true, false));
      expect(s.lastWhere, {'cloud'});
      expect(s.sheetsSince, 0);
    });

    test('one place failing is retried on the next run even with no new sheets', () async {
      await addSheet();
      cloud.ioError = true;
      expect(await run(), isTrue);
      expect((await db.backupState()).cloud.error, isTrue);
      expect((await db.backupState()).phone.error, isFalse);
      cloud.ioError = false;
      expect(await run(), isTrue);
      expect(cloud.files['Backups'], hasLength(1));
      expect((await db.backupState()).cloud.error, isFalse);
    });

    test('a retry writes only the failed place, leaves the date, and keeps both in where', () async {
      await addSheet();
      await db.customStatement('UPDATE sheets SET created_at = created_at - 60');
      cloud.ioError = true;
      await run();
      final at = await db.getPref('last_backup_at');
      fake.files.clear();
      cloud.ioError = false;
      expect(await run(), isTrue);
      expect(fake.files, isEmpty); // the healthy phone place was not rewritten
      expect(cloud.files['Backups'], hasLength(1));
      expect(await db.getPref('last_backup_at'), at);
      expect((await db.backupState()).lastWhere, {'phone', 'cloud'});
    });

    test('a lost place clears its error and is not retried', () async {
      await addSheet();
      await db.customStatement('UPDATE sheets SET created_at = created_at - 60');
      cloud.ioError = true;
      await run();
      cloud.ioError = false;
      cloud.lost = true;
      await run();
      var s = await db.backupState();
      expect((s.cloud.lost, s.cloud.error), (true, false));
      cloud.lost = false;
      expect(await run(), isFalse); // nothing new, nothing to retry
      expect(cloud.files['Backups'] ?? {}, isEmpty);
    });

    test('both failing: false, both marked', () async {
      await addSheet();
      fake.ioError = cloud.ioError = true;
      expect(await run(), isFalse);
      final s = await db.backupState();
      expect((s.phone.error, s.cloud.error), (true, true));
    });

    test("an edit in one place's gradebook is kept there only", () async {
      await addSheet();
      await run();
      cloud.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      await addSheet();
      await run();
      expect(cloud.files[''], contains('Gradebook (your edits, Dec 10).xlsx'));
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
      final s = await db.backupState();
      expect(s.cloud.editsKept, 'Gradebook (your edits, Dec 10).xlsx');
      expect(s.phone.editsKept, isNull);
    });

    test('no places set: nothing happens', () async {
      await db.deletePref('phone_folder_uri');
      await db.deletePref('cloud_folder_uri');
      await addSheet();
      expect(await run(), isFalse);
    });
  });

  group('migrating the single folder of an earlier version', () {
    Future<void> legacy() async {
      await db.deletePref('phone_folder_uri');
      await db.setPref('backup_folder_uri', 'content://old');
      await db.setPref('backup_folder_name', 'Old');
      await db.setPref('backup_folder_error', '1');
      await db.setPref('gradebook_written', '3:4');
      await db.setPref('gradebook_edits_kept', 'k.xlsx');
      await db.setPref('last_backup_at', '2026-12-09T10:00:00.000');
      await db.setPref('last_backup_where', 'folder');
    }

    for (final cloud in [false, true]) {
      test('goes to the ${cloud ? 'cloud' : 'phone'} place', () async {
        await legacy();
        fake.described = (where: 'x', cloud: cloud);
        await migrateSingleFolder(db, fake);
        final to = cloud ? 'cloud' : 'phone', other = cloud ? 'phone' : 'cloud';
        expect([for (final s in ['folder_uri', 'folder_name', 'folder_error', 'gradebook_written', 'gradebook_edits_kept', 'last_saved_at']) await db.getPref('${to}_$s')],
            ['content://old', 'Old', '1', '3:4', 'k.xlsx', '2026-12-09T10:00:00.000']);
        expect(await db.getPref('${other}_folder_uri'), isNull);
        expect(await db.getPref('last_backup_where'), to);
        for (final k in legacyFolderPrefs) {
          expect(await db.getPref(k), isNull, reason: k);
        }
      });
    }

    test('a lost folder that cannot be described goes to the phone place', () async {
      await legacy();
      fake.describeThrows = const FolderLost();
      await migrateSingleFolder(db, fake);
      expect(await db.getPref('phone_folder_uri'), 'content://old');
      expect(await db.getPref('backup_folder_uri'), isNull);
    });

    test('when the target place is already set the legacy folder is dropped and released, unless in use', () async {
      await legacy();
      await db.setPref('phone_folder_uri', 'content://other');
      await migrateSingleFolder(db, fake);
      expect(fake.released, ['content://old']);
      expect(await db.getPref('phone_folder_uri'), 'content://other');
      expect(await db.getPref('backup_folder_uri'), isNull);
      await legacy();
      await db.setPref('phone_folder_uri', 'content://old'); // the same uri is the target's own
      fake.released.clear();
      await migrateSingleFolder(db, fake);
      expect(fake.released, isEmpty);
    });

    test('an undescribable folder stays for next time', () async {
      await legacy();
      fake.describeThrows = PlatformException(code: 'io');
      await migrateSingleFolder(db, fake);
      expect(await db.getPref('backup_folder_uri'), 'content://old');
      expect(await db.getPref('phone_folder_uri'), isNull);
    });

    test('runAutoBackup migrates first', () async {
      await legacy();
      fake.described = (where: 'x', cloud: true);
      await runAutoBackup(db, fake, tmp, _day, force: true);
      expect(await db.getPref('cloud_folder_uri'), 'content://old');
      expect(fake.files['Backups'], hasLength(1));
    });
  });
}
