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

void main() {
  late Directory tmp;
  late AppDb db;
  late FakeBackupFolder fake;
  late int quiz, cls, ana;
  late AutoSaver saver;

  Future<void> addSheet() => db.addSheet(
        quizId: quiz,
        classListId: cls,
        studentRowId: ana,
        responsesJson: jsonEncode({'student_id': '1', for (var q = 1; q <= 10; q++) 'q$q': 'A'}),
        flagsJson: '[]',
        resolvedJson: '{}',
        photo: Uint8List(64),
      );

  // Real time, short delays: file work does not run under fakeAsync.
  const book = Duration(milliseconds: 500), full = Duration(milliseconds: 2000);
  Future<void> wait(Duration d) => Future.delayed(d);
  int gradebookWrites() => fake.writes.where((w) => w == 'Gradebook.xlsx').length;
  int backupWrites() => fake.writes.where((w) => w.startsWith('BubbleLibre backup')).length;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('auto_saver');
    db = AppDb.open(File('${tmp.path}/db.sqlite'));
    fake = FakeBackupFolder();
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
    quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
    await db.setQuizClasses(quiz, [cls]);
    saver = AutoSaver(db, fake, () async => tmp, gradebookDelay: book, fullDelay: full);
  });
  tearDown(() async {
    saver.dispose();
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  test('a burst of sheets gives one gradebook write, then one backup after the quiet minute', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    for (var i = 0; i < 5; i++) {
      await addSheet();
      await wait(const Duration(milliseconds: 30));
    }
    expect(autoPending.value, isTrue);
    expect(gradebookWrites(), 0, reason: 'nothing is written while sheets keep coming');
    await wait(book + const Duration(milliseconds: 250));
    expect(gradebookWrites(), 1);
    expect(backupWrites(), 0, reason: 'the gradebook alone leaves the backup file be');
    expect((await db.backupState()).sheetsSince, 5, reason: 'a gradebook is not a backup');
    await wait(full);
    expect(backupWrites(), 1);
    expect((await db.backupState()).sheetsSince, 0);
    expect(autoPending.value, isFalse);
  });

  test('a key or student edit updates the gradebook only', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await wait(book + const Duration(milliseconds: 300));
    expect(gradebookWrites(), 1);
    await db.addStudent(classListId: cls, studentId: '3', name: 'Cy Lim');
    await wait(book + const Duration(milliseconds: 300));
    expect(gradebookWrites(), 2);
    expect(backupWrites(), 0);
  });

  test('the saver writing its own prefs does not wake it', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await db.setPref('anything', '1');
    await wait(book + const Duration(milliseconds: 300));
    expect(autoPending.value, isFalse);
    expect(fake.writes, isEmpty);
  });

  test('no place set: nothing is written', () async {
    await addSheet();
    await wait(full + const Duration(milliseconds: 300));
    expect(fake.files, isEmpty);
  });

  test('a run that finds the lock busy tries again when its timer next fires', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await wait(book * 2 + const Duration(milliseconds: 100));
    expect(gradebookWrites(), 0);
    expect(autoPending.value, isTrue);
    held.complete();
    await wait(book + const Duration(milliseconds: 300));
    expect(gradebookWrites(), 1);
  });

  test('hide cancels the timers and runs the full backup', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await addSheet();
    await saver.hide();
    expect(autoPending.value, isFalse);
    expect(backupWrites(), 1);
    await wait(full + const Duration(milliseconds: 300));
    expect(backupWrites(), 1);
    expect(gradebookWrites(), 1);
  });
}
