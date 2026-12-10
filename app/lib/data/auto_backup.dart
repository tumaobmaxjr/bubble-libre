/// The rules for automatic backups to a folder: file names and which old backups to delete.
library;

import 'dart:io';

import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import 'backup_folder.dart';
import 'backup_xlsx.dart';
import 'dates.dart' show months;
import 'db.dart';
import 'exclusive.dart';
import 'gradebook.dart';
import 'gradebook_xlsx.dart';

/// The folder's sub-folder holding the dated backups.
const backupsSub = 'Backups';
const gradebookFolderFileName = 'Gradebook.xlsx';

String backupFileName(DateTime day) =>
    'BubbleLibre backup ${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}.xlsx';

/// 'Gradebook (your edits, Dec 10).xlsx', then '... Dec 10 2).xlsx': where a teacher's edited gradebook is kept.
String gradebookEditsName(DateTime day, Set<String> taken) {
  final base = 'Gradebook (your edits, ${months[day.month - 1]} ${day.day}';
  for (var n = 1;; n++) {
    final name = '$base${n == 1 ? '' : ' $n'}).xlsx';
    if (!taken.contains(name)) return name;
  }
}

/// 'length:crc32' of a file's bytes.
String _fingerprint(List<int> b) => '${b.length}:${getCrc32(b)}';

/// True while an automatic run is going; Settings shows "Saving…".
final autoSaving = ValueNotifier<bool>(false);

/// Our dated backup names, and nothing else.
final datedBackupName = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx$');
final _leftover = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx\.(partial|old)$');

/// Our dated backups past the newest [keep], and our leftover .partial and .old files; no other name.
List<String> backupsToDelete(List<String> names, {int keep = 10}) {
  final dated = names.where(datedBackupName.hasMatch).toList()..sort(); // ISO dates sort as text
  return [...dated.take((dated.length - keep).clamp(0, dated.length)), ...names.where(_leftover.hasMatch)];
}

/// Writes today's backup and the gradebook into the teacher's folder and prunes old backups, when a folder is set
/// and there are new sheets. True if it wrote a backup; false if it had nothing to do, was skipped because something
/// else is running, or failed (a gone folder also sets `backup_folder_lost`).
/// [force] backs up even without new sheets (a folder was just picked).
Future<bool> runAutoBackup(AppDb db, BackupFolder folder, Directory temp, DateTime now, {bool force = false}) async {
  if (exclusiveBusy) return false;
  var wrote = false;
  await runExclusive(() async {
    final dir = Directory('${temp.path}/auto-backup');
    try {
      final uri = await db.getPref('backup_folder_uri');
      if (uri == null || !force && (await db.backupState()).sheetsSince == 0) return;
      autoSaving.value = true;
      var failed = false;
      final began = DateTime.now();
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final school = await db.getPref('backup_school') ?? '', teacher = await db.getPref('backup_teacher') ?? '';
      final backup = '${dir.path}/${backupFileName(now)}';
      await writeBackupXlsx(db, backup, school: school, teacher: teacher);
      await folder.write(uri, backupsSub, backupFileName(now), backup);
      final books = await gradebooks(db);
      if (books.isNotEmpty) {
        final book = File('${dir.path}/$gradebookFolderFileName');
        await book.writeAsBytes(await gradebookXlsx(books, school: school, teacher: teacher, now: now, locked: true));
        // A file whose bytes are not the ones we last wrote was edited in another app (Sheets ignores the protection): keep it.
        final bytes = await book.readAsBytes();
        final written = await db.getPref('gradebook_written');
        final names = (await folder.list(uri, '')).toSet();
        var skip = false, kept = false;
        try {
          if (names.contains(gradebookFolderFileName) && written != null) {
            final there = File('${dir.path}/there.xlsx');
            await folder.copyOut(uri, '', gradebookFolderFileName, there.path);
            final theirs = await there.readAsBytes();
            if (written != _fingerprint(theirs)) {
              final keptName = gradebookEditsName(now, names);
              await folder.rename(uri, '', gradebookFolderFileName, keptName);
              await db.setPref('gradebook_edits_kept', keptName);
              kept = true;
            }
          }
        } on PlatformException {
          skip = failed = true; // never overwrite what could not be checked or kept
        }
        if (!kept && !skip) await db.deletePref('gradebook_edits_kept');
        if (!skip) {
          await folder.write(uri, '', gradebookFolderFileName, book.path);
          await db.setPref('gradebook_written', _fingerprint(bytes));
        }
      } else {
        await db.deletePref('gradebook_edits_kept');
      }
      for (final name in backupsToDelete(await folder.list(uri, backupsSub))) {
        await folder.delete(uri, backupsSub, name);
      }
      await db.markBackedUp(at: began, inFolder: true);
      await db.setPref('backup_folder_lost', '');
      await db.setPref('backup_folder_error', failed ? '1' : '');
      wrote = true;
    } on FolderLost {
      await db.setPref('backup_folder_lost', '1');
    } catch (e) {
      debugPrint('automatic backup failed: ${e.runtimeType}'); // no message: it could carry a path or name
      try {
        await db.setPref('backup_folder_error', '1');
      } catch (_) {}
    } finally {
      autoSaving.value = false;
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
  });
  return wrote;
}
