import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bubblelibre/data/auto_backup.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/exclusive.dart';
import 'package:bubblelibre/data/quiz_data.dart';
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
    await db.setPref('backup_folder_uri', 'content://x');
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
    await (db.delete(db.prefs)..where((p) => p.key.equals('backup_folder_uri'))).go();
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
    expect((await db.backupState()).lastInFolder, isTrue);
    await db.markBackedUp();
    expect((await db.backupState()).lastInFolder, isFalse);
    await db.deletePref('backup_folder_uri');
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
    expect(await db.getPref('backup_folder_lost'), '1');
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
    expect(await db.getPref('backup_folder_lost'), isNot('1'));
    expect((await db.backupState()).sheetsSince, 1);
  });

  group('a teacher edit of the gradebook', () {
    const kept = 'Gradebook (your edits, Dec 10).xlsx';
    test('the first run after updating (nothing recorded) renames nothing', () async {
      await addSheet();
      fake.files[''] = {'Gradebook.xlsx': [1, 2, 3]};
      await run();
      expect(fake.files[''], isNot(contains(kept)));
      expect(await db.getPref('gradebook_written'), isNotNull);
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
      expect((await db.backupState()).folderError, isTrue);
    });

    test('a successful run with no gradebook clears the note', () async {
      await db.setPref('gradebook_edits_kept', 'x.xlsx');
      await db.customStatement('PRAGMA foreign_keys = OFF');
      await db.customStatement('DELETE FROM class_lists');
      await addSheet();
      await run();
      expect((await db.backupState()).editsKept, isNull);
    });

    test('an unchanged gradebook is simply replaced', () async {
      await addSheet();
      await run();
      await addSheet();
      await run();
      expect(fake.files['']!.keys, ['Gradebook.xlsx']);
      expect(await db.getPref('gradebook_edits_kept'), isNull);
    });

    test('an edited one is kept under a new name, a new one is written, and a clean run clears the note', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      await addSheet();
      await run();
      expect(fake.files['']![kept], [9, 9, 9]);
      expect(fake.files['']!['Gradebook.xlsx']!.length, greaterThan(3));
      expect((await db.backupState()).editsKept, kept);
      await addSheet();
      await run();
      expect((await db.backupState()).editsKept, isNull);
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

    test('if the edit cannot be renamed it is not overwritten, and the error is recorded', () async {
      await addSheet();
      await run();
      fake.edit('', 'Gradebook.xlsx', [9, 9, 9]);
      fake.renameFails = true;
      await addSheet();
      await run();
      expect(fake.files['']!['Gradebook.xlsx'], [9, 9, 9]);
      expect((await db.backupState()).folderError, isTrue);
    });
  });

  test('an ordinary failure sets the error, and the next good run clears it', () async {
    await addSheet();
    fake.ioError = true;
    await run();
    expect((await db.backupState()).folderError, isTrue);
    fake.ioError = false;
    await run();
    expect((await db.backupState()).folderError, isFalse);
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
}
