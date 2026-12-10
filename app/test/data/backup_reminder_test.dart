import 'package:bubblelibre/data/backup_reminder.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 20, 9);
  DateTime ago(int days) => DateTime(2026, 12, 20 - days, 23);
  BackupState state({int? last, int? closed, int sheets = 5, int? oldest = 30, bool hasData = true, bool folderSet = false, bool folderLost = false, bool inFolder = true, bool error = false, String? kept, bool cloud = false}) => (
        lastBackup: last == null ? null : ago(last),
        closedAt: closed == null ? null : ago(closed),
        sheetsSince: sheets,
        oldestSince: sheets == 0 || oldest == null ? null : ago(oldest),
        hasData: hasData,
        phone: (set: folderSet, lost: folderLost, error: error, editsKept: kept, savedAt: inFolder && last != null ? ago(last) : null),
        cloud: (set: cloud, lost: false, error: false, editsKept: null, savedAt: cloud && last != null ? ago(last) : null),
        lastWhere: {if (inFolder) 'phone', if (cloud) 'cloud'},
      );
  bool shows(BackupState s) => showBackupCard(s, now);

  group('showBackupCard', () {
    test('a folder set: shows once sheets stay unbacked 8+ days (a failing folder), hidden when none are unbacked', () {
      expect(shows(state(last: 8, folderSet: true)), true);
      expect(shows(state(last: 3, folderSet: true)), false);
      expect(shows(state(last: 30, folderSet: true, sheets: 0)), false);
      expect(shows(state(last: 30, folderSet: true, folderLost: true)), true);
    });
    test('never backed up: once the oldest sheet is 7 days old', () {
      expect(shows(state(oldest: 0)), isFalse);
      expect(shows(state(oldest: 6)), isFalse);
      expect(shows(state(oldest: 7)), isTrue);
    });

    test('backed up: only more than 7 days ago', () {
      expect(shows(state(last: 7)), isFalse);
      expect(shows(state(last: 8)), isTrue);
      expect(shows(state(last: 8, oldest: 0)), isTrue); // the 7-day wait is for the first reminder only
    });

    test('closed: hidden for 7 days', () {
      expect(shows(state(last: 20, closed: 3)), isFalse);
      expect(shows(state(last: 20, closed: 7)), isFalse);
      expect(shows(state(last: 20, closed: 8)), isTrue);
      expect(shows(state(closed: 3)), isFalse);
    });

    test('no sheets since: hidden', () {
      expect(shows(state(last: 30, sheets: 0)), isFalse);
      expect(shows(state(sheets: 0)), isFalse);
    });

    test('a date in the future reads as today', () {
      expect(shows(state(last: -40)), isFalse);
      expect(shows(state(last: 20, closed: -40)), isFalse);
      expect(lastBackupLine(state(last: -40), now), 'Last backup: today');
    });
  });

  test('the Save to a folder status, most urgent first, with exact copy', () {
    String? line(BackupState s, {bool saving = false, bool pending = false}) => folderStatusLine(s, s.phone, now, saving: saving, pending: pending);
    final every = state(last: 0, sheets: 3, folderSet: true, folderLost: true, error: true, kept: 'Gradebook (your edits, Dec 10).xlsx');
    expect(line(every, saving: true), "⚠ Couldn't save. Folder not found. Tap to pick again.");
    expect(line(state(last: 0, sheets: 3, folderSet: true, kept: 'Gradebook (your edits, Dec 10).xlsx'), saving: true),
        '⚠ Gradebook.xlsx was edited outside the app. Your copy was kept as "Gradebook (your edits, Dec 10)".');
    expect(line(state(last: 0, sheets: 3, folderSet: true, error: true), saving: true), "⚠ Couldn't save last time. It tries again when you leave the app.");
    expect(line(state(last: 0, sheets: 3, folderSet: true), saving: true), '↻ Saving…');
    expect(line(state(last: 0, sheets: 3, folderSet: true), pending: true), '• Saving soon…');
    expect(line(state(last: 0, sheets: 3, folderSet: true), saving: true, pending: true), '↻ Saving…');
    expect(line(state(last: 0, sheets: 3, folderSet: true)), '• 3 new sheets. Saves when you leave the app.');
    expect(line(state(last: 0, sheets: 1, folderSet: true)), '• 1 new sheet. Saves when you leave the app.');
    expect(line(state(last: 0, sheets: 0, folderSet: true)), '✓ Saved today, 11:00 PM');
    expect(line(state(last: 1, sheets: 0, folderSet: true)), '✓ Saved yesterday, 11:00 PM');
    expect(line(state(last: 17, sheets: 0, folderSet: true)), '✓ Saved Dec 3, 11:00 PM');
    expect(line(state(last: 0, sheets: 0, folderSet: true, inFolder: false)), isNull);
    expect(line(state(last: 0, sheets: 0)), isNull);
  });

  test('the Settings line', () {
    String line(BackupState s) => lastBackupLine(s, now);
    expect(line(state(sheets: 0, hasData: false)), 'Last backup: never');
    expect(line(state()), 'Last backup: not recorded yet');
    expect(line(state(sheets: 0)), 'Last backup: not recorded yet'); // quizzes, no sheets
    expect(line(state(last: 0)), 'Last backup: today'); // 23:00 against 09:00: calendar days
    expect(line(state(last: 1)), 'Last backup: yesterday');
    expect(line(state(last: 3)), 'Last backup: 3 days ago');
    expect(line(state(last: 7)), 'Last backup: 7 days ago');
    expect(line(state(last: 12, sheets: 85)), 'Last backup: 12 days ago · 85 sheets since');
    expect(line(state(last: 12, sheets: 1)), 'Last backup: 12 days ago · 1 sheet since');
    expect(line(state(last: 12, sheets: 0)), 'Last backup: 12 days ago');
    expect(line(state(last: 0, folderSet: true)), 'Last backup: today, on this phone');
    expect(line(state(last: 1, folderSet: true)), 'Last backup: yesterday, on this phone');
    expect(line(state(last: 3, folderSet: true)), 'Last backup: 3 days ago, on this phone');
    expect(line(state(last: 12, sheets: 3, folderSet: true)), 'Last backup: 12 days ago, on this phone · 3 sheets since');
    expect(line(state(last: 0, folderSet: true, folderLost: true)), 'Last backup: today');
    expect(line(state(last: 0, folderSet: true, inFolder: false)), 'Last backup: today'); // shared by hand or restored
    expect(line(state(last: 0, folderSet: true, cloud: true)), 'Last backup: today, on this phone and in the cloud');
    expect(line(state(last: 0, cloud: true, inFolder: false)), 'Last backup: today, in the cloud');
  });

  test('the card body', () {
    expect(backupCardBody(state(last: 12, sheets: 85), now),
        'Your last backup was 12 days ago. 85 sheets were scanned since. A backup file keeps them if this phone is lost.');
    expect(backupCardBody(state(last: 12, sheets: 1), now),
        'Your last backup was 12 days ago. 1 sheet was scanned since. A backup file keeps it if this phone is lost.');
    expect(backupCardBody(state(sheets: 85), now),
        "No backup recorded yet. A backup file keeps your 85 scanned sheets if this phone is lost.");
    expect(backupCardBody(state(sheets: 1), now),
        "No backup recorded yet. A backup file keeps your 1 scanned sheet if this phone is lost.");
  });

  test('backupState counts the sheets saved after the last backup; markBackedUp starts over', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    var s = await db.backupState();
    expect((s.lastBackup, s.closedAt, s.sheetsSince, s.oldestSince, s.hasData), (null, null, 0, null, false));

    final c = await db.addClassList('Grade 8 Rizal');
    expect((await db.backupState()).hasData, isTrue);
    final quiz = await createQuiz(db, {'name': 'Q', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 5}]});
    for (final day in [1, 5]) {
      final id = await db.addSheet(quizId: quiz, classListId: c, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      await (db.update(db.sheets)..where((r) => r.id.equals(id))).write(SheetsCompanion(createdAt: Value(DateTime(2025, 12, day))));
    }
    s = await db.backupState();
    expect((s.sheetsSince, s.oldestSince), (2, DateTime(2025, 12, 1)));

    await db.setPref('last_backup_at', DateTime(2025, 12, 3).toIso8601String());
    await db.setPref('backup_card_closed_at', DateTime(2025, 12, 4).toIso8601String());
    s = await db.backupState();
    expect((s.lastBackup, s.closedAt, s.sheetsSince, s.oldestSince), (DateTime(2025, 12, 3), DateTime(2025, 12, 4), 1, DateTime(2025, 12, 5)));

    final before = DateTime.now();
    await db.markBackedUp();
    s = await db.backupState();
    expect(s.lastBackup!.isBefore(before), isFalse);
    expect((s.closedAt, s.sheetsSince), (null, 0));

    await db.markBackedUp(where: ['phone', 'cloud']);
    expect((await db.backupState()).lastWhere, {'phone', 'cloud'});
    await db.markBackedUp();
    expect((await db.backupState()).lastWhere, isEmpty);
  });
}
