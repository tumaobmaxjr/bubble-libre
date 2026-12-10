import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
    final other = AppDb.open(File('${tmp.path}/other.sqlite'));
    expect(await runAutoBackup(other, fake, tmp, _day), isFalse);
    await other.close();
    expect(fake.files, isEmpty);
  });

  test('no new sheets: nothing written', () async {
    expect(await run(), isFalse);
    expect(fake.files, isEmpty);
  });

  test('writes backup and gradebook', () async {
    await addSheet();
    expect(await run(), isTrue);
    expect(fake.files['Backups']!.keys, ['BubbleLibre backup 2026-12-10.xlsx']);
    expect(fake.files[''], contains('Gradebook.xlsx'));
    expect((await db.backupState()).sheetsSince, 0);
  });

  test('same day replaces', () async {
    await addSheet();
    await run();
    await db.setPref('last_backup_at', DateTime(2020).toIso8601String()); // sheets are stamped to the second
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
