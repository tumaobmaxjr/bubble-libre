/// The rules for automatic backups to a folder: file names and which old backups to delete.
library;

import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart' show getCrc32;
import 'package:drift/drift.dart' show TableUpdateQuery;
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

/// True while an [AutoSaver] timer is waiting; Settings shows "Saving soon…".
final autoPending = ValueNotifier<bool>(false);

/// Our dated backup names, and nothing else.
final datedBackupName = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx$');
final _leftover = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx\.(partial|old)$');

/// Our dated backups past the newest [keep], and our leftover .partial and .old files; no other name.
List<String> backupsToDelete(List<String> names, {int keep = 10}) {
  final dated = names.where(datedBackupName.hasMatch).toList()..sort(); // ISO dates sort as text
  return [...dated.take((dated.length - keep).clamp(0, dated.length)), ...names.where(_leftover.hasMatch)];
}

/// The two places a backup is saved to; each has its own prefs, named `<place>_<suffix>`.
const places = ['phone', 'cloud'];
const placeSuffixes = ['folder_uri', 'folder_name', 'folder_lost', 'folder_error', 'gradebook_written', 'gradebook_edits_kept', 'last_saved_at', 'writing'];

/// The prefs of one place, for turning it off or carrying them across a restore.
List<String> placePrefs(String place) => [for (final s in placeSuffixes) '${place}_$s'];

/// The single-folder prefs of earlier versions, which a restored backup may bring back.
const legacyFolderPrefs = [
  'backup_folder_uri', 'backup_folder_name', 'backup_folder_lost', 'backup_folder_error', 'gradebook_written', 'gradebook_edits_kept',
];

/// Moves an earlier version's one folder to the place that matches where it is; left alone if it cannot be asked.
Future<void> migrateSingleFolder(AppDb db, BackupFolder folder) async {
  final uri = await db.getPref('backup_folder_uri');
  if (uri == null) return;
  bool cloud;
  try {
    cloud = (await folder.describe(uri)).cloud;
  } on FolderLost {
    cloud = false; // cannot be told apart: the phone row lets the teacher pick again
  } on PlatformException {
    return; // try again next time
  }
  final to = cloud ? 'cloud' : 'phone';
  if (await db.getPref('${to}_folder_uri') == null) {
    for (final s in ['folder_uri', 'folder_name', 'folder_lost', 'folder_error']) {
      final v = await db.getPref('backup_$s');
      if (v != null) await db.setPref('${to}_$s', v);
    }
    for (final s in ['gradebook_written', 'gradebook_edits_kept']) {
      final v = await db.getPref(s);
      if (v != null) await db.setPref('${to}_$s', v);
    }
    if (await db.getPref('last_backup_where') == 'folder') {
      await db.setPref('last_backup_where', to);
      if (await db.getPref('last_backup_at') case final at?) await db.setPref('${to}_last_saved_at', at);
    }
  }
  for (final k in legacyFolderPrefs) {
    await db.deletePref(k);
  }
  await releaseUnlessUsed(db, folder, uri);
}

/// Gives up the app's permission to [uri], unless the other place still uses it (the permission belongs to the uri).
Future<void> releaseUnlessUsed(AppDb db, BackupFolder folder, String uri) async {
  for (final p in places) {
    if (await db.getPref('${p}_folder_uri') == uri) return;
  }
  await folder.release(uri);
}

Future<void> _flag(AppDb db, String place, String what) async {
  try {
    await db.setPref('${place}_folder_$what', '1');
  } catch (_) {}
}

/// Writes today's backup and the gradebook into every place that is set and prunes old backups, when there are new
/// sheets (or a place failed last time). A failure in one place never stops the other. True if at least one place
/// got the backup; false if it had nothing to do, was skipped because something else is running, or all failed
/// (a gone folder also sets that place's `_folder_lost`).
/// [force] backs up even without new sheets (a folder was just picked).
Future<bool> runAutoBackup(AppDb db, BackupFolder folder, Directory temp, DateTime now, {bool force = false}) =>
    _run(db, folder, temp, now, full: true, force: force);

/// Writes only the gradebook into every place that is set: no backup file, no pruning, no reminder reset, and no
/// new sheets needed. Same results as [runAutoBackup].
Future<bool> runAutoGradebook(AppDb db, BackupFolder folder, Directory temp, DateTime now) =>
    _run(db, folder, temp, now, full: false, force: true);

Future<bool> _run(AppDb db, BackupFolder folder, Directory temp, DateTime now, {required bool full, required bool force}) async {
  if (exclusiveBusy) return false;
  var wrote = false;
  await runExclusive(() async {
    final dir = Directory('${temp.path}/auto-backup');
    final uris = <String, String>{};
    try {
      await migrateSingleFolder(db, folder);
      for (final p in places) {
        if (await db.getPref('${p}_folder_uri') case final u?) uris[p] = u;
      }
      if (uris.isEmpty) return;
      // Nothing new: only the places that failed last time are tried again.
      final all = force || (await db.backupState()).sheetsSince > 0;
      final todo = {
        for (final e in uris.entries)
          if (all || await db.getPref('${e.key}_folder_error') == '1') e.key: e.value,
      };
      if (todo.isEmpty) return;
      autoSaving.value = true;
      final began = DateTime.now();
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final school = await db.getPref('backup_school') ?? '', teacher = await db.getPref('backup_teacher') ?? '';
      String? backup;
      if (full) {
        backup = '${dir.path}/${backupFileName(now)}';
        await writeBackupXlsx(db, backup, school: school, teacher: teacher);
      }
      final books = await gradebooks(db);
      File? book;
      if (books.isNotEmpty) {
        book = File('${dir.path}/$gradebookFolderFileName');
        await book.writeAsBytes(await gradebookXlsx(books, school: school, teacher: teacher, now: now, locked: true));
      }
      final saved = <String>[];
      for (final MapEntry(key: place, value: uri) in todo.entries) {
        try {
          final failed = await _savePlace(db, folder, place, uri, dir, backup, book, now);
          if (full) await db.setPref('${place}_last_saved_at', began.toIso8601String());
          await db.setPref('${place}_folder_lost', '');
          // a gradebook run never clears the flag: the place's backup may be what failed
          if (full || failed) await db.setPref('${place}_folder_error', failed ? '1' : '');
          saved.add(place);
        } on FolderLost {
          await _flag(db, place, 'lost');
          try {
            await db.setPref('${place}_folder_error', ''); // a lost place waits for a re-pick, not for retries
          } catch (_) {}
        } catch (e) {
          debugPrint('automatic backup failed: ${e.runtimeType}'); // no message: it could carry a path or name
          await _flag(db, place, 'error');
        }
      }
      if (saved.isNotEmpty) {
        // a gradebook is not a backup: its run leaves the reminder and its dates alone
        if (full) {
          if (all) {
            await db.markBackedUp(at: began, where: saved);
          } else {
            // a retry only: the date stands, the place joins where the last backup went
            final was = (await db.getPref('last_backup_where') ?? '').split(',').where((w) => w.isNotEmpty);
            await db.setPref('last_backup_where', {...was, ...saved}.join(','));
          }
        }
        wrote = true;
      }
    } catch (e) {
      debugPrint('automatic backup failed: ${e.runtimeType}');
      for (final p in uris.keys) {
        await _flag(db, p, 'error');
      }
    } finally {
      autoSaving.value = false;
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
  });
  return wrote;
}

/// Writes the gradebook into the existing file; `<place>_writing` names it until the write returns, so a gradebook a
/// kill left half-written is known to be ours, not a teacher's edit. A backup has no edit check, so it needs no note.
Future<void> _writeGradebook(AppDb db, BackupFolder folder, String place, String uri, String src) async {
  await db.setPref('${place}_writing', gradebookFolderFileName);
  await folder.write(uri, '', gradebookFolderFileName, src);
  await db.deletePref('${place}_writing');
}

/// Saves into one place. True if the gradebook there was left alone because it could not be checked.
Future<bool> _savePlace(AppDb db, BackupFolder folder, String place, String uri, Directory dir, String? backup, File? book, DateTime now) async {
  var failed = false;
  if (backup != null) await folder.write(uri, backupsSub, backupFileName(now), backup);
  final writtenKey = '${place}_gradebook_written', keptKey = '${place}_gradebook_edits_kept';
  if (book != null) {
    // A file whose bytes are not the ones we last wrote was edited in another app (Sheets ignores the protection): keep it.
    final bytes = await book.readAsBytes();
    final written = await db.getPref(writtenKey);
    final names = (await folder.list(uri, '')).toSet();
    var skip = false, kept = false;
    try {
      final halfWritten = await db.getPref('${place}_writing') == gradebookFolderFileName;
      if (names.contains(gradebookFolderFileName) && written != null && !halfWritten) {
        final there = File('${dir.path}/there.xlsx');
        await folder.copyOut(uri, '', gradebookFolderFileName, there.path);
        final theirs = await there.readAsBytes();
        if (written != _fingerprint(theirs)) {
          final keptName = gradebookEditsName(now, names);
          await folder.rename(uri, '', gradebookFolderFileName, keptName);
          await db.setPref(keptKey, keptName);
          kept = true;
        }
      }
    } on PlatformException {
      skip = failed = true; // never overwrite what could not be checked or kept
    }
    if (!kept && !skip) await db.deletePref(keptKey);
    if (!skip) {
      await _writeGradebook(db, folder, place, uri, book.path);
      await db.setPref(writtenKey, _fingerprint(bytes));
    }
  } else {
    await db.deletePref(keptKey);
  }
  if (backup != null) {
    for (final name in backupsToDelete(await folder.list(uri, backupsSub))) {
      await folder.delete(uri, backupsSub, name);
    }
  }
  return failed;
}

/// Keeps the folders up to date while the app is open: the gradebook [gradebookDelay] after the last change to the
/// data it shows, the full backup [fullDelay] after the last sheet, and everything when the app is hidden.
/// Scanning is never slowed: nothing is written while changes keep arriving faster than the delay.
class AutoSaver {
  AutoSaver(this.db, this.folder, this.temp,
      {this.gradebookDelay = const Duration(seconds: 5), this.fullDelay = const Duration(seconds: 60), this.timer = Timer.new}) {
    // Not prefs: the saver's own writes there must not wake it.
    _subs = [
      db.tableUpdates(TableUpdateQuery.onAllTables([db.sheets])).listen((_) {
        _arm(gradebook: true, full: true);
      }),
      db.tableUpdates(TableUpdateQuery.onAllTables([db.quizzes, db.quizClasses, db.students, db.classLists, db.studentMarks])).listen((_) {
        _arm(gradebook: true, full: false);
      }),
    ];
  }

  final AppDb db;
  final BackupFolder folder;
  final Future<Directory> Function() temp;
  final Duration gradebookDelay, fullDelay;
  /// Made by [Timer.new]; tests pass a fake that records the delays.
  final Timer Function(Duration, void Function()) timer;
  late final List<StreamSubscription<Object?>> _subs;
  Timer? _gradebookTimer, _fullTimer;
  Future<Object?>? _inFlight;
  bool _disposed = false;

  /// The run now going, if any.
  @visibleForTesting
  Future<Object?>? get inFlight => _inFlight;

  void _arm({required bool gradebook, required bool full}) {
    if (_disposed) return;
    if (gradebook) {
      _gradebookTimer?.cancel();
      _gradebookTimer = timer(gradebookDelay, () => _fire(full: false));
    }
    if (full) {
      _fullTimer?.cancel();
      _fullTimer = timer(fullDelay, () => _fire(full: true));
    }
    _pending();
  }

  void _pending() => autoPending.value = !_disposed && ((_gradebookTimer?.isActive ?? false) || (_fullTimer?.isActive ?? false));

  /// A timer fired: run, or wait for the lock by arming the same timer again, never dropping the run.
  void _fire({required bool full}) {
    if (_disposed) return;
    if (full) _gradebookTimer?.cancel(); // the full run writes the gradebook too
    _pending();
    unawaited(_attempt(full: full)); // _inFlight is set by the run itself, not by an attempt that may find the lock busy
  }

  Future<void> _attempt({required bool full}) async {
    try {
      final dir = await temp();
      if (exclusiveBusy) return _arm(gradebook: !full, full: full);
      // no await between the check above and the run taking the lock
      // both take the lock synchronously when called; only a run that really started is kept for hide() to wait for
      final run = full ? runAutoBackup(db, folder, dir, DateTime.now()) : runAutoGradebook(db, folder, dir, DateTime.now());
      _inFlight = run;
      await run;
    } catch (e) {
      debugPrint('automatic backup failed: ${e.runtimeType}');
    }
  }

  /// The app left the screen: save everything now, after a run already going has finished and freed the lock.
  Future<void> hide() async {
    _gradebookTimer?.cancel();
    _fullTimer?.cancel();
    _pending();
    try {
      await _inFlight;
    } catch (_) {} // already logged by its own attempt
    try {
      final dir = await temp();
      if (exclusiveBusy) return _arm(gradebook: false, full: true); // e.g. a manual backup: try again soon, never drop it
      await runAutoBackup(db, folder, dir, DateTime.now());
    } catch (e) {
      debugPrint('automatic backup failed: ${e.runtimeType}');
    }
  }

  void dispose() {
    _disposed = true;
    _gradebookTimer?.cancel();
    _fullTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    autoPending.value = false;
  }
}
