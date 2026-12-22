import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _abcd = {'type': 'options', 'options': 4, 'count': 5};

/// A real database file holding one quiz called [quiz].
Future<File> quizFile(String path, String quiz) async {
  final file = File(path);
  final db = AppDb.open(file);
  await createQuiz(db, {'name': quiz, 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
  await db.close();
  return file;
}

Future<void> tamper(File file, List<String> statements) async {
  final db = AppDb.open(file);
  for (final s in statements) {
    await db.customStatement(s);
  }
  await db.close();
}

Future<String> quizIn(File file) async {
  final db = AppDb.open(file);
  try {
    return (await db.allQuizzes()).single.name;
  } finally {
    await db.close();
  }
}

Future<List<int>> _quizIds(File file) async {
  final db = AppDb.open(file);
  try {
    return [for (final q in await db.allQuizzes()) q.id];
  } finally {
    await db.close();
  }
}

/// A real failure: nothing can be renamed or deleted in a read-only folder. Needs a non-root user.
void setWritable(Directory dir, {required bool writable}) =>
    Process.runSync('chmod', [writable ? 'u+w' : 'u-w', dir.path]);

/// Takes [db] back to what version 8 wrote: no triggers, no changed_at.
/// The file as version 9 left it: sheets without typed results.
Future<void> backToV10(AppDb db) async {
  for (final t in ['added', 'changed', 'removed']) {
    await db.customStatement('DROP TRIGGER quiz_set_$t');
  }
  await db.customStatement('DROP TABLE quiz_sets');
  await db.customStatement('ALTER TABLE sheets DROP COLUMN set_letter');
  await db.customStatement('ALTER TABLE quizzes DROP COLUMN key_sheet_at');
}

Future<void> backToV9(AppDb db) async {
  await backToV10(db);
  for (final c in ['typed', 'typed_score', 'typed_reason']) {
    await db.customStatement('ALTER TABLE sheets DROP COLUMN $c');
  }
}

Future<void> backToV8(AppDb db) async {
  await backToV9(db);
  for (final r in await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'").get()) {
    await db.customStatement('DROP TRIGGER ${r.read<String>('name')}');
  }
  await db.customStatement('ALTER TABLE quizzes DROP COLUMN changed_at');
  await db.customStatement('ALTER TABLE class_lists DROP COLUMN changed_at');
}

Future<void> _on(File f, Future<void> Function(AppDb db) change) async {
  final db = AppDb.open(f);
  try {
    await change(db);
  } finally {
    await db.close();
  }
}

class _CloseFails extends AppDb {
  _CloseFails(super.file) : super.open();

  @override
  Future<void> close() async {
    await super.close();
    throw StateError('close failed');
  }
}

void main() {
  late Directory tmp, phone, cache;
  late File live, old, incoming;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('restore_test');
    phone = Directory('${tmp.path}/phone')..createSync();
    cache = Directory('${tmp.path}/cache')..createSync();
    live = File('${phone.path}/live.sqlite');
    old = File('${live.path}.old');
    incoming = File('${live.path}.restoring');
  });
  tearDown(() {
    setWritable(phone, writable: true);
    tmp.deleteSync(recursive: true);
  });

  /// The phone's providers on real files; [onOpen] runs each time the database is opened.
  ProviderContainer phoneWith({void Function()? onOpen, AppDb Function()? open}) {
    final container = ProviderContainer(overrides: [
      dbFileProvider.overrideWithValue(() async => live),
      dbProvider.overrideWith((ref) {
        onOpen?.call();
        final db = open?.call() ?? AppDb.open(live);
        ref.onDispose(() => db.close().catchError((Object _) {}));
        return db;
      }),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  group('restore', () {
    late File backup;

    setUp(() async {
      await quizFile(live.path, 'On this phone');
      backup = await quizFile('${tmp.path}/backup.sqlite', 'From the old phone');
    });

    test('a good backup replaces the database and leaves no side files', () async {
      final phone = phoneWith();
      await phone.read(restoreDbProvider)(backup.path);
      expect((await phone.read(dbProvider).allQuizzes()).single.name, 'From the old phone');
      expect(old.existsSync(), isFalse);
      expect(incoming.existsSync(), isFalse);
    });

    test('the phone keeps its backup folder; a phone with none keeps none', () async {
      await _on(live, (db) async {
        await db.setPref('phone_folder_uri', 'content://phone');
        await db.setPref('phone_folder_name', 'Phone folder');
        await db.setPref('phone_folder_lost', '1');
        await db.setPref('cloud_folder_where', 'Google Drive › X');
        await db.setPref('cloud_folder_cloud', '1');
        await db.setPref('cloud_folder_uri', 'content://cloud');
        await db.setPref('cloud_last_saved_at', '2026-12-10T10:00:00.000');
      });
      await _on(backup, (db) async {
        await db.setPref('phone_folder_uri', 'content://other');
        await db.setPref('phone_folder_name', 'Other');
        await db.setPref('cloud_folder_uri', 'content://othercloud');
      });
      var p = phoneWith();
      await p.read(restoreDbProvider)(backup.path);
      var db = p.read(dbProvider);
      expect([for (final k in ['phone_folder_uri', 'phone_folder_name', 'phone_folder_lost', 'cloud_folder_uri', 'cloud_last_saved_at', 'cloud_folder_where', 'cloud_folder_cloud']) await db.getPref(k)],
          ['content://phone', 'Phone folder', '1', 'content://cloud', '2026-12-10T10:00:00.000', 'Google Drive › X', '1']);
      p.dispose();

      await File(live.path).delete();
      await quizFile(live.path, 'On this phone');
      p = phoneWith();
      await p.read(restoreDbProvider)(backup.path);
      db = p.read(dbProvider);
      expect([await db.getPref('phone_folder_uri'), await db.getPref('cloud_folder_uri')], [null, null]); // the backup's folders are not this phone's
    });

    test('a v7 backup keeps the marks, retake_of and retake_rule', () async {
      final src = File('${tmp.path}/v7.sqlite');
      final db = AppDb.open(src);
      final cls = await db.addClassList('A');
      final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
      final orig = await createQuiz(db, {'name': 'Orig', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
      final retake = await createQuiz(db, {'name': 'Orig retake', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
      await db.setRetakeRule(orig, 'highest');
      await (db.update(db.quizzes)..where((q) => q.id.equals(retake))).write(QuizzesCompanion(retakeOf: Value(orig)));
      await db.into(db.studentMarks).insert(StudentMarksCompanion.insert(quizId: orig, studentRowId: ana, mark: 'exempt'));
      await db.close();

      final phone = phoneWith();
      await phone.read(restoreDbProvider)(src.path);
      final restored = phone.read(dbProvider);
      expect((await restored.getQuiz(orig))!.retakeRule, 'highest');
      expect((await restored.getQuiz(retake))!.retakeOf, orig);
      expect(await restored.marksFor(orig), {ana: 'exempt'});
    });

    group('an old backup', () {
      /// A v5 file, as the last version wrote it: a student, her sheet, and none of the v6 columns.
      Future<File> v5File(String path) async {
        final db = AppDb.open(File(path));
        final cls = await db.addClassList('A');
        final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        final quiz = await createQuiz(db, {'name': 'Old', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
        await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        await backToV8(db);
        for (final s in [
          'DROP TABLE student_marks',
          'ALTER TABLE quizzes DROP COLUMN retake_of',
          'ALTER TABLE quizzes DROP COLUMN retake_rule',
          'ALTER TABLE students DROP COLUMN added_at',
          'ALTER TABLE students DROP COLUMN left_at',
          'ALTER TABLE students DROP COLUMN back_at',
          'ALTER TABLE students DROP COLUMN removed_at',
          'ALTER TABLE sheets DROP COLUMN moved_from',
          'PRAGMA user_version = 5'
        ]) {
          await db.customStatement(s);
        }
        await db.close();
        return File(path);
      }

      Future<void> expectKept(ProviderContainer phone) async {
        final db = phone.read(dbProvider);
        expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
        expect((await db.allQuizzes()).single.name, 'Old');
        final students = await db.allStudents(includeRemoved: true);
        expect(students.map((s) => (s.name, s.removedAt)), [('Ana', null)]);
        final sheet = (await db.sheetsFor((await db.allQuizzes()).single.id)).single;
        expect((sheet.studentRowId, sheet.movedFrom), (students.single.id, null));
      }

      test('restoring_old_backup_upgrades: .sqlite', () async {
        final phone = phoneWith();
        await phone.read(restoreDbProvider)((await v5File('${tmp.path}/v5.sqlite')).path);
        await expectKept(phone);
      });

      test('restoring_old_backup_upgrades: .xlsx', () async {
        final v5 = await v5File('${tmp.path}/v5.sqlite');
        // A workbook as the last version wrote it: the same package with the v5 database inside.
        final current = AppDb.open(File('${tmp.path}/blank.sqlite'));
        await writeBackupXlsx(current, '${tmp.path}/blank.xlsx');
        await current.close();
        final archive = Archive();
        for (final f in ZipDecoder().decodeBytes(File('${tmp.path}/blank.xlsx').readAsBytesSync())) {
          archive.add(ArchiveFile.bytes(f.name, f.name == backupPart ? v5.readAsBytesSync() : f.readBytes()!));
        }
        File('${tmp.path}/v5.xlsx').writeAsBytesSync(ZipEncoder().encode(archive));

        final extracted = '${tmp.path}/extracted.sqlite';
        expect(await extractBackupDb('${tmp.path}/v5.xlsx', extracted), isTrue);
        final phone = phoneWith();
        expect(await phone.read(dbProvider).backupContents(extracted), (quizzes: 1, sheets: 1));
        await phone.read(restoreDbProvider)(extracted);
        await expectKept(phone);
      });
    });

    group('schema 9: changed_at and its triggers', () {
      /// A v8 file: a class with a student added, a quiz with a sheet, and no triggers or changed_at.
      Future<File> v8File(String path) async {
        final db = AppDb.open(File(path));
        final cls = await db.addClassList('Old class');
        final ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        final quiz = await createQuiz(db, {'name': 'Old', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
        await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        await db.customStatement('UPDATE sheets SET created_at = 1700000000');
        await db.customStatement('UPDATE quizzes SET created_at = 1700000000');
        await backToV8(db);
        await db.customStatement('PRAGMA user_version = 8');
        await db.close();
        return File(path);
      }

      test('a v8 backup restores, gets the triggers and a backfilled changed_at', () async {
        final phone = phoneWith();
        final v8 = await v8File('${tmp.path}/v8.sqlite');
        expect(await phone.read(dbProvider).backupContents(v8.path), (quizzes: 1, sheets: 1));
        await phone.read(restoreDbProvider)(v8.path);
        final db = phone.read(dbProvider);
        expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
        expect((await db.customSelect("SELECT COUNT(*) AS n FROM sqlite_master WHERE type = 'trigger'").getSingle()).read<int>('n'), AppDb.triggers.length);
        expect((await db.customSelect('SELECT changed_at FROM quizzes').getSingle()).read<int>('changed_at'), 1700000000);
        expect((await db.customSelect('SELECT changed_at FROM class_lists').getSingle()).read<int>('changed_at'), 1700000000);
        await db.renameClassList(1, 'Renamed'); // and the triggers work on it
        expect((await db.customSelect('SELECT changed_at FROM class_lists').getSingle()).read<int>('changed_at'), greaterThan(1700000000));
      });

      test('backupContents reads a v9 file, and refuses one whose quizzes lack changed_at', () async {
        final phone = phoneWith();
        final good = await quizFile('${tmp.path}/v9.sqlite', 'A v9');
        expect(await phone.read(dbProvider).backupContents(good.path), (quizzes: 1, sheets: 0));
        final bad = await quizFile('${tmp.path}/v9-bad.sqlite', 'Torn');
        final db = AppDb.open(bad);
        await backToV8(db);
        await db.customStatement('ALTER TABLE class_lists ADD COLUMN changed_at INTEGER'); // only the quizzes lack it
        await db.close();
        expect(await phone.read(dbProvider).backupContents(bad.path), isNull);
      });
    });

    group('schema 10: typed results', () {
      test('a v9 backup restores with every sheet scanned, not typed', () async {
        final path = '${tmp.path}/v9.sqlite';
        final old = AppDb.open(File(path));
        final cls = await old.addClassList('A');
        final ana = await old.addStudent(classListId: cls, studentId: '1', name: 'Ana');
        final quiz = await createQuiz(old, {'name': 'Old', 'paper': 'a4', 'student_id_digits': 6, 'sections': [_abcd]});
        await old.addSheet(quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
        await backToV9(old);
        await old.customStatement('PRAGMA user_version = 9');
        await old.close();

        final phone = phoneWith();
        expect(await phone.read(dbProvider).backupContents(path), (quizzes: 1, sheets: 1));
        await phone.read(restoreDbProvider)(path);
        final db = phone.read(dbProvider);
        expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
        final sheet = (await db.sheetsFor((await db.allQuizzes()).single.id)).single;
        expect((sheet.typed, sheet.typedScore, sheet.typedReason), (false, null, null));
      });

      test('backupContents refuses a v10 file whose sheets lack the typed columns', () async {
        final bad = await quizFile('${tmp.path}/v10-bad.sqlite', 'Torn');
        final db = AppDb.open(bad);
        await backToV9(db);
        await db.close();
        expect(await phoneWith().read(dbProvider).backupContents(bad.path), isNull);
      });
    });

    group('template ids do not rewind: sheets printed since the backup are still out there', () {
      Future<T> onFile<T>(File file, Future<T> Function(AppDb db) change) async {
        final db = AppDb.open(file);
        try {
          return await change(db);
        } finally {
          await db.close();
        }
      }

      /// 400 ids the phone would hand out next, from different seeds.
      Future<Set<int>> nextIds(AppDb db) async {
        final out = <int>{};
        for (var seed = 0; seed < 400; seed++) {
          db.random = Random(seed);
          out.add(await db.nextTemplateId());
        }
        return out;
      }

      test('a quiz made after the backup', () async {
        final made = await onFile(live, (db) async => [await createQuiz(db, {'name': 'Q', 'sections': [_abcd]})]);
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        final db = phone.read(dbProvider);
        expect((await db.allQuizzes()).single.name, 'From the old phone');
        expect((await db.usedTemplateIds()).$2, containsAll(made));
        expect(await nextIds(db), isNot(anyElement(isIn(made))));
      });

      test('a quiz deleted on the phone before the restore, and the phone\'s live quizzes', () async {
        final (gone, kept) = await onFile(live, (db) async {
          final gone = await createQuiz(db, {'name': 'Gone', 'sections': [_abcd]});
          await db.deleteQuiz(gone);
          return (gone, (await db.allQuizzes()).single.id);
        });
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        final db = phone.read(dbProvider);
        expect((await db.usedTemplateIds()).$2, containsAll([gone, kept]));
        expect(await nextIds(db), isNot(anyElement(isIn([gone, kept]))));
      });

      test('a backup ahead of the phone keeps its own deleted ids and its frozen floor', () async {
        final gone = await onFile(backup, (db) async {
          final gone = await createQuiz(db, {'name': 'Gone', 'sections': [_abcd]});
          await db.deleteQuiz(gone);
          await db.setPref('highest_deleted_template_id', '9000');
          return gone;
        });
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        final db = phone.read(dbProvider);
        expect(await db.getPref('highest_deleted_template_id'), '9000');
        expect((await db.usedTemplateIds()).$2, contains(gone));
        expect(await nextIds(db), everyElement(greaterThan(9000)));
      });

      test('a phone with a higher floor than the backup keeps it', () async {
        await onFile(live, (db) => db.setPref('highest_deleted_template_id', '500'));
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        expect(await phone.read(dbProvider).getPref('highest_deleted_template_id'), '500');
      });

      test('a phone too damaged to say its ids can still be restored: it is the way back', () async {
        await tamper(live, ['DROP TABLE quizzes']);
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        expect((await phone.read(dbProvider).allQuizzes()).single.name, 'From the old phone');
      });
    });

    test('a failed rollback keeps the .old file, says so, and the next launch brings it back', () async {
      final before = live.readAsBytesSync();
      await tamper(backup, ['PRAGMA user_version = 1']); // its upgrade fails, which starts the rollback
      // The swap has happened once .old exists: from then on the rename back cannot succeed.
      final container = phoneWith(onOpen: () {
        if (old.existsSync()) setWritable(phone, writable: false);
      });
      await expectLater(container.read(restoreDbProvider)(backup.path), throwsA(isA<RestoreRollbackFailed>()));
      expect(old.readAsBytesSync(), before);

      setWritable(phone, writable: true);
      container.dispose();
      await recoverDbFiles(live, cache);
      expect(await quizIn(live), 'On this phone');
      expect(old.existsSync(), isFalse);
    });

    test('a close that throws during rollback does not stop the rename back', () async {
      await tamper(backup, ['PRAGMA user_version = 1']);
      // A fake close: sqlite3 gives no way to make a real one fail.
      var opens = 0; // the first close, before the swap, must work: this is about the rollback's
      final container = phoneWith(open: () => opens++ == 0 ? AppDb.open(live) : _CloseFails(live));
      await expectLater(container.read(restoreDbProvider)(backup.path),
          throwsA(isNot(isA<RestoreRollbackFailed>())));
      expect(await quizIn(live), 'On this phone');
      expect(old.existsSync(), isFalse);
    });

    test('a copy that fails changes nothing and the database still opens', () async {
      final before = live.readAsBytesSync();
      final container = phoneWith();
      final first = container.read(dbProvider);
      await expectLater(container.read(restoreDbProvider)('${tmp.path}/missing'), throwsA(anything));
      expect(identical(container.read(dbProvider), first), isFalse); // invalidated, so screens reopen it
      expect((await container.read(dbProvider).allQuizzes()).single.name, 'On this phone');
      expect(old.existsSync(), isFalse);
      expect(incoming.existsSync(), isFalse);
      await container.read(dbProvider).close();
      expect(live.readAsBytesSync(), before);
    });

    test('a kept .old file is never overwritten by another restore', () async {
      old.writeAsStringSync('the only good copy');
      final container = phoneWith();
      await expectLater(container.read(restoreDbProvider)(backup.path), throwsA(isA<RestoreRollbackFailed>()));
      expect(old.readAsStringSync(), 'the only good copy');
      expect((await container.read(dbProvider).allQuizzes()).single.name, 'On this phone');
    });

    test('.old that cannot be deleted after a good swap is not reported as a failure', () async {
      await tamper(live, ['DELETE FROM quizzes']); // nothing to carry over: the restored file needs no write
      final container = phoneWith(onOpen: () {
        if (old.existsSync()) setWritable(phone, writable: false);
      });
      await container.read(restoreDbProvider)(backup.path);
      expect((await container.read(dbProvider).allQuizzes()).single.name, 'From the old phone');
      expect(old.existsSync(), isTrue); // startup removes it
    });
  });

  group('startup after a killed restore', () {
    setUp(() async {
      await quizFile(old.path, 'The good copy');
    });

    test('a leftover .old and a good live file: .old is deleted', () async {
      await quizFile(live.path, 'Restored');
      await recoverDbFiles(live, cache);
      expect(old.existsSync(), isFalse);
      expect(await quizIn(live), 'Restored');
    });

    test('a kill after the swap hands .old\'s used quiz numbers to the live file before .old goes', () async {
      await quizFile(live.path, 'Restored');
      await tamper(old, ["INSERT OR REPLACE INTO prefs (key, value) VALUES ('highest_deleted_template_id', '777'), ('used_template_ids', '[900]')"]);
      final oldQuiz = (await _quizIds(old)).single;
      await recoverDbFiles(live, cache);
      expect(old.existsSync(), isFalse);
      final db = AppDb.open(live);
      try {
        final (floor, used) = await db.usedTemplateIds();
        expect(floor, 777);
        expect(used, {900, oldQuiz});
      } finally {
        await db.close();
      }
    });

    Future<void> putsBack() async {
      await recoverDbFiles(live, cache);
      expect(old.existsSync(), isFalse);
      expect(await quizIn(live), 'The good copy');
    }

    test('a leftover .old and a broken live file: .old is put back', () async {
      live.writeAsStringSync('not a database' * 100);
      await putsBack();
    });

    test('a leftover .old and no live file: .old is put back', putsBack);

    test('a leftover .old and an empty live file: .old is put back', () async {
      live.createSync();
      await putsBack();
    });

    test('a leftover .old and a live file whose upgrade fails: .old is put back', () async {
      await quizFile(live.path, 'Bad backup');
      await tamper(live, ['PRAGMA user_version = 1']);
      await putsBack();
    });

    test('a stale journal from the broken file is not applied to the good copy', () async {
      live.writeAsStringSync('not a database' * 100);
      final journal = File('${live.path}-journal')..writeAsStringSync('stale');
      await putsBack();
      expect(journal.existsSync(), isFalse);
    });
  });

  group('startup clears leftovers', () {
    test('a leftover .restoring goes; a live file with no .old is not touched', () async {
      incoming.writeAsStringSync('half a backup');
      live.writeAsStringSync('even a damaged live file is the teacher\'s to keep');
      final before = live.readAsBytesSync();
      await recoverDbFiles(live, cache);
      expect(incoming.existsSync(), isFalse);
      expect(live.readAsBytesSync(), before);
    });

    test('backups and exports in the cache go, partial ones included; other cache files stay', () async {
      for (final path in ['shared-backup/partial.sqlite', 'share_plus/bubblelibre-backup.sqlite', 'shared-csv/results.csv', 'other/keep.txt']) {
        File('${cache.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync('x');
      }
      await recoverDbFiles(live, cache);
      expect(Directory('${cache.path}/shared-backup').existsSync(), isFalse);
      expect(Directory('${cache.path}/share_plus').existsSync(), isFalse);
      expect(Directory('${cache.path}/shared-csv').existsSync(), isFalse);
      expect(File('${cache.path}/other/keep.txt').existsSync(), isTrue);
    });
  });
}
