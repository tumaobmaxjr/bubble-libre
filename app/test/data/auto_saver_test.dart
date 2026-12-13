import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/data/auto_backup.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/exclusive.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../fake_backup_folder.dart';

const _sections = [{'type': 'options', 'options': 4, 'count': 10}];

void main() {
  late Directory tmp;
  late AppDb db;
  late FakeBackupFolder fake;
  late int quiz, cls, ana;
  late AutoSaver saver;
  final timers = <_FakeTimer>[];

  Future<void> addSheet() => db.addSheet(
        quizId: quiz,
        classListId: cls,
        studentRowId: ana,
        responsesJson: jsonEncode({'student_id': '1', for (var q = 1; q <= 10; q++) 'q$q': 'A'}),
        flagsJson: '[]',
        resolvedJson: '{}',
        photo: Uint8List(64),
      );

  Future<void> pump() => pumpEventQueue();
  Iterable<_FakeTimer> live(Duration d) => timers.where((t) => t.duration == d && t.isActive);
  final book = const Duration(seconds: 5), full = const Duration(seconds: 60);
  int gradebookWrites([FakeBackupFolder? f]) => (f ?? fake).writes.where((w) => w == 'Gradebook.xlsx').length;
  int backupWrites([FakeBackupFolder? f]) => (f ?? fake).writes.where((w) => w.startsWith('BubbleLibre backup')).length;
  /// Fires the newest live timer of [d] and waits for the run it starts.
  Future<void> fire(Duration d) async {
    live(d).single.fire();
    await pump(); // the attempt starts after it has the temp folder
    await saver.inFlight;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('auto_saver');
    db = AppDb.open(File('${tmp.path}/db.sqlite'));
    fake = FakeBackupFolder();
    timers.clear();
    autoPending.value = false;
    cls = await db.addClassList('Grade 8');
    ana = await db.addStudent(classListId: cls, studentId: '1', name: 'Ana Reyes');
    quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
    await db.setQuizClasses(quiz, [cls]);
    await pump();
    saver = AutoSaver(db, fake, () async => tmp, timer: (d, cb) => _FakeTimer(d, cb)..also(timers.add));
  });
  tearDown(() async {
    saver.dispose();
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  test('a burst of sheets restarts both timers, then gives one gradebook write and, later, one backup', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    for (var i = 0; i < 5; i++) {
      await addSheet();
      await pump();
    }
    expect(timers.where((t) => t.duration == book), hasLength(greaterThanOrEqualTo(5))); // a sheet also touches other tables
    expect(timers.where((t) => t.duration == full), hasLength(5));
    expect(live(book), hasLength(1), reason: 'each change cancels the earlier timer');
    expect(live(full), hasLength(1));
    expect(autoPending.value, isTrue);
    expect(fake.writes, isEmpty, reason: 'nothing is written while sheets keep coming');
    await fire(book);
    expect(gradebookWrites(), 1);
    expect(backupWrites(), 0, reason: 'the gradebook alone leaves the backup file be');
    expect((await db.backupState()).sheetsSince, 5, reason: 'a gradebook is not a backup');
    expect(autoPending.value, isTrue, reason: 'the backup is still to come');
    await fire(full);
    expect(backupWrites(), 1);
    expect((await db.backupState()).lastWhere, {'phone'}); // marked as backed up (sheetsSince keeps a 1 s margin)
    expect(autoPending.value, isFalse);
  });

  test('sheets saved before the saver existed arm the full timer at start, and it backs them up', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await addSheet();
    await pump();
    timers.clear();
    final late = AutoSaver(db, fake, () async => tmp, timer: (d, cb) => _FakeTimer(d, cb)..also(timers.add));
    addTearDown(late.dispose);
    await pump();
    expect(live(full), hasLength(1));
    saver = late;
    await fire(full);
    expect((await db.backupState()).lastWhere, {'phone'}); // sheetsSince keeps a 1 s margin
  });

  test('a failed place arms the full timer at start; no place or nothing owed arms nothing', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await db.setPref('phone_folder_error', '1');
    timers.clear();
    final a = AutoSaver(db, fake, () async => tmp, timer: (d, cb) => _FakeTimer(d, cb)..also(timers.add));
    addTearDown(a.dispose);
    await pump();
    expect(live(full), hasLength(1));
    await db.setPref('phone_folder_error', '');
    timers.clear();
    final b = AutoSaver(db, fake, () async => tmp, timer: (d, cb) => _FakeTimer(d, cb)..also(timers.add));
    addTearDown(b.dispose);
    await pump();
    expect(timers, isEmpty);
    await db.deletePref('phone_folder_uri');
    await addSheet();
    await pump();
    timers.clear();
    final c = AutoSaver(db, fake, () async => tmp, timer: (d, cb) => _FakeTimer(d, cb)..also(timers.add));
    addTearDown(c.dispose);
    await pump();
    expect(timers, isEmpty, reason: 'no place set');
  });

  test('a student edit arms only the gradebook timer and updates the gradebook only', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await pump();
    expect(live(full), isEmpty);
    await fire(book);
    expect(gradebookWrites(), 1);
    expect(backupWrites(), 0);
  });

  test('a key edit just before leaving is written by hide, though there are no new sheets', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await (db.update(db.quizzes)..where((q) => q.id.equals(quiz))).write(const QuizzesCompanion(name: Value('Q2')));
    await pump();
    expect(live(book), hasLength(1));
    await saver.hide(); // within the 5 s: the gradebook timer is cancelled
    expect(gradebookWrites(), 1);
    expect(backupWrites(), 0);
    await saver.hide();
    expect(gradebookWrites(), 1, reason: 'owed no longer');
  });

  test('the saver writing its own prefs does not wake it', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await db.setPref('anything', '1');
    await pump();
    expect(timers, isEmpty);
    expect(autoPending.value, isFalse);
  });

  test('no place set: nothing is written', () async {
    await addSheet();
    await pump();
    await fire(book);
    await fire(full);
    expect(fake.files, isEmpty);
  });

  test('a run that finds the lock busy arms its timer again and runs when it is free', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await pump();
    await fire(book);
    expect(gradebookWrites(), 0);
    expect(live(book), hasLength(1), reason: 're-armed');
    expect(autoPending.value, isTrue);
    held.complete();
    await pump();
    await fire(book);
    expect(gradebookWrites(), 1);
  });

  test('hide while a gradebook run is in flight still makes the full backup', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await addSheet();
    await pump();
    final inWrite = Completer<void>(), go = Completer<void>();
    fake.onWrite = (sub, name) async {
      if (name == 'Gradebook.xlsx' && !inWrite.isCompleted) {
        inWrite.complete();
        await go.future;
      }
    };
    live(book).single.fire();
    await inWrite.future;
    final hid = saver.hide();
    await pump();
    expect(backupWrites(), 0, reason: 'waits for the run holding the lock');
    go.complete();
    await hid;
    expect(backupWrites(), 1);
    expect(live(book), isEmpty);
    expect(live(full), isEmpty);
    expect(autoPending.value, isFalse);
  });

  test('hide waits for a slow gradebook run even when a later timer found the lock busy', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await addSheet();
    await pump();
    final inWrite = Completer<void>(), go = Completer<void>();
    fake.onWrite = (sub, name) async {
      if (name == 'Gradebook.xlsx' && !inWrite.isCompleted) {
        inWrite.complete();
        await go.future;
      }
    };
    live(book).single.fire();
    await inWrite.future;
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await pump();
    live(book).single.fire(); // busy: re-arms and finishes at once
    await pump();
    expect(live(book), hasLength(1));
    final hid = saver.hide();
    await pump();
    expect(backupWrites(), 0);
    go.complete();
    await hid;
    expect(backupWrites(), 1);
  });

  test('hide with the lock held elsewhere re-arms the full timer', () async {
    await db.setPref('phone_folder_uri', 'content://x');
    await addSheet();
    await pump();
    final held = Completer<void>();
    unawaited(runExclusive(() => held.future));
    await saver.hide();
    expect(backupWrites(), 0);
    expect(live(full), hasLength(1));
    held.complete();
    await pump();
    await fire(full);
    expect(backupWrites(), 1);
  });

  test('a gradebook run never clears the retry of a failed backup', () async {
    final cloud = FakeBackupFolder()..described = (where: 'Google Drive', cloud: true);
    fake.others['content://cloud'] = cloud;
    await db.setPref('cloud_folder_uri', 'content://cloud');
    await addSheet();
    await pump();
    cloud.ioError = true;
    await saver.hide();
    expect(await db.getPref('cloud_folder_error'), '1');
    cloud.ioError = false;
    await db.addStudent(classListId: cls, studentId: '2', name: 'Ben Cruz');
    await pump();
    await fire(book);
    expect(gradebookWrites(cloud), 1);
    expect(await db.getPref('cloud_folder_error'), '1', reason: 'the backup is still owed');
    await saver.hide();
    expect(backupWrites(cloud), 1);
    expect(await db.getPref('cloud_folder_error'), '');
  });
}

class _FakeTimer implements Timer {
  _FakeTimer(this.duration, this.callback);
  final Duration duration;
  final void Function() callback;
  bool _done = false;
  void also(void Function(_FakeTimer) f) => f(this);
  void fire() {
    _done = true;
    callback();
  }

  @override
  void cancel() => _done = true;
  @override
  bool get isActive => !_done;
  @override
  int get tick => 0;
}
