import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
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

/// A real failure: nothing can be renamed or deleted in a read-only folder. Needs a non-root user.
void setWritable(Directory dir, {required bool writable}) =>
    Process.runSync('chmod', [writable ? 'u+w' : 'u-w', dir.path]);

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

    group('template ids do not rewind: sheets printed since the backup are still out there', () {
      Future<void> onFile(File file, Future<void> Function(AppDb db) change) async {
        final db = AppDb.open(file);
        await change(db);
        await db.close();
      }

      Future<void> addQuizzes(AppDb db, int upTo) async {
        while (await db.nextTemplateId() <= upTo) {
          await createQuiz(db, {'name': 'Quiz', 'sections': [_abcd]});
        }
      }

      test('a quiz made after the backup', () async {
        await onFile(live, (db) => addQuizzes(db, 6));
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        expect((await phone.read(dbProvider).allQuizzes()).single.name, 'From the old phone');
        expect(await phone.read(dbProvider).nextTemplateId(), 7);
      });

      test('a quiz deleted on the phone before the restore', () async {
        await onFile(live, (db) async {
          await addQuizzes(db, 6);
          await db.deleteQuiz(6);
        });
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        expect(await phone.read(dbProvider).nextTemplateId(), 7);
      });

      test('a backup ahead of the phone keeps its own ids and its mark', () async {
        await onFile(backup, (db) async {
          await addQuizzes(db, 9);
          await db.deleteQuiz(9);
        });
        final phone = phoneWith();
        await phone.read(restoreDbProvider)(backup.path);
        expect(await phone.read(dbProvider).getPref('highest_deleted_template_id'), '9');
        expect(await phone.read(dbProvider).nextTemplateId(), 10);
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
