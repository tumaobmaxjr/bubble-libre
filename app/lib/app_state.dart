/// What the screens need from the phone, as providers so tests can swap in fakes.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'data/auto_backup.dart';
import 'data/backup_folder.dart';
import 'data/db.dart';
import 'engine/capture.dart';
import 'engine/engine.dart';
import 'engine/phone/phone_engine.dart';
import 'feedback.dart';

/// The folder the teacher picked for automatic backup.
final backupFolderProvider = Provider<BackupFolder>((ref) => const BackupFolder());

/// The phone's database file.
final dbFileProvider = Provider<Future<File> Function()>(
    (ref) => () async => File('${(await getApplicationDocumentsDirectory()).path}/bubblelibre.sqlite'));

final dbProvider = Provider<AppDb>((ref) {
  final file = ref.read(dbFileProvider);
  final db = AppDb(driftDatabase(
      name: 'bubblelibre', native: DriftNativeOptions(databasePath: () async => (await file()).path)));
  ref.onDispose(db.close);
  return db;
});

/// Saves the gradebook soon after each change and the backup soon after each sheet; lives as long as the database.
final autoSaverProvider = Provider<AutoSaver>((ref) {
  final saver = AutoSaver(ref.watch(dbProvider), ref.watch(backupFolderProvider), ref.watch(tempDirProvider));
  ref.onDispose(saver.dispose);
  return saver;
});

/// Light, Dark or System, in pref `theme`. New installs start on Light.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  /// Done when the stored choice is in [state]: the app waits for it, so a Dark phone never flashes Light.
  late Future<void> loaded;

  @override
  ThemeMode build() {
    loaded = ref.watch(dbProvider).getPref('theme').then<void>((v) {
      if (ref.mounted) state = ThemeMode.values.asNameMap()[v] ?? ThemeMode.light;
    }).catchError((Object _) {}); // an unreadable database must still open the app; its screens say what is wrong
    return ThemeMode.light;
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(dbProvider).setPref('theme', mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

/// Pref `show_scores_in_lists`: off until the teacher turns it on, so an upgrade hides scores too.
class ShowScoresNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(dbProvider).getPref('show_scores_in_lists').then((v) {
      if (ref.mounted) state = v == 'true';
    }).catchError((Object _) {}); // unreadable: stay hidden
    return false;
  }

  Future<void> set(bool on) async {
    state = on;
    await ref.read(dbProvider).setPref('show_scores_in_lists', '$on');
  }
}

final showScoresProvider = NotifierProvider<ShowScoresNotifier, bool>(ShowScoresNotifier.new);

final scanFeedbackProvider = Provider<ScanFeedback>((ref) => ScanFeedback(ref.watch(dbProvider)));

final engineProvider = Provider<Engine>((ref) => PhoneEngine());

final captureProvider = Provider<Future<CaptureSource> Function()>((ref) => CameraCaptureSource.open);

/// Opens the phone's print/share menu; true when the teacher printed or shared it.
final printPdfProvider = Provider<Future<bool> Function(Uint8List pdf, String name)>(
    (ref) => (pdf, name) => Printing.layoutPdf(onLayout: (_) async => pdf, name: name));

/// Page 1 of a PDF as PNG bytes, for the sheet preview. Tests swap in a fake: the real one needs the phone's PDF renderer.
final sheetRasterProvider = Provider<Future<Uint8List> Function(Uint8List pdf, {double dpi})>((ref) => (pdf, {double dpi = 96}) async {
      await for (final page in Printing.raster(pdf, pages: [0], dpi: dpi)) {
        return page.toPng();
      }
      throw StateError('The sheet has no page');
    });

/// A class list file the teacher picked, as it is on the phone.
typedef PickedFile = ({String name, Uint8List bytes});

/// The Excel or CSV file the teacher picks for a class list, or null if they cancel.
final pickListProvider = Provider<Future<PickedFile?> Function()>((ref) => () async {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xls', 'csv', 'txt']);
      if (files.isEmpty) return null;
      return (name: files.first.name, bytes: await files.first.xFile.readAsBytes());
    });

/// A sheet photo the teacher picks from the phone, or null if they cancel. The picker's copy is removed at once:
/// like a camera shot, only the straightened sheet the engine makes is kept (ADR-0006).
final pickPhotoProvider = Provider<Future<Uint8List?> Function()>((ref) => () async {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty) return null;
      try {
        return await files.first.xFile.readAsBytes();
      } finally {
        await FilePicker.clearTemporaryFiles();
      }
    });

/// Writes the blank class list template to one file and opens the share menu (ADR-0006).
final shareTemplateProvider = Provider<Future<ShareResultStatus> Function(List<int> xlsx, String fileName)>((ref) => (xlsx, fileName) async =>
    shareExportFile(xlsx, fileName,
        dir: await getTemporaryDirectory(),
        share: (path) async => (await SharePlus.instance.share(ShareParams(files: [XFile(path)]))).status));

/// Writes the CSV to one file on the phone and opens the share menu; nothing is sent unless the
/// teacher sends it (ADR-0006).
final shareCsvProvider = Provider<Future<ShareResultStatus> Function(String csv, String fileName)>((ref) => (csv, fileName) async =>
    shareCsvFile(csv, fileName,
        dir: await getTemporaryDirectory(),
        share: (path) async => (await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'text/csv')]))).status));

/// Writes the student summary to one file on the phone and opens the share menu; nothing is sent unless
/// the teacher sends it (ADR-0006).
final sharePdfProvider = Provider<Future<ShareResultStatus> Function(List<int> pdf, String fileName)>((ref) => (pdf, fileName) async =>
    shareExportFile(pdf, fileName,
        dir: await getTemporaryDirectory(),
        share: (path) async => (await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/pdf')]))).status));

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Writes the gradebook to one file on the phone and opens the share menu; nothing is sent unless the
/// teacher sends it (ADR-0006).
final shareGradebookProvider = Provider<Future<ShareResultStatus> Function(List<int> xlsx, String fileName)>((ref) => (xlsx, fileName) async =>
    shareExportFile(xlsx, fileName,
        dir: await getTemporaryDirectory(),
        share: (path) async => (await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: _xlsxMime)]))).status));

final tempDirProvider = Provider<Future<Directory> Function()>((ref) => getTemporaryDirectory);

/// Opens the share menu for a backup file; nothing is sent unless the teacher sends it (ADR-0006).
final shareBackupProvider = Provider<Future<ShareResultStatus> Function(String path)>(
    (ref) => (path) async => (await SharePlus.instance.share(
        ShareParams(files: [XFile(path, mimeType: _xlsxMime)]))).status);

/// The path of a backup file the teacher picks, or null if they cancel.
final pickBackupProvider = Provider<Future<String?> Function()>((ref) => () async {
      // Any file type: phones do not know .sqlite, so a filter would hide the backup.
      final files = await FilePicker.pickFiles(type: FileType.any);
      return files.isEmpty ? null : files.first.path;
    });

/// Free bytes on the disk holding [dir], or null if they cannot be read (then a full disk shows as a write error).
final freeSpaceProvider = Provider<Future<int?> Function(Directory dir)>((ref) => (dir) async {
      try {
        final out = await Process.run('df', ['-Pk', dir.path]);
        final kb = int.tryParse((out.stdout as String).trim().split('\n').last.split(RegExp(r'\s+'))[3]);
        return out.exitCode == 0 && kb != null ? kb * 1024 : null;
      } catch (_) {
        return null;
      }
    });

/// Removes the copies the picker made of files the teacher picked.
final clearPickedFilesProvider = Provider<Future<void> Function()>((ref) => FilePicker.clearTemporaryFiles);

/// A restore failed and the old database could not be put back: it is kept as `<db>.old`, and
/// [recoverDbFiles] brings it back at the next launch.
class RestoreRollbackFailed implements Exception {
  const RestoreRollbackFailed();
}

final _folderPrefs = [for (final p in places) ...placePrefs(p)];

/// Replaces the phone's database with the backup at [path], which [AppDb.backupContents] accepted. The
/// old file is kept until the backup has opened and upgraded, so a failure leaves the phone as it was;
/// if even that fails, throws [RestoreRollbackFailed].
final restoreDbProvider = Provider<Future<void> Function(String path)>((ref) => (path) async {
      final live = await ref.read(dbFileProvider)();
      final incoming = File('${live.path}.restoring');
      final old = File('${live.path}.old');
      if (await old.exists()) throw const RestoreRollbackFailed(); // the only good copy: never overwrite it
      var swapped = false;
      try {
        await File(path).copy(incoming.path);
        await _flush(incoming);
        // Sheets printed since the backup are out there: the restored database must not reuse their ids.
        (int, Set<int>) memory = (0, <int>{});
        try {
          memory = await ref.read(dbProvider).templateIdMemory();
        } catch (_) {} // a phone too damaged to say must still be able to restore: it is the way back
        // The folder belongs to this phone, not to the backup: carry it across the swap.
        final folderPrefs = <String, String?>{};
        try {
          for (final k in _folderPrefs) {
            folderPrefs[k] = await ref.read(dbProvider).getPref(k);
          }
        } catch (_) {
          folderPrefs.clear();
        }
        await ref.read(dbProvider).close();
        await live.copy(old.path);
        await _flush(old);
        await incoming.rename(live.path); // atomic: a crash leaves one whole database or the other
        swapped = true;
        ref.invalidate(dbProvider);
        final restored = ref.read(dbProvider);
        // opening it runs the migrations
        await restored.keepTemplateIds(memory.$1, memory.$2);
        try {
          for (final e in folderPrefs.entries) {
            final v = e.value;
            v == null ? await restored.deletePref(e.key) : await restored.setPref(e.key, v);
          }
        } catch (_) {} // a folder that cannot be kept must not fail a good restore
      } catch (_) {
        if (swapped) {
          try {
            await ref.read(dbProvider).close();
          } catch (_) {} // the rename back matters more
          try {
            await _putBack(old, live);
          } catch (_) {
            ref.invalidate(dbProvider);
            throw const RestoreRollbackFailed();
          }
        } else {
          await _deleteQuietly(old); // the live file was not touched, so this is only a copy
        }
        ref.invalidate(dbProvider);
        rethrow;
      } finally {
        await _deleteQuietly(incoming);
      }
      try {
        await ref.read(dbProvider).markBackedUp(); // everything on the phone now came from a file
      } catch (_) {} // a date that cannot be saved must not fail a good restore
      await _deleteQuietly(old);
    });

/// Run before the database opens: finishes what a killed restore left, and removes backups and
/// exports lingering in [cache]. A `.old` file is deleted only once the live file is known to work. Throws if
/// that could not be decided or `.old` could not be put back; `.old` is then kept for the next launch.
Future<void> recoverDbFiles(File live, Directory cache) async {
  // Our shared copies and share_plus's copy of them (Share.kt, shareCacheFolder), which it otherwise
  // keeps until the next share. Not right after sharing: the receiving app may still be reading it.
  for (final name in ['shared-backup', 'shared-csv', 'share_plus', 'restoring-backup', 'restoring-copy', 'auto-backup']) {
    await _deleteQuietly(Directory('${cache.path}/$name'));
  }
  await _deleteQuietly(File('${live.path}.restoring'));
  final old = File('${live.path}.old');
  if (!await old.exists()) return;
  if (await _opens(live)) {
    // A kill after the swap but before the numbers were carried over: .old is their only record.
    final oldDb = AppDb.open(old);
    try {
      final (floor, used) = await oldDb.templateIdMemory();
      final liveDb = AppDb.open(live);
      try {
        await liveDb.keepTemplateIds(floor, used);
      } finally {
        await liveDb.close();
      }
    } catch (_) {
      // a .old too damaged to read must not keep the app from starting
    } finally {
      await oldDb.close().catchError((Object _) {});
    }
    await _deleteQuietly(old);
  } else {
    await _putBack(old, live);
  }
}

/// True if [file] is one of our databases and upgrades: sqlite would happily "open" a missing or
/// empty file as a new, empty database.
Future<bool> _opens(File file) async {
  final probe = AppDb.memory();
  try {
    if (!await file.exists() || await probe.backupContents(file.path) == null) return false;
  } finally {
    await probe.close();
  }
  final db = AppDb.open(file);
  try {
    await db.getPref('theme'); // opening it runs the migrations
    return true;
  } catch (_) {
    return false;
  } finally {
    await db.close().catchError((Object _) {});
  }
}

Future<void> _putBack(File old, File live) async {
  // sqlite would replay a journal left by the file being replaced onto the good copy.
  for (final suffix in ['-journal', '-wal', '-shm']) {
    await _deleteQuietly(File('${live.path}$suffix'));
  }
  await old.rename(live.path);
}

Future<void> _flush(File file) async {
  final open = await file.open(mode: FileMode.append);
  try {
    await open.flush();
  } finally {
    await open.close();
  }
}

Future<void> _deleteQuietly(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) await entity.delete(recursive: true);
  } catch (_) {} // a leftover the next launch tries again
}

/// What to tell the teacher after the share menu closes; null when they cancelled, so nothing false is said.
String? csvSharedMessage(ShareResultStatus status) => switch (status) {
      ShareResultStatus.success => 'CSV shared',
      ShareResultStatus.unavailable => 'Sent to the share menu', // the platform cannot say what the teacher did
      ShareResultStatus.dismissed => null,
    };

/// Writes [csv] to [dir] with a UTF-8 BOM (so Excel reads accented names right) and hands it to [share].
Future<ShareResultStatus> shareCsvFile(String csv, String fileName,
        {required Directory dir, required Future<ShareResultStatus> Function(String path) share}) =>
    shareExportFile([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)], fileName, dir: dir, share: share);

/// Writes [bytes] to [dir] and hands the file to [share]. The file must outlive share(): the receiving
/// app may read it later. Earlier exports are deleted first and [recoverDbFiles] clears the last one at the
/// next launch; until then this file and share_plus's copy of it are on the phone.
Future<ShareResultStatus> shareExportFile(List<int> bytes, String fileName,
    {required Directory dir, required Future<ShareResultStatus> Function(String path) share}) async {
  final shared = Directory('${dir.path}/shared-csv');
  if (await shared.exists()) await shared.delete(recursive: true);
  await shared.create(recursive: true);
  final file = File('${shared.path}/$fileName');
  await file.writeAsBytes(bytes);
  return share(file.path);
}
